import * as admin from 'firebase-admin';
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { REGION } from './config';
import { isMasterEmail } from './adminAccounts';

/** Origens oficiais permitidas para chamadas CORS ao backend TrazAi. */
export const ALLOWED_CORS_ORIGINS: (string | RegExp)[] = [
  'https://saborja-delivery-582.web.app',
  'https://saborja-delivery-582.firebaseapp.com',
  /^https:\/\/([a-z0-9-]+\.)?trazai\.(com|com\.br|pt)$/,
  /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/,
];

export const MAX_DELIVERY_CODE_ATTEMPTS = 5;
export const DELIVERY_CODE_LOCKOUT_MS = 5 * 60 * 1000; // 5 minutos

const options = {
  region: REGION,
  cors: true,
  timeoutSeconds: 45,
  ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
};

/**
 * Mascara dados sensíveis (CPF, CNPJ, NIF, IBAN, PIX, Telefone) para exibição segura.
 */
export function maskSensitiveValue(
  raw: string | undefined | null,
  kind: 'doc' | 'pix' | 'iban' | 'phone' = 'doc',
): string {
  const value = String(raw ?? '').trim();
  if (!value) return '';
  if (kind === 'iban') {
    const clean = value.replace(/\s+/g, '');
    if (clean.length <= 8) return '****';
    return `${clean.slice(0, 4)} **** **** **** ${clean.slice(-4)}`;
  }
  if (kind === 'pix') {
    if (value.includes('@')) {
      const [user, domain] = value.split('@');
      const head = user.slice(0, Math.min(2, user.length));
      return `${head}***@${domain}`;
    }
    if (value.length <= 6) return '****';
    return `${value.slice(0, 3)}****${value.slice(-3)}`;
  }
  if (kind === 'phone') {
    const digits = value.replace(/\D/g, '');
    if (digits.length < 6) return '****';
    return `${digits.slice(0, 2)}*****${digits.slice(-4)}`;
  }
  // CPF / CNPJ / NIF
  const digits = value.replace(/\D/g, '');
  if (digits.length <= 4) return '****';
  return `***.***.${digits.slice(-5, -2)}-${digits.slice(-2)}`;
}

/**
 * Calcula estado de bloqueio anti-força bruta para o código de entrega de 4 dígitos.
 */
export function evaluateDeliveryCodeAttempt(params: {
  failedAttempts: number;
  lockedUntilMs: number | null;
  nowMs: number;
}): { locked: boolean; retryAfterSeconds: number; nextFailedAttempts: number; shouldLockNow: boolean } {
  if (params.lockedUntilMs && params.lockedUntilMs > params.nowMs) {
    return {
      locked: true,
      retryAfterSeconds: Math.max(1, Math.ceil((params.lockedUntilMs - params.nowMs) / 1000)),
      nextFailedAttempts: params.failedAttempts,
      shouldLockNow: false,
    };
  }
  const next = params.failedAttempts + 1;
  return {
    locked: false,
    retryAfterSeconds: 0,
    nextFailedAttempts: next,
    shouldLockNow: next >= MAX_DELIVERY_CODE_ATTEMPTS,
  };
}

/**
 * Rate limiter distribuído server-side usando coleção privada `rate_limits`.
 */
export async function enforceRateLimit(
  db: FirebaseFirestore.Firestore,
  key: string,
  maxRequests: number,
  windowSeconds: number,
): Promise<void> {
  const safeKey = key.replace(/[^a-zA-Z0-9_:-]/g, '_').slice(0, 120);
  const ref = db.collection('rate_limits').doc(safeKey);
  const nowMs = Date.now();
  const windowMs = windowSeconds * 1000;

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.data();
    const windowStartMs = Number(data?.windowStartMs ?? 0);
    const count = Number(data?.count ?? 0);

    if (!snap.exists || nowMs - windowStartMs >= windowMs) {
      tx.set(ref, {
        windowStartMs: nowMs,
        count: 1,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
      return;
    }

    if (count >= maxRequests) {
      const waitSec = Math.max(1, Math.ceil((windowStartMs + windowMs - nowMs) / 1000));
      throw new HttpsError(
        'resource-exhausted',
        `Muitas solicitações. Aguarde ${waitSec}s e tente novamente.`,
      );
    }

    tx.update(ref, {
      count: count + 1,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  });
}

/**
 * Anonimiza dados pessoais (LGPD / RGPD) nos pedidos históricos de um usuário excluído,
 * preservando os valores financeiros para fins fiscais/contábeis.
 */
export async function anonymizeUserOrders(
  db: FirebaseFirestore.Firestore,
  uid: string,
): Promise<number> {
  const snap = await db.collection('orders').where('customerId', '==', uid).get();
  if (snap.empty) return 0;

  const now = admin.firestore.FieldValue.serverTimestamp();
  let updated = 0;
  let batch = db.batch();
  let ops = 0;

  for (const docSnap of snap.docs) {
    batch.update(docSnap.ref, {
      customerName: 'Usuário removido (LGPD/RGPD)',
      customerAddress: 'Endereço anonimizado',
      destinationLat: null,
      destinationLng: null,
      notes: '',
      customerAnonymizedAt: now,
    });
    updated += 1;
    ops += 1;
    if (ops >= 400) {
      await batch.commit();
      batch = db.batch();
      ops = 0;
    }
  }
  if (ops > 0) await batch.commit();
  return updated;
}

/**
 * Verifica sessão administrativa no servidor e sincroniza Custom Claims do Firebase Auth
 * (`admin: true`, `role: 'super_admin' | 'financeiro' | 'moderacao' | 'suporte'`).
 * Evita depender de listas fixas de e-mails no código público do navegador.
 */
export const getAdminSession = onCall(options, async (request: CallableRequest) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Login obrigatório.');
  }

  const db = admin.firestore();
  const email = String(request.auth?.token?.email ?? '').trim().toLowerCase();
  const verified = request.auth?.token?.email_verified === true;
  const authTimeSec = Number(request.auth?.token?.auth_time ?? 0);
  const authAgeSeconds = authTimeSec > 0 ? Math.max(0, Math.floor(Date.now() / 1000) - authTimeSec) : 0;

  let authorized = false;
  let isMaster = false;
  let role = 'none';

  if (isMasterEmail(email, verified)) {
    authorized = true;
    isMaster = true;
    role = 'super_admin';
  } else {
    const adminDoc = await db.collection('admins').doc(uid).get();
    const data = adminDoc.data();
    if (adminDoc.exists && data?.active !== false) {
      authorized = true;
      role = String(data?.role || 'suporte');
      isMaster = role === 'super_admin';
    }
  }

  if (authorized) {
    try {
      const userRec = await admin.auth().getUser(uid);
      const currentClaims = (userRec.customClaims ?? {}) as Record<string, unknown>;
      if (currentClaims.admin !== true || currentClaims.role !== role) {
        await admin.auth().setCustomUserClaims(uid, {
          ...currentClaims,
          admin: true,
          role,
        });
      }
    } catch (_) {
      // Não bloqueia login caso claims não possam ser gravadas no emulador
    }
  }

  return {
    authorized,
    isMaster,
    role,
    authAgeSeconds,
  };
});

/**
 * LGPD / RGPD — Portabilidade: exporta todos os dados pessoais do titular autenticado.
 */
export const exportMyData = onCall(options, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Login obrigatório.');
  }

  const db = admin.firestore();
  await enforceRateLimit(db, `export_data:${uid}`, 5, 3600);

  const [userSnap, ordersSnap, ticketsSnap] = await Promise.all([
    db.collection('users').doc(uid).get(),
    db.collection('orders').where('customerId', '==', uid).limit(200).get(),
    db.collection('support_tickets').where('userId', '==', uid).limit(100).get(),
  ]);

  const profile = userSnap.data() ?? {};
  // Remove campos internos de pagamento/tokens antes de exportar
  const {
    fcmToken: _fcm,
    stripeCustomerId: _stripe,
    ...safeProfile
  } = profile;
  void _fcm;
  void _stripe;

  return {
    exportedAt: new Date().toISOString(),
    uid,
    profile: safeProfile,
    orders: ordersSnap.docs.map((d) => {
      const o = d.data();
      return {
        orderId: d.id,
        restaurantName: o.restaurantName ?? '',
        status: o.status ?? '',
        total: o.total ?? 0,
        countryCode: o.countryCode ?? 'BR',
        paymentMethod: o.paymentMethod ?? '',
        createdAt: o.createdAt?.toDate?.()?.toISOString?.() ?? null,
      };
    }),
    supportTickets: ticketsSnap.docs.map((d) => {
      const t = d.data();
      return {
        ticketId: d.id,
        subject: t.subject ?? '',
        status: t.status ?? '',
        createdAt: t.createdAt?.toDate?.()?.toISOString?.() ?? null,
      };
    }),
  };
});

/**
 * LGPD / RGPD — Direito ao esquecimento: autoexclusão segura da conta pelo próprio titular.
 * Exige ausência de pedidos em andamento, anonimiza histórico e remove Auth + Perfil + KYC.
 */
export const deleteMyAccount = onCall(options, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Login obrigatório.');
  }

  const email = String(request.auth?.token?.email ?? '').trim().toLowerCase();
  if (isMasterEmail(email, true)) {
    throw new HttpsError(
      'failed-precondition',
      'Contas Administrador Master não podem ser excluídas pelo aplicativo.',
    );
  }

  const db = admin.firestore();
  await enforceRateLimit(db, `delete_account:${uid}`, 3, 3600);

  // Impede exclusão enquanto houver pedido ativo em andamento
  const activeOrders = await db
    .collection('orders')
    .where('customerId', '==', uid)
    .where('status', 'in', [
      'aguardando_restaurante',
      'aceito',
      'preparando',
      'pronto_para_entrega',
      'a_caminho',
    ])
    .limit(1)
    .get();
  if (!activeOrders.empty) {
    throw new HttpsError(
      'failed-precondition',
      'Conclua ou aguarde a finalização do seu pedido em andamento antes de excluir a conta.',
    );
  }

  const anonymizedOrders = await anonymizeUserOrders(db, uid);

  // Remove documentos KYC e perfil
  await db.collection('users').doc(uid).collection('kyc').doc('documents').delete().catch(() => {});
  await db.collection('users').doc(uid).delete().catch(() => {});

  // Remove estabelecimentos e pratos se for conta restaurante
  const storesSnap = await db.collection('restaurants').where('ownerId', '==', uid).get();
  for (const storeDoc of storesSnap.docs) {
    const dishesSnap = await db.collection('dishes').where('restaurantId', '==', storeDoc.id).get();
    const batch = db.batch();
    for (const dishDoc of dishesSnap.docs) batch.delete(dishDoc.ref);
    batch.delete(storeDoc.ref);
    await batch.commit();
  }

  await admin.auth().deleteUser(uid).catch((err: unknown) => {
    if ((err as { code?: string })?.code !== 'auth/user-not-found') throw err;
  });

  return { ok: true, anonymizedOrders };
});

/**
 * Cofre de Documentos Privados: gera URL assinada temporária (5 min) para arquivos
 * sensíveis (KYC / comprovantes) no Firebase Storage e registra auditoria de acesso.
 */
export const getSignedDocumentUrl = onCall(options, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Login obrigatório.');
  }

  const storagePath = String(request.data?.storagePath ?? '').trim().replace(/^\/+/, '');
  if (
    !storagePath ||
    storagePath.includes('..') ||
    !/^(kyc|payouts|orders)\/[a-zA-Z0-9_./-]+$/.test(storagePath)
  ) {
    throw new HttpsError('invalid-argument', 'Caminho de documento inválido.');
  }

  const db = admin.firestore();
  await enforceRateLimit(db, `signed_doc:${uid}`, 60, 300);

  const email = String(request.auth?.token?.email ?? '').trim().toLowerCase();
  const verified = request.auth?.token?.email_verified === true;
  const isAdminUser =
    isMasterEmail(email, verified) ||
    Boolean((await db.collection('admins').doc(uid).get()).data()?.active !== false &&
      (await db.collection('admins').doc(uid).get()).exists);

  const pathOwnerUid = storagePath.split('/')[1] || '';
  if (!isAdminUser && pathOwnerUid !== uid) {
    throw new HttpsError('permission-denied', 'Sem permissão para acessar este documento.');
  }

  const bucket = admin.storage().bucket();
  const file = bucket.file(storagePath);
  const [exists] = await file.exists();
  if (!exists) {
    throw new HttpsError('not-found', 'Documento não encontrado no cofre.');
  }

  const expiresMs = Date.now() + 5 * 60 * 1000;
  const [url] = await file.getSignedUrl({
    action: 'read',
    expires: expiresMs,
  });

  if (isAdminUser) {
    await db.collection('admin_logs').add({
      action: 'Acessou documento privado (URL 5 min)',
      targetType: storagePath.startsWith('payouts/') ? 'repasse' : 'motoboy',
      targetId: pathOwnerUid || uid,
      targetName: storagePath.slice(0, 150),
      reason: 'Acesso temporário via cofre seguro',
      adminUid: uid,
      adminEmail: email || uid,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  }

  return { url, expiresAtMs: expiresMs };
});

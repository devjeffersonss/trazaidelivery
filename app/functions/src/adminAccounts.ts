import * as admin from 'firebase-admin';
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { REGION } from './config';
import { anonymizeUserOrders } from './security';

export const MASTER_ADMIN_EMAILS = new Set([
  'admin@saborja.com',
  '582jeffersons@gmail.com',
]);

const VALID_ACCOUNT_TYPES = new Set(['cliente', 'motoboy', 'restaurante']);
const VALID_APPROVAL_STATUSES = new Set([
  'aprovado',
  'pendente',
  'rejeitado',
  'suspenso',
]);
const VALID_COUNTRIES = new Set(['BR', 'PT']);

export function isMasterEmail(
  email: string | undefined,
  emailVerified: boolean,
): boolean {
  if (!emailVerified || !email) return false;
  return MASTER_ADMIN_EMAILS.has(email.trim().toLowerCase());
}

const VALID_ADMIN_ROLES = new Set([
  'none',
  'suporte',
  'moderacao',
  'financeiro',
  'super_admin',
]);

export interface NormalizedAccountUpdate {
  name?: string;
  email?: string;
  phone?: string;
  accountType?: 'cliente' | 'motoboy' | 'restaurante';
  countryCode?: 'BR' | 'PT';
  approvalStatus?: 'aprovado' | 'pendente' | 'rejeitado' | 'suspenso';
  approvalReason?: string;
  vehicle?: string;
  vehiclePlate?: string;
  adminRole?: 'none' | 'suporte' | 'moderacao' | 'financeiro' | 'super_admin';
}

export function normalizeAccountUpdate(
  raw: Record<string, unknown>,
): NormalizedAccountUpdate {
  const out: NormalizedAccountUpdate = {};

  if (typeof raw.name === 'string') {
    const name = raw.name.trim();
    if (name.length < 2 || name.length > 120) {
      throw new HttpsError(
        'invalid-argument',
        'Nome deve ter entre 2 e 120 caracteres.',
      );
    }
    out.name = name;
  }

  if (typeof raw.email === 'string') {
    const email = raw.email.trim().toLowerCase();
    if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new HttpsError('invalid-argument', 'E-mail inválido.');
    }
    out.email = email;
  }

  if (typeof raw.phone === 'string') {
    const phone = raw.phone.trim();
    if (phone.length > 32) {
      throw new HttpsError('invalid-argument', 'Telefone muito longo.');
    }
    out.phone = phone;
  }

  if (typeof raw.accountType === 'string') {
    const type = raw.accountType.trim().toLowerCase();
    if (!VALID_ACCOUNT_TYPES.has(type)) {
      throw new HttpsError(
        'invalid-argument',
        'Tipo de conta inválido (use cliente, motoboy ou restaurante).',
      );
    }
    out.accountType = type as NormalizedAccountUpdate['accountType'];
  }

  if (typeof raw.countryCode === 'string') {
    const cc = raw.countryCode.trim().toUpperCase();
    if (!VALID_COUNTRIES.has(cc)) {
      throw new HttpsError('invalid-argument', 'País inválido (use BR ou PT).');
    }
    out.countryCode = cc as NormalizedAccountUpdate['countryCode'];
  }

  if (typeof raw.approvalStatus === 'string') {
    const st = raw.approvalStatus.trim().toLowerCase();
    if (!VALID_APPROVAL_STATUSES.has(st)) {
      throw new HttpsError('invalid-argument', 'Status de aprovação inválido.');
    }
    out.approvalStatus = st as NormalizedAccountUpdate['approvalStatus'];
  }

  if (typeof raw.approvalReason === 'string') {
    out.approvalReason = raw.approvalReason.trim().slice(0, 300);
  }

  if (typeof raw.vehicle === 'string') {
    out.vehicle = raw.vehicle.trim().slice(0, 80);
  }

  if (typeof raw.vehiclePlate === 'string') {
    out.vehiclePlate = raw.vehiclePlate.trim().toUpperCase().slice(0, 20);
  }

  if (typeof raw.adminRole === 'string') {
    const role = raw.adminRole.trim().toLowerCase();
    if (!VALID_ADMIN_ROLES.has(role)) {
      throw new HttpsError('invalid-argument', 'Permissão administrativa inválida.');
    }
    out.adminRole = role as NormalizedAccountUpdate['adminRole'];
  }

  return out;
}

async function requireMasterAdmin(
  db: FirebaseFirestore.Firestore,
  request: CallableRequest,
): Promise<{ uid: string; email: string }> {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Login obrigatório.');
  }
  const email = String(request.auth?.token?.email ?? '').trim().toLowerCase();
  const verified = request.auth?.token?.email_verified === true;
  if (isMasterEmail(email, verified)) {
    return { uid, email };
  }

  const adminDoc = await db.collection('admins').doc(uid).get();
  const adminData = adminDoc.data();
  if (
    adminDoc.exists &&
    adminData?.active !== false &&
    adminData?.role === 'super_admin'
  ) {
    return { uid, email: email || String(adminData.email || uid) };
  }

  throw new HttpsError(
    'permission-denied',
    'Ação restrita ao Administrador Master (Super Admin).',
  );
}

async function isTargetProtectedMaster(
  db: FirebaseFirestore.Firestore,
  targetUid: string,
  targetEmail: string,
): Promise<boolean> {
  if (MASTER_ADMIN_EMAILS.has(targetEmail.trim().toLowerCase())) {
    return true;
  }
  const targetAdmin = await db.collection('admins').doc(targetUid).get();
  const data = targetAdmin.data();
  return Boolean(
    targetAdmin.exists && data?.active !== false && data?.role === 'super_admin',
  );
}

async function syncOwnedRestaurantsStatus(
  db: FirebaseFirestore.Firestore,
  ownerUid: string,
  approvalStatus: string,
  approvalReason: string,
): Promise<void> {
  const storesSnap = await db
    .collection('restaurants')
    .where('ownerId', '==', ownerUid)
    .get();
  if (storesSnap.empty) return;
  const batch = db.batch();
  const now = admin.firestore.FieldValue.serverTimestamp();
  for (const docSnap of storesSnap.docs) {
    const patch: Record<string, unknown> = {
      approvalStatus,
      approvalReason,
      updatedAt: now,
    };
    if (approvalStatus === 'suspenso' || approvalStatus === 'rejeitado') {
      patch.isOpen = false;
    }
    batch.update(docSnap.ref, patch);
  }
  await batch.commit();
}

const options = {
  region: REGION,
  cors: true,
  timeoutSeconds: 45,
  ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
};

const MASTER_REAUTH_WINDOW_SECONDS = 30 * 60; // 30 minutos

function requireRecentMasterAuth(request: CallableRequest): void {
  const authTime = Number(request.auth?.token?.auth_time ?? 0);
  if (authTime <= 0) return;
  const ageSec = Math.floor(Date.now() / 1000) - authTime;
  if (ageSec > MASTER_REAUTH_WINDOW_SECONDS) {
    throw new HttpsError(
      'failed-precondition',
      'Por segurança, faça login novamente (reautenticação Master) antes de excluir uma conta.',
      { reason: 'reauth_required' },
    );
  }
}

/**
 * Gestão Master de Contas Cadastradas (Usuários Comuns, Motoboys e Estabelecimentos).
 * actions: 'update' | 'suspend' | 'activate' | 'delete'
 */
export const manageRegisteredAccount = onCall(options, async (request) => {
  const db = admin.firestore();
  const actor = await requireMasterAdmin(db, request);
  const input = (request.data ?? {}) as Record<string, unknown>;
  const action = String(input.action ?? '').trim().toLowerCase();
  const targetUid = String(input.targetUid ?? '').trim();

  if (!['update', 'suspend', 'activate', 'delete'].includes(action)) {
    throw new HttpsError('invalid-argument', 'Ação inválida.');
  }
  if (!targetUid || targetUid.includes('/') || targetUid.length > 128) {
    throw new HttpsError('invalid-argument', 'UID da conta inválido.');
  }
  if (targetUid === actor.uid) {
    throw new HttpsError(
      'failed-precondition',
      'Você não pode suspender, alterar privilégios ou excluir a própria conta Master.',
    );
  }

  const userRef = db.collection('users').doc(targetUid);
  const userSnap = await userRef.get();
  const existing = userSnap.data() ?? {};
  const targetEmail = String(existing.email ?? '').trim();
  const targetName = String(existing.name || targetEmail || targetUid).trim();

  const targetIsRootMaster = MASTER_ADMIN_EMAILS.has(targetEmail.toLowerCase());
  const actorIsRootMaster = MASTER_ADMIN_EMAILS.has(actor.email.toLowerCase());
  if (targetIsRootMaster || (!actorIsRootMaster && await isTargetProtectedMaster(db, targetUid, targetEmail))) {
    throw new HttpsError(
      'permission-denied',
      'Não é permitido modificar, suspender ou excluir a conta Master principal.',
    );
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  const authApi = admin.auth();

  const writeLog = async (logAction: string, reason = '') => {
    await db.collection('admin_logs').add({
      action: logAction.slice(0, 60),
      targetType:
        existing.accountType === 'motoboy'
          ? 'motoboy'
          : existing.accountType === 'restaurante'
            ? 'estabelecimento'
            : 'usuario',
      targetId: targetUid,
      targetName: targetName.slice(0, 150),
      reason: reason.slice(0, 300),
      adminUid: actor.uid,
      adminEmail: actor.email,
      createdAt: now,
    });
  };

  if (action === 'suspend') {
    const reason = String(input.reason ?? '').trim().slice(0, 300);
    if (!reason) {
      throw new HttpsError(
        'invalid-argument',
        'Informe o motivo da suspensão.',
      );
    }
    await userRef.set(
      {
        approvalStatus: 'suspenso',
        approvalReason: reason,
        updatedAt: now,
      },
      { merge: true },
    );
    await syncOwnedRestaurantsStatus(db, targetUid, 'suspenso', reason);
    try {
      await authApi.updateUser(targetUid, { disabled: true });
      await authApi.revokeRefreshTokens(targetUid);
    } catch (err: unknown) {
      const code = (err as { code?: string })?.code;
      if (code !== 'auth/user-not-found') throw err;
    }
    await writeLog('Suspendeu conta (Master)', reason);
    return { ok: true, action, targetUid, approvalStatus: 'suspenso' };
  }

  if (action === 'activate') {
    await userRef.set(
      {
        approvalStatus: 'aprovado',
        approvalReason: '',
        updatedAt: now,
      },
      { merge: true },
    );
    await syncOwnedRestaurantsStatus(db, targetUid, 'aprovado', '');
    try {
      await authApi.updateUser(targetUid, { disabled: false });
    } catch (err: unknown) {
      const code = (err as { code?: string })?.code;
      if (code !== 'auth/user-not-found') throw err;
    }
    await writeLog('Reativou conta (Master)', '');
    return { ok: true, action, targetUid, approvalStatus: 'aprovado' };
  }

  if (action === 'update') {
    const patch = normalizeAccountUpdate(input);
    if (Object.keys(patch).length === 0) {
      throw new HttpsError(
        'invalid-argument',
        'Nenhuma alteração informada.',
      );
    }
    const { adminRole, ...profilePatch } = patch;
    const firestorePatch: Record<string, unknown> = {
      ...profilePatch,
      updatedAt: now,
    };
    if (profilePatch.approvalStatus === 'aprovado' && profilePatch.approvalReason === undefined) {
      firestorePatch.approvalReason = '';
    }

    const authPatch: admin.auth.UpdateRequest = {};
    if (profilePatch.name) authPatch.displayName = profilePatch.name;
    if (profilePatch.email && profilePatch.email !== targetEmail.toLowerCase()) {
      authPatch.email = profilePatch.email;
    }
    if (profilePatch.approvalStatus === 'suspenso') {
      authPatch.disabled = true;
    } else if (profilePatch.approvalStatus === 'aprovado') {
      authPatch.disabled = false;
    }

    if (Object.keys(authPatch).length > 0) {
      try {
        await authApi.updateUser(targetUid, authPatch);
        if (authPatch.disabled === true) {
          await authApi.revokeRefreshTokens(targetUid);
        }
      } catch (err: unknown) {
        const code = (err as { code?: string })?.code;
        if (code === 'auth/email-already-exists') {
          throw new HttpsError(
            'already-exists',
            'Este e-mail já está em uso por outra conta.',
          );
        }
        if (code !== 'auth/user-not-found') throw err;
      }
    }

    if (Object.keys(profilePatch).length > 0) {
      await userRef.set(firestorePatch, { merge: true });
    }
    if (profilePatch.approvalStatus) {
      await syncOwnedRestaurantsStatus(
        db,
        targetUid,
        profilePatch.approvalStatus,
        String(firestorePatch.approvalReason ?? ''),
      );
    }

    if (adminRole !== undefined) {
      const adminDocRef = db.collection('admins').doc(targetUid);
      if (adminRole === 'none') {
        await adminDocRef.delete().catch(() => {});
        await authApi.setCustomUserClaims(targetUid, { admin: false, role: null }).catch(() => {});
      } else {
        await adminDocRef.set(
          {
            uid: targetUid,
            email: profilePatch.email || targetEmail,
            name: profilePatch.name || targetName,
            role: adminRole,
            active: true,
            updatedAt: now,
            updatedBy: actor.email,
          },
          { merge: true },
        );
        await authApi.setCustomUserClaims(targetUid, { admin: true, role: adminRole }).catch(() => {});
      }
    }

    await writeLog(
      adminRole !== undefined
        ? `Alterou permissão para ${adminRole} (Master)`
        : 'Modificou dados da conta (Master)',
      `Campos: ${Object.keys(patch).join(', ')}`,
    );
    return { ok: true, action, targetUid, updatedFields: Object.keys(patch) };
  }

  // action === 'delete'
  requireRecentMasterAuth(request);
  const reason = String(input.reason ?? 'Exclusão definitiva pelo Master').trim().slice(0, 300);

  // Anonimiza pedidos antigos do usuário (LGPD/RGPD) preservando valores contábeis
  const anonymizedOrders = await anonymizeUserOrders(db, targetUid);

  // Remove documentos KYC privados
  await db.collection('users').doc(targetUid).collection('kyc').doc('documents').delete().catch(() => {});

  // Remove estabelecimentos e pratos vinculados a esta conta (se for estabelecimento)
  const storesSnap = await db
    .collection('restaurants')
    .where('ownerId', '==', targetUid)
    .get();
  for (const storeDoc of storesSnap.docs) {
    const dishesSnap = await db
      .collection('dishes')
      .where('restaurantId', '==', storeDoc.id)
      .get();
    const batch = db.batch();
    for (const dishDoc of dishesSnap.docs) {
      batch.delete(dishDoc.ref);
    }
    batch.delete(storeDoc.ref);
    await batch.commit();
  }

  if (userSnap.exists) {
    await userRef.delete();
  }

  try {
    await authApi.deleteUser(targetUid);
  } catch (err: unknown) {
    const code = (err as { code?: string })?.code;
    if (code !== 'auth/user-not-found') throw err;
  }

  await writeLog('Excluiu conta definitivamente (Master)', reason);
  return {
    ok: true,
    action,
    targetUid,
    deletedRestaurants: storesSnap.size,
    anonymizedOrders,
  };
});

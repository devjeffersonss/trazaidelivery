import * as admin from 'firebase-admin';
import * as logger from 'firebase-functions/logger';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { REGION, round2 } from '../config';
import { sendPushToUser } from '../utils/fcm';

const ADMIN_EMAILS = new Set([
  'admin@saborja.com',
  '582jeffersons@gmail.com',
]);

const options = {
  region: REGION,
  timeoutSeconds: 30,
  ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
};

export interface WalletSummary {
  totalEarned: number;
  totalWithdrawnOrPending: number;
  availableBalance: number;
  minPayout: number;
  currency: string;
}

export async function computePartnerWallet(
  db: FirebaseFirestore.Firestore,
  uid: string,
  role: 'restaurante' | 'motoboy',
  countryCode: string,
): Promise<WalletSummary> {
  const orderField = role === 'restaurante' ? 'restaurantOwnerId' : 'courierId';
  const [ordersSnap, payoutsSnap] = await Promise.all([
    db.collection('orders').where(orderField, '==', uid).get(),
    db.collection('payout_requests').where('requesterUid', '==', uid).get(),
  ]);

  let totalEarned = 0;
  for (const doc of ordersSnap.docs) {
    const o = doc.data();
    if (o.status !== 'entregue') continue;
    if ((o.countryCode ?? 'BR') !== countryCode) continue;
    if (role === 'restaurante') {
      totalEarned += Number(o.restaurantNetAmount ?? 0);
    } else {
      totalEarned += Number(o.courierNetAmount ?? 0) + Number(o.courierTip ?? 0);
    }
  }

  let totalWithdrawnOrPending = 0;
  for (const doc of payoutsSnap.docs) {
    const p = doc.data();
    if (p.status === 'rejeitado') continue;
    if ((p.countryCode ?? 'BR') !== countryCode) continue;
    totalWithdrawnOrPending += Number(p.amount ?? 0);
  }

  const earned = round2(totalEarned);
  const withdrawn = round2(totalWithdrawnOrPending);
  const available = round2(Math.max(0, earned - withdrawn));
  const isPt = countryCode === 'PT';

  return {
    totalEarned: earned,
    totalWithdrawnOrPending: withdrawn,
    availableBalance: available,
    minPayout: isPt ? 5.0 : 10.0,
    currency: isPt ? 'EUR' : 'BRL',
  };
}

/**
 * Permite que Lojistas e Motoboys solicitem saque do saldo disponível
 * com cálculo autoritativo no servidor (impede saque acima do saldo real).
 */
export const requestPayout = onCall(options, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Login obrigatório.');

  const input = (request.data ?? {}) as Record<string, unknown>;
  const db = admin.firestore();
  const userSnap = await db.collection('users').doc(uid).get();
  const profile = userSnap.data() ?? {};
  const role = String(profile.accountType ?? '');
  if (role !== 'restaurante' && role !== 'motoboy') {
    throw new HttpsError('permission-denied', 'Apenas estabelecimentos e motoboys podem solicitar saques.');
  }

  const countryCode = String(input.countryCode ?? profile.countryCode ?? 'BR').toUpperCase() === 'PT'
    ? 'PT'
    : 'BR';
  const payoutMethod = countryCode === 'PT' ? 'iban' : 'pix';
  const destination = String(input.payoutDestination ?? '').trim();
  const amount = round2(Number(input.amount ?? 0));
  const note = String(input.note ?? '').trim().slice(0, 180);

  if (countryCode === 'PT') {
    const cleanIban = destination.replace(/\s+/g, '').toUpperCase();
    if (!/^PT50[0-9]{21}$/.test(cleanIban)) {
      throw new HttpsError('invalid-argument', 'Informe um IBAN português válido (ex.: PT50 seguido de 21 dígitos).');
    }
  } else if (destination.length < 5 || destination.length > 120) {
    throw new HttpsError('invalid-argument', 'Informe uma chave PIX válida (CPF/CNPJ, e-mail, celular ou chave aleatória).');
  }

  const wallet = await computePartnerWallet(db, uid, role, countryCode);
  if (!Number.isFinite(amount) || amount < wallet.minPayout) {
    throw new HttpsError(
      'failed-precondition',
      `O valor mínimo para saque é ${countryCode === 'PT' ? '€ 5,00' : 'R$ 10,00'}.`,
    );
  }
  if (amount > wallet.availableBalance + 0.001) {
    throw new HttpsError('failed-precondition', 'Saldo disponível insuficiente para este saque.');
  }

  const payoutRef = db.collection('payout_requests').doc();
  const now = admin.firestore.FieldValue.serverTimestamp();
  await payoutRef.set({
    requesterUid: uid,
    requesterRole: role,
    requesterName: String(profile.name ?? 'Parceiro TrazAi').trim(),
    requesterEmail: String(profile.email ?? request.auth?.token?.email ?? '').trim(),
    countryCode,
    currency: wallet.currency,
    amount,
    payoutMethod,
    payoutDestination: countryCode === 'PT'
      ? destination.replace(/\s+/g, '').toUpperCase()
      : destination,
    status: 'pendente',
    note,
    adminNote: '',
    createdAt: now,
    updatedAt: now,
    processedBy: null,
    processedAt: null,
  });

  logger.info('requestPayout.created', {
    payoutId: payoutRef.id,
    uid,
    role,
    countryCode,
    amount,
  });

  return {
    ok: true,
    id: payoutRef.id,
    amount,
    availableBalanceAfter: round2(Math.max(0, wallet.availableBalance - amount)),
  };
});

/**
 * Permite que o Administrador aprove, marque como pago ou rejeite um saque.
 */
export const processPayoutRequest = onCall(options, async (request) => {
  const uid = request.auth?.uid;
  const email = String(request.auth?.token?.email ?? '').toLowerCase();
  if (!uid) throw new HttpsError('unauthenticated', 'Login obrigatório.');

  const db = admin.firestore();
  const callerSnap = await db.collection('users').doc(uid).get();
  const isAdmin =
    ADMIN_EMAILS.has(email) || callerSnap.data()?.accountType === 'admin';
  if (!isAdmin) {
    throw new HttpsError('permission-denied', 'Acesso restrito ao administrador.');
  }

  const input = (request.data ?? {}) as Record<string, unknown>;
  const payoutId = String(input.payoutId ?? '').trim();
  const nextStatus = String(input.status ?? '').trim();
  const adminNote = String(input.adminNote ?? '').trim().slice(0, 240);

  if (!payoutId || !['aprovado', 'pago', 'rejeitado'].includes(nextStatus)) {
    throw new HttpsError('invalid-argument', 'Dados de processamento inválidos.');
  }

  const ref = db.collection('payout_requests').doc(payoutId);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError('not-found', 'Solicitação de saque não encontrada.');
  }
  const payout = snap.data()!;
  if (payout.status === 'pago' || payout.status === 'rejeitado') {
    throw new HttpsError('failed-precondition', 'Esta solicitação já foi finalizada.');
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  await ref.update({
    status: nextStatus,
    adminNote,
    processedBy: email || uid,
    processedAt: now,
    updatedAt: now,
  });

  const amountLabel = payout.countryCode === 'PT'
    ? `€ ${Number(payout.amount ?? 0).toFixed(2).replace('.', ',')}`
    : `R$ ${Number(payout.amount ?? 0).toFixed(2).replace('.', ',')}`;

  const title = nextStatus === 'pago'
    ? 'Repasse enviado!'
    : nextStatus === 'aprovado'
    ? 'Saque aprovado'
    : 'Saque recusado';
  const body = nextStatus === 'pago'
    ? `Seu saque de ${amountLabel} foi transferido para ${payout.payoutDestination}.`
    : nextStatus === 'aprovado'
    ? `Seu saque de ${amountLabel} foi aprovado e entrou na fila de transferência.`
    : `Seu saque de ${amountLabel} foi recusado.${adminNote ? ` Motivo: ${adminNote}` : ''}`;

  await sendPushToUser(String(payout.requesterUid ?? ''), {
    title,
    body,
    data: { type: 'payout_update', payoutId, status: nextStatus },
  }).catch(() => {});

  return { ok: true, id: payoutId, status: nextStatus };
});

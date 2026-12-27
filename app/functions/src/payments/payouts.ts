import * as admin from 'firebase-admin';
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { REGION, round2 } from '../config';
import { attachReceipt, correctDuplicate, readReceipt } from './payoutReview';
import { sendLocalizedPushToUser } from '../utils/fcm';

const ADMIN_EMAILS = new Set(['admin@saborja.com', '582jeffersons@gmail.com']);
const options = {
  region: REGION,
  timeoutSeconds: 30,
  ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
};

type Role = 'restaurante' | 'motoboy';
type Data = FirebaseFirestore.DocumentData;
type Transaction = FirebaseFirestore.Transaction;

export interface WalletSummary {
  totalEarned: number;
  totalWithdrawnOrPending: number;
  availableBalance: number;
  minPayout: number;
  currency: string;
}

function orderEarnings(order: Data, role: Role): number {
  if (order.status !== 'entregue' || order.paymentStatus !== 'pago' ||
      order.paymentMethod === 'dinheiro') return 0;
  // Net snapshots already include the courier tip. Historical orders used 10%.
  const items = round2(Math.max(0, Number(order.subtotal ?? 0) - Number(order.discount ?? 0)));
  const delivery = Number(order.deliveryFee ?? 0);
  const tip = Number(order.courierTip ?? 0);
  const amount = role === 'restaurante'
    ? order.restaurantNetPayout ?? order.restaurantNetAmount ??
      (items - (order.restaurantPlatformFee ?? round2(items * 0.1)))
    : order.courierNetPayout ?? ((order.courierNetAmount ??
      (delivery - (order.courierPlatformFee ?? round2(delivery * 0.1)))) + tip);
  return Number.isFinite(amount) ? round2(Math.max(0, amount)) : 0;
}

export async function computePartnerWallet(
  db: FirebaseFirestore.Firestore, uid: string, role: Role, countryCode: string,
  tx?: Transaction, allocation?: { amount: number; shares: { orderId: string; amount: number }[] },
): Promise<WalletSummary> {
  const orderField = role === 'restaurante' ? 'restaurantOwnerId' : 'courierId';
  const read = (collection: string, key: string) => {
    const query = db.collection(collection).where(key, '==', uid);
    return tx ? tx.get(query) : query.get();
  };
  const [orders, requests, transfers] = await Promise.all([
    read('orders', orderField), read('payout_requests', 'requesterUid'), read('payouts', 'recipientId'),
  ]);
  let earnedCents = 0;
  let reservedCents = 0;
  const eligible: { id: string; date: number; cents: number }[] = [];
  const allocated = new Map<string, number>();
  let legacyCents = 0;
  for (const doc of orders.docs) {
    const order = doc.data();
    if ((order.countryCode ?? 'BR') === countryCode) {
      const cents = Math.round(orderEarnings(order, role) * 100);
      earnedCents += cents;
      if (allocation && cents > 0) {
        eligible.push({ id: doc.id, date: order.createdAt?.toMillis?.() ?? 0, cents });
      }
    }
  }
  for (const doc of [...requests.docs, ...transfers.docs]) {
    const payout = doc.data();
    if ((payout.countryCode ?? 'BR') !== countryCode ||
        (payout.requesterRole ?? payout.recipientRole) !== role ||
        !['pendente', 'aprovado', 'pago'].includes(payout.status)) continue;
    const cents = Math.round(Math.max(0, Number(payout.amount)) * 100);
    reservedCents += cents;
    if (allocation && Array.isArray(payout.orderShares)) {
      for (const share of payout.orderShares) {
        allocated.set(share.orderId, (allocated.get(share.orderId) ?? 0) + Math.round(share.amount * 100));
      }
    } else {
      legacyCents += cents;
    }
  }
  if (allocation && earnedCents - reservedCents >= Math.round(allocation.amount * 100)) {
    // Older transfers had no per-order breakdown. Consume their balance first.
    let remaining = Math.round(allocation.amount * 100);
    eligible.sort((a, b) => a.date - b.date || a.id.localeCompare(b.id));
    for (const order of eligible) {
      const free = Math.max(0, order.cents - (allocated.get(order.id) ?? 0));
      const used = Math.min(free, legacyCents);
      legacyCents -= used;
      const share = Math.min(remaining, free - used);
      if (share > 0) allocation.shares.push({ orderId: order.id, amount: share / 100 });
      remaining -= share;
      if (!remaining) break;
    }
    if (remaining > 0) throw new HttpsError('failed-precondition', 'Confira os pedidos da carteira.');
  }
  const isPt = countryCode === 'PT';
  return {
    totalEarned: earnedCents / 100,
    totalWithdrawnOrPending: reservedCents / 100,
    availableBalance: Math.max(0, earnedCents - reservedCents) / 100,
    minPayout: isPt ? 5 : 10,
    currency: isPt ? 'EUR' : 'BRL',
  };
}

function destinationFor(value: unknown, country: string): string {
  const destination = String(value ?? '').trim();
  if (country === 'PT') {
    const iban = destination.replace(/\s+/g, '').toUpperCase();
    if (/^PT50\d{21}$/.test(iban) && BigInt(iban.slice(4) + '252950') % 97n === 1n) {
      return iban;
    }
  } else {
    const email = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    const randomKey = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
    const digits = destination.replace(/[.\/\s()-]/g, '');
    if (destination.length <= 120 && (email.test(destination) || randomKey.test(destination) ||
        /^(?:\d{11}|\d{14}|\+55\d{10,11})$/.test(digits))) return destination;
  }
  throw new HttpsError('invalid-argument', 'Destino inválido.', { reason: 'destination' });
}

async function reserve(
  db: FirebaseFirestore.Firestore, uid: string, input: Data, actor?: string,
) {
  const country = String(input.countryCode ?? 'BR').toUpperCase();
  if (!['BR', 'PT'].includes(country)) throw new HttpsError('invalid-argument', 'País inválido.');
  const amount = input.amount;
  if (typeof amount !== 'number' || !Number.isFinite(amount) || amount !== round2(amount) ||
      amount < (country === 'PT' ? 5 : 10)) {
    throw new HttpsError('invalid-argument', 'Valor inválido.', { reason: 'amount' });
  }
  const destination = destinationFor(input.payoutDestination, country);
  const periodLabel = String(input.periodLabel ?? '').trim().slice(0, 80);
  if (actor && (!periodLabel || !['pago', 'pendente'].includes(input.status))) {
    throw new HttpsError('invalid-argument', 'Informe o período e o status.');
  }
  const key = String(input.requestId ?? '');
  if (key && !/^[a-zA-Z0-9_-]{16,64}$/.test(key)) {
    throw new HttpsError('invalid-argument', 'Identificador inválido.');
  }
  const collection = db.collection(actor ? 'payouts' : 'payout_requests');
  const ref = key ? collection.doc(uid + '_' + key) : collection.doc();
  const userRef = db.doc('users/' + uid);
  return db.runTransaction(async tx => {
    const [profileDoc, existing] = await Promise.all([tx.get(userRef), tx.get(ref)]);
    const profile = profileDoc.data() ?? {};
    const role = profile.accountType;
    if (!['restaurante', 'motoboy'].includes(role) || (profile.approvalStatus ?? 'aprovado') !== 'aprovado') {
      throw new HttpsError('permission-denied', 'Parceiro sem aprovação.', { reason: 'approval' });
    }
    if (existing.exists) {
      const record = existing.data()!;
      if (record.amount !== amount || record.countryCode !== country ||
          (record.pixKey ?? record.payoutDestination) !== destination) {
        throw new HttpsError('already-exists', 'Solicitação já registrada.');
      }
      return { ok: true, id: ref.id, amount, status: record.status };
    }
    if (actor) {
      const previous = await tx.get(collection.where('recipientId', '==', uid));
      if (previous.docs.some(doc => {
        const record = doc.data();
        return (record.countryCode ?? 'BR') === country &&
          record.amount === amount && record.periodLabel === periodLabel;
      })) {
        throw new HttpsError('already-exists', 'Repasse já registrado para este período.');
      }
    }
    const allocation = { amount, shares: [] };
    const wallet = await computePartnerWallet(db, uid, role, country, tx, allocation);
    if (amount > wallet.availableBalance) {
      throw new HttpsError('failed-precondition', 'Saldo insuficiente.', { reason: 'balance' });
    }
    const now = admin.firestore.FieldValue.serverTimestamp();
    const name = String(profile.name || 'Parceiro TrazAi').trim().slice(0, 120);
    const common = {
      countryCode: country, amount, createdAt: now, updatedAt: now, orderShares: allocation.shares,
    };
    // Serialize reservations from both channels even when the payout queries are empty.
    tx.update(userRef, { updatedAt: now });
    if (actor) {
      const status = input.status;
      tx.create(ref, {
        ...common, recipientId: uid, recipientRole: role, recipientName: name,
        pixKey: destination, periodLabel, status, paidAt: status === 'pago' ? now : null,
        ordersCount: 0, notes: String(input.note ?? '').trim().slice(0, 300), createdBy: actor,
      });
    } else {
      tx.create(ref, {
        ...common, requesterUid: uid, requesterRole: role, requesterName: name,
        requesterEmail: String(profile.email ?? '').trim(), currency: wallet.currency,
        payoutMethod: country === 'PT' ? 'iban' : 'pix', payoutDestination: destination,
        status: 'pendente', note: String(input.note ?? '').trim().slice(0, 180),
        adminNote: '', processedBy: null, processedAt: null,
      });
    }
    return { ok: true, id: ref.id, amount, availableBalanceAfter: round2(wallet.availableBalance - amount) };
  });
}

export const requestPayout = onCall(options, async request => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Login obrigatório.');
  if (request.data?.action === 'readReceipt') return readReceipt(admin.firestore(), request.data, uid);
  return reserve(admin.firestore(), uid, request.data ?? {});
});

async function requireAdmin(db: FirebaseFirestore.Firestore, request: CallableRequest) {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Login obrigatório.');
  const email = String(request.auth?.token?.email ?? '').toLowerCase();
  if (!(request.auth?.token?.email_verified === true && ADMIN_EMAILS.has(email)) &&
      !(await db.doc('admins/' + uid).get()).exists) {
    throw new HttpsError('permission-denied', 'Acesso restrito ao administrador.');
  }
  return email || uid;
}

export const processPayoutRequest = onCall(options, async request => {
  const db = admin.firestore();
  const actor = await requireAdmin(db, request);
  const input = request.data ?? {};
  if (input.action === 'correctDuplicate') return correctDuplicate(db, input, request.auth!.uid, actor);
  if (input.action === 'attachReceipt') return attachReceipt(db, input, request.auth!.uid, actor);
  if (input.action === 'readReceipt') return readReceipt(db, input);
  if (input.action === 'manual') {
    const recipient = String(input.recipientId ?? '');
    if (!recipient || recipient.includes('/')) throw new HttpsError('invalid-argument', 'Parceiro inválido.');
    return reserve(db, recipient, input, actor);
  }
  const id = String(input.payoutId ?? '').trim();
  const status = String(input.status ?? '');
  const manual = input.action === 'settleManual';
  if (!id || id.includes('/') || !['aprovado', 'pago', 'rejeitado'].includes(status) ||
      (manual && status !== 'pago')) {
    throw new HttpsError('invalid-argument', 'Dados de processamento inválidos.');
  }
  const ref = db.collection(manual ? 'payouts' : 'payout_requests').doc(id);
  const note = String(input.adminNote ?? '').trim().slice(0, 240);
  const payout = await db.runTransaction(async tx => {
    const data = (await tx.get(ref)).data();
    if (!data) throw new HttpsError('not-found', 'Solicitação não encontrada.');
    if (data.status !== 'pendente' && !(data.status === 'aprovado' && status !== 'aprovado')) {
      throw new HttpsError('failed-precondition', 'Solicitação já processada.');
    }
    const now = admin.firestore.FieldValue.serverTimestamp();
    if (status !== 'rejeitado') {
      const uid = data.requesterUid ?? data.recipientId;
      const role = data.requesterRole ?? data.recipientRole;
      const profile = (await tx.get(db.doc('users/' + uid))).data();
      if (!profile || profile.accountType !== role || (profile.approvalStatus ?? 'aprovado') !== 'aprovado') {
        throw new HttpsError('failed-precondition', 'Parceiro sem aprovação.');
      }
      const wallet = await computePartnerWallet(db, uid, role, data.countryCode ?? 'BR', tx);
      if (wallet.totalWithdrawnOrPending > wallet.totalEarned) {
        throw new HttpsError('failed-precondition', 'Saldo insuficiente. Confira os repasses anteriores.');
      }
    }
    tx.update(ref, manual ? { status, paidAt: now, updatedAt: now } :
      { status, adminNote: note, processedBy: actor, processedAt: now, updatedAt: now });
    return data;
  });
  const targetUid = String(payout.requesterUid ?? payout.recipientId ?? '').trim();
  if (targetUid) {
    await sendLocalizedPushToUser(targetUid, locale => {
      const amount = new Intl.NumberFormat(locale, {
        style: 'currency', currency: payout.countryCode === 'PT' ? 'EUR' : 'BRL',
      }).format(payout.amount);
      const title = locale === 'en'
        ? ({ pago: 'Payout paid', aprovado: 'Payout approved', rejeitado: 'Payout declined' })[status]
        : ({ pago: 'Repasse pago', aprovado: 'Saque aprovado', rejeitado: 'Saque recusado' })[status];
      return { title: title!, body: amount, data: { type: 'payout_update', payoutId: id, status } };
    }, payout.countryCode).catch(() => {});
  }
  return { ok: true, id, status };
});

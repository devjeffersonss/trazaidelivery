import * as admin from 'firebase-admin';
import { HttpsError } from 'firebase-functions/v2/https';
import { randomUUID } from 'node:crypto';

type Data = FirebaseFirestore.DocumentData;
type Ref = FirebaseFirestore.DocumentReference;
type Transaction = FirebaseFirestore.Transaction;
const limit = 3 * 1024 * 1024;

export function payoutRef(db: FirebaseFirestore.Firestore, input: Data): Ref {
  const id = input.payoutId;
  if (typeof id !== 'string' || !id || id.includes('/') || id.length > 240) {
    throw new HttpsError('invalid-argument', 'Identificador inválido.');
  }
  return db.collection(input.manual === true ? 'payouts' : 'payout_requests').doc(id);
}

export function owner(data: Data): string {
  return data.requesterUid ?? data.recipientId;
}

function audit(tx: Transaction, ref: Ref, data: Data, uid: string, actor: string, action: string, reason: string) {
  tx.create(ref.firestore.collection('admin_logs').doc(), {
    action, targetType: 'repasse', targetId: ref.id,
    targetName: String(data.requesterName ?? data.recipientName ?? 'Parceiro').slice(0, 150),
    adminUid: uid, adminEmail: actor, reason, createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });
}

export async function correctDuplicate(db: FirebaseFirestore.Firestore, input: Data, uid: string, actor: string) {
  const ref = payoutRef(db, input);
  const keep = payoutRef(db, { payoutId: input.keepId, manual: input.keepManual });
  const reason = String(input.reason ?? '').trim();
  if (ref.path === keep.path || !reason || reason.length > 240 || input.confirmed !== true) {
    throw new HttpsError('invalid-argument', 'Confirme o registro a manter e o motivo da correção.');
  }
  return db.runTransaction(async tx => {
    const [duplicate, original] = (await tx.getAll(ref, keep)).map(snap => snap.data());
    if (!duplicate || !original) throw new HttpsError('not-found', 'Repasse não encontrado.');
    const active = ['pendente', 'aprovado', 'pago'];
    if (!active.includes(duplicate.status) || !active.includes(original.status) ||
        duplicate.duplicatesCorrected || owner(duplicate) !== owner(original) ||
        (duplicate.requesterRole ?? duplicate.recipientRole) !== (original.requesterRole ?? original.recipientRole) ||
        (duplicate.countryCode ?? 'BR') !== (original.countryCode ?? 'BR') ||
        duplicate.amount !== original.amount ||
        (duplicate.periodLabel && original.periodLabel && duplicate.periodLabel !== original.periodLabel) ||
        (duplicate.status === 'pago' && original.status !== 'pago')) {
      throw new HttpsError('failed-precondition', 'Os registros não podem ser conciliados como duplicados.');
    }
    const now = admin.firestore.FieldValue.serverTimestamp();
    tx.update(ref, {
      status: 'duplicado', updatedAt: now,
      correction: { keptPath: keep.path, previousStatus: duplicate.status, reason, by: actor, at: now },
    });
    tx.update(keep, { duplicatesCorrected: admin.firestore.FieldValue.increment(1), updatedAt: now });
    audit(tx, ref, duplicate, uid, actor, 'Corrigiu repasse duplicado',
      `Mantido ${keep.path} • ${duplicate.amount} • ${reason}`);
    return { ok: true, id: ref.id, status: 'duplicado' };
  });
}

function receiptFile(ref: Ref, key: string) {
  // This prefix is private. All access goes through the authenticated functions.
  const bucket = admin.storage().bucket();
  return bucket.file(`private/payout-receipts/${ref.path}/${key}`);
}

function parseReceipt(input: Data) {
  const raw = input.base64;
  if (typeof raw !== 'string' || raw.length > 4 * Math.ceil(limit / 3)) {
    throw new HttpsError('invalid-argument', 'Comprovante acima de 3 MB.');
  }
  const bytes = Buffer.from(raw, 'base64');
  const mimeType = bytes.subarray(0, 5).toString() === '%PDF-' ? 'application/pdf'
    : bytes.subarray(0, 8).toString('hex') === '89504e470d0a1a0a' ? 'image/png'
    : bytes.subarray(0, 3).toString('hex') === 'ffd8ff' ? 'image/jpeg' : null;
  if (!mimeType || bytes.length < 16 || bytes.length > limit || bytes.toString('base64') !== raw) {
    throw new HttpsError('invalid-argument', 'Use um PDF, PNG ou JPEG válido de até 3 MB.');
  }
  return { bytes, mimeType };
}

export async function attachReceipt(db: FirebaseFirestore.Firestore, input: Data, uid: string, actor: string) {
  const ref = payoutRef(db, input);
  const { bytes, mimeType } = parseReceipt(input);
  const current = (await ref.get()).data();
  if (current?.status !== 'pago' || current.receipt) {
    throw new HttpsError('failed-precondition', 'O repasse precisa estar pago e sem comprovante.');
  }
  const key = randomUUID();
  const file = receiptFile(ref, key);
  await file.save(bytes, {
    resumable: false, metadata: { contentType: mimeType, cacheControl: 'private, no-store' },
    preconditionOpts: { ifGenerationMatch: 0 },
  });
  try {
    await db.runTransaction(async tx => {
      const data = (await tx.get(ref)).data();
      if (data?.status !== 'pago' || data.receipt) {
        throw new HttpsError('failed-precondition', 'O repasse foi alterado. Confira o histórico.');
      }
      const now = admin.firestore.FieldValue.serverTimestamp();
      tx.update(ref, { receipt: { key, mimeType, size: bytes.length, by: actor, at: now }, updatedAt: now });
      audit(tx, ref, data, uid, actor, 'Anexou comprovante de repasse', mimeType);
    });
  } catch (error) {
    const saved = (await ref.get()).data();
    if (saved?.receipt?.key !== key) await file.delete({ ignoreNotFound: true });
    throw error;
  }
  return { ok: true };
}

export async function readReceipt(db: FirebaseFirestore.Firestore, input: Data, partnerUid?: string) {
  const ref = payoutRef(db, input);
  const data = (await ref.get()).data();
  if (!data || (partnerUid && owner(data) !== partnerUid)) {
    throw new HttpsError('permission-denied', 'Comprovante indisponível.');
  }
  if (!data.receipt) throw new HttpsError('not-found', 'Comprovante não encontrado.');
  const [bytes] = await receiptFile(ref, data.receipt.key).download();
  return { ok: true, mimeType: data.receipt.mimeType, base64: bytes.toString('base64') };
}

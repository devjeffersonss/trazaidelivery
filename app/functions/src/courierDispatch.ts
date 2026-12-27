import * as admin from 'firebase-admin';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { haversineKm, REGION } from './config';

type Data = FirebaseFirestore.DocumentData;
function validPoint(lat: unknown, lng: unknown): boolean {
  return typeof lat === 'number' && Math.abs(lat) <= 90 &&
    typeof lng === 'number' && Math.abs(lng) <= 180;
}

export function canPair(first: Data, next: Data, store: Data, lat: number, lng: number): boolean {
  if (first.countryCode !== next.countryCode || first.isExternalDispatch || next.isExternalDispatch ||
      !validPoint(lat, lng) || !validPoint(store.latitude, store.longitude) ||
      !validPoint(first.destinationLat, first.destinationLng) ||
      !validPoint(next.destinationLat, next.destinationLng)) return false;
  return haversineKm(lat, lng, store.latitude, store.longitude) <= 4.5 &&
    haversineKm(first.destinationLat, first.destinationLng, next.destinationLat, next.destinationLng) <= 4.5;
}

export const acceptDelivery = onCall({ region: REGION }, async request => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Login necessário.');
  const { orderId, courierLat, courierLng } = request.data ?? {};
  if (typeof orderId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(orderId) ||
      ((courierLat != null || courierLng != null) && !validPoint(courierLat, courierLng))) {
    throw new HttpsError('invalid-argument', 'Dados inválidos.');
  }
  const db = admin.firestore();
  const orderRef = db.doc('orders/' + orderId);
  const lock = db.doc('courier_dispatch/' + uid);
  return db.runTransaction(async tx => {
    const [orderDoc, profileDoc] = await tx.getAll(orderRef, db.doc('users/' + uid), lock);
    const order = orderDoc.data();
    const profile = profileDoc.data();
    if (!profile || profile.accountType !== 'motoboy' ||
        (profile.approvalStatus ?? 'aprovado') !== 'aprovado' || profile.isOnline === false) {
      throw new HttpsError('permission-denied', 'Entregador indisponível.');
    }
    if (order?.status === 'a_caminho' && order.courierId === uid) return { ok: true };
    if (!order || order.status !== 'pronto_para_entrega' || order.courierId ||
        (order.countryCode ?? 'BR') !== (profile.countryCode ?? 'BR') ||
        order.declinedCourierIds?.includes(uid)) {
      throw new HttpsError('failed-precondition', 'Corrida indisponível.');
    }
    const current = await tx.get(db.collection('orders').where('courierId', '==', uid)
      .where('status', '==', 'a_caminho').limit(2));
    if (current.size >= 2) throw new HttpsError('failed-precondition', 'Limite de duas corridas.');
    if (current.size === 1) {
      const store = (await tx.get(db.doc('restaurants/' + order.restaurantId))).data();
      if (!store || !canPair(current.docs[0].data(), order, store, courierLat, courierLng)) {
        throw new HttpsError('failed-precondition', 'A segunda corrida precisa estar próxima.');
      }
    }
    const now = admin.firestore.FieldValue.serverTimestamp();
    tx.set(lock, { updatedAt: now });
    tx.update(orderRef, {
      courierId: uid,
      courierName: String(profile.name || 'Motoboy').slice(0, 120),
      courierVehicle: String(request.data.courierVehicle ?? '').slice(0, 80),
      ...(courierLat == null ? {} : { courierLat, courierLng, courierUpdatedAt: now }),
      status: 'a_caminho', acceptedAt: now, pickedUpAt: null, updatedAt: now,
    });
    return { ok: true };
  });
});

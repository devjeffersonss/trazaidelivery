import * as admin from 'firebase-admin';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { calculateAuthoritativePricing, regionalTariff } from './config';
import { calculateOrderDistanceKm, parseCustomizedDishId } from './payments/checkoutQuote';

export const storeMenu = onCall({ region: 'southamerica-east1' }, async request => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Login necessário.');
  const { restaurantId, destinationLat, destinationLng } = request.data ?? {};
  if (typeof restaurantId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(restaurantId)) {
    throw new HttpsError('invalid-argument', 'Loja inválida.');
  }
  const db = admin.firestore();
  const [storeDoc, configDoc, profileDoc] = await db.getAll(
    db.doc('restaurants/' + restaurantId), db.doc('platform_config/default'),
    db.doc('users/' + request.auth.uid),
  );
  const store = storeDoc.data();
  if (!store || (store.approvalStatus ?? 'aprovado') !== 'aprovado') {
    throw new HttpsError('not-found', 'Loja indisponível.');
  }
  const config = configDoc.data() ?? {};
  const profile = profileDoc.data() ?? {};
  const countryCode = store.countryCode === 'PT' ? 'PT' : 'BR';
  const tariff = regionalTariff(countryCode, config);
  const orders = await db.collection('orders').where('restaurantId', '==', restaurantId)
    .select('status', 'items', 'rating', 'isExternalDispatch').limit(300).get();
  const counts = new Map<string, number>();
  const stars = [0, 0, 0, 0, 0];
  for (const doc of orders.docs) {
    const order = doc.data();
    if (order.status !== 'entregue' || order.isExternalDispatch) continue;
    if (Number.isInteger(order.rating) && order.rating >= 1 && order.rating <= 5) {
      stars[order.rating - 1]++;
    }
    for (const item of order.items ?? []) {
      if (typeof item.dishId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(item.dishId)) continue;
      const id = parseCustomizedDishId(item.dishId).baseDishId;
      if (Number.isSafeInteger(item.quantity) && item.quantity > 0) {
        counts.set(id, (counts.get(id) ?? 0) + item.quantity);
      }
    }
  }
  const popular = [...counts].sort((a, b) => b[1] - a[1]).map(([id]) => id);
  if (destinationLat == null || destinationLng == null || store.latitude == null || store.longitude == null) {
    return { popular, stars };
  }
  const distanceKm = await calculateOrderDistanceKm(store, {destinationLat, destinationLng});
  const freeShipping = config.plusEnabled !== false && profile.isPlusMember === true &&
    (!profile.plusExpiresAt || profile.plusExpiresAt.toMillis() > Date.now()) &&
    distanceKm <= tariff.plusFreeDeliveryMaxKm;
  const price = calculateAuthoritativePricing({subtotal: 0, config, countryCode, distanceKm, freeShipping});
  return { popular, stars, deliveryFee: freeShipping ? 0 : price.deliveryFee,
    outsideRadius: distanceKm > (tariff.maxDeliveryKm ?? 25) };
});

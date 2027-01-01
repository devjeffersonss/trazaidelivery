import * as admin from 'firebase-admin';
import * as logger from 'firebase-functions/logger';
import { HttpsError } from 'firebase-functions/v2/https';
import tzLookup from 'tz-lookup';
import { calculateAuthoritativePricing, haversineKm, regionalTariff, round2 } from '../config';

type Data = FirebaseFirestore.DocumentData;

export function availableCredit(history: FirebaseFirestore.QuerySnapshot, profile: Data, country: string) {
  let balance = (profile.countryCode ?? 'BR') === country ? Number(profile.referralBonusBalance ?? 0) : 0;
  for (const doc of history.docs) {
    const order = doc.data();
    if ((order.countryCode ?? 'BR') !== country || ['cancelado','recusado'].includes(order.status)) continue;
    if (order.status === 'entregue' && (order.paymentConfirmedAt || order.checkoutVerifiedAt)) {
      balance += Number(order.cashbackEarned ?? 0);
    }
    balance -= Number(order.cashbackUsed ?? 0);
  }
  return round2(balance);
}

export function requireValid(condition: unknown, reason = 'invalid'): asserts condition {
  if (!condition) throw new HttpsError('failed-precondition', 'Confira os dados do pedido.', { reason });
}

function docId(id: unknown): string {
  requireValid(typeof id === 'string' && /^[\w-]{1,128}$/.test(id), 'invalid_id');
  return id;
}

function clean(value: unknown, limit: number): string {
  requireValid(typeof value === 'string' && value.length <= limit, 'invalid_text');
  return value.trim();
}

export interface ParsedDishKey {
  rawDishId: string;
  baseDishId: string;
  groupSelections: Map<number, number[]>;
  optionSelections: number[];
}

function optionIndices(value: string): number[] {
  const seen = new Set<number>();
  const result: number[] = [];
  for (const token of value.split('-')) {
    const [index, count = 1] = token.split('x').map(Number);
    requireValid(!seen.has(index) && count >= 1 && count <= 10, 'invalid_options');
    seen.add(index);
    for (let n = 0; n < count; n++) result.push(index);
  }
  return result;
}

export function parseCustomizedDishId(raw: unknown): ParsedDishKey {
  const rawDishId = docId(raw);
  const match = rawDishId.match(/^([\w-]+?)((?:_g\d+_\d+(?:x\d+)?(?:-\d+(?:x\d+)?)*)+)?(?:_o_(\d+(?:x\d+)?(?:-\d+(?:x\d+)?)*))?$/);
  const groupsPart = match?.[2] ?? '';
  const optionsPart = match?.[3] ?? '';
  if (!match || (!groupsPart && !optionsPart)) {
    return {
      rawDishId,
      baseDishId: rawDishId,
      groupSelections: new Map(),
      optionSelections: [],
    };
  }
  const groupSelections = new Map<number, number[]>();
  if (groupsPart) {
    for (const groupMatch of groupsPart.matchAll(/_g(\d+)_(\d+(?:x\d+)?(?:-\d+(?:x\d+)?)*)/g)) {
      const gi = Number(groupMatch[1]);
      requireValid(!groupSelections.has(gi), 'invalid_options');
      const indices = optionIndices(groupMatch[2]);
      groupSelections.set(gi, indices);
    }
  }
  const optionSelections = optionsPart ? optionIndices(optionsPart) : [];
  return {
    rawDishId,
    baseDishId: match[1],
    groupSelections,
    optionSelections,
  };
}

function storeClock(store: Data, now: Date) {
  const hasCoords =
    typeof store.latitude === 'number' && Number.isFinite(store.latitude) && Math.abs(store.latitude) <= 90 &&
    typeof store.longitude === 'number' && Number.isFinite(store.longitude) && Math.abs(store.longitude) <= 180;
  const zone = hasCoords
    ? tzLookup(store.latitude, store.longitude)
    : (store.countryCode === 'PT' ? 'Europe/Lisbon' : 'America/Sao_Paulo');
  const local = new Intl.DateTimeFormat('en-GB', {
    timeZone: zone, weekday: 'short', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  }).formatToParts(now);
  const get = (type: string) => local.find(p => p.type === type)?.value;
  return get;
}

export function inSaleWindow(store: Data, window: unknown, now = new Date()): boolean {
  if (window == null) return true;
  if (typeof window !== 'string' || !/^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$/.test(window)) return false;
  const get = storeClock(store, now);
  const minute = Number(get('hour')) * 60 + Number(get('minute'));
  const [start, end] = window.split('-').map(t => Number(t.slice(0, 2)) * 60 + Number(t.slice(3)));
  if (start === end) return false;
  return start < end ? minute >= start && minute < end : minute >= start || minute < end;
}

export function storeOpen(store: Data, now = new Date()): boolean {
  if (!store || store.isOpen === false || (store.approvalStatus ?? 'aprovado') !== 'aprovado') return false;
  const schedule = store.weeklySchedule;
  if (!store.autoScheduleEnabled || !schedule || !Object.keys(schedule).length) return true;
  const get = storeClock(store, now);
  const days = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
  const day = days.indexOf(get('weekday')!.toLowerCase());
  const minute = Number(get('hour')) * 60 + Number(get('minute'));
  const time = (s: string) => {
    if (!/^([01]?\d|2[0-3]):[0-5]\d$/.test(s)) return NaN;
    const [h, m] = s.split(':').map(Number);
    return h * 60 + m;
  };
  return [false, true].some(previous => {
    const slot = schedule[days[previous ? (day + 6) % 7 : day]];
    if (!slot || slot.enabled === false) return false;
    const start = time(slot.open ?? '08:00');
    const end = time(slot.close ?? '22:00');
    if (!Number.isFinite(start + end)) return false;
    return previous ? end < start && minute < end :
      minute >= start && (end < start || minute < end);
  });
}

function parseDistanceKm(raw: unknown): number | null {
  if (typeof raw !== 'string' || !raw.trim()) return null;
  const match = raw.match(/(\d+(?:[.,]\d+)?)/);
  if (!match) return null;
  const numeric = Number(match[1].replace(',', '.'));
  if (!Number.isFinite(numeric) || numeric <= 0) return null;
  return Math.max(1, Math.min(80, Math.round(numeric * 10) / 10));
}

function validLatLng(lat: unknown, lng: unknown): boolean {
  return typeof lat === 'number' && Number.isFinite(lat) && Math.abs(lat) <= 90 &&
    typeof lng === 'number' && Number.isFinite(lng) && Math.abs(lng) <= 180;
}

export async function calculateOrderDistanceKm(store: Data, input: Data): Promise<number> {
  const storeHasCoords = validLatLng(store.latitude, store.longitude);
  const destProvided = input.destinationLat != null || input.destinationLng != null;
  const destHasCoords = validLatLng(input.destinationLat, input.destinationLng);
  if (storeHasCoords) {
    // Loja com GPS cadastrado exige coordenadas reais do destino para impedir
    // pedidos fora do raio máximo (maxDeliveryKm) ou frete artificial de 2,5 km.
    requireValid(destHasCoords, 'missing_location');
  } else {
    if (destProvided) {
      requireValid(destHasCoords, 'missing_location');
    }
    logger.warn('checkoutQuote.missing_store_coordinates', {
      restaurantName: String(store.name ?? ''),
    });
    return parseDistanceKm(store.distance) ?? 2.5;
  }

  const coords = [store.longitude, store.latitude, input.destinationLng, input.destinationLat];
  const path = coords.map(n => n.toFixed(6));
  const coordPair = `${path.slice(0, 2)};${path.slice(2)}`;

  // 1. Mapbox Directions v5 (com trânsito ao vivo), mantendo paridade 1:1 com OsrmRoutingService no app Flutter.
  const mapboxToken = (process.env.MAPBOX_ACCESS_TOKEN || '').trim();
  if (mapboxToken) {
    try {
      const mbUrl =
        `https://api.mapbox.com/directions/v5/mapbox/driving-traffic/${coordPair}` +
        `?overview=false&access_token=${encodeURIComponent(mapboxToken)}`;
      const mbReply = await fetch(mbUrl, { signal: AbortSignal.timeout(7000) });
      if (mbReply.ok) {
        const mbResult = await mbReply.json() as { routes?: { distance: number }[] };
        const meters = mbResult.routes?.[0]?.distance;
        if (typeof meters === 'number' && Number.isFinite(meters) && meters >= 0) {
          return Math.max(1, Math.min(80, Math.round(meters / 100) / 10));
        }
      }
      logger.warn('checkoutQuote.mapbox_fallback', { status: mbReply.status });
    } catch (error) {
      logger.warn('checkoutQuote.mapbox_fallback', {
        message: error instanceof Error ? error.message : 'fetch_failed',
      });
    }
  }

  // 2. OSRM (VPS própria via OSRM_BASE_URL ou fallback público)
  const origin = process.env.OSRM_BASE_URL || 'https://router.project-osrm.org';
  try {
    const reply = await fetch(`${origin}/route/v1/driving/${coordPair}?overview=false`, {
      signal: AbortSignal.timeout(8000),
    });
    if (reply.ok) {
      const result = await reply.json() as { routes?: { distance: number }[] };
      const meters = result.routes?.[0]?.distance;
      if (typeof meters === 'number' && Number.isFinite(meters) && meters >= 0) {
        return Math.max(1, Math.min(80, Math.round(meters / 100) / 10));
      }
    }
    logger.warn('checkoutQuote.osrm_fallback', { status: reply.status });
  } catch (error) {
    logger.warn('checkoutQuote.osrm_fallback', {
      message: error instanceof Error ? error.message : 'fetch_failed',
    });
  }

  const straightKm = haversineKm(store.latitude, store.longitude, input.destinationLat, input.destinationLng);
  return Math.max(1, Math.min(80, Math.round(Math.max(1, straightKm * 1.25) * 10) / 10));
}

export function catalogItems(input: Data, dishes: Data[], store: Data) {
  const seen = new Set<string>();
  const qtyByBaseDish = new Map<string, number>();
  return dishes.map((dish, index) => {
    const { dishId, quantity } = input.items[index];
    const note = clean(input.items[index].note ?? '', 180);
    const lineKey = JSON.stringify([dishId, note]);
    const parsed = parseCustomizedDishId(dishId);
    requireValid(!seen.has(lineKey) && dish?.restaurantId === input.restaurantId &&
      dish.available !== false && Number.isSafeInteger(quantity) && quantity > 0 && quantity <= 99 &&
      Number.isFinite(dish.price) && dish.price >= 0, 'invalid_item');
    requireValid(inSaleWindow(store, dish.saleWindow), 'item_unavailable');
    seen.add(lineKey);
    const totalBaseQty = (qtyByBaseDish.get(parsed.baseDishId) ?? 0) + quantity;
    requireValid(dish.stockQuantity == null || dish.stockQuantity >= totalBaseQty, 'out_of_stock');
    qtyByBaseDish.set(parsed.baseDishId, totalBaseQty);

    const groups = Array.isArray(dish.optionGroups) ? dish.optionGroups : [];
    const flatOptions = Array.isArray(dish.options) ? dish.options : [];
    let extraPrice = 0;
    const chosenNames: string[] = [];

    for (const [gi, indices] of parsed.groupSelections.entries()) {
      requireValid(gi >= 0 && gi < groups.length, 'invalid_options');
      const group = groups[gi];
      const groupItems = Array.isArray(group?.items) ? group.items : [];
      const maxSelect = Math.max(1, Number(group?.maxSelect ?? 1));
      requireValid(indices.length <= maxSelect, 'invalid_options');
      for (const ii of new Set(indices)) {
        requireValid(ii >= 0 && ii < groupItems.length, 'invalid_options');
        const opt = groupItems[ii];
        const add = Number(opt?.extraPrice ?? 0);
        requireValid(Number.isFinite(add) && add >= 0, 'invalid_options');
        const count = indices.filter(i => i === ii).length;
        extraPrice += add * count;
        if (typeof opt?.name === 'string' && opt.name.trim()) chosenNames.push((count > 1 ? count + 'x ' : '') + opt.name.trim());
      }
    }
    for (let gi = 0; gi < groups.length; gi++) {
      const group = groups[gi];
      const minSelect = Math.max(0, Number(group?.minSelect ?? 0));
      const groupItems = Array.isArray(group?.items) ? group.items : [];
      if (minSelect > 0 && groupItems.length > 0) {
        requireValid((parsed.groupSelections.get(gi)?.length ?? 0) >= minSelect, 'invalid_options');
      }
    }
    for (const oi of new Set(parsed.optionSelections)) {
      requireValid(oi >= 0 && oi < flatOptions.length, 'invalid_options');
      const opt = flatOptions[oi];
      const add = Number(opt?.extraPrice ?? 0);
      requireValid(Number.isFinite(add) && add >= 0, 'invalid_options');
      const count = parsed.optionSelections.filter(i => i === oi).length;
      extraPrice += add * count;
      if (typeof opt?.name === 'string' && opt.name.trim()) chosenNames.push((count > 1 ? count + 'x ' : '') + opt.name.trim());
    }

    const unitPrice = round2(Number(dish.price) + extraPrice);
    const name = chosenNames.length > 0 ? `${dish.name} (${chosenNames.join(', ')})` : dish.name;
    return { dishId, name, restaurantName: store.name, unitPrice, quantity, ...(note ? {note} : {}) };
  });
}

function paymentDetailsLabel(paymentMethod: unknown, changeFor: unknown): string {
  if (paymentMethod === 'dinheiro') {
    const change = clean(changeFor ?? '', 40);
    return change ? `Dinheiro (troco p/ ${change})` : 'Dinheiro na entrega';
  }
  switch (paymentMethod) {
    case 'pix':
      return 'PIX';
    case 'mbway':
      return 'MB WAY';
    case 'multibanco':
      return 'Multibanco';
    case 'cartao_debito':
      return 'Cartão de Débito';
    case 'cartao_credito':
      return 'Cartão de Crédito';
    default:
      return 'Pagamento no app';
  }
}

export async function quote(db: FirebaseFirestore.Firestore, uid: string, input: Data) {
  const restaurantId = docId(input.restaurantId);
  requireValid(Array.isArray(input.items) && input.items.length > 0 && input.items.length <= 50, 'empty_items');
  const parsedItems = input.items.map((row: Data) => parseCustomizedDishId(row?.dishId));
  const uniqueBaseIds = [...new Set(parsedItems.map((p: ParsedDishKey) => p.baseDishId))];
  const refs = uniqueBaseIds.map(baseId => db.collection('dishes').doc(baseId));
  const [storeDoc, profileDoc, configDoc, ...productDocs] = await db.getAll(
    db.collection('restaurants').doc(restaurantId), db.collection('users').doc(uid),
    db.doc('platform_config/default'), ...refs);
  const store = storeDoc.data()!;
  const profile = profileDoc.data() ?? {};
  const cfg = configDoc.data() ?? {};
  requireValid(cfg.maintenanceMode !== true, 'maintenance');
  const countryCode = store?.countryCode === 'PT' ? 'PT' : 'BR';
  requireValid(countryCode === input.countryCode, 'country_mismatch');
  requireValid(!cfg.maintenanceMode, 'maintenance_mode');
  requireValid(!['restaurante', 'motoboy'].includes(profile.accountType), 'account_type');
  requireValid(storeOpen(store), 'store_closed');
  const dishByBaseId = new Map<string, Data>();
  uniqueBaseIds.forEach((baseId, idx) => {
    const data = productDocs[idx]?.data();
    if (data) dishByBaseId.set(baseId, data);
  });
  const items = catalogItems(
    input,
    parsedItems.map((p: ParsedDishKey) => dishByBaseId.get(p.baseDishId)!),
    store,
  );
  const subtotal = round2(items.reduce((sum, item) => sum + item.unitPrice * item.quantity, 0));
  const courierTip = input.courierTip;
  const activeTariff = regionalTariff(countryCode, cfg);
  requireValid(subtotal >= activeTariff.minOrderValue, 'min_order');
  requireValid(Number.isFinite(courierTip) && courierTip >= 0 && courierTip <= 500, 'invalid_tip');
  const distanceKm = await calculateOrderDistanceKm(store, input);
  requireValid(distanceKm <= activeTariff.maxDeliveryKm, 'max_distance');
  const couponCode = clean(input.couponCode ?? '', 64);
  let couponId = '';
  let discount = 0;
  let restaurantDiscount = 0;
  let freeShipping = false;
  let customerHistory: FirebaseFirestore.QuerySnapshot | null = null;
  async function getCustomerHistory() {
    if (!customerHistory) {
      customerHistory = await db.collection('orders').where('customerId', '==', uid).get();
    }
    return customerHistory;
  }
  if (couponCode) {
    const doc = input.couponId ? await db.collection('coupons').doc(docId(input.couponId)).get() : null;
    const coupon = doc?.data();
    requireValid(Boolean(coupon), 'coupon_invalid');
    const isFirstOrderCoupon = coupon?.firstOrderOnly === true;
    if (isFirstOrderCoupon || coupon?.onePerUser === true) {
      const history = await getCustomerHistory();
      const nonCanceled = history.docs
        .map(d => d.data())
        .filter(o => !['cancelado', 'recusado'].includes(o.status));
      if (isFirstOrderCoupon) {
        requireValid(nonCanceled.length === 0, 'coupon_first_order_only');
      }
      if (coupon?.onePerUser === true) {
        const alreadyUsed = nonCanceled.some(
          o => String(o.couponCode ?? '').trim().toUpperCase() === couponCode,
        );
        requireValid(!alreadyUsed, 'coupon_already_used');
      }
    }
    requireValid((coupon!.code ?? doc!.id).trim().toUpperCase() === couponCode &&
      coupon!.active !== false && subtotal >= (coupon!.minOrderValue ?? 0) &&
      (!coupon!.expiresAt || coupon!.expiresAt.toMillis() > Date.now()) &&
      (!coupon!.maxUses || (coupon!.usedCount ?? 0) < coupon!.maxUses), 'coupon_invalid');
    couponId = doc!.id;
    requireValid(coupon!.fundedBy !== 'restaurante' ||
      (coupon!.restaurantId === restaurantId && coupon!.ownerId === store.ownerId &&
        coupon!.type !== 'free_shipping'), 'coupon_invalid');
    freeShipping = coupon!.type === 'free_shipping';
    discount = freeShipping ? 0 : coupon!.type === 'percent' ?
      round2(subtotal * coupon!.value / 100) : round2(Number(coupon!.value ?? 0));
    if (coupon!.fundedBy === 'restaurante') restaurantDiscount = Math.min(discount, subtotal);
    discount = Math.min(subtotal, Math.max(0, round2(discount)));
  }
  const cashbackUsed = input.cashbackUsed ?? 0;
  requireValid(Number.isFinite(cashbackUsed) && cashbackUsed >= 0, 'cashback_invalid');
  if (cashbackUsed > 0) {
    const history = await getCustomerHistory();
    requireValid(cashbackUsed <= availableCredit(history, profile, countryCode) &&
      cashbackUsed <= round2(subtotal - discount), 'cashback_insufficient');
  }
  const isPlusOrder = cfg.plusEnabled !== false && profile.isPlusMember === true &&
    (!profile.plusExpiresAt || profile.plusExpiresAt.toMillis() > Date.now());
  const { customerTotal: total, ...pricing } = calculateAuthoritativePricing({
    subtotal, distanceKm, courierTip, cashbackUsed, discount: discount + cashbackUsed, restaurantDiscount,
    countryCode, config: cfg, freeShipping: freeShipping ||
      (isPlusOrder && distanceKm <= activeTariff.plusFreeDeliveryMaxKm),
    zeroCustomerFee: isPlusOrder && cfg.plusZeroPlatformFee !== false,
  });
  const serverTotalCents = Math.round(total * 100);
  if (total <= 0 || serverTotalCents !== input.amountCents) {
    logger.warn('checkoutQuote.amount_mismatch', {
      restaurantId,
      countryCode,
      serverTotalCents,
      clientAmountCents: input.amountCents,
      distanceKm,
      subtotal,
      deliveryFee: pricing.deliveryFee,
      discount: pricing.discount,
      customerPlatformFee: pricing.customerPlatformFee,
    });
    requireValid(false, 'price_changed');
  }
  const customerAddress = clean(input.customerAddress, 250);
  requireValid(customerAddress && store.ownerId && store.name, 'missing_address');
  const order = {
    ...pricing, total, items, countryCode, restaurantId, restaurantName: store.name,
    restaurantOwnerId: store.ownerId, customerId: uid, customerAddress,
    customerName: clean(profile.name || input.customerName || 'Cliente', 120),
    destinationLat: input.destinationLat ?? null, destinationLng: input.destinationLng ?? null,
    notes: clean(input.notes ?? '', 250), paymentMethod: input.paymentMethod,
    paymentDetails: paymentDetailsLabel(input.paymentMethod, input.changeFor),
    isPlusOrder, couponCode: couponCode || null, restaurantDiscount,
    cashbackEarned: round2((subtotal - pricing.discount) * (store.cashbackPercent ?? 0) / 100),
    ...(input.scheduledFor ? { scheduledFor: admin.firestore.Timestamp.fromMillis(input.scheduledFor),
      scheduledWindow: clean(input.scheduledWindow, 60) } : {}),
  };
  if (input.scheduledFor) {
    requireValid(input.scheduledFor > Date.now() && input.scheduledFor < Date.now() + 172800000, 'invalid_schedule');
  }
  return { order, couponId };
}

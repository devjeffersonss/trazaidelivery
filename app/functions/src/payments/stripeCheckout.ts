import * as admin from 'firebase-admin';
import { createHash } from 'node:crypto';
import * as logger from 'firebase-functions/logger';
import { defineSecret } from 'firebase-functions/params';
import { onCall, onRequest, HttpsError } from 'firebase-functions/v2/https';
import { onDocumentUpdated } from 'firebase-functions/v2/firestore';
import Stripe from 'stripe';
import { REGION } from '../config';
import { inSaleWindow, availableCredit, parseCustomizedDishId, quote, requireValid, storeOpen } from './checkoutQuote';
import { stripeCurrency } from './paymentUtils';
import { syncSubscriptionStateFromStripe } from './plusSubscription';

const key = defineSecret('STRIPE_SECRET_KEY');
const signingSecret = defineSecret('STRIPE_CHECKOUT_WEBHOOK_SECRET');
const emulator = process.env.FUNCTIONS_EMULATOR === 'true';
const mode = emulator ? 'test' : 'live';
const options = {
  region: REGION,
  secrets: [key],
  timeoutSeconds: 45,
  ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
};
type Session = Stripe.Checkout.Session;
type PaymentIntent = Stripe.PaymentIntent;
type Data = FirebaseFirestore.DocumentData;
type AllowedStripeMethod = 'card' | 'pix' | 'mb_way' | 'multibanco';

function stripe() {
  const secret = key.value().trim();
  requireValid(new RegExp(`^(sk|rk)_${mode}_`).test(secret), 'stripe_key_invalid');
  return new Stripe(secret, { timeout: 10000, maxNetworkRetries: 1 });
}

function resolveStripeMethod(order: Data): { currency: string; method: AllowedStripeMethod } {
  const currency = stripeCurrency(order.countryCode);
  const methods: Record<string, AllowedStripeMethod> = {
    cartao_credito: 'card',
    cartao_debito: 'card',
    ...(currency === 'brl' ? { pix: 'pix' } : { mbway: 'mb_way', multibanco: 'multibanco' }),
  };
  const method = methods[order.paymentMethod];
  requireValid(['card', 'pix', 'mb_way', 'multibanco'].includes(method), 'payment_method_unavailable');
  return { currency, method };
}

export function classifyStripeCreateError(error: unknown): string | null {
  if (!error || typeof error !== 'object') return null;
  const err = error as { type?: string; param?: string; code?: string; message?: string };
  const isInvalidRequest =
    error instanceof Stripe.errors.StripeInvalidRequestError ||
    err.type === 'StripeInvalidRequestError';
  if (!isInvalidRequest) return null;
  if (err.param === 'allowed_payment_method_types' ||
      /allowed_payment_method_types|payment.?method/i.test(err.message ?? '')) {
    return 'payment_method_unavailable';
  }
  return 'stripe_invalid_request';
}

export function paymentIntentParams(id: string, order: Data): Stripe.PaymentIntentCreateParams {
  const { currency, method } = resolveStripeMethod(order);
  const params: Record<string, unknown> = {
    amount: Math.round(order.total * 100),
    currency,
    allowed_payment_method_types: [method],
    metadata: { checkoutId: id },
    description: 'TrazAi • ' + order.restaurantName,
  };
  return params as unknown as Stripe.PaymentIntentCreateParams;
}

export function sessionParams(id: string, order: Data, expiresAt: number): Stripe.Checkout.SessionCreateParams {
  const { currency, method } = resolveStripeMethod(order);
  const endpoint = emulator ? 'http://127.0.0.1:5001/demo-trazai' :
    'https://southamerica-east1-saborja-delivery-582.cloudfunctions.net';
  return {
    mode: 'payment', expires_at: expiresAt, client_reference_id: id,
    metadata: { checkoutId: id }, payment_intent_data: { metadata: { checkoutId: id } },
    allowed_payment_method_types: [method],
    adaptive_pricing: { enabled: false },
    success_url: endpoint + (emulator ? '/' + REGION : '') + '/stripeReturn?result=return',
    cancel_url: endpoint + (emulator ? '/' + REGION : '') + '/stripeReturn?result=cancel',
    line_items: [{ quantity: 1, price_data: { currency, unit_amount: Math.round(order.total * 100),
      product_data: { name: 'TrazAi • ' + order.restaurantName } } }],
  };
}

export function sessionMatches(session: Session, id: string, draft: Data) {
  return session.id === draft.sessionId && session.metadata?.checkoutId === id &&
    session.client_reference_id === id && session.livemode === (mode === 'live') &&
    session.mode === 'payment' && session.currency === stripeCurrency(draft.order.countryCode) &&
    session.amount_total === Math.round(draft.order.total * 100);
}

export function paymentIntentMatches(pi: PaymentIntent, id: string, draft: Data) {
  return pi.id === draft.paymentIntent && pi.metadata?.checkoutId === id &&
    pi.livemode === (mode === 'live') &&
    pi.currency === stripeCurrency(draft.order.countryCode) &&
    pi.amount === Math.round(draft.order.total * 100);
}

async function finalizeOrderInTx(
  db: FirebaseFirestore.Firestore,
  tx: FirebaseFirestore.Transaction,
  ref: FirebaseFirestore.DocumentReference,
  id: string,
  draft: Data,
  paymentIntentId: string | null,
) {
  const purchase = draft.order;
  const store = (await tx.get(db.collection('restaurants').doc(purchase.restaurantId))).data();
  const coupon = draft.couponId ? await tx.get(db.collection('coupons').doc(draft.couponId)) : null;

  // Agregação de estoque por dishId base (baixa atômica na mesma transação)
  const stockQtyByDish = new Map<string, number>();
  const itemsList = Array.isArray(purchase.items) ? purchase.items : [];
  for (const row of itemsList) {
    if (!row?.dishId) continue;
    const parsed = parseCustomizedDishId(row.dishId);
    const qty = Number(row.quantity ?? 0);
    if (qty > 0) {
      stockQtyByDish.set(parsed.baseDishId, (stockQtyByDish.get(parsed.baseDishId) ?? 0) + qty);
    }
  }
  const dishSnapshots = new Map<string, FirebaseFirestore.DocumentSnapshot>();
  for (const baseDishId of stockQtyByDish.keys()) {
    dishSnapshots.set(baseDishId, await tx.get(db.collection('dishes').doc(baseDishId)));
  }

  let outOfStock = false;
  for (const [baseDishId, neededQty] of stockQtyByDish.entries()) {
    const snap = dishSnapshots.get(baseDishId);
    const data = snap?.data();
    if (!data || !store || data.available === false || !inSaleWindow(store, data.saleWindow) ||
        (data.stockQuantity != null && Number(data.stockQuantity) < neededQty)) {
      outOfStock = true;
      break;
    }
  }

  let insufficientCredit = false;
  let couponAbuse = false;
  const couponCode = String(purchase.couponCode ?? '').trim().toUpperCase();
  const needsHistoryCheck =
    purchase.cashbackUsed > 0 ||
    couponCode === 'PRIMEIRA20' ||
    coupon?.get('firstOrderOnly') === true ||
    coupon?.get('onePerUser') === true;
  if (needsHistoryCheck) {
    const profile = await tx.get(db.collection('users').doc(purchase.customerId));
    const history = await tx.get(db.collection('orders').where('customerId', '==', purchase.customerId));
    if (purchase.cashbackUsed > 0) {
      insufficientCredit = purchase.cashbackUsed > availableCredit(history, profile.data() ?? {}, purchase.countryCode);
    }
    const nonCanceled = history.docs
      .map(d => d.data())
      .filter(o => !['cancelado', 'recusado'].includes(o.status));
    if ((couponCode === 'PRIMEIRA20' || coupon?.get('firstOrderOnly') === true) && nonCanceled.length > 0) {
      couponAbuse = true;
    }
    if (coupon?.get('onePerUser') === true &&
        nonCanceled.some(o => String(o.couponCode ?? '').trim().toUpperCase() === couponCode)) {
      couponAbuse = true;
    }
  }

  if (outOfStock || couponAbuse || insufficientCredit || !store || !storeOpen(store) ||
      store.ownerId !== purchase.restaurantOwnerId ||
      (purchase.scheduledFor && purchase.scheduledFor.toMillis() <= Date.now()) ||
      (coupon && (!coupon.exists || coupon.get('active') === false ||
        (coupon.get('fundedBy') === 'restaurante' &&
         (coupon.get('restaurantId') !== purchase.restaurantId || coupon.get('ownerId') !== purchase.restaurantOwnerId)) ||
        (coupon.get('maxUses') &&
        (coupon.get('usedCount') ?? 0) >= coupon.get('maxUses'))))) {
    if (!paymentIntentId) {
      tx.update(ref, { state: 'expired' });
      return 'expired';
    }
    tx.update(ref, { state: 'refund_required', paymentIntent: paymentIntentId });
    return 'refund_required';
  }

  // Baixa atômica de estoque + pausa automática quando zera
  for (const [baseDishId, neededQty] of stockQtyByDish.entries()) {
    const snap = dishSnapshots.get(baseDishId);
    const data = snap?.data();
    if (snap && snap.exists && data && data.stockQuantity != null) {
      const nextStock = Math.max(0, Number(data.stockQuantity) - neededQty);
      tx.update(snap.ref, {
        stockQuantity: nextStock,
        ...(nextStock <= 0 ? { available: false } : {}),
      });
    }
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  tx.create(db.collection('orders').doc(id), {
    ...purchase, status: 'aguardando_restaurante', paymentStatus: paymentIntentId ? 'pago' : 'pendente_entrega',
    createdAt: now, updatedAt: now, checkoutVerifiedAt: now,
    ...(paymentIntentId ? { paymentConfirmedAt: now } : {}),
    rejectionReason: null, rating: null, reviewComment: null,
  });
  if (coupon) tx.update(coupon.ref, { usedCount: admin.firestore.FieldValue.increment(1) });
  const state = paymentIntentId ? 'paid' : 'placed';
  tx.update(ref, { state, ...(paymentIntentId ? { paymentIntent: paymentIntentId } : {}) });
  return state;
}

export async function settle(db: FirebaseFirestore.Firestore, id: string, session: Session | null, failed = false) {
  const ref = db.collection('stripe_checkouts').doc(id);
  return db.runTransaction(async tx => {
    const draft = (await tx.get(ref)).data();
    requireValid(draft && (session ? sessionMatches(session, id, draft) : draft.order.paymentMethod === 'dinheiro'));
    if (['paid', 'placed', 'refunded', 'refund_required', 'refund_pending'].includes(draft.state)) return draft.state;
    if (session && (session.status !== 'complete' || session.payment_status !== 'paid')) {
      if (failed || session.status === 'expired') {
        tx.update(ref, { state: 'expired' });
        return 'expired';
      }
      return draft.state === 'expired' ? 'expired' : session.status === 'open' ? 'open' : 'pending';
    }
    const paymentIntent = session?.payment_intent;
    if (session) requireValid(typeof paymentIntent === 'string');
    return finalizeOrderInTx(db, tx, ref, id, draft, session ? (paymentIntent as string) : null);
  });
}

export async function settlePaymentIntent(
  db: FirebaseFirestore.Firestore,
  id: string,
  pi: PaymentIntent,
  failed = false,
) {
  const ref = db.collection('stripe_checkouts').doc(id);
  return db.runTransaction(async tx => {
    const draft = (await tx.get(ref)).data();
    requireValid(draft && paymentIntentMatches(pi, id, draft));
    if (['paid', 'refunded', 'refund_required', 'refund_pending'].includes(draft.state)) return draft.state;
    if (pi.status !== 'succeeded') {
      if (failed || pi.status === 'canceled') {
        tx.update(ref, { state: 'expired' });
        return 'expired';
      }
      if (draft.state === 'expired') return 'expired';
      return pi.status === 'processing' ? 'pending' : 'requires_payment';
    }
    requireValid((pi.amount_received ?? 0) >= pi.amount);
    return finalizeOrderInTx(db, tx, ref, id, draft, pi.id);
  });
}

async function resolveRefundIfNeeded(
  db: FirebaseFirestore.Firestore,
  api: Stripe,
  id: string,
  state: string,
  paymentIntentId: string,
) {
  let next = state;
  if (next === 'refund_pending') {
    const ref = db.collection('stripe_checkouts').doc(id);
    const refund = await api.refunds.retrieve((await ref.get()).get('refundId'));
    if (refund.status === 'succeeded') {
      next = await recordRefund(id, refund);
    }
  }
  if (next === 'refund_required') {
    const refund = await api.refunds.create(
      { payment_intent: paymentIntentId, metadata: { checkoutId: id } },
      { idempotencyKey: 'refund-' + id },
    );
    requireValid(refund.status === 'succeeded' || refund.status === 'pending');
    next = await recordRefund(id, refund);
  }
  return next;
}

async function reconcile(db: FirebaseFirestore.Firestore, api: Stripe, id: string, session: Session, failed = false) {
  const initial = await settle(db, id, session, failed);
  const state = await resolveRefundIfNeeded(db, api, id, initial, String(session.payment_intent ?? ''));
  return { id, state, url: state === 'open' ? session.url : null };
}

function formatBrazilTaxId(digits: string): string {
  if (digits.length === 11) {
    return `${digits.slice(0, 3)}.${digits.slice(3, 6)}.${digits.slice(6, 9)}-${digits.slice(9)}`;
  }
  if (digits.length === 14) {
    return `${digits.slice(0, 2)}.${digits.slice(2, 5)}.${digits.slice(5, 8)}/${digits.slice(8, 12)}-${digits.slice(12)}`;
  }
  return digits;
}

async function reconcilePaymentIntent(
  db: FirebaseFirestore.Firestore,
  api: Stripe,
  id: string,
  pi: PaymentIntent,
  order: Data,
  failed = false,
  confirmError: string | null = null,
) {
  const initial = await settlePaymentIntent(db, id, pi, failed);
  const state = await resolveRefundIfNeeded(db, api, id, initial, pi.id);
  const pixRaw = pi.next_action?.pix_display_qr_code;
  const pixQrCode =
    state === 'requires_payment' &&
    pixRaw &&
    typeof pixRaw.data === 'string' &&
    pixRaw.data.length > 0
      ? {
          data: pixRaw.data,
          imageUrlPng: pixRaw.image_url_png ?? null,
          imageUrlSvg: pixRaw.image_url_svg ?? null,
          expiresAt: pixRaw.expires_at ?? null,
        }
      : null;
  const mbRaw = pi.next_action?.multibanco_display_details;
  const multibanco =
    state === 'requires_payment' &&
    mbRaw &&
    typeof mbRaw.reference === 'string' &&
    mbRaw.reference.length > 0
      ? {
          entity: mbRaw.entity ?? null,
          reference: mbRaw.reference,
          expiresAt: mbRaw.expires_at ?? null,
        }
      : null;
  const mbwayPending =
    state === 'requires_payment' &&
    order.paymentMethod === 'mbway' &&
    pi.status === 'requires_action'
      ? {
          expiresAt: Math.floor(Date.now() / 1000) + 240,
        }
      : null;
  return {
    id,
    state,
    clientSecret: state === 'requires_payment' ? pi.client_secret : null,
    amountCents: Math.round(order.total * 100),
    currency: stripeCurrency(order.countryCode),
    countryCode: order.countryCode,
    paymentMethod: order.paymentMethod,
    restaurantName: order.restaurantName,
    customerName: order.customerName ?? '',
    paymentIntentStatus: pi.status,
    pixQrCode,
    multibanco,
    mbway: mbwayPending,
    ...(confirmError ? { confirmError } : {}),
  };
}

async function customerForUser(db: FirebaseFirestore.Firestore, api: Stripe, uid: string, create: boolean) {
  const ref = db.collection('users').doc(uid);
  const profile = (await ref.get()).data();
  if (!profile || profile.isAnonymous || ['restaurante', 'motoboy'].includes(profile.accountType)) {
    return null;
  }
  if (profile.stripeCustomerId) {
    const customer = await api.customers.retrieve(profile.stripeCustomerId);
    requireValid(!customer.deleted && customer.metadata.uid === uid, 'wallet_unavailable');
    return customer.id;
  }
  if (!create) return null;
  const customer = await api.customers.create({ metadata: { uid } },
    { idempotencyKey: 'trazai-wallet-' + uid });
  return db.runTransaction(async tx => {
    const current = (await tx.get(ref)).data();
    requireValid(current && (!current.stripeCustomerId || current.stripeCustomerId === customer.id));
    tx.update(ref, { stripeCustomerId: customer.id });
    return customer.id;
  });
}

export const stripeCheckout = onCall(options, async request => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Login obrigatório.');
  const input = request.data;
  if (input?.action === 'wallet') {
    const api = stripe();
    const customer = await customerForUser(admin.firestore(), api, uid, false);
    if (!customer) return { cards: [] };
    const methods = await api.paymentMethods.list({ customer, type: 'card', limit: 20 });
    return { cards: methods.data.filter(pm => pm.card && pm.customer === customer)
      .map(pm => ({ id: pm.id, brand: pm.card!.brand, last4: pm.card!.last4 })) };
  }
  if (input?.action === 'wallet_detach') {
    const cardId = typeof input?.cardId === 'string' ? input.cardId.trim() : '';
    requireValid(/^pm_[a-zA-Z0-9]+$/.test(cardId), 'wallet_unavailable');
    const api = stripe();
    const customer = await customerForUser(admin.firestore(), api, uid, false);
    requireValid(customer, 'wallet_unavailable');
    const pm = await api.paymentMethods.retrieve(cardId);
    requireValid(pm.type === 'card' && pm.customer === customer, 'wallet_unavailable');
    await api.paymentMethods.detach(pm.id);
    return { detached: true, id: pm.id };
  }
  requireValid(typeof input?.attempt === 'string' && /^[a-f0-9]{32}$/.test(input.attempt));
  const id = createHash('sha256').update(uid + ':' + input.attempt).digest('hex');
  const db = admin.firestore();
  const ref = db.collection('stripe_checkouts').doc(id);
  let draft = (await ref.get()).data();
  if (!draft) {
    if (input.action !== 'create') return { id, state: 'missing' };
    let quoteReason: string | null = null;
    const purchase = await quote(db, uid, input).catch(error => {
      if (error instanceof HttpsError) {
        const details = error.details as { reason?: string } | undefined;
        quoteReason = details?.reason ?? 'invalid';
        return null;
      }
      throw error;
    });
    if (!purchase) {
      logger.warn('stripeCheckout.quote_rejected', {
        id,
        uid,
        reason: quoteReason,
        restaurantId: input?.restaurantId ?? null,
        paymentMethod: input?.paymentMethod ?? null,
        countryCode: input?.countryCode ?? null,
      });
      return { id, state: 'invalid', reason: quoteReason };
    }
    const expiresAt = Math.floor(Date.now() / 1000) + 3600;
    let piParams: Stripe.PaymentIntentCreateParams | null = null;
    try {
      piParams = purchase.order.paymentMethod === 'dinheiro'
        ? null
        : paymentIntentParams(id, purchase.order);
      if (input.saveCard === true || input.savedCardId) {
        requireValid(piParams && ['cartao_credito','cartao_debito'].includes(purchase.order.paymentMethod),
          'wallet_unavailable');
        const api = stripe();
        const customer = await customerForUser(db, api, uid, input.saveCard === true);
        requireValid(customer, 'wallet_unavailable');
        piParams.customer = customer;
        if (input.savedCardId) {
          requireValid(typeof input.savedCardId === 'string' && /^pm_[a-zA-Z0-9]+$/.test(input.savedCardId),
            'wallet_unavailable');
          const pm = await api.paymentMethods.retrieve(input.savedCardId);
          requireValid(pm.type === 'card' && pm.customer === customer, 'wallet_unavailable');
          piParams.payment_method = pm.id;
        } else {
          piParams.setup_future_usage = 'on_session';
        }
      }
    } catch (error) {
      if (error instanceof HttpsError) {
        const details = error.details as { reason?: string } | undefined;
        const reason = details?.reason ?? 'payment_method_unavailable';
        logger.warn('stripeCheckout.params_rejected', {
          id,
          uid,
          reason,
          paymentMethod: purchase.order.paymentMethod,
          countryCode: purchase.order.countryCode,
        });
        return { id, state: 'invalid', reason };
      }
      throw error;
    }
    draft = await db.runTransaction(async tx => {
      const current = (await tx.get(ref)).data();
      if (current) return current;
      const data = {
        ...purchase,
        uid,
        expiresAt,
        state: 'creating',
        paymentMode: 'embedded',
        piParams,
      };
      tx.create(ref, data);
      return data;
    });
  }
  requireValid(draft.uid === uid);
  if (draft.state === 'invalid') {
    return { id, state: 'invalid', reason: draft.errorReason ?? 'invalid' };
  }
  if (['paid', 'placed', 'expired', 'refunded'].includes(draft.state)) return { id, state: draft.state };
  if (draft.order.paymentMethod === 'dinheiro') {
    return { id, state: await settle(db, id, null) };
  }
  const api = stripe();

  // Compatibilidade com sessões legadas criadas antes do checkout embutido
  if (draft.sessionId) {
    let session = await api.checkout.sessions.retrieve(draft.sessionId);
    if (input.action === 'cancel' && session.status === 'open') {
      session = await api.checkout.sessions.expire(session.id);
    }
    return reconcile(db, api, id, session);
  }

  // Fluxo principal: PaymentIntent embutido dentro do aplicativo TrazAi
  if (!draft.paymentIntent) {
    if (input.action === 'cancel' || draft.expiresAt <= Date.now() / 1000) {
      await ref.update({ state: 'expired' });
      return { id, state: 'expired' };
    }
    const createParams = draft.piParams ?? paymentIntentParams(id, draft.order);
    let pi: PaymentIntent;
    try {
      pi = await api.paymentIntents.create(createParams, { idempotencyKey: 'pi-' + id });
    } catch (error) {
      const invalidReason = classifyStripeCreateError(error);
      if (invalidReason) {
        const err = error as { param?: string; code?: string; message?: string };
        logger.error('stripeCheckout.pi_create_rejected', {
          id,
          uid,
          reason: invalidReason,
          paymentMethod: draft.order?.paymentMethod ?? null,
          countryCode: draft.order?.countryCode ?? null,
          param: err.param ?? null,
          code: err.code ?? null,
          message: err.message ?? 'invalid_request_error',
        });
        await ref.update({ state: 'invalid', errorReason: invalidReason });
        return { id, state: 'invalid', reason: invalidReason };
      }
      logger.error('stripeCheckout.pi_create_error', {
        id,
        uid,
        message: error instanceof Error ? error.message : String(error),
      });
      throw error;
    }
    await ref.update({ paymentIntent: pi.id });
    return reconcilePaymentIntent(db, api, id, pi, draft.order);
  }

  let pi = await api.paymentIntents.retrieve(draft.paymentIntent);
  if (input.action === 'confirm_pix' &&
      draft.order.paymentMethod === 'pix' &&
      pi.status === 'requires_payment_method') {
    const billingName = String(input.name ?? draft.order.customerName ?? '').trim();
    const billingEmail = String(input.email ?? request.auth?.token?.email ?? '').trim();
    const rawTaxDigits = String(input.taxId ?? '').replace(/\D/g, '');
    if (billingName.length < 2) {
      return reconcilePaymentIntent(db, api, id, pi, draft.order, false, 'Informe o nome completo do pagador.');
    }
    if (!billingEmail.includes('@') || !billingEmail.includes('.')) {
      return reconcilePaymentIntent(db, api, id, pi, draft.order, false, 'Informe um e-mail válido para o comprovante.');
    }
    if (rawTaxDigits.length !== 11 && rawTaxDigits.length !== 14) {
      return reconcilePaymentIntent(db, api, id, pi, draft.order, false, 'Informe um CPF (11 dígitos) ou CNPJ (14 dígitos) válido.');
    }
    const baseConfirm = (includeTaxId: boolean): Stripe.PaymentIntentConfirmParams => ({
      payment_method_data: {
        type: 'pix',
        billing_details: {
          name: billingName,
          email: billingEmail,
          ...(includeTaxId ? { tax_id: formatBrazilTaxId(rawTaxDigits) } : {}),
        },
      } as unknown as Stripe.PaymentIntentConfirmParams.PaymentMethodData,
    });
    try {
      pi = await api.paymentIntents.confirm(pi.id, baseConfirm(true));
    } catch (error) {
      const err = error as { code?: string; message?: string };
      if (err?.code === 'tax_id_prohibited' || /tax_id/i.test(err?.message ?? '') && /prohibit|not allowed/i.test(err?.message ?? '')) {
        try {
          pi = await api.paymentIntents.confirm(pi.id, baseConfirm(false));
        } catch (retryErr) {
          const rErr = retryErr as { message?: string };
          logger.warn('stripeCheckout.confirm_pix_retry_failed', { id, uid, message: rErr?.message });
          return reconcilePaymentIntent(
            db,
            api,
            id,
            pi,
            draft.order,
            false,
            rErr?.message || 'Não foi possível gerar o QR Code PIX. Verifique os dados.',
          );
        }
      } else {
        logger.warn('stripeCheckout.confirm_pix_failed', { id, uid, code: err?.code, message: err?.message });
        return reconcilePaymentIntent(
          db,
          api,
          id,
          pi,
          draft.order,
          false,
          err?.message || 'Não foi possível gerar o QR Code PIX. Verifique o CPF/CNPJ informado.',
        );
      }
    }
    return reconcilePaymentIntent(db, api, id, pi, draft.order);
  }
  if (input.action === 'confirm_multibanco' &&
      draft.order.paymentMethod === 'multibanco' &&
      pi.status === 'requires_payment_method') {
    const billingName = String(input.name ?? draft.order.customerName ?? 'Cliente TrazAi').trim();
    const billingEmail = String(input.email ?? request.auth?.token?.email ?? '').trim();
    if (!billingEmail.includes('@') || !billingEmail.includes('.')) {
      return reconcilePaymentIntent(db, api, id, pi, draft.order, false, 'Informe um e-mail válido.');
    }
    try {
      pi = await api.paymentIntents.confirm(pi.id, {
        payment_method_data: {
          type: 'multibanco',
          billing_details: {
            name: billingName.length >= 2 ? billingName : 'Cliente TrazAi',
            email: billingEmail,
          },
        } as unknown as Stripe.PaymentIntentConfirmParams.PaymentMethodData,
      });
    } catch (error) {
      const err = error as { message?: string };
      logger.warn('stripeCheckout.confirm_multibanco_failed', { id, uid, message: err?.message });
      return reconcilePaymentIntent(
        db,
        api,
        id,
        pi,
        draft.order,
        false,
        err?.message || 'Não foi possível gerar a referência Multibanco.',
      );
    }
    return reconcilePaymentIntent(db, api, id, pi, draft.order);
  }
  if (input.action === 'confirm_mbway' &&
      draft.order.paymentMethod === 'mbway' &&
      pi.status === 'requires_payment_method') {
    const billingName = String(input.name ?? draft.order.customerName ?? 'Cliente TrazAi').trim();
    const billingEmail = String(input.email ?? request.auth?.token?.email ?? '').trim();
    const digits = String(input.phone ?? '').replace(/\D/g, '');
    const normalizedPhone = digits.startsWith('351') && digits.length === 12
      ? `+${digits}`
      : digits.length === 9 && digits.startsWith('9')
      ? `+351${digits}`
      : '';
    if (!normalizedPhone) {
      return reconcilePaymentIntent(
        db,
        api,
        id,
        pi,
        draft.order,
        false,
        'Informe um telemóvel MB WAY português válido (9 dígitos começando por 9).',
      );
    }
    try {
      pi = await api.paymentIntents.confirm(pi.id, {
        payment_method_data: {
          type: 'mb_way',
          billing_details: {
            name: billingName.length >= 2 ? billingName : 'Cliente TrazAi',
            ...(billingEmail.includes('@') ? { email: billingEmail } : {}),
            phone: normalizedPhone,
          },
        } as unknown as Stripe.PaymentIntentConfirmParams.PaymentMethodData,
      });
    } catch (error) {
      const err = error as { message?: string };
      logger.warn('stripeCheckout.confirm_mbway_failed', { id, uid, message: err?.message });
      return reconcilePaymentIntent(
        db,
        api,
        id,
        pi,
        draft.order,
        false,
        err?.message || 'Não foi possível enviar o pedido MB WAY. Verifique o número.',
      );
    }
    return reconcilePaymentIntent(db, api, id, pi, draft.order);
  }
  if (input.action === 'cancel' &&
      ['requires_payment_method', 'requires_capture', 'requires_confirmation', 'requires_action'].includes(pi.status)) {
    pi = await api.paymentIntents.cancel(pi.id);
  }
  return reconcilePaymentIntent(db, api, id, pi, draft.order);
});

export const stripeCheckoutWebhook = onRequest({ ...options, secrets: [key, signingSecret] }, async (req, res) => {
  if (req.method !== 'POST') { res.sendStatus(405); return; }
  const api = stripe();
  const signature = req.header('stripe-signature') ?? '';
  let event: Stripe.Event;
  try {
    event = api.webhooks.constructEvent(req.rawBody, signature, signingSecret.value().trim());
  } catch (error) {
    logger.warn('stripeCheckoutWebhook.signature_failed', {
      hasSignature: Boolean(signature),
      rawBodyBytes: req.rawBody?.length ?? 0,
      message: error instanceof Error ? error.message : 'invalid_signature',
    });
    res.sendStatus(400);
    return;
  }

  if (event.livemode !== (mode === 'live')) {
    logger.warn('stripeCheckoutWebhook.livemode_mismatch', {
      eventId: event.id,
      type: event.type,
      eventLivemode: event.livemode,
      expectedLive: mode === 'live',
    });
    res.sendStatus(200);
    return;
  }

  const db = admin.firestore();

  if (event.type === 'customer.subscription.created' ||
      event.type === 'customer.subscription.updated' ||
      event.type === 'customer.subscription.deleted') {
    const sub = event.data.object as Stripe.Subscription;
    await syncSubscriptionStateFromStripe(db, sub);
    res.sendStatus(200);
    return;
  }

  if (event.type === 'invoice.paid' || event.type === 'invoice.payment_failed') {
    const invoice = event.data.object as unknown as { subscription?: string | { id?: string } | null };
    const subId = typeof invoice.subscription === 'string'
      ? invoice.subscription
      : invoice.subscription?.id ?? null;
    if (subId) {
      try {
        const sub = await api.subscriptions.retrieve(subId);
        await syncSubscriptionStateFromStripe(db, sub);
      } catch (err) {
        logger.warn('stripeCheckoutWebhook.subscription_sync_failed', { subId, err });
      }
    }
    res.sendStatus(200);
    return;
  }

  if (event.type === 'payment_intent.succeeded' ||
      event.type === 'payment_intent.payment_failed' ||
      event.type === 'payment_intent.canceled') {
    const pi = event.data.object;
    const id = pi.metadata?.checkoutId;
    if (!id || !/^[a-f0-9]{64}$/.test(id)) {
      logger.info('stripeCheckoutWebhook.ignored_unmanaged_pi', {
        eventId: event.id,
        type: event.type,
        paymentIntentId: pi.id,
      });
      res.sendStatus(200);
      return;
    }
    const ref = db.collection('stripe_checkouts').doc(id);
    const draft = (await ref.get()).data();
    if (!draft) {
      logger.warn('stripeCheckoutWebhook.draft_not_found', {
        eventId: event.id,
        type: event.type,
        id,
        paymentIntentId: pi.id,
      });
      res.sendStatus(200);
      return;
    }
    if (!draft.paymentIntent && draft.state === 'creating' &&
        pi.metadata?.checkoutId === id &&
        pi.currency === stripeCurrency(draft.order.countryCode) &&
        pi.amount === Math.round(draft.order.total * 100)) {
      await db.runTransaction(async tx => {
        const fresh = (await tx.get(ref)).data();
        if (fresh && !fresh.paymentIntent && fresh.state === 'creating') {
          tx.update(ref, { paymentIntent: pi.id });
        }
      });
    }
    try {
      await reconcilePaymentIntent(
        db,
        api,
        id,
        pi,
        draft.order,
        event.type === 'payment_intent.canceled',
      );
    } catch (error) {
      if (error instanceof HttpsError && error.code === 'failed-precondition') {
        logger.warn('stripeCheckoutWebhook.pi_reconcile_mismatch', {
          eventId: event.id,
          type: event.type,
          id,
          paymentIntentId: pi.id,
        });
        res.sendStatus(200);
        return;
      }
      logger.error('stripeCheckoutWebhook.pi_reconcile_error', {
        eventId: event.id,
        type: event.type,
        id,
        message: error instanceof Error ? error.message : String(error),
      });
      res.sendStatus(500);
      return;
    }
  }

  if (event.type === 'checkout.session.completed' || event.type === 'checkout.session.async_payment_succeeded' ||
      event.type === 'checkout.session.async_payment_failed' || event.type === 'checkout.session.expired') {
    const session = event.data.object;
    const id = session.metadata?.checkoutId;
    if (!id || !/^[a-f0-9]{64}$/.test(id)) {
      logger.info('stripeCheckoutWebhook.ignored_unmanaged_session', {
        eventId: event.id,
        type: event.type,
        sessionId: session.id,
      });
      res.sendStatus(200);
      return;
    }
    const ref = db.collection('stripe_checkouts').doc(id);
    const draft = (await ref.get()).data();
    if (!draft) {
      logger.warn('stripeCheckoutWebhook.draft_not_found', {
        eventId: event.id,
        type: event.type,
        id,
        sessionId: session.id,
      });
      res.sendStatus(200);
      return;
    }
    if (!draft.sessionId && draft.state === 'creating' &&
        session.metadata?.checkoutId === id &&
        session.client_reference_id === id &&
        session.mode === 'payment' &&
        session.currency === stripeCurrency(draft.order.countryCode) &&
        session.amount_total === Math.round(draft.order.total * 100)) {
      await db.runTransaction(async tx => {
        const fresh = (await tx.get(ref)).data();
        if (fresh && !fresh.sessionId && fresh.state === 'creating') {
          tx.update(ref, { sessionId: session.id });
        }
      });
    }
    try {
      await reconcile(db, api, id, session, event.type === 'checkout.session.async_payment_failed');
    } catch (error) {
      if (error instanceof HttpsError && error.code === 'failed-precondition') {
        logger.warn('stripeCheckoutWebhook.reconcile_mismatch', {
          eventId: event.id,
          type: event.type,
          id,
          sessionId: session.id,
        });
        res.sendStatus(200);
        return;
      }
      logger.error('stripeCheckoutWebhook.reconcile_error', {
        eventId: event.id,
        type: event.type,
        id,
        message: error instanceof Error ? error.message : String(error),
      });
      res.sendStatus(500);
      return;
    }
  }
  if (event.type === 'refund.updated' || event.type === 'refund.created') {
    const refund = event.data.object;
    const id = refund.metadata?.checkoutId;
    if (id && /^[a-f0-9]{64}$/.test(id)) {
      try {
        await recordRefund(id, refund);
      } catch (error) {
        if (error instanceof HttpsError && error.code === 'failed-precondition') {
          logger.warn('stripeCheckoutWebhook.refund_mismatch', {
            eventId: event.id,
            type: event.type,
            id,
            refundId: refund.id,
          });
          res.sendStatus(200);
          return;
        }
        logger.error('stripeCheckoutWebhook.refund_error', {
          eventId: event.id,
          type: event.type,
          id,
          message: error instanceof Error ? error.message : String(error),
        });
        res.sendStatus(500);
        return;
      }
    }
  }
  res.sendStatus(200);
});

export async function recordRefund(id: string, refund: Stripe.Refund) {
  const db = admin.firestore();
  const ref = db.collection('stripe_checkouts').doc(id);
  return db.runTransaction(async tx => {
    const draft = (await tx.get(ref)).data();
    requireValid(draft && refund.payment_intent === draft.paymentIntent &&
      refund.amount === Math.round(draft.order.total * 100) &&
      refund.currency === stripeCurrency(draft.order.countryCode));
    if (draft.state === 'refunded') return 'refunded';
    const status = refund.status === 'succeeded' ? 'refunded' : 'refund_pending';
    const hasOrder = draft.state === 'paid' || draft.hasOrder === true;
    tx.update(ref, { state: status, refundId: refund.id, hasOrder });
    if (hasOrder) {
      tx.update(db.collection('orders').doc(id), {
        paymentStatus: status === 'refunded' ? 'reembolsado' : 'reembolso_pendente',
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    }
    return status;
  });
}

export const refundStripeOrder = onDocumentUpdated({
  ...options, document: 'orders/{orderId}', retry: true,
}, async event => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!after || before?.status === after.status || !['cancelado', 'recusado'].includes(after.status)) return;
  const id = event.params.orderId;
  const draft = (await admin.firestore().collection('stripe_checkouts').doc(id).get()).data();
  if (!draft || draft.state !== 'paid' || !draft.paymentIntent) return;
  const refund = await stripe().refunds.create({
    payment_intent: draft.paymentIntent, metadata: { checkoutId: id },
  }, { idempotencyKey: 'refund-' + id });
  await recordRefund(id, refund);
});

export const stripeReturn = onRequest({ region: REGION }, (req, res) => {
  const cancelled = req.query.result === 'cancel';
  res.set('Cache-Control', 'no-store').type('html').send(
    '<!doctype html><html lang="pt"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">' +
    '<title>TrazAi</title><body style="font:18px system-ui;background:#0f1117;color:#fff;padding:6vw">' +
    '<h1 style="color:#ff5261">TrazAi</h1><p>' + (cancelled ? 'Pagamento interrompido.' : 'Consulte o estado do pagamento.') +
    '</p><p>Volte ao TrazAi para acompanhar o pedido.</p></body></html>');
});

/**
 * Hospeda o contêiner leve do Stripe Payment Element para WebView nativo (Android/iOS).
 * O `clientSecret` é injetado em memória via JavaScriptChannel (nunca na URL).
 */
export const stripeElement = onRequest({ region: REGION }, (_req, res) => {
  const returnUrl = 'https://southamerica-east1-saborja-delivery-582.cloudfunctions.net/stripeReturn?result=return';
  res.set('Cache-Control', 'no-store').type('html').send(`<!doctype html>
<html lang="pt">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
  <title>TrazAi Pagamento</title>
  <script src="https://js.stripe.com/v3/"></script>
  <style>
    * { box-sizing: border-box; }
    html, body {
      margin: 0;
      padding: 0;
      background: transparent;
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
      overflow-x: hidden;
    }
    #payment-element { min-height: 160px; }
    #error-box {
      display: none;
      margin-top: 10px;
      padding: 10px 12px;
      border-radius: 10px;
      background: rgba(234, 29, 44, 0.12);
      color: #EA1D2C;
      font-size: 13px;
      font-weight: 600;
    }
  </style>
</head>
<body>
  <div id="payment-element"></div>
  <div id="error-box"></div>
  <script>
    (function() {
      var stripeInstance = null;
      var elementsInstance = null;
      var currentConfig = null;

      function emit(payload) {
        try {
          if (window.TrazAiPayment && window.TrazAiPayment.postMessage) {
            window.TrazAiPayment.postMessage(JSON.stringify(payload));
          }
        } catch (e) {}
      }

      function reportHeight() {
        var h = Math.max(180, Math.ceil(document.body.scrollHeight || 0));
        emit({ type: 'height', height: h });
      }

      var ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(reportHeight) : null;
      if (ro) ro.observe(document.body);

      window.trazaiMountPayment = function(cfg) {
        currentConfig = cfg || {};
        var errBox = document.getElementById('error-box');
        errBox.style.display = 'none';
        errBox.textContent = '';
        if (typeof Stripe !== 'function') {
          emit({ type: 'error', message: 'Serviço de pagamento indisponível.' });
          return;
        }
        try {
          var isDark = !!cfg.isDark;
          document.body.style.color = isDark ? '#F3F4F6' : '#14171F';
          stripeInstance = Stripe(cfg.publishableKey, { locale: cfg.locale || 'pt-BR' });
          elementsInstance = stripeInstance.elements({
            clientSecret: cfg.clientSecret,
            appearance: {
              theme: isDark ? 'night' : 'stripe',
              variables: {
                colorPrimary: '#EA1D2C',
                colorBackground: isDark ? '#1E2433' : '#F7F7F9',
                colorText: isDark ? '#F3F4F6' : '#14171F',
                colorTextSecondary: isDark ? '#9CA3AF' : '#646978',
                colorDanger: '#EA1D2C',
                borderRadius: '12px',
                spacingUnit: '4px',
              },
            },
          });
          var container = document.getElementById('payment-element');
          container.innerHTML = '';
          if (cfg.savedCardId) {
            reportHeight();
            emit({ type: 'ready' });
            return;
          }
          var pe = elementsInstance.create('payment', {
            layout: 'tabs',
            defaultValues: {
              billingDetails: {
                name: cfg.customerName || '',
                email: cfg.customerEmail || '',
              },
            },
          });
          pe.on('ready', function() {
            reportHeight();
            emit({ type: 'ready' });
          });
          pe.on('change', function() {
            errBox.style.display = 'none';
            setTimeout(reportHeight, 100);
          });
          pe.mount('#payment-element');
        } catch (e) {
          emit({ type: 'error', message: (e && e.message) || 'Erro ao carregar pagamento.' });
        }
      };

      window.trazaiConfirmPayment = async function() {
        var errBox = document.getElementById('error-box');
        errBox.style.display = 'none';
        errBox.textContent = '';
        if (!stripeInstance || !elementsInstance) {
          emit({ type: 'error', message: 'Formulário de pagamento ainda carregando.' });
          return;
        }
        try {
          var result = currentConfig.savedCardId
            ? await stripeInstance.confirmCardPayment(currentConfig.clientSecret, {payment_method: currentConfig.savedCardId})
            : await stripeInstance.confirmPayment({
            elements: elementsInstance,
            confirmParams: {
              return_url: ${JSON.stringify(returnUrl)},
              payment_method_data: {
                billing_details: {
                  name: (currentConfig && currentConfig.customerName) || undefined,
                  email: (currentConfig && currentConfig.customerEmail) || undefined,
                },
              },
            },
            redirect: 'if_required',
          });
          reportHeight();
          if (result.error) {
            errBox.textContent = result.error.message || 'Não foi possível confirmar o pagamento.';
            errBox.style.display = 'block';
            reportHeight();
            emit({ type: 'confirm_error', message: result.error.message || 'Pagamento recusado.' });
            return;
          }
          var pi = result.paymentIntent;
          emit({ type: 'confirmed', status: pi ? pi.status : 'processing' });
        } catch (e) {
          var msg = (e && e.message) || 'Erro ao confirmar pagamento.';
          errBox.textContent = msg;
          errBox.style.display = 'block';
          reportHeight();
          emit({ type: 'confirm_error', message: msg });
        }
      };

      emit({ type: 'loaded' });
    })();
  </script>
</body>
</html>`);
});

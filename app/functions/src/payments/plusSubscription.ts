import * as admin from 'firebase-admin';
import * as logger from 'firebase-functions/logger';
import { defineSecret } from 'firebase-functions/params';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import Stripe from 'stripe';
import { REGION } from '../config';
import { stripeCurrency } from './paymentUtils';
import { sendLocalizedPushToUser } from '../utils/fcm';

const key = defineSecret('STRIPE_SECRET_KEY');
const emulator = process.env.FUNCTIONS_EMULATOR === 'true';
const mode = emulator ? 'test' : 'live';

const options = {
  region: REGION,
  secrets: [key],
  timeoutSeconds: 45,
  ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
};

function getStripe(): Stripe {
  const secret = key.value().trim();
  if (!new RegExp(`^(sk|rk)_${mode}_`).test(secret)) {
    throw new HttpsError('failed-precondition', 'Configuração de cobrança indisponível.');
  }
  return new Stripe(secret, { timeout: 10000, maxNetworkRetries: 1 });
}

export async function syncSubscriptionStateFromStripe(
  db: FirebaseFirestore.Firestore,
  sub: Stripe.Subscription,
): Promise<{ uid: string | null; isPlusMember: boolean; status: string }> {
  let uid = (sub.metadata?.uid ?? '').trim();
  if (!uid && typeof sub.customer === 'string') {
    const snap = await db
      .collection('users')
      .where('stripeCustomerId', '==', sub.customer)
      .limit(1)
      .get();
    if (!snap.empty) uid = snap.docs[0].id;
  }
  if (!uid) return { uid: null, isPlusMember: false, status: sub.status };

  const active = sub.status === 'active' || sub.status === 'trialing';
  const periodEndSec = (sub as unknown as { current_period_end?: number }).current_period_end
    ?? sub.items?.data?.[0]?.current_period_end
    ?? null;
  const updatePayload: Record<string, unknown> = {
    isPlusMember: active,
    plusStatus: sub.status,
    plusSubscriptionId: sub.id,
    plusCancelAtPeriodEnd: Boolean(sub.cancel_at_period_end),
    plusUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
  if (typeof periodEndSec === 'number' && periodEndSec > 0) {
    updatePayload.plusExpiresAt = admin.firestore.Timestamp.fromMillis(periodEndSec * 1000);
  }
  await db.collection('users').doc(uid).set(updatePayload, { merge: true });

  if (active && !sub.cancel_at_period_end) {
    const cc = String(sub.metadata?.countryCode ?? 'BR').toUpperCase();
    await sendLocalizedPushToUser(
      uid,
      (locale) => {
        if (locale === 'en') {
          return {
            title: 'TrazAi Plus is active!',
            body: 'Free delivery and zero platform fee are now unlocked on your account.',
            data: { type: 'plus_active' },
          };
        }
        if (locale === 'pt-PT') {
          return {
            title: 'TrazAi Plus ativo!',
            body: 'As suas vantagens de entrega grátis e taxa zero já estão disponíveis.',
            data: { type: 'plus_active' },
          };
        }
        return {
          title: 'TrazAi Plus ativo!',
          body: 'Seus benefícios de frete grátis e taxa zero já estão liberados.',
          data: { type: 'plus_active' },
        };
      },
      cc,
    ).catch(() => {});
  }
  return { uid, isPlusMember: active, status: sub.status };
}

/**
 * Gerencia a assinatura mensal recorrente do TrazAi Plus via Stripe Billing.
 * actions: 'status' | 'subscribe' | 'cancel'
 */
export const managePlusSubscription = onCall(options, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Login obrigatório.');

  const input = (request.data ?? {}) as Record<string, unknown>;
  const action = String(input.action ?? 'status').trim();
  if (!['status', 'subscribe', 'cancel'].includes(action)) {
    throw new HttpsError('invalid-argument', 'Ação de assinatura inválida.');
  }

  const db = admin.firestore();
  const [userDoc, cfgDoc] = await db.getAll(
    db.collection('users').doc(uid),
    db.doc('platform_config/default'),
  );
  const profile = userDoc.data() ?? {};
  const cfg = cfgDoc.data() ?? {};

  if (cfg.plusEnabled === false && action === 'subscribe') {
    return { state: 'disabled', reason: 'plus_disabled' };
  }

  const countryCode = String(input.countryCode ?? profile.countryCode ?? 'BR').toUpperCase() === 'PT'
    ? 'PT'
    : 'BR';
  const currency = stripeCurrency(countryCode);
  const monthlyPrice = countryCode === 'PT'
    ? Number(cfg.plusMonthlyPricePt ?? cfg.plusMonthlyPriceEur ?? 4.99)
    : Number(cfg.plusMonthlyPriceBr ?? cfg.plusMonthlyPriceBrl ?? 19.90);
  const amountCents = Math.round(monthlyPrice * 100);
  if (action === 'subscribe' && (!Number.isFinite(amountCents) || amountCents < 100)) {
    throw new HttpsError('failed-precondition', 'Mensalidade do Plus inválida.');
  }

  const api = getStripe();
  const existingSubId = String(profile.plusSubscriptionId ?? '').trim();

  if (action === 'status') {
    if (existingSubId) {
      try {
        const sub = await api.subscriptions.retrieve(existingSubId, {
          expand: ['latest_invoice.payment_intent'],
        });
        const synced = await syncSubscriptionStateFromStripe(db, sub);
        const latestInv = sub.latest_invoice as unknown as {
          payment_intent?: { client_secret?: string } | null;
        } | null;
        const periodEndSec = (sub as unknown as { current_period_end?: number }).current_period_end
          ?? sub.items?.data?.[0]?.current_period_end
          ?? null;
        return {
          state: synced.isPlusMember ? 'active' : sub.status === 'incomplete' ? 'requires_payment' : sub.status,
          isPlusMember: synced.isPlusMember,
          subscriptionId: sub.id,
          cancelAtPeriodEnd: Boolean(sub.cancel_at_period_end),
          currentPeriodEndMs: periodEndSec ? periodEndSec * 1000 : null,
          clientSecret: sub.status === 'incomplete'
            ? (latestInv?.payment_intent?.client_secret ?? null)
            : null,
          amountCents,
          currency,
          countryCode,
        };
      } catch (err) {
        logger.warn('managePlusSubscription.status_retrieve_failed', { uid, existingSubId, err });
      }
    }
    return {
      state: profile.isPlusMember === true ? 'active' : 'inactive',
      isPlusMember: profile.isPlusMember === true,
      subscriptionId: existingSubId || null,
      cancelAtPeriodEnd: Boolean(profile.plusCancelAtPeriodEnd),
      currentPeriodEndMs: profile.plusExpiresAt?.toMillis?.() ?? null,
      amountCents,
      currency,
      countryCode,
    };
  }

  if (action === 'cancel') {
    if (!existingSubId) {
      return { state: 'inactive', isPlusMember: false };
    }
    const updated = await api.subscriptions.update(existingSubId, {
      cancel_at_period_end: true,
    });
    const synced = await syncSubscriptionStateFromStripe(db, updated);
    const periodEndSec = (updated as unknown as { current_period_end?: number }).current_period_end
      ?? updated.items?.data?.[0]?.current_period_end
      ?? null;
    return {
      state: synced.isPlusMember ? 'active' : updated.status,
      isPlusMember: synced.isPlusMember,
      subscriptionId: updated.id,
      cancelAtPeriodEnd: true,
      currentPeriodEndMs: periodEndSec ? periodEndSec * 1000 : null,
      amountCents,
      currency,
      countryCode,
    };
  }

  // action === 'subscribe'
  let customerId = String(profile.stripeCustomerId ?? '').trim();
  if (!customerId) {
    const customer = await api.customers.create({
      email: String(profile.email ?? request.auth?.token?.email ?? '').trim() || undefined,
      name: String(profile.name ?? 'Cliente TrazAi').trim(),
      metadata: { uid, countryCode },
    });
    customerId = customer.id;
    await db.collection('users').doc(uid).set({ stripeCustomerId: customerId }, { merge: true });
  }

  // Se já existe uma assinatura ativa ou pendente, reaproveita com segurança
  if (existingSubId) {
    try {
      const existing = await api.subscriptions.retrieve(existingSubId, {
        expand: ['latest_invoice.payment_intent'],
      });
      if (existing.status === 'active' || existing.status === 'trialing') {
        if (existing.cancel_at_period_end) {
          await api.subscriptions.update(existing.id, { cancel_at_period_end: false });
        }
        await syncSubscriptionStateFromStripe(db, existing);
        return {
          state: 'active',
          isPlusMember: true,
          subscriptionId: existing.id,
          cancelAtPeriodEnd: false,
          amountCents,
          currency,
          countryCode,
        };
      }
      if (existing.status === 'incomplete') {
        const latestInv = existing.latest_invoice as unknown as {
          payment_intent?: { client_secret?: string } | null;
        } | null;
        const secret = latestInv?.payment_intent?.client_secret ?? null;
        if (secret) {
          return {
            state: 'requires_payment',
            isPlusMember: false,
            subscriptionId: existing.id,
            clientSecret: secret,
            amountCents,
            currency,
            countryCode,
          };
        }
      }
    } catch (_) {
      // cria nova assinatura abaixo
    }
  }

  // Garante produto + preço mensal do TrazAi Plus
  const product = await api.products.create(
    { name: `TrazAi Plus (${countryCode})` },
    { idempotencyKey: `trazai-plus-product-${countryCode}-${mode}` },
  );
  const price = await api.prices.create({
    product: product.id,
    unit_amount: amountCents,
    currency,
    recurring: { interval: 'month' },
  });

  const subscription = await api.subscriptions.create({
    customer: customerId,
    items: [{ price: price.id }],
    payment_behavior: 'default_incomplete',
    payment_settings: {
      save_default_payment_method: 'on_subscription',
    },
    metadata: { uid, countryCode, plan: 'trazai_plus_monthly' },
    expand: ['latest_invoice.payment_intent'],
  });

  await db.collection('users').doc(uid).set(
    {
      plusSubscriptionId: subscription.id,
      plusStatus: subscription.status,
      plusCancelAtPeriodEnd: false,
    },
    { merge: true },
  );

  const latestInv = subscription.latest_invoice as unknown as {
    payment_intent?: { client_secret?: string } | null;
  } | null;
  const clientSecret = latestInv?.payment_intent?.client_secret ?? null;
  if (!clientSecret) {
    await syncSubscriptionStateFromStripe(db, subscription);
    return {
      state: subscription.status === 'active' ? 'active' : 'pending',
      isPlusMember: subscription.status === 'active',
      subscriptionId: subscription.id,
      amountCents,
      currency,
      countryCode,
    };
  }

  return {
    state: 'requires_payment',
    isPlusMember: false,
    subscriptionId: subscription.id,
    clientSecret,
    amountCents,
    currency,
    countryCode,
  };
});

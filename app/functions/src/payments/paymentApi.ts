import * as admin from 'firebase-admin';
import { logger } from 'firebase-functions/v2';
import { HttpsError, onCall, onRequest } from 'firebase-functions/v2/https';

import {
  DELIVERY_CODE_LOCKOUT_MS,
  MAX_DELIVERY_CODE_ATTEMPTS,
  evaluateDeliveryCodeAttempt,
} from '../security';
import {
  REGION,
  calculateAuthoritativePricing,
  formatMoney,
  shortOrderCode,
} from '../config';
import { sendPushToUser } from '../utils/fcm';
import {
  buildSandboxMultibancoReference,
  buildSandboxPixPayload,
  verifyAsaasToken,
  verifyStripeSignature,
  matchesStripePayment,
  stripeCurrency,
} from './paymentUtils';

interface CreateChargeRequest {
  orderId?: string;
  paymentMethod?: string;
  customerTaxId?: string;
}

/**
 * Cria uma cobrança segura no servidor para um pedido existente:
 * - Brasil (`BR`): PIX / Cartão via Asaas (ou Sandbox PIX EMV válido quando sem chave live)
 * - Portugal (`PT`): Multibanco / MB WAY / Cartão via Stripe (ou Sandbox Multibanco/MB WAY)
 * Salva metadados na coleção server-only `payment_intents/{chargeId}`.
 */
export const createPaymentCharge = onCall(
  {
    region: REGION,
    cors: true,
    ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError('unauthenticated', 'Autenticação obrigatória para iniciar pagamento.');
    }

    const payload = (request.data || {}) as CreateChargeRequest;
    const orderId = String(payload.orderId || '').trim();
    if (!orderId) {
      throw new HttpsError('invalid-argument', 'Informe o orderId do pedido.');
    }

    const db = admin.firestore();
    const orderRef = db.collection('orders').doc(orderId);
    const orderSnap = await orderRef.get();
    if (!orderSnap.exists) {
      throw new HttpsError('not-found', 'Pedido não encontrado.');
    }

    const order = orderSnap.data()!;
    if (order.customerId !== uid) {
      throw new HttpsError('permission-denied', 'Apenas o cliente dono do pedido pode pagar.');
    }
    if (order.paymentStatus === 'pago') {
      return {
        alreadyPaid: true,
        orderId,
        status: 'pago',
      };
    }

    const cc = String(order.countryCode || 'BR').toUpperCase();
    const method = String(order.paymentMethod);
    if (method === 'dinheiro' || (payload.paymentMethod && payload.paymentMethod !== method)) {
      throw new HttpsError('failed-precondition', 'Método incompatível com o pedido.');
    }
    const cfgSnap = await db.collection('platform_config').doc('default').get();
    const pricing = calculateAuthoritativePricing({
      subtotal: Number(order.subtotal || 0),
      distanceKm: Number(order.distanceKm || 2.5),
      discount: Number(order.discount || 0),
      cashbackUsed: Number(order.cashbackUsed || 0),
      courierTip: Number(order.courierTip || 0),
      countryCode: cc,
      config: cfgSnap.exists ? cfgSnap.data() : undefined,
    });

    const amount = pricing.customerTotal;
    const mode = (process.env.PAYMENT_MODE || 'sandbox').toLowerCase();
    const expiresAt = new Date(Date.now() + 15 * 60 * 1000).toISOString();
    const code = shortOrderCode(orderId);

    // 1. Fluxo Live Asaas (Brasil) quando ASAAS_API_KEY está configurada
    const asaasKey = (process.env.ASAAS_API_KEY || '').trim();
    if (cc === 'BR' && mode === 'live' && asaasKey && method === 'pix' &&
        process.env.BR_PAYMENT_PROVIDER !== 'stripe') {
      const apiUrl = (process.env.ASAAS_API_URL || 'https://api.asaas.com/v3').replace(/\/+$/, '');
      const chargeRes = await fetch(`${apiUrl}/payments`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          access_token: asaasKey,
        },
        body: JSON.stringify({
          billingType: 'PIX',
          value: amount,
          dueDate: new Date().toISOString().slice(0, 10),
          description: `TrazAi Pedido #${code} - ${order.restaurantName || 'Loja'}`,
          externalReference: orderId,
        }),
      });
      if (!chargeRes.ok) {
        logger.error('Erro ao criar cobrança PIX no Asaas', { status: chargeRes.status });
        throw new HttpsError('internal', 'Não foi possível gerar o PIX no provedor de pagamento.');
      }
      const created = (await chargeRes.json()) as { id: string; invoiceUrl?: string };
      const qrRes = await fetch(`${apiUrl}/payments/${created.id}/pixQrCode`, {
        headers: { access_token: asaasKey },
      });
      const qrJson = qrRes.ok
        ? ((await qrRes.json()) as { encodedImage?: string; payload?: string })
        : {};

      await db.collection('payment_intents').doc(created.id).set({
        chargeId: created.id,
        provider: 'asaas',
        mode: 'live',
        orderId,
        customerId: uid,
        countryCode: cc,
        paymentMethod: method,
        amount,
        status: 'pending',
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      return {
        chargeId: created.id,
        provider: 'asaas',
        mode: 'live',
        orderId,
        amount,
        currency: 'BRL',
        pixCopyPaste: qrJson.payload || '',
        pixQrCodeBase64: qrJson.encodedImage || '',
        invoiceUrl: created.invoiceUrl || '',
        expiresAt,
      };
    }

    // O modo de testes do Stripe usa a API real com credenciais de teste.
    const stripeKey = (process.env.STRIPE_SECRET_KEY || '').trim();
    if (mode === 'live' || mode === 'stripe_test') {
      const expectedKey = mode === 'live' ? /^(sk|rk)_live_/ : /^(sk|rk)_test_/;
      if ((mode === 'stripe_test' && process.env.FUNCTIONS_EMULATOR !== 'true') ||
          !expectedKey.test(stripeKey) || !process.env.STRIPE_WEBHOOK_SECRET ||
          !['BR', 'PT'].includes(cc) || !Number.isFinite(amount) || amount <= 0 ||
          Math.round(order.total * 100) !== Math.round(amount * 100)) {
        throw new HttpsError('failed-precondition', 'Configuração ou total de pagamento inválido.');
      }
      const currency = stripeCurrency(cc);
      const paymentType = ['cartao_credito', 'cartao_debito'].includes(method) ? 'card' :
        method === 'mbway' ? 'mb_way' : method;
      if (!['card', ...(cc === 'BR' ? ['pix'] : ['mb_way', 'multibanco'])].includes(paymentType)) {
        throw new HttpsError('failed-precondition', 'Método indisponível neste país.');
      }
      const formBody = new URLSearchParams({
        amount: String(Math.round(amount * 100)),
        currency,
        'metadata[orderId]': orderId,
        'metadata[countryCode]': cc,
        'payment_method_types[0]': paymentType,
      });
      const stripeRes = await fetch('https://api.stripe.com/v1/payment_intents', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${stripeKey}`,
          'Idempotency-Key': `trazai-${orderId}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: formBody.toString(),
      });
      if (!stripeRes.ok) {
        logger.error('Erro ao criar PaymentIntent no Stripe', { status: stripeRes.status });
        throw new HttpsError('internal', 'Não foi possível iniciar o pagamento.');
      }
      const pi = (await stripeRes.json()) as { id: string; client_secret?: string };
      const chargeRef = db.collection('payment_intents').doc(pi.id);
      await db.runTransaction(async tx => {
        if ((await tx.get(chargeRef)).exists) return;
        tx.create(chargeRef, {
          chargeId: pi.id,
          provider: 'stripe',
          mode,
          orderId,
          customerId: uid,
          countryCode: cc,
          paymentMethod: method,
          amount,
          status: 'pending',
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      });

      return {
        chargeId: pi.id,
        provider: 'stripe',
        mode,
        orderId,
        amount,
        currency: currency.toUpperCase(),
        clientSecret: pi.client_secret || '',
        expiresAt,
      };
    }

    // 3. Fluxo Sandbox completo (BR PIX EMV + PT Multibanco / MB WAY)
    if (mode !== 'sandbox') throw new HttpsError('failed-precondition', 'Modo inválido.');
    const chargeId = `sbx_${cc.toLowerCase()}_${orderId.slice(-8)}_${Date.now()}`;
    const pixCopyPaste =
      cc === 'BR'
        ? buildSandboxPixPayload({
            pixKey: 'pagamentos@trazai.com.br',
            merchantName: String(order.restaurantName || 'TrazAi Delivery'),
            merchantCity: 'SAO PAULO',
            amount,
            txId: `TRAZAI${code}`,
          })
        : '';
    const multibanco = cc === 'PT' ? buildSandboxMultibancoReference(orderId) : null;

    await db.collection('payment_intents').doc(chargeId).set({
      chargeId,
      provider: cc === 'PT' ? 'stripe_sandbox' : 'asaas_sandbox',
      mode: 'sandbox',
      orderId,
      customerId: uid,
      countryCode: cc,
      paymentMethod: method,
      amount,
      status: 'pending',
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return {
      chargeId,
      provider: cc === 'PT' ? 'stripe_sandbox' : 'asaas_sandbox',
      mode: 'sandbox',
      orderId,
      amount,
      currency: cc === 'PT' ? 'EUR' : 'BRL',
      pixCopyPaste,
      multibancoEntity: multibanco?.entity || '',
      multibancoReference: multibanco?.reference || '',
      expiresAt,
    };
  },
);

/**
 * Webhook HTTPS para confirmação automática de pagamentos (Asaas BR e Stripe PT).
 * Valida assinatura/token, atualiza o pedido para `paymentStatus = 'pago'` de forma
 * idempotente e envia push FCM de confirmação imediata.
 */
export const paymentWebhook = onRequest(
  { region: REGION },
  async (req, res) => {
    if (req.method !== 'POST') {
      res.status(405).json({ error: 'Method Not Allowed' });
      return;
    }

    const db = admin.firestore();
    const rawBody =
      req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body || {});
    const stripeSig = req.header('stripe-signature');
    const asaasToken = req.header('asaas-access-token');

    let orderId = '';
    let chargeId = '';
    let provider = '';
    let isPaidEvent = false;
    let stripePayment: FirebaseFirestore.DocumentData | undefined;

    if (stripeSig) {
      const ok = verifyStripeSignature({
        rawBody,
        signatureHeader: stripeSig,
        webhookSecret: process.env.STRIPE_WEBHOOK_SECRET,
      });
      if (!ok) {
        res.status(401).json({ error: 'Assinatura Stripe inválida.' });
        return;
      }
      provider = 'stripe';
      const event = req.body as {
        type?: string;
        data?: { object?: { id?: string; metadata?: { orderId?: string } } };
      };
      isPaidEvent = event.type === 'payment_intent.succeeded';
      stripePayment = event.data?.object;
      chargeId = String(event.data?.object?.id || '');
      orderId = String(event.data?.object?.metadata?.orderId || '');
    } else if (asaasToken) {
      const ok = verifyAsaasToken(asaasToken, process.env.ASAAS_WEBHOOK_TOKEN);
      if (!ok) {
        res.status(401).json({ error: 'Token Asaas inválido.' });
        return;
      }
      provider = 'asaas';
      const body = req.body as {
        event?: string;
        payment?: { id?: string; externalReference?: string };
      };
      isPaidEvent =
        body.event === 'PAYMENT_RECEIVED' || body.event === 'PAYMENT_CONFIRMED';
      chargeId = String(body.payment?.id || '');
      orderId = String(body.payment?.externalReference || '');
    } else {
      res.status(400).json({ error: 'Cabeçalho de autenticação do provedor ausente.' });
      return;
    }

    if (!isPaidEvent || !orderId || !chargeId || orderId.includes('/') || chargeId.includes('/')) {
      res.status(200).json({ received: true, ignored: true });
      return;
    }

    const orderRef = db.collection('orders').doc(orderId);
    const updatedOrder = await db.runTransaction(async (tx) => {
      const snap = await tx.get(orderRef);
      if (!snap.exists) return null;
      const data = snap.data()!;
      if (data.paymentStatus === 'pago') return null; // Idempotente
      const charge = (await tx.get(db.collection('payment_intents').doc(chargeId))).data();
      if (!charge) throw new Error('Cobrança ainda não registrada.');
      if (charge.provider !== provider || charge.orderId !== orderId ||
          charge.customerId !== data.customerId || charge.status !== 'pending') return null;
      if (provider === 'stripe' && (charge.mode !== process.env.PAYMENT_MODE ||
          (charge.mode === 'stripe_test' && process.env.FUNCTIONS_EMULATOR !== 'true') ||
          !stripePayment || !matchesStripePayment(
        { ...stripePayment, livemode: req.body.livemode }, charge, data,
      ))) return null;

      tx.update(orderRef, {
        paymentStatus: 'pago',
        paymentConfirmedAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      if (chargeId) {
        tx.set(
          db.collection('payment_intents').doc(chargeId),
          {
            status: 'paid',
            paidAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
      }
      return data;
    });

    if (updatedOrder) {
      const cc = String(updatedOrder.countryCode || 'BR');
      const code = shortOrderCode(orderId);
      await db.collection('audit_logs').add({
        action: `Pagamento confirmado via webhook (${provider})`,
        targetType: 'pedido',
        targetId: orderId,
        targetName: `#${code} • ${formatMoney(Number(updatedOrder.total || 0), cc)}`,
        adminEmail: 'payments@trazai.cloud',
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      await sendPushToUser(String(updatedOrder.customerId || ''), {
        title: `Pagamento confirmado! (#${code})`,
        body: `Recebemos seu pagamento de ${formatMoney(Number(updatedOrder.total || 0), cc)}.`,
        data: { type: 'payment_confirmed', orderId },
      });
    }

    res.status(200).json({ received: true, orderId });
  },
);

/**
 * Validação autoritativa no servidor do código de entrega de 4 dígitos.
 * Executa em transação Firestore garantindo que apenas o motoboy atribuído
 * conclua a corrida mediante código exato.
 */
export const confirmDeliveryCodeServer = onCall(
  {
    region: REGION,
    cors: true,
    ...(process.env.ENFORCE_APP_CHECK === 'true' ? { enforceAppCheck: true } : {}),
  },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) {
      throw new HttpsError('unauthenticated', 'Faça login para finalizar a entrega.');
    }

    const orderId = String(request.data?.orderId || '').trim();
    const enteredCode = String(request.data?.deliveryCode || '').trim();
    if (!orderId || !/^\d{4}$/.test(enteredCode)) {
      throw new HttpsError(
        'invalid-argument',
        'Informe o pedido e o código numérico de 4 dígitos.',
      );
    }

    const db = admin.firestore();
    const orderRef = db.collection('orders').doc(orderId);

    await db.runTransaction(async (tx) => {
      const snap = await tx.get(orderRef);
      if (!snap.exists) {
        throw new HttpsError('not-found', 'Pedido não encontrado.');
      }
      const data = snap.data()!;
      if (data.courierId !== uid) {
        throw new HttpsError(
          'permission-denied',
          'Apenas o motoboy atribuído a esta corrida pode finalizá-la.',
        );
      }
      if (data.status !== 'a_caminho') {
        throw new HttpsError(
          'failed-precondition',
          'Este pedido não está mais em rota de entrega.',
        );
      }
      const nowMs = Date.now();
      const lockedUntilMs = data.deliveryCodeLockedUntil?.toMillis?.() ?? null;
      const failedAttempts = Number(data.deliveryCodeFailedAttempts ?? 0);
      const attempt = evaluateDeliveryCodeAttempt({
        failedAttempts,
        lockedUntilMs,
        nowMs,
      });

      if (attempt.locked) {
        throw new HttpsError(
          'resource-exhausted',
          `Muitas tentativas incorretas. Aguarde ${attempt.retryAfterSeconds}s antes de tentar novamente.`,
        );
      }

      if (String(data.deliveryCode || '').trim() !== enteredCode) {
        const failPatch: Record<string, unknown> = {
          deliveryCodeFailedAttempts: attempt.nextFailedAttempts,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        };
        if (attempt.shouldLockNow) {
          failPatch.deliveryCodeLockedUntil = admin.firestore.Timestamp.fromMillis(
            nowMs + DELIVERY_CODE_LOCKOUT_MS,
          );
        }
        tx.update(orderRef, failPatch);
        const remaining = Math.max(0, MAX_DELIVERY_CODE_ATTEMPTS - attempt.nextFailedAttempts);
        throw new HttpsError(
          attempt.shouldLockNow ? 'resource-exhausted' : 'invalid-argument',
          attempt.shouldLockNow
            ? 'Código bloqueado por 5 minutos após 5 tentativas incorretas.'
            : `Código incorreto. Restam ${remaining} tentativa(s).`,
        );
      }

      tx.update(orderRef, {
        status: 'entregue',
        deliveryCodeConfirmed: true,
        deliveryCodeFailedAttempts: 0,
        deliveryCodeLockedUntil: null,
        paymentStatus:
          data.paymentStatus === 'pendente_entrega' ? 'pago' : data.paymentStatus,
        deliveredAt: admin.firestore.FieldValue.serverTimestamp(),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    });

    return { ok: true, orderId, status: 'entregue' };
  },
);

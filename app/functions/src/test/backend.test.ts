import * as assert from 'node:assert/strict';
import * as crypto from 'node:crypto';
import {
  classifyStripeCreateError,
  paymentIntentMatches,
  paymentIntentParams,
  sessionParams,
} from '../payments/stripeCheckout';
import {
  calculateOrderDistanceKm,
  catalogItems,
  inSaleWindow,
  parseCustomizedDishId,
  storeOpen,
} from '../payments/checkoutQuote';
import { describe, it } from 'node:test';

import {
  calculateAuthoritativePricing,
  haversineKm,
  regionalTariff,
  isLicenseExpired,
  parseLicenseExpiry,
} from '../config';
import {
  buildCourierArrivingNotification,
  buildOrderStatusNotification,
  resolveOrderChatRecipient,
} from '../triggers/orderNotifications';
import { isMasterEmail, normalizeAccountUpdate } from '../adminAccounts';
import {
  ALLOWED_CORS_ORIGINS,
  evaluateDeliveryCodeAttempt,
  maskSensitiveValue,
} from '../security';
import { resolvePushLocale } from '../utils/fcm';
import {
  buildSandboxMultibancoReference,
  buildSandboxPixPayload,
  computeCrc16Ccitt,
  verifyAsaasToken,
  verifyStripeSignature,
  matchesStripePayment,
  stripeCurrency,
} from '../payments/paymentUtils';

it('Frete e pedido mínimo independentes por país', () => {
  const config = { baseDeliveryFee: 6, perKmFee: 2, minOrderValue: 25,
    baseDeliveryFeePt: 2, perKmFeePt: 0.95, minOrderValuePt: 0 };
  const quote = { subtotal: 50, distanceKm: 3, config };
  assert.equal(calculateAuthoritativePricing(quote).deliveryFee, 12);
  assert.equal(calculateAuthoritativePricing({ ...quote, countryCode: 'PT' }).deliveryFee, 4.85);
  assert.equal(regionalTariff('PT', config).minOrderValue, 0);
  assert.equal(regionalTariff('BR', config).minOrderValue, 25);
});

it('Desconto da loja preserva as taxas e o repasse do entregador', () => {
  const normal = calculateAuthoritativePricing({ subtotal: 100, distanceKm: 3, courierTip: 5 });
  const offer = calculateAuthoritativePricing({
    subtotal: 100, distanceKm: 3, courierTip: 5, discount: 10, restaurantDiscount: 10,
  });
  assert.equal(offer.platformTotalRevenue, normal.platformTotalRevenue);
  assert.equal(offer.restaurantNetPayout, normal.restaurantNetPayout - 10);
  assert.equal(offer.customerTotal, normal.customerTotal - 10);
  assert.equal(offer.courierNetPayout, normal.courierNetPayout);
});

it('Checkout usa o catálogo e limita os meios de pagamento ao país', () => {
  const store = { name: 'Loja', isOpen: true };
  const input = { restaurantId: 'r', items: [{ dishId: 'd', quantity: 2, unitPrice: 0.01 }] };
  const dish = { restaurantId: 'r', price: 8.5, name: 'Café' };
  assert.equal(catalogItems(input, [dish], store)[0].unitPrice, 8.5);
  assert.throws(() => catalogItems(input, [{ ...dish, stockQuantity: 1 }], store));
  assert.throws(() => catalogItems(input, [{ ...dish, restaurantId: 'other' }], store));
  for (const [countryCode, paymentMethod, method] of [
    ['BR', 'pix', 'pix'], ['PT', 'mbway', 'mb_way'], ['PT', 'multibanco', 'multibanco'],
    ['BR', 'cartao_credito', 'card'], ['PT', 'cartao_debito', 'card'],
  ]) {
    const params = sessionParams('test', { countryCode, paymentMethod, total: 14.99, restaurantName: 'Loja' }, 1000);
    assert.deepEqual(params.allowed_payment_method_types, [method]);
    assert.equal(params.line_items?.[0].price_data?.unit_amount, 1499);
    assert.equal(params.line_items?.[0].price_data?.currency, countryCode === 'PT' ? 'eur' : 'brl');
  }
  assert.throws(() => sessionParams('test', { countryCode: 'PT', paymentMethod: 'pix' }, 1000));
  assert.equal(storeOpen({ ...store, latitude: 38.72, longitude: -9.14, autoScheduleEnabled: true,
    weeklySchedule: { sun: { open: '21:00', close: '02:00' } } }, new Date('2026-01-05T01:00Z')), true);
  assert.equal(storeOpen({ ...store, countryCode: 'PT', autoScheduleEnabled: true,
    weeklySchedule: { mon: { open: '09:00', close: '18:00' } } }, new Date('2026-01-05T12:00Z')), true);
  assert.equal(storeOpen({ ...store, countryCode: 'BR', autoScheduleEnabled: true,
    weeklySchedule: { mon: { open: '09:00', close: '18:00' } } }, new Date('2026-01-05T15:00Z')), true);
});

it('Checkout valida adicionais autoritativos, classifica erros do Stripe e faz fallback de rota', async () => {
  const store = { name: 'Hamburgueria', isOpen: true, distance: '3,4 km' };
  const dish = {
    restaurantId: 'r1',
    name: 'Burger',
    price: 25,
    stockQuantity: 3,
    optionGroups: [
      {
        name: 'Ponto',
        minSelect: 1,
        maxSelect: 1,
        items: [
          { name: 'Ao ponto', extraPrice: 0 },
          { name: 'Bem passado', extraPrice: 2.5 },
        ],
      },
    ],
    options: [{ name: 'Bacon extra', extraPrice: 4 }],
  };

  const parsed = parseCustomizedDishId('dish1_g0_1_o_0');
  assert.equal(parsed.baseDishId, 'dish1');
  assert.deepEqual(parsed.groupSelections.get(0), [1]);
  assert.deepEqual(parsed.optionSelections, [0]);

  const items = catalogItems(
    {
      restaurantId: 'r1',
      items: [
        { dishId: 'dish1_g0_1_o_0', quantity: 2, unitPrice: 0.01 },
        { dishId: 'dish1_g0_0', quantity: 1, unitPrice: 0.01 },
      ],
    },
    [dish, dish],
    store,
  );
  assert.equal(items[0].unitPrice, 31.5);
  assert.equal(items[0].name, 'Burger (Bem passado, Bacon extra)');
  assert.equal(items[1].unitPrice, 25);
  const midnight = new Date('2026-01-15T00:30:00Z');
  assert.equal(inSaleWindow({ countryCode: 'PT' }, '23:00-01:00', midnight), true);
  assert.equal(inSaleWindow({ countryCode: 'BR' }, '23:00-01:00', midnight), false);
  assert.equal(inSaleWindow({ countryCode: 'PT' }, '11:00-15:00', midnight), false);
  const extra = catalogItems({ restaurantId: 'r1', items: [
    { dishId: 'dish1_g0_1_o_0x2', quantity: 1, note: 'sem cebola' },
  ] }, [dish], store)[0];
  assert.equal(extra.unitPrice, 35.5);
  assert.equal(extra.name, 'Burger (Bem passado, 2x Bacon extra)');
  assert.equal(extra.note, 'sem cebola');
  assert.throws(() => parseCustomizedDishId('dish1_o_0x11'));
  assert.throws(() => parseCustomizedDishId('dish1_o_0-0'));

  // Estoque acumulado excedido entre duas variantes do mesmo prato
  assert.throws(() =>
    catalogItems(
      {
        restaurantId: 'r1',
        items: [
          { dishId: 'dish1_g0_1', quantity: 2 },
          { dishId: 'dish1_g0_0', quantity: 2 },
        ],
      },
      [dish, dish],
      store,
    ),
  );
  // Grupo obrigatório ausente
  assert.throws(() =>
    catalogItems({ restaurantId: 'r1', items: [{ dishId: 'dish1', quantity: 1 }] }, [dish], store),
  );

  // Classificação de erros de criação de sessão no Stripe
  assert.equal(
    classifyStripeCreateError({
      type: 'StripeInvalidRequestError',
      param: 'allowed_payment_method_types',
      message: 'The payment method type provided: multibanco is invalid.',
    }),
    'payment_method_unavailable',
  );

  // PaymentIntent embutido no app (BR e PT)
  for (const [countryCode, paymentMethod, expectedMethod, expectedCurrency] of [
    ['BR', 'pix', 'pix', 'brl'],
    ['BR', 'cartao_credito', 'card', 'brl'],
    ['PT', 'mbway', 'mb_way', 'eur'],
    ['PT', 'multibanco', 'multibanco', 'eur'],
    ['PT', 'cartao_debito', 'card', 'eur'],
  ] as const) {
    const piParams = paymentIntentParams('chk1', {
      countryCode,
      paymentMethod,
      total: 19.5,
      restaurantName: 'DW Bebidas',
    }) as unknown as Record<string, unknown>;
    assert.equal(piParams.amount, 1950);
    assert.equal(piParams.currency, expectedCurrency);
    assert.deepEqual(piParams.allowed_payment_method_types, [expectedMethod]);
    assert.deepEqual(piParams.metadata, { checkoutId: 'chk1' });
  }
  assert.throws(() =>
    paymentIntentParams('chk1', { countryCode: 'PT', paymentMethod: 'pix', total: 10, restaurantName: 'Loja' }),
  );
  const draft = {
    paymentIntent: 'pi_123',
    order: { countryCode: 'PT', total: 19.5 },
  };
  const validPi = {
    id: 'pi_123',
    metadata: { checkoutId: 'chk1' },
    livemode: true,
    currency: 'eur',
    amount: 1950,
  } as unknown as Parameters<typeof paymentIntentMatches>[0];
  assert.equal(paymentIntentMatches(validPi, 'chk1', draft), true);
  assert.equal(paymentIntentMatches({ ...validPi, amount: 1949 }, 'chk1', draft), false);
  assert.equal(paymentIntentMatches({ ...validPi, currency: 'brl' }, 'chk1', draft), false);
  assert.equal(
    classifyStripeCreateError({
      type: 'StripeInvalidRequestError',
      param: 'line_items',
      message: 'Invalid amount',
    }),
    'stripe_invalid_request',
  );
  assert.equal(classifyStripeCreateError(new Error('network timeout')), null);

  // Fallback de distância sem coordenadas da loja e rejeição de coordenada inválida
  assert.equal(await calculateOrderDistanceKm(store, { destinationLat: null, destinationLng: null }), 3.4);
  await assert.rejects(() =>
    calculateOrderDistanceKm(store, { destinationLat: Number.NaN, destinationLng: -46.6 }),
  );
  // Loja com coordenadas cadastradas exige coordenadas válidas do cliente (impede bypass de frete/raio)
  await assert.rejects(() =>
    calculateOrderDistanceKm(
      { ...store, latitude: -15.7939, longitude: -47.8828 },
      { destinationLat: null, destinationLng: null },
    ),
  );
});

it('Stripe exige correspondência entre cobrança, pedido e evento em BRL e EUR', () => {
  for (const countryCode of ['BR', 'PT']) {
    const order = { countryCode, customerId: 'cliente', paymentMethod: 'cartao_credito', total: 14.99 };
    const charge = { ...order, amount: 14.99, provider: 'stripe', mode: 'stripe_test',
      status: 'pending', chargeId: 'pi_1', orderId: 'pedido' };
    const event = { id: 'pi_1', status: 'succeeded', livemode: false, amount: 1499,
      amount_received: 1499, currency: stripeCurrency(countryCode), metadata: { orderId: 'pedido' } };
    assert.ok(matchesStripePayment(event, charge, order));
    for (const change of [{ amount_received: 1498 }, { currency: 'usd' }, { livemode: true },
      { id: 'pi_2' }, { metadata: { orderId: 'outro' } }]) {
      assert.equal(matchesStripePayment({ ...event, ...change }, charge, order), false);
    }
    assert.equal(matchesStripePayment(event, { ...charge, status: 'paid' }, order), false);
    assert.equal(matchesStripePayment(event, charge, { ...order, total: 15 }), false);
  }
});

describe('TrazAi Cloud Functions — Motor Financeiro (BR & PT)', () => {
  it('calcula split 10% x 3 no Brasil com gorjeta 100% para o motoboy', () => {
    const res = calculateAuthoritativePricing({
      subtotal: 50,
      distanceKm: 3.0,
      courierTip: 5,
      countryCode: 'BR',
    });

    // Frete BR: 4 + 3 * 2 = 10
    assert.equal(res.deliveryFee, 10);
    // Taxas 10%
    assert.equal(res.customerPlatformFee, 6); // 10% de (50 + 10)
    assert.equal(res.restaurantPlatformFee, 5); // 10% de 50
    assert.equal(res.courierPlatformFee, 1); // 10% de 10
    assert.equal(res.platformTotalRevenue, 12);
    // Repasses líquidos
    assert.equal(res.restaurantNetPayout, 45);
    assert.equal(res.courierNetPayout, 14); // 9 da corrida + 5 de gorjeta (100%)
    // Total cliente: 50 + 10 + 6 + 5 = 71
    assert.equal(res.customerTotal, 71);
  });

  it('calcula tarifas de Portugal em Euros com cashback sem duplicar desconto', () => {
    // Igual ao Checkout Flutter: discount já inclui cashbackUsed (5)
    const res = calculateAuthoritativePricing({
      subtotal: 20,
      distanceKm: 2.0,
      discount: 5,
      cashbackUsed: 5,
      countryCode: 'PT',
    });

    // Frete PT: 2.50 + 2 * 0.90 = 4.30 | itemsBase = 15.00
    assert.equal(res.deliveryFee, 4.3);
    assert.equal(res.customerPlatformFee, 1.93); // 10% de (15 + 4.30)
    assert.equal(res.cashbackUsed, 5);
    assert.equal(res.customerTotal, 21.23); // 15 + 4.30 + 1.93
  });
  it('suporta modalidades editáveis (Isento, Fixo e Híbrido % + Fixo) por ponta', () => {
    const res = calculateAuthoritativePricing({
      subtotal: 100,
      distanceKm: 3.0,
      countryCode: 'BR',
      config: {
        customerFeeMode: 'free',
        customerFeePercent: 10,
        customerFeeFixed: 0,
        restaurantFeeMode: 'fixed',
        restaurantFeePercent: 0,
        restaurantFeeFixed: 4.5,
        courierFeeMode: 'percent_plus_fixed',
        courierFeePercent: 5,
        courierFeeFixed: 1.0,
      },
    });

    // Frete BR 3 km: R$ 10,00
    assert.equal(res.deliveryFee, 10);
    // Cliente isento
    assert.equal(res.customerPlatformFee, 0);
    // Loja taxa fixa R$ 4,50 -> repasse R$ 95,50
    assert.equal(res.restaurantPlatformFee, 4.5);
    assert.equal(res.restaurantNetPayout, 95.5);
    // Motoboy 5% de 10 (0,50) + R$ 1,00 fixo = R$ 1,50 -> repasse R$ 8,50
    assert.equal(res.courierPlatformFee, 1.5);
    assert.equal(res.courierNetPayout, 8.5);
    assert.equal(res.platformTotalRevenue, 6.0);
    assert.equal(res.customerTotal, 110);
  });
});

describe('TrazAi Cloud Functions — Validade de CNH / Carta & Proximidade', () => {
  it('detecta corretamente habilitação vencida e válida em DD/MM/YYYY e MM/YYYY', () => {
    const refNow = new Date('2026-12-21T00:00:00Z');
    assert.equal(isLicenseExpired('10/11/2025', refNow), true);
    assert.equal(isLicenseExpired('2026-01-15', refNow), true);
    assert.equal(isLicenseExpired('12/2028', refNow), false);
    assert.equal(isLicenseExpired('31/12/2026', refNow), false);
    assert.equal(parseLicenseExpiry('invalido'), null);
  });

  it('calcula distância Haversine entre dois pontos em Brasília', () => {
    const km = haversineKm(-15.7939, -47.8828, -15.805, -47.901);
    assert.ok(km > 2.0 && km < 2.6, `Esperado ~2.3 km, obtido ${km}`);
  });
});

describe('TrazAi Cloud Functions — Pagamentos (PIX EMV, Multibanco e Webhooks)', () => {
  it('gera payload PIX EMV com CRC16 válido', () => {
    const payload = buildSandboxPixPayload({
      pixKey: 'pagamentos@trazai.com.br',
      merchantName: 'DW Bebidas',
      merchantCity: 'Brasília',
      amount: 29.9,
      txId: 'TRAZAI4829',
    });

    assert.ok(payload.startsWith('000201'));
    assert.ok(payload.includes('br.gov.bcb.pix'));
    assert.ok(payload.includes('540529.90'));
    const withoutCrc = payload.slice(0, -4);
    const crc = payload.slice(-4);
    assert.equal(crc, computeCrc16Ccitt(withoutCrc));
  });

  it('gera referência Multibanco determinística de 9 dígitos', () => {
    const ref1 = buildSandboxMultibancoReference('order-pt-100');
    const ref2 = buildSandboxMultibancoReference('order-pt-100');
    assert.equal(ref1.entity, '11604');
    assert.equal(ref1.reference, ref2.reference);
    assert.match(ref1.reference, /^\d{3} \d{3} \d{3}$/);
  });

  it('valida assinatura HMAC-SHA256 do Stripe e rejeita payloads adulterados', () => {
    const secret = 'whsec_test_trazai_secret';
    const rawBody = JSON.stringify({ type: 'payment_intent.succeeded' });
    const ts = 1766275200;
    const sig = crypto
      .createHmac('sha256', secret)
      .update(`${ts}.${rawBody}`, 'utf8')
      .digest('hex');

    assert.equal(
      verifyStripeSignature({
        rawBody,
        signatureHeader: `t=${ts},v1=${sig}`,
        webhookSecret: secret,
        nowSeconds: ts + 30,
      }),
      true,
    );

    assert.equal(
      verifyStripeSignature({
        rawBody: `${rawBody} `,
        signatureHeader: `t=${ts},v1=${sig}`,
        webhookSecret: secret,
        nowSeconds: ts + 30,
      }),
      false,
    );

    assert.equal(
      verifyStripeSignature({
        rawBody,
        signatureHeader: `t=${ts},v1=${sig}`,
        webhookSecret: secret,
        nowSeconds: ts + 600, // Expirado > 300s
      }),
      false,
    );
  });

  it('valida token do webhook Asaas com comparação segura', () => {
    assert.equal(verifyAsaasToken('tok_123456', 'tok_123456'), true);
    assert.equal(verifyAsaasToken('tok_wrong', 'tok_123456'), false);
    assert.equal(verifyAsaasToken(undefined, 'tok_123456'), false);
  });
});

describe('TrazAi Push Notifications FCM (Idiomas, Código 4 Dígitos & Roteamento de Chat)', () => {
  it('resolve idioma do push a partir de preferredLanguage ou countryCode', () => {
    assert.equal(resolvePushLocale('en', 'BR'), 'en');
    assert.equal(resolvePushLocale('pt-PT', 'BR'), 'pt-PT');
    assert.equal(resolvePushLocale('pt-BR', 'PT'), 'pt-BR');
    assert.equal(resolvePushLocale('', 'PT'), 'pt-PT');
    assert.equal(resolvePushLocale(undefined, 'BR'), 'pt-BR');
  });

  it('monta push localizado com código de 4 dígitos no aceite e na rota (PT-BR, PT-PT e EN)', () => {
    const ctx = {
      orderId: 'abc123456',
      shortCode: 'ABC123',
      restaurantName: 'DW Bebidas',
      courierName: 'Henrique',
      deliveryCode: '4829',
    };

    const brOnWay = buildOrderStatusNotification('a_caminho', ctx, 'pt-BR');
    assert.ok(brOnWay);
    assert.match(brOnWay.title, /Motoboy a caminho/i);
    assert.match(brOnWay.body, /4829/);
    assert.equal(brOnWay.data?.deliveryCode, '4829');

    const ptOnWay = buildOrderStatusNotification('a_caminho', ctx, 'pt-PT');
    assert.ok(ptOnWay);
    assert.match(ptOnWay.title, /Estafeta a caminho/i);
    assert.match(ptOnWay.body, /4829/);

    const enAccepted = buildOrderStatusNotification('aceito', ctx, 'en');
    assert.ok(enAccepted);
    assert.match(enAccepted.title, /Order #ABC123 accepted/i);
    assert.match(enAccepted.body, /4829/);

    assert.equal(buildOrderStatusNotification('desconhecido', ctx, 'pt-BR'), null);

    const brArriving = buildCourierArrivingNotification(ctx, 'pt-BR');
    assert.match(brArriving.title, /Entregador chegando/i);
    assert.match(brArriving.body, /4829/);
    assert.equal(brArriving.data?.type, 'courier_arriving');

    const ptArriving = buildCourierArrivingNotification(ctx, 'pt-PT');
    assert.match(ptArriving.title, /Estafeta a chegar/i);
    assert.match(ptArriving.body, /4829/);

    const enArriving = buildCourierArrivingNotification(ctx, 'en');
    assert.match(enArriving.title, /Courier arriving/i);
    assert.match(enArriving.body, /4829/);
  });

  it('roteia mensagens do chat do pedido (loja e motoboy) sem auto-notificação', () => {
    const order = {
      customerId: 'cust-1',
      restaurantOwnerId: 'owner-2',
      courierId: 'moto-3',
    };

    assert.equal(
      resolveOrderChatRecipient(order, {
        senderId: 'cust-1',
        senderRole: 'cliente',
        channel: 'loja',
      }),
      'owner-2',
    );
    assert.equal(
      resolveOrderChatRecipient(order, {
        senderId: 'owner-2',
        senderRole: 'restaurante',
        channel: 'loja',
      }),
      'cust-1',
    );
    assert.equal(
      resolveOrderChatRecipient(order, {
        senderId: 'cust-1',
        senderRole: 'cliente',
        channel: 'motoboy',
      }),
      'moto-3',
    );
    assert.equal(
      resolveOrderChatRecipient(order, {
        senderId: 'moto-3',
        senderRole: 'motoboy',
        channel: 'motoboy',
      }),
      'cust-1',
    );
    // Nunca envia push para o próprio remetente
    assert.equal(
      resolveOrderChatRecipient(
        { customerId: 'same-uid', restaurantOwnerId: 'same-uid' },
        { senderId: 'same-uid', senderRole: 'cliente', channel: 'loja' },
      ),
      null,
    );
  });
});

describe('Tarifas Independentes Brasil (BR) vs Portugal (PT) & Repasse ao Motoboy', () => {
  const splitConfig = {
    baseDeliveryFee: 5.0,
    perKmFee: 2.5,
    minDeliveryFee: 7.0,
    minOrderValue: 20.0,
    maxDeliveryKm: 30.0,
    surgeMultiplier: 1.5,
    surgeLabel: 'Chuva SP',
    plusFreeDeliveryMaxKm: 8.0,
    customerFeeMode: 'fixed' as const,
    customerFeePercent: 10,
    customerFeeFixed: 3.5,
    restaurantFeeMode: 'percent' as const,
    restaurantFeePercent: 12,
    restaurantFeeFixed: 0,
    courierFeeMode: 'fixed' as const,
    courierFeePercent: 10,
    courierFeeFixed: 1.5,

    baseDeliveryFeePt: 2.0,
    perKmFeePt: 1.0,
    minDeliveryFeePt: 3.0,
    minOrderValuePt: 10.0,
    maxDeliveryKmPt: 15.0,
    surgeMultiplierPt: 1.0,
    surgeLabelPt: '',
    plusFreeDeliveryMaxKmPt: 4.0,
    customerFeeModePt: 'percent_plus_fixed' as const,
    customerFeePercentPt: 5,
    customerFeeFixedPt: 0.5,
    restaurantFeeModePt: 'percent' as const,
    restaurantFeePercentPt: 8,
    restaurantFeeFixedPt: 0,
    courierFeeModePt: 'free' as const,
    courierFeePercentPt: 0,
    courierFeeFixedPt: 0,
  };

  it('mantém modalidades, dinâmica, raio e repasse do entregador 100% independentes entre BR e PT', () => {
    const brTariff = regionalTariff('BR', splitConfig);
    const ptTariff = regionalTariff('PT', splitConfig);

    assert.equal(brTariff.surgeMultiplier, 1.5);
    assert.equal(ptTariff.surgeMultiplier, 1.0);
    assert.equal(brTariff.maxDeliveryKm, 30.0);
    assert.equal(ptTariff.maxDeliveryKm, 15.0);
    assert.equal(brTariff.courierFeeMode, 'fixed');
    assert.equal(ptTariff.courierFeeMode, 'free');

    // Corrida de 4 km no Brasil (base 5 + 4*2.5 = 15 * 1.5 surge = 22.50)
    // Taxa motoboy fixa R$ 1.50 -> Motoboy recebe 21.00 + R$ 5.00 gorjeta = 26.00
    const brPricing = calculateAuthoritativePricing({
      subtotal: 100,
      discount: 0,
      distanceKm: 4,
      courierTip: 5,
      config: splitConfig,
      countryCode: 'BR',
    });
    assert.equal(brPricing.deliveryFee, 22.5);
    assert.equal(brPricing.customerPlatformFee, 3.5);
    assert.equal(brPricing.restaurantPlatformFee, 12.0);
    assert.equal(brPricing.courierPlatformFee, 1.5);
    assert.equal(brPricing.courierNetPayout, 26.0);

    // Mesma corrida de 4 km em Portugal (base 2 + 4*1 = 6 * 1.0 = 6.00)
    // Estafeta isento (free) -> recebe 100% do frete (6.00) + €2.00 gorjeta = 8.00
    const ptPricing = calculateAuthoritativePricing({
      subtotal: 100,
      discount: 0,
      distanceKm: 4,
      courierTip: 2,
      config: splitConfig,
      countryCode: 'PT',
    });
    assert.equal(ptPricing.deliveryFee, 6.0);
    assert.equal(ptPricing.courierPlatformFee, 0.0);
    assert.equal(ptPricing.courierNetPayout, 8.0);
    assert.equal(ptPricing.restaurantPlatformFee, 8.0);
    assert.equal(ptPricing.customerPlatformFee, 5.8); // 5% de 106 + 0.50 = 5.80
  });
});

describe('Gestão Master de Contas Cadastradas (Clientes, Motoboys e Estabelecimentos)', () => {
  it('valida permissão Master apenas para e-mail verificado autorizado', () => {
    assert.equal(isMasterEmail('582jeffersons@gmail.com', true), true);
    assert.equal(isMasterEmail('ADMIN@SABORJA.COM', true), true);
    assert.equal(isMasterEmail('582jeffersons@gmail.com', false), false);
    assert.equal(isMasterEmail('operador@trazai.com', true), false);
  });

  it('normaliza e valida alterações de conta (tipo, país, status e placa)', () => {
    const clean = normalizeAccountUpdate({
      name: '  João Entregador  ',
      email: '  JOAO@TRAZAI.COM ',
      phone: ' 11999998888 ',
      accountType: 'motoboy',
      countryCode: 'pt',
      approvalStatus: 'suspenso',
      approvalReason: 'Documento pendente',
      vehicle: 'Honda PCX',
      vehiclePlate: 'ab-12-cd',
    });
    assert.equal(clean.name, 'João Entregador');
    assert.equal(clean.email, 'joao@trazai.com');
    assert.equal(clean.accountType, 'motoboy');
    assert.equal(clean.countryCode, 'PT');
    assert.equal(clean.approvalStatus, 'suspenso');
    assert.equal(clean.vehiclePlate, 'AB-12-CD');

    assert.throws(() => normalizeAccountUpdate({ accountType: 'super_admin' }));
    assert.throws(() => normalizeAccountUpdate({ email: 'invalido' }));
    assert.throws(() => normalizeAccountUpdate({ countryCode: 'US' }));
  });
});

describe('Segurança Avançada (Mascaramento, CORS e Anti-Força Bruta 4 Dígitos)', () => {
  it('mascara CPF/NIF, PIX, IBAN e telefone sem vazar dados completos', () => {
    assert.equal(maskSensitiveValue('123.456.789-01', 'doc'), '***.***.789-01');
    assert.equal(maskSensitiveValue('PT50000201231234567890154', 'iban'), 'PT50 **** **** **** 0154');
    assert.equal(maskSensitiveValue('cliente@dominio.com', 'pix'), 'cl***@dominio.com');
    assert.equal(maskSensitiveValue('(11) 98765-4321', 'phone'), '11*****4321');
  });

  it('bloqueia código de entrega após 5 tentativas erradas e respeita janela de 5 min', () => {
    const now = 1_700_000_000_000;
    const fourth = evaluateDeliveryCodeAttempt({ failedAttempts: 3, lockedUntilMs: null, nowMs: now });
    assert.equal(fourth.locked, false);
    assert.equal(fourth.shouldLockNow, false);
    assert.equal(fourth.nextFailedAttempts, 4);

    const fifth = evaluateDeliveryCodeAttempt({ failedAttempts: 4, lockedUntilMs: null, nowMs: now });
    assert.equal(fifth.shouldLockNow, true);

    const duringLock = evaluateDeliveryCodeAttempt({
      failedAttempts: 5,
      lockedUntilMs: now + 120_000,
      nowMs: now,
    });
    assert.equal(duringLock.locked, true);
    assert.equal(duringLock.retryAfterSeconds, 120);
  });

  it('restringe origens CORS ao domínio oficial do TrazAi', () => {
    assert.ok(ALLOWED_CORS_ORIGINS.includes('https://saborja-delivery-582.web.app'));
    assert.ok(!ALLOWED_CORS_ORIGINS.includes('*'));
  });
});

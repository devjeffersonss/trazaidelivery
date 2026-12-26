import * as crypto from 'crypto';

export function stripeCurrency(country: string): string {
  if (country === 'BR') return 'brl';
  if (country === 'PT') return 'eur';
  throw new Error('País fora da cobertura.');
}

export function matchesStripePayment(
  event: FirebaseFirestore.DocumentData,
  charge: FirebaseFirestore.DocumentData,
  order: FirebaseFirestore.DocumentData,
): boolean {
  const cents = Math.round(Number(charge.amount) * 100);
  return charge.provider === 'stripe' && charge.status === 'pending' &&
    (charge.mode === 'live' || charge.mode === 'stripe_test') &&
    event.livemode === (charge.mode === 'live') &&
    event.id === charge.chargeId && event.status === 'succeeded' &&
    event.metadata?.orderId === charge.orderId &&
    charge.customerId === order.customerId && charge.countryCode === order.countryCode &&
    (charge.countryCode === 'BR' || charge.countryCode === 'PT') &&
    event.currency === stripeCurrency(charge.countryCode) &&
    Number.isSafeInteger(cents) && cents > 0 &&
    event.amount_received === cents && event.amount === cents &&
    Math.round(Number(order.total) * 100) === cents &&
    order.paymentMethod === charge.paymentMethod && order.paymentMethod !== 'dinheiro' &&
    !['cancelado', 'recusado', 'entregue'].includes(order.status) &&
    order.paymentStatus !== 'reembolsado';
}

/**
 * Calcula CRC16-CCITT (polinômio 0x1021, inicial 0xFFFF) exigido pelo padrão
 * EMVCo / Banco Central do Brasil para payloads PIX Copia e Cola.
 */
export function computeCrc16Ccitt(payload: string): string {
  let crc = 0xffff;
  for (let i = 0; i < payload.length; i++) {
    crc ^= payload.charCodeAt(i) << 8;
    for (let bit = 0; bit < 8; bit++) {
      crc = (crc & 0x8000) !== 0 ? ((crc << 1) ^ 0x1021) & 0xffff : (crc << 1) & 0xffff;
    }
  }
  return crc.toString(16).toUpperCase().padStart(4, '0');
}

function emvField(id: string, value: string): string {
  const len = value.length.toString().padStart(2, '0');
  return `${id}${len}${value}`;
}

/**
 * Gera payload PIX Copia e Cola válido no padrão EMV para ambiente Sandbox/Homologação.
 */
export function buildSandboxPixPayload(params: {
  pixKey: string;
  merchantName: string;
  merchantCity: string;
  amount: number;
  txId: string;
}): string {
  const safeName = params.merchantName
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^A-Za-z0-9 ]/g, '')
    .trim()
    .slice(0, 25) || 'TRAZAI DELIVERY';
  const safeCity = params.merchantCity
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^A-Za-z0-9 ]/g, '')
    .trim()
    .slice(0, 15) || 'SAO PAULO';
  const safeTxId = params.txId.replace(/[^A-Za-z0-9]/g, '').slice(0, 25) || 'TRAZAI001';
  const amountStr = Math.max(0.01, params.amount).toFixed(2);

  const merchantAccount =
    emvField('00', 'br.gov.bcb.pix') +
    emvField('01', params.pixKey.trim().slice(0, 77));
  const additionalData = emvField('05', safeTxId);

  const body =
    emvField('00', '01') +
    emvField('26', merchantAccount) +
    emvField('52', '0000') +
    emvField('53', '986') +
    emvField('54', amountStr) +
    emvField('58', 'BR') +
    emvField('59', safeName) +
    emvField('60', safeCity) +
    emvField('62', additionalData) +
    '6304';

  return `${body}${computeCrc16Ccitt(body)}`;
}

/**
 * Gera referência Multibanco determinística (Entidade 5 dígitos + Referência 9 dígitos)
 * para testes em Sandbox em Portugal.
 */
export function buildSandboxMultibancoReference(orderId: string): {
  entity: string;
  reference: string;
} {
  const hash = crypto.createHash('sha256').update(orderId).digest('hex');
  const digits = BigInt(`0x${hash.slice(0, 12)}`).toString().padStart(9, '0').slice(0, 9);
  const formattedRef = `${digits.slice(0, 3)} ${digits.slice(3, 6)} ${digits.slice(6, 9)}`;
  return {
    entity: '11604',
    reference: formattedRef,
  };
}

/**
 * Verificação timing-safe do token de webhook do Asaas (`asaas-access-token`).
 */
export function verifyAsaasToken(
  receivedToken: string | undefined,
  expectedToken: string | undefined,
): boolean {
  if (!receivedToken || !expectedToken) return false;
  const a = Buffer.from(receivedToken.trim());
  const b = Buffer.from(expectedToken.trim());
  if (a.length !== b.length) return false;
  return crypto.timingSafeEqual(a, b);
}

/**
 * Verificação HMAC-SHA256 da assinatura de webhook do Stripe (`stripe-signature`).
 */
export function verifyStripeSignature(params: {
  rawBody: string;
  signatureHeader: string | undefined;
  webhookSecret: string | undefined;
  nowSeconds?: number;
  toleranceSeconds?: number;
}): boolean {
  const { rawBody, signatureHeader, webhookSecret } = params;
  if (!signatureHeader || !webhookSecret) return false;

  const parts = signatureHeader.split(',').reduce<Record<string, string[]>>((acc, item) => {
    const [k, v] = item.trim().split('=');
    if (k && v) {
      acc[k] = acc[k] || [];
      acc[k].push(v);
    }
    return acc;
  }, {});

  const timestamp = Number(parts.t?.[0] || 0);
  const signatures = parts.v1 || [];
  if (!timestamp || signatures.length === 0) return false;

  const nowSec = params.nowSeconds ?? Math.floor(Date.now() / 1000);
  const tolerance = params.toleranceSeconds ?? 300;
  if (Math.abs(nowSec - timestamp) > tolerance) return false;

  const expected = crypto
    .createHmac('sha256', webhookSecret.trim())
    .update(`${timestamp}.${rawBody}`, 'utf8')
    .digest('hex');
  const expectedBuf = Buffer.from(expected, 'hex');

  return signatures.some((sig) => {
    try {
      const sigBuf = Buffer.from(sig, 'hex');
      if (sigBuf.length !== expectedBuf.length) return false;
      return crypto.timingSafeEqual(sigBuf, expectedBuf);
    } catch {
      return false;
    }
  });
}

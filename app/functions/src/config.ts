export const REGION = 'southamerica-east1';

export type FeeMode = 'percent' | 'fixed' | 'percent_plus_fixed' | 'free';

export interface PlatformPricingConfig {
  customerFeeMode?: FeeMode;
  customerFeePercent: number;
  customerFeeFixed?: number;
  restaurantFeeMode?: FeeMode;
  restaurantFeePercent: number;
  restaurantFeeFixed?: number;
  courierFeeMode?: FeeMode;
  courierFeePercent: number;
  courierFeeFixed?: number;
  customerFeeModePt?: FeeMode;
  customerFeePercentPt?: number;
  customerFeeFixedPt?: number;
  restaurantFeeModePt?: FeeMode;
  restaurantFeePercentPt?: number;
  restaurantFeeFixedPt?: number;
  courierFeeModePt?: FeeMode;
  courierFeePercentPt?: number;
  courierFeeFixedPt?: number;
  baseDeliveryFee: number;
  perKmFee: number;
  minDeliveryFee: number;
  minOrderValue?: number;
  maxDeliveryKm?: number;
  plusFreeDeliveryMaxKm?: number;
  baseDeliveryFeePt?: number;
  perKmFeePt?: number;
  minDeliveryFeePt?: number;
  minOrderValuePt?: number;
  maxDeliveryKmPt?: number;
  plusFreeDeliveryMaxKmPt?: number;
  surgeMultiplier: number;
  surgeMultiplierPt?: number;
  surgeLabel?: string;
  surgeLabelPt?: string;
  restaurantAcceptTimeoutMinutes: number;
}

export const DEFAULT_BR_CONFIG: PlatformPricingConfig = {
  customerFeePercent: 10,
  restaurantFeePercent: 10,
  courierFeePercent: 10,
  baseDeliveryFee: 4.0,
  perKmFee: 2.0,
  minDeliveryFee: 5.0,
  surgeMultiplier: 1.0,
  restaurantAcceptTimeoutMinutes: 15,
};

export const DEFAULT_PT_CONFIG: PlatformPricingConfig = {
  customerFeePercent: 10,
  restaurantFeePercent: 10,
  courierFeePercent: 10,
  baseDeliveryFee: 2.5,
  perKmFee: 0.9,
  minDeliveryFee: 3.0,
  surgeMultiplier: 1.0,
  restaurantAcceptTimeoutMinutes: 15,
};

export interface ServerPricingBreakdown {
  subtotal: number;
  distanceKm: number;
  deliveryFee: number;
  customerPlatformFee: number;
  restaurantPlatformFee: number;
  courierPlatformFee: number;
  platformTotalRevenue: number;
  restaurantNetPayout: number;
  courierNetPayout: number;
  courierTip: number;
  discount: number;
  cashbackUsed: number;
  customerTotal: number;
}

export function round2(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

export function regionalTariff(countryCode: string, config: Partial<PlatformPricingConfig>) {
  if (countryCode.toUpperCase() === 'PT') {
    return {
      baseDeliveryFee: config.baseDeliveryFeePt ?? DEFAULT_PT_CONFIG.baseDeliveryFee,
      perKmFee: config.perKmFeePt ?? DEFAULT_PT_CONFIG.perKmFee,
      minDeliveryFee: config.minDeliveryFeePt ?? DEFAULT_PT_CONFIG.minDeliveryFee,
      minOrderValue: config.minOrderValuePt ?? config.minOrderValue ?? 0,
      maxDeliveryKm: config.maxDeliveryKmPt ?? config.maxDeliveryKm ?? 25,
      plusFreeDeliveryMaxKm: config.plusFreeDeliveryMaxKmPt ?? config.plusFreeDeliveryMaxKm ?? 6,
      surgeMultiplier: config.surgeMultiplierPt ?? config.surgeMultiplier ?? DEFAULT_PT_CONFIG.surgeMultiplier,
      customerFeeMode: config.customerFeeModePt ?? config.customerFeeMode ?? 'percent',
      customerFeePercent: config.customerFeePercentPt ?? config.customerFeePercent ?? DEFAULT_PT_CONFIG.customerFeePercent,
      customerFeeFixed: config.customerFeeFixedPt ?? config.customerFeeFixed ?? 0,
      restaurantFeeMode: config.restaurantFeeModePt ?? config.restaurantFeeMode ?? 'percent',
      restaurantFeePercent: config.restaurantFeePercentPt ?? config.restaurantFeePercent ?? DEFAULT_PT_CONFIG.restaurantFeePercent,
      restaurantFeeFixed: config.restaurantFeeFixedPt ?? config.restaurantFeeFixed ?? 0,
      courierFeeMode: config.courierFeeModePt ?? config.courierFeeMode ?? 'percent',
      courierFeePercent: config.courierFeePercentPt ?? config.courierFeePercent ?? DEFAULT_PT_CONFIG.courierFeePercent,
      courierFeeFixed: config.courierFeeFixedPt ?? config.courierFeeFixed ?? 0,
    };
  }
  return {
    baseDeliveryFee: config.baseDeliveryFee ?? DEFAULT_BR_CONFIG.baseDeliveryFee,
    perKmFee: config.perKmFee ?? DEFAULT_BR_CONFIG.perKmFee,
    minDeliveryFee: config.minDeliveryFee ?? DEFAULT_BR_CONFIG.minDeliveryFee,
    minOrderValue: config.minOrderValue ?? 0,
    maxDeliveryKm: config.maxDeliveryKm ?? 25,
    plusFreeDeliveryMaxKm: config.plusFreeDeliveryMaxKm ?? 6,
    surgeMultiplier: config.surgeMultiplier ?? DEFAULT_BR_CONFIG.surgeMultiplier,
    customerFeeMode: config.customerFeeMode ?? 'percent',
    customerFeePercent: config.customerFeePercent ?? DEFAULT_BR_CONFIG.customerFeePercent,
    customerFeeFixed: config.customerFeeFixed ?? 0,
    restaurantFeeMode: config.restaurantFeeMode ?? 'percent',
    restaurantFeePercent: config.restaurantFeePercent ?? DEFAULT_BR_CONFIG.restaurantFeePercent,
    restaurantFeeFixed: config.restaurantFeeFixed ?? 0,
    courierFeeMode: config.courierFeeMode ?? 'percent',
    courierFeePercent: config.courierFeePercent ?? DEFAULT_BR_CONFIG.courierFeePercent,
    courierFeeFixed: config.courierFeeFixed ?? 0,
  };
}

export function formatMoney(value: number, countryCode?: string): string {
  const isPt = (countryCode || 'BR').toUpperCase() === 'PT';
  const formatted = Number(value || 0).toFixed(2).replace('.', ',');
  return isPt ? `€ ${formatted}` : `R$ ${formatted}`;
}

export function shortOrderCode(orderId: string): string {
  const clean = (orderId || '').replace(/[^a-zA-Z0-9]/g, '');
  if (!clean) return '0001';
  return (clean.length >= 6 ? clean.slice(-6) : clean).toUpperCase();
}

export function computePartyFee(params: {
  base: number;
  mode?: string;
  percent: number;
  fixed?: number;
  capAtBase?: boolean;
}): number {
  const safeBase = Math.max(0, params.base);
  const safePct = Math.min(50, Math.max(0, Number(params.percent || 0))) / 100;
  const safeFixed = Math.min(100, Math.max(0, Number(params.fixed || 0)));
  let raw = 0;
  switch (params.mode) {
    case 'free':
      raw = 0;
      break;
    case 'fixed':
      raw = safeFixed;
      break;
    case 'percent_plus_fixed':
      raw = safeBase * safePct + safeFixed;
      break;
    case 'percent':
    default:
      raw = safeBase * safePct;
      break;
  }
  if (params.capAtBase) raw = Math.min(safeBase, raw);
  return round2(Math.max(0, raw));
}

export function calculateAuthoritativePricing(params: {
  subtotal: number;
  distanceKm: number;
  discount?: number;
  cashbackUsed?: number;
  courierTip?: number;
  countryCode?: string;
  config?: Partial<PlatformPricingConfig>;
  freeShipping?: boolean;
  restaurantDiscount?: number;
  zeroCustomerFee?: boolean;
}): ServerPricingBreakdown {
  const isPt = (params.countryCode || 'BR').toUpperCase() === 'PT';
  const baseDefaults = isPt ? DEFAULT_PT_CONFIG : DEFAULT_BR_CONFIG;
  const cfg: PlatformPricingConfig = {
    ...baseDefaults,
    ...params.config,
    ...regionalTariff(params.countryCode ?? 'BR', params.config ?? {}),
  };

  const subtotal = Math.max(0, round2(params.subtotal));
  const distanceKm = Math.max(0.5, Math.round(params.distanceKm * 10) / 10);
  const surge = Math.max(1.0, Number(cfg.surgeMultiplier || 1.0));

  const rawDelivery = (cfg.baseDeliveryFee + distanceKm * cfg.perKmFee) * surge;
  const deliveryFee = round2(Math.max(cfg.minDeliveryFee, rawDelivery));

  // No Checkout Flutter, `order.discount` já inclui `cashbackUsed` quando aplicado.
  // Garantimos compatibilidade tanto quando o chamador passa apenas `cashbackUsed`
  // quanto quando `discount` já contém a soma (cupom + cashback), sem deduzir em dobro.
  const cashbackUsed = Math.min(subtotal, Math.max(0, round2(params.cashbackUsed || 0)));
  const rawDiscount = Math.max(0, round2(params.discount || 0));
  const totalDiscount = Math.min(subtotal, Math.max(rawDiscount, cashbackUsed));
  const itemsBase = round2(Math.max(0, subtotal - totalDiscount));
  const courierTip = Math.max(0, round2(params.courierTip || 0));

  const chargedDelivery = params.freeShipping ? 0 : deliveryFee;
  const feeBase = round2(itemsBase + Math.min(totalDiscount, Math.max(0, params.restaurantDiscount ?? 0)));
  const customerFeeBase = round2(Math.max(0, feeBase + chargedDelivery));
  const customerPlatformFee = params.zeroCustomerFee ? 0 : computePartyFee({
    base: customerFeeBase,
    mode: cfg.customerFeeMode,
    percent: cfg.customerFeePercent,
    fixed: cfg.customerFeeFixed,
    capAtBase: false,
  });
  const restaurantPlatformFee = computePartyFee({
    base: feeBase,
    mode: cfg.restaurantFeeMode,
    percent: cfg.restaurantFeePercent,
    fixed: cfg.restaurantFeeFixed,
    capAtBase: true,
  });
  const courierPlatformFee = computePartyFee({
    base: deliveryFee,
    mode: cfg.courierFeeMode,
    percent: cfg.courierFeePercent,
    fixed: cfg.courierFeeFixed,
    capAtBase: true,
  });
  const platformTotalRevenue = round2(
    customerPlatformFee + restaurantPlatformFee + courierPlatformFee,
  );

  const restaurantNetPayout = round2(Math.max(0, itemsBase - restaurantPlatformFee));
  // Gorjeta é 100% do entregador (0% comissão da plataforma)
  const courierNetPayout = round2(Math.max(0, deliveryFee - courierPlatformFee) + courierTip);

  const customerTotal = round2(
    Math.max(0, itemsBase + chargedDelivery + customerPlatformFee + courierTip),
  );

  return {
    subtotal,
    distanceKm,
    deliveryFee,
    customerPlatformFee,
    restaurantPlatformFee,
    courierPlatformFee,
    platformTotalRevenue,
    restaurantNetPayout,
    courierNetPayout,
    courierTip,
    discount: totalDiscount,
    cashbackUsed,
    customerTotal,
  };
}

export function haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const R = 6371;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/**
 * Analisa data de validade da CNH / Carta de Condução em formatos:
 * - "DD/MM/YYYY" (padrão Brasil / Portugal)
 * - "YYYY-MM-DD" (ISO)
 * - "MM/YYYY"
 */
export function parseLicenseExpiry(raw?: string | null): Date | null {
  if (!raw || typeof raw !== 'string') return null;
  const clean = raw.trim();
  if (!clean) return null;

  const dmy = clean.match(/^(\d{2})\/(\d{2})\/(\d{4})$/);
  if (dmy) {
    const d = Number(dmy[1]);
    const m = Number(dmy[2]);
    const y = Number(dmy[3]);
    if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      return new Date(Date.UTC(y, m - 1, d, 23, 59, 59));
    }
  }

  const iso = clean.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (iso) {
    return new Date(Date.UTC(Number(iso[1]), Number(iso[2]) - 1, Number(iso[3]), 23, 59, 59));
  }

  const my = clean.match(/^(\d{2})\/(\d{4})$/);
  if (my) {
    const m = Number(my[1]);
    const y = Number(my[2]);
    if (m >= 1 && m <= 12) {
      // Último dia do mês
      return new Date(Date.UTC(y, m, 0, 23, 59, 59));
    }
  }

  return null;
}

export function isLicenseExpired(raw?: string | null, now: Date = new Date()): boolean {
  const parsed = parseLicenseExpiry(raw);
  if (!parsed) return false;
  return parsed.getTime() < now.getTime();
}

import 'dart:math' as math;

import '../models/platform_models.dart';
import 'app_services.dart';
import 'region_service.dart';

class PricingBreakdown {
  const PricingBreakdown({
    required this.distanceKm,
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.customerPlatformFee,
    required this.restaurantPlatformFee,
    required this.courierPlatformFee,
    required this.platformTotalRevenue,
    required this.restaurantNetPayout,
    required this.courierNetPayout,
    required this.customerTotal,
    this.courierTip = 0.0,
    this.surgeMultiplier = 1.0,
    this.customerFeePercent = 10.0,
    this.restaurantFeePercent = 10.0,
    this.courierFeePercent = 10.0,
  });

  final double distanceKm;
  final double subtotal;
  final double discount;
  final double deliveryFee;
  final double customerPlatformFee;
  final double restaurantPlatformFee;
  final double courierPlatformFee;
  final double platformTotalRevenue;
  final double restaurantNetPayout;
  final double courierNetPayout;
  final double customerTotal;
  final double courierTip;
  final double surgeMultiplier;
  final double customerFeePercent;
  final double restaurantFeePercent;
  final double courierFeePercent;
}

class DeliveryPricingService {
  DeliveryPricingService._();

  static PlatformConfig currentConfig = PlatformConfig.defaults;

  static double get platformRate => currentConfig.customerRate;
  static double get baseDeliveryFee => currentConfig.baseDeliveryFee;
  static double get ratePerKm => currentConfig.perKmFee;
  static double get minDeliveryFee => currentConfig.minDeliveryFee;
  static const double minDistanceKm = 1.0;
  static const double defaultDistanceKm = 2.5;
  static const double roadDistanceFactor = 1.25;

  static double round2(double value) => (value * 100).roundToDouble() / 100;

  /// Calcula a distância em km entre estabelecimento e cliente.
  /// Usa Haversine (com fator viário de 1,25x) quando há coordenadas reais;
  /// caso contrário tenta ler o texto de distância (ex.: "2,4 km") ou usa 2,5 km.
  static double calculateDistanceKm({
    double? restaurantLat,
    double? restaurantLng,
    double? customerLat,
    double? customerLng,
    String? fallbackDistanceText,
  }) {
    if (restaurantLat != null &&
        restaurantLng != null &&
        customerLat != null &&
        customerLng != null) {
      final straightKm = _haversineKm(
        restaurantLat,
        restaurantLng,
        customerLat,
        customerLng,
      );
      // Check coverage against the actual estimate before applying fee caps.
      final roadKm = math.max(minDistanceKm, straightKm * roadDistanceFactor);
      return (roadKm * 10).roundToDouble() / 10;
    }

    final parsed = parseDistanceKm(fallbackDistanceText);
    if (parsed != null) {
      return parsed.clamp(minDistanceKm, 80.0);
    }
    return defaultDistanceKm;
  }

  static double? parseDistanceKm(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final match = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(raw);
    if (match == null) return null;
    final numeric = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (numeric == null || numeric <= 0) return null;
    return (numeric * 10).roundToDouble() / 10;
  }

  /// Valor bruto da corrida do motoboy calculado pela plataforma por km + tarifa dinâmica.
  /// Quando em Portugal e a configuração global está no padrão BR, aplica tarifas regionais em Euros (€).
  static double calculateDeliveryFee(
    double distanceKm, {
    PlatformConfig? config,
    AppRegion? region,
  }) {
    final cfg = config ?? currentConfig;
    final activeRegion = region ?? AppServices.region.current;
    final isUsingDefaultBrTariff = cfg.baseDeliveryFee == 4.0 &&
        cfg.perKmFee == 2.0 &&
        cfg.minDeliveryFee == 5.0;
    final baseFee = activeRegion == AppRegion.pt && isUsingDefaultBrTariff
        ? activeRegion.defaultBaseDeliveryFee
        : cfg.baseDeliveryFee;
    final perKm = activeRegion == AppRegion.pt && isUsingDefaultBrTariff
        ? activeRegion.defaultPerKmFee
        : cfg.perKmFee;
    final minFee = activeRegion == AppRegion.pt && isUsingDefaultBrTariff
        ? activeRegion.defaultMinDeliveryFee
        : cfg.minDeliveryFee;

    final safeKm = distanceKm.clamp(minDistanceKm, 80.0);
    final raw = (baseFee + (safeKm * perKm)) * cfg.surgeMultiplier;
    return round2(math.max(minFee, raw));
  }

  static double computePartyFee({
    required double base,
    required String mode,
    required double percent,
    required double fixed,
    bool capAtBase = false,
  }) {
    final safeBase = math.max(0.0, base);
    final safePct = percent.clamp(0.0, 50.0) / 100.0;
    final safeFixed = fixed.clamp(0.0, 100.0);
    double raw;
    switch (FeeModality.normalize(mode)) {
      case FeeModality.free:
        raw = 0.0;
        break;
      case FeeModality.fixed:
        raw = safeFixed;
        break;
      case FeeModality.percentPlusFixed:
        raw = (safeBase * safePct) + safeFixed;
        break;
      case FeeModality.percent:
      default:
        raw = safeBase * safePct;
        break;
    }
    if (capAtBase) {
      raw = math.min(safeBase, raw);
    }
    return round2(math.max(0.0, raw));
  }

  static String customerFeeLabel(PlatformConfig cfg) {
    final pctLabel = cfg.customerFeePercent == cfg.customerFeePercent.roundToDouble()
        ? cfg.customerFeePercent.toStringAsFixed(0)
        : cfg.customerFeePercent.toStringAsFixed(1).replaceAll('.', ',');
    switch (FeeModality.normalize(cfg.customerFeeMode)) {
      case FeeModality.free:
        return 'Taxa da plataforma (Isenta)';
      case FeeModality.fixed:
        return 'Taxa da plataforma (Fixa)';
      case FeeModality.percentPlusFixed:
        return 'Taxa da plataforma ($pctLabel% + ${AppServices.region.formatPrice(cfg.customerFeeFixed)})';
      case FeeModality.percent:
      default:
        return 'Taxa da plataforma ($pctLabel%)';
    }
  }

  /// Calcula o split completo de um pedido usando as modalidades e taxas configuradas no painel gestor.
  static PricingBreakdown calculateBreakdown({
    required double subtotal,
    double discount = 0.0,
    required double distanceKm,
    double courierTip = 0.0,
    PlatformConfig? config,
    bool freeShipping = false,
    bool isPlusMember = false,
  }) {
    final cfg = config ?? currentConfig;
    final safeSubtotal = round2(math.max(0.0, subtotal));
    final safeDiscount = round2(discount.clamp(0.0, safeSubtotal));
    final safeTip = round2(courierTip.clamp(0.0, 500.0));
    final itemsBase = round2(math.max(0.0, safeSubtotal - safeDiscount));
    final safeKm =
        (distanceKm.clamp(minDistanceKm, 80.0) * 10).roundToDouble() / 10;
    final rawDeliveryFee = calculateDeliveryFee(safeKm, config: cfg);
    final plusFreeDelivery = isPlusMember &&
        cfg.plusEnabled &&
        safeKm <= cfg.plusFreeDeliveryMaxKm;
    final customerDeliveryFee =
        (freeShipping || plusFreeDelivery) ? 0.0 : rawDeliveryFee;

    final plusZeroFee =
        isPlusMember && cfg.plusEnabled && cfg.plusZeroPlatformFee;
    final customerPlatformFee = plusZeroFee
        ? 0.0
        : computePartyFee(
            base: itemsBase + customerDeliveryFee,
            mode: cfg.customerFeeMode,
            percent: cfg.customerFeePercent,
            fixed: cfg.customerFeeFixed,
            capAtBase: false,
          );
    final restaurantPlatformFee = computePartyFee(
      base: itemsBase,
      mode: cfg.restaurantFeeMode,
      percent: cfg.restaurantFeePercent,
      fixed: cfg.restaurantFeeFixed,
      capAtBase: true,
    );
    final courierPlatformFee = computePartyFee(
      base: rawDeliveryFee,
      mode: cfg.courierFeeMode,
      percent: cfg.courierFeePercent,
      fixed: cfg.courierFeeFixed,
      capAtBase: true,
    );

    final restaurantNetPayout =
        round2(math.max(0.0, itemsBase - restaurantPlatformFee));
    // Gorjeta é 100% repassada ao motoboy (sem taxa da plataforma).
    final courierNetPayout =
        round2(math.max(0.0, rawDeliveryFee - courierPlatformFee) + safeTip);
    final platformTotalRevenue = round2(
      customerPlatformFee + restaurantPlatformFee + courierPlatformFee,
    );
    final customerTotal =
        round2(itemsBase + customerDeliveryFee + customerPlatformFee + safeTip);

    return PricingBreakdown(
      distanceKm: safeKm,
      subtotal: safeSubtotal,
      discount: safeDiscount,
      deliveryFee: rawDeliveryFee,
      customerPlatformFee: customerPlatformFee,
      restaurantPlatformFee: restaurantPlatformFee,
      courierPlatformFee: courierPlatformFee,
      platformTotalRevenue: platformTotalRevenue,
      restaurantNetPayout: restaurantNetPayout,
      courierNetPayout: courierNetPayout,
      customerTotal: customerTotal,
      courierTip: safeTip,
      surgeMultiplier: cfg.surgeMultiplier,
      customerFeePercent: cfg.customerFeePercent,
      restaurantFeePercent: cfg.restaurantFeePercent,
      courierFeePercent: cfg.courierFeePercent,
    );
  }

  static String formatKm(double km) {
    return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  static double _haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);
}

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
  static double get baseDeliveryFee =>
      currentConfig.tariffFor(AppServices.region.code).base;
  static double get ratePerKm =>
      currentConfig.tariffFor(AppServices.region.code).perKm;
  static double get minDeliveryFee =>
      currentConfig.tariffFor(AppServices.region.code).minimum;
  static const double minDistanceKm = 1.0;
  static const double defaultDistanceKm = 2.5;
  static const double roadDistanceFactor = 1.25;

  static double round2(double value) =>
      ((value + 2.220446049250313e-16) * 100).roundToDouble() / 100;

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
  static double calculateDeliveryFee(
    double distanceKm, {
    PlatformConfig? config,
    AppRegion? region,
    String? countryCode,
  }) {
    final cfg = config ?? currentConfig;
    final code = countryCode ?? region?.code ?? AppServices.region.code;
    final tariff = cfg.tariffFor(code);
    final safeKm = (distanceKm.clamp(minDistanceKm, 80.0) * 10).round() / 10;
    final raw = (tariff.base + safeKm * tariff.perKm) * tariff.surgeMultiplier;
    return round2(math.max(tariff.minimum, raw));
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

  static String customerFeeLabel(PlatformConfig cfg, {String? countryCode}) {
    final code = countryCode ?? AppServices.region.code;
    final tariff = cfg.tariffFor(code);
    final pctLabel =
        tariff.customerFeePercent == tariff.customerFeePercent.roundToDouble()
            ? tariff.customerFeePercent.toStringAsFixed(0)
            : tariff.customerFeePercent
                .toStringAsFixed(1)
                .replaceAll('.', ',');
    switch (FeeModality.normalize(tariff.customerFeeMode)) {
      case FeeModality.free:
        return 'Taxa da plataforma (Isenta)';
      case FeeModality.fixed:
        return 'Taxa da plataforma (Fixa)';
      case FeeModality.percentPlusFixed:
        return 'Taxa da plataforma ($pctLabel% + ${AppRegion.fromCode(code).formatPrice(tariff.customerFeeFixed)})';
      case FeeModality.percent:
      default:
        return 'Taxa da plataforma ($pctLabel%)';
    }
  }

  /// Calcula o split completo de um pedido usando as modalidades e taxas independentes por país (BR / PT).
  static PricingBreakdown calculateBreakdown({
    required double subtotal,
    double discount = 0.0,
    required double distanceKm,
    double courierTip = 0.0,
    PlatformConfig? config,
    bool freeShipping = false,
    bool isPlusMember = false,
    double restaurantDiscount = 0,
    String? countryCode,
  }) {
    final cfg = config ?? currentConfig;
    final code = countryCode ?? AppServices.region.code;
    final tariff = cfg.tariffFor(code);
    final safeSubtotal = round2(math.max(0.0, subtotal));
    final safeDiscount = round2(discount.clamp(0.0, safeSubtotal));
    final safeTip = round2(courierTip.clamp(0.0, 500.0));
    final itemsBase = round2(math.max(0.0, safeSubtotal - safeDiscount));
    final feeBase = round2(itemsBase + restaurantDiscount.clamp(0, safeDiscount));
    final safeKm =
        (distanceKm.clamp(minDistanceKm, 80.0) * 10).roundToDouble() / 10;
    final rawDeliveryFee =
        calculateDeliveryFee(safeKm, config: cfg, countryCode: code);
    final plusFreeDelivery = isPlusMember &&
        cfg.plusEnabled &&
        safeKm <= tariff.plusFreeDeliveryMaxKm;
    final customerDeliveryFee =
        (freeShipping || plusFreeDelivery) ? 0.0 : rawDeliveryFee;

    final plusZeroFee =
        isPlusMember && cfg.plusEnabled && cfg.plusZeroPlatformFee;
    final customerPlatformFee = plusZeroFee
        ? 0.0
        : computePartyFee(
            base: feeBase + customerDeliveryFee,
            mode: tariff.customerFeeMode,
            percent: tariff.customerFeePercent,
            fixed: tariff.customerFeeFixed,
            capAtBase: false,
          );
    final restaurantPlatformFee = computePartyFee(
      base: feeBase,
      mode: tariff.restaurantFeeMode,
      percent: tariff.restaurantFeePercent,
      fixed: tariff.restaurantFeeFixed,
      capAtBase: true,
    );
    final courierPlatformFee = computePartyFee(
      base: rawDeliveryFee,
      mode: tariff.courierFeeMode,
      percent: tariff.courierFeePercent,
      fixed: tariff.courierFeeFixed,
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
      surgeMultiplier: tariff.surgeMultiplier,
      customerFeePercent: tariff.customerFeePercent,
      restaurantFeePercent: tariff.restaurantFeePercent,
      courierFeePercent: tariff.courierFeePercent,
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

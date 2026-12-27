import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/app_services.dart';

typedef CountryTariff = ({
  double base,
  double perKm,
  double minimum,
  double minOrder,
  double maxDeliveryKm,
  double surgeMultiplier,
  String surgeLabel,
  double plusFreeDeliveryMaxKm,
  String customerFeeMode,
  double customerFeePercent,
  double customerFeeFixed,
  String restaurantFeeMode,
  double restaurantFeePercent,
  double restaurantFeeFixed,
  String courierFeeMode,
  double courierFeePercent,
  double courierFeeFixed,
});

class FeeModality {
  FeeModality._();

  static const String percent = 'percent';
  static const String fixed = 'fixed';
  static const String percentPlusFixed = 'percent_plus_fixed';
  static const String free = 'free';

  static String normalize(String? raw) {
    switch (raw?.trim()) {
      case fixed:
        return fixed;
      case percentPlusFixed:
        return percentPlusFixed;
      case free:
        return free;
      default:
        return percent;
    }
  }
}

class PlatformConfig {
  const PlatformConfig({
    this.customerFeeMode = FeeModality.percent,
    this.customerFeePercent = 10.0,
    this.customerFeeFixed = 0.0,
    this.restaurantFeeMode = FeeModality.percent,
    this.restaurantFeePercent = 10.0,
    this.restaurantFeeFixed = 0.0,
    this.courierFeeMode = FeeModality.percent,
    this.courierFeePercent = 10.0,
    this.courierFeeFixed = 0.0,
    this.customerFeeModePt,
    this.customerFeePercentPt,
    this.customerFeeFixedPt,
    this.restaurantFeeModePt,
    this.restaurantFeePercentPt,
    this.restaurantFeeFixedPt,
    this.courierFeeModePt,
    this.courierFeePercentPt,
    this.courierFeeFixedPt,
    this.baseDeliveryFee = 4.0,
    this.perKmFee = 2.0,
    this.minDeliveryFee = 5.0,
    this.baseDeliveryFeePt = 2.5,
    this.perKmFeePt = 0.9,
    this.minDeliveryFeePt = 3.0,
    this.minOrderValuePt,
    this.maxDeliveryKmPt,
    this.surgeMultiplierPt,
    this.surgeLabelPt,
    this.plusFreeDeliveryMaxKmPt,
    this.surgeMultiplier = 1.0,
    this.surgeLabel = '',
    this.minOrderValue = 0.0,
    this.maxDeliveryKm = 25.0,
    this.restaurantAcceptTimeoutMinutes = 15,
    this.maintenanceMode = false,
    this.maintenanceMessage =
        'Estamos realizando melhorias na plataforma. Voltamos em instantes.',
    this.heroBadge = 'CLUBE TRAZAI • EXPRESS',
    this.heroTitle = 'Tudo o que você precisa, entregue já',
    this.heroSubtitle =
        'Mercado, farmácia, bebidas, pet shop e muito mais com rastreio ao vivo.',
    this.featuredRestaurantIds = const [],
    this.showHeroBanner = false,
    this.showPartnerBanner = false,
    this.showMotoboyBanner = false,
    this.dailyGoalDeliveries = 10,
    this.dailyGoalBonusBr = 25.0,
    this.dailyGoalBonusPt = 12.0,
    this.plusEnabled = true,
    this.plusMonthlyPriceBr = 19.90,
    this.plusMonthlyPricePt = 4.99,
    this.plusFreeDeliveryMaxKm = 6.0,
    this.plusZeroPlatformFee = true,
    this.referralBonusBr = 10.0,
    this.referralBonusPt = 5.0,
  });

  static const PlatformConfig defaults = PlatformConfig();

  final String customerFeeMode;
  final double customerFeePercent;
  final double customerFeeFixed;
  final String restaurantFeeMode;
  final double restaurantFeePercent;
  final double restaurantFeeFixed;
  final String courierFeeMode;
  final double courierFeePercent;
  final double courierFeeFixed;
  final String? customerFeeModePt;
  final double? customerFeePercentPt;
  final double? customerFeeFixedPt;
  final String? restaurantFeeModePt;
  final double? restaurantFeePercentPt;
  final double? restaurantFeeFixedPt;
  final String? courierFeeModePt;
  final double? courierFeePercentPt;
  final double? courierFeeFixedPt;
  final double baseDeliveryFee;
  final double perKmFee;
  final double minDeliveryFee;
  final double baseDeliveryFeePt;
  final double perKmFeePt;
  final double minDeliveryFeePt;
  final double? minOrderValuePt;
  final double? maxDeliveryKmPt;
  final double? surgeMultiplierPt;
  final String? surgeLabelPt;
  final double? plusFreeDeliveryMaxKmPt;

  ({
    double base,
    double perKm,
    double minimum,
    double minOrder,
    double maxDeliveryKm,
    double surgeMultiplier,
    String surgeLabel,
    double plusFreeDeliveryMaxKm,
    String customerFeeMode,
    double customerFeePercent,
    double customerFeeFixed,
    String restaurantFeeMode,
    double restaurantFeePercent,
    double restaurantFeeFixed,
    String courierFeeMode,
    double courierFeePercent,
    double courierFeeFixed,
  }) tariffFor(String country) {
    if (country.toUpperCase() == 'PT') {
      return (
        base: baseDeliveryFeePt,
        perKm: perKmFeePt,
        minimum: minDeliveryFeePt,
        minOrder: minOrderValuePt ?? minOrderValue,
        maxDeliveryKm: maxDeliveryKmPt ?? maxDeliveryKm,
        surgeMultiplier: surgeMultiplierPt ?? surgeMultiplier,
        surgeLabel: surgeLabelPt ?? surgeLabel,
        plusFreeDeliveryMaxKm: plusFreeDeliveryMaxKmPt ?? plusFreeDeliveryMaxKm,
        customerFeeMode: customerFeeModePt ?? customerFeeMode,
        customerFeePercent: customerFeePercentPt ?? customerFeePercent,
        customerFeeFixed: customerFeeFixedPt ?? customerFeeFixed,
        restaurantFeeMode: restaurantFeeModePt ?? restaurantFeeMode,
        restaurantFeePercent: restaurantFeePercentPt ?? restaurantFeePercent,
        restaurantFeeFixed: restaurantFeeFixedPt ?? restaurantFeeFixed,
        courierFeeMode: courierFeeModePt ?? courierFeeMode,
        courierFeePercent: courierFeePercentPt ?? courierFeePercent,
        courierFeeFixed: courierFeeFixedPt ?? courierFeeFixed,
      );
    }
    return (
      base: baseDeliveryFee,
      perKm: perKmFee,
      minimum: minDeliveryFee,
      minOrder: minOrderValue,
      maxDeliveryKm: maxDeliveryKm,
      surgeMultiplier: surgeMultiplier,
      surgeLabel: surgeLabel,
      plusFreeDeliveryMaxKm: plusFreeDeliveryMaxKm,
      customerFeeMode: customerFeeMode,
      customerFeePercent: customerFeePercent,
      customerFeeFixed: customerFeeFixed,
      restaurantFeeMode: restaurantFeeMode,
      restaurantFeePercent: restaurantFeePercent,
      restaurantFeeFixed: restaurantFeeFixed,
      courierFeeMode: courierFeeMode,
      courierFeePercent: courierFeePercent,
      courierFeeFixed: courierFeeFixed,
    );
  }

  final double surgeMultiplier;
  final String surgeLabel;
  final double minOrderValue;
  final double maxDeliveryKm;
  final int restaurantAcceptTimeoutMinutes;
  final bool maintenanceMode;
  final String maintenanceMessage;
  final String heroBadge;
  final String heroTitle;
  final String heroSubtitle;
  final List<String> featuredRestaurantIds;
  final bool showHeroBanner;
  final bool showPartnerBanner;
  final bool showMotoboyBanner;
  final int dailyGoalDeliveries;
  final double dailyGoalBonusBr;
  final double dailyGoalBonusPt;
  final bool plusEnabled;
  final double plusMonthlyPriceBr;
  final double plusMonthlyPricePt;
  final double plusFreeDeliveryMaxKm;
  final bool plusZeroPlatformFee;
  final double referralBonusBr;
  final double referralBonusPt;

  double dailyGoalBonusFor(String countryCode) =>
      countryCode.toUpperCase() == 'PT' ? dailyGoalBonusPt : dailyGoalBonusBr;

  double plusMonthlyPriceFor(String countryCode) =>
      countryCode.toUpperCase() == 'PT'
          ? plusMonthlyPricePt
          : plusMonthlyPriceBr;

  double referralBonusFor(String countryCode) =>
      countryCode.toUpperCase() == 'PT' ? referralBonusPt : referralBonusBr;

  bool get isSurgeActive => surgeMultiplier > 1.0;
  double get customerRate => (customerFeePercent / 100.0).clamp(0.0, 0.5);
  double get restaurantRate => (restaurantFeePercent / 100.0).clamp(0.0, 0.5);
  double get courierRate => (courierFeePercent / 100.0).clamp(0.0, 0.5);

  factory PlatformConfig.fromMap(Map<String, dynamic> data) {
    final featured = (data['featuredRestaurantIds'] as List<dynamic>?)
            ?.whereType<String>()
            .toList() ??
        const <String>[];

    return PlatformConfig(
      customerFeeMode: FeeModality.normalize(data['customerFeeMode'] as String?),
      customerFeePercent:
          ((data['customerFeePercent'] as num?)?.toDouble() ?? 10.0)
              .clamp(0.0, 50.0),
      customerFeeFixed:
          ((data['customerFeeFixed'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 100.0),
      restaurantFeeMode:
          FeeModality.normalize(data['restaurantFeeMode'] as String?),
      restaurantFeePercent:
          ((data['restaurantFeePercent'] as num?)?.toDouble() ?? 10.0)
              .clamp(0.0, 50.0),
      restaurantFeeFixed:
          ((data['restaurantFeeFixed'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 100.0),
      courierFeeMode: FeeModality.normalize(data['courierFeeMode'] as String?),
      courierFeePercent:
          ((data['courierFeePercent'] as num?)?.toDouble() ?? 10.0)
              .clamp(0.0, 50.0),
      courierFeeFixed:
          ((data['courierFeeFixed'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 100.0),
      customerFeeModePt: data['customerFeeModePt'] is String
          ? FeeModality.normalize(data['customerFeeModePt'] as String?)
          : null,
      customerFeePercentPt:
          (data['customerFeePercentPt'] as num?)?.toDouble().clamp(0.0, 50.0),
      customerFeeFixedPt:
          (data['customerFeeFixedPt'] as num?)?.toDouble().clamp(0.0, 100.0),
      restaurantFeeModePt: data['restaurantFeeModePt'] is String
          ? FeeModality.normalize(data['restaurantFeeModePt'] as String?)
          : null,
      restaurantFeePercentPt:
          (data['restaurantFeePercentPt'] as num?)?.toDouble().clamp(0.0, 50.0),
      restaurantFeeFixedPt:
          (data['restaurantFeeFixedPt'] as num?)?.toDouble().clamp(0.0, 100.0),
      courierFeeModePt: data['courierFeeModePt'] is String
          ? FeeModality.normalize(data['courierFeeModePt'] as String?)
          : null,
      courierFeePercentPt:
          (data['courierFeePercentPt'] as num?)?.toDouble().clamp(0.0, 50.0),
      courierFeeFixedPt:
          (data['courierFeeFixedPt'] as num?)?.toDouble().clamp(0.0, 100.0),
      baseDeliveryFee:
          ((data['baseDeliveryFee'] as num?)?.toDouble() ?? 4.0)
              .clamp(0.0, 100.0),
      perKmFee:
          ((data['perKmFee'] as num?)?.toDouble() ?? 2.0).clamp(0.0, 50.0),
      baseDeliveryFeePt: ((data['baseDeliveryFeePt'] as num?)?.toDouble() ?? 2.5).clamp(0.0, 100.0),
      perKmFeePt: ((data['perKmFeePt'] as num?)?.toDouble() ?? 0.9).clamp(0.0, 50.0),
      minDeliveryFeePt: ((data['minDeliveryFeePt'] as num?)?.toDouble() ?? 3.0).clamp(0.0, 100.0),
      minOrderValuePt: (data['minOrderValuePt'] as num?)?.toDouble().clamp(0.0, 1000.0),
      maxDeliveryKmPt: (data['maxDeliveryKmPt'] as num?)?.toDouble().clamp(1.0, 100.0),
      surgeMultiplierPt: (data['surgeMultiplierPt'] as num?)?.toDouble().clamp(1.0, 5.0),
      surgeLabelPt: (data['surgeLabelPt'] as String?)?.trim(),
      plusFreeDeliveryMaxKmPt:
          (data['plusFreeDeliveryMaxKmPt'] as num?)?.toDouble().clamp(0.0, 50.0),
      minDeliveryFee:
          ((data['minDeliveryFee'] as num?)?.toDouble() ?? 5.0)
              .clamp(0.0, 100.0),
      surgeMultiplier:
          ((data['surgeMultiplier'] as num?)?.toDouble() ?? 1.0)
              .clamp(1.0, 5.0),
      surgeLabel: (data['surgeLabel'] as String?)?.trim() ?? '',
      minOrderValue:
          ((data['minOrderValue'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 1000.0),
      maxDeliveryKm:
          ((data['maxDeliveryKm'] as num?)?.toDouble() ?? 25.0)
              .clamp(1.0, 100.0),
      restaurantAcceptTimeoutMinutes:
          ((data['restaurantAcceptTimeoutMinutes'] as num?)?.toInt() ?? 15)
              .clamp(1, 120),
      maintenanceMode: data['maintenanceMode'] as bool? ?? false,
      maintenanceMessage: (data['maintenanceMessage'] as String?)
                  ?.trim()
                  .isNotEmpty ==
              true
          ? (data['maintenanceMessage'] as String).trim()
          : defaults.maintenanceMessage,
      heroBadge: (data['heroBadge'] as String?)?.trim().isNotEmpty == true
          ? (data['heroBadge'] as String).trim()
          : defaults.heroBadge,
      heroTitle: (data['heroTitle'] as String?)?.trim().isNotEmpty == true
          ? (data['heroTitle'] as String).trim()
          : defaults.heroTitle,
      heroSubtitle: (data['heroSubtitle'] as String?)?.trim().isNotEmpty == true
          ? (data['heroSubtitle'] as String).trim()
          : defaults.heroSubtitle,
      featuredRestaurantIds: featured,
      showHeroBanner: data['showHeroBanner'] as bool? ?? false,
      showPartnerBanner: data['showPartnerBanner'] as bool? ?? false,
      showMotoboyBanner: data['showMotoboyBanner'] as bool? ?? false,
      dailyGoalDeliveries:
          ((data['dailyGoalDeliveries'] as num?)?.toInt() ?? 10).clamp(1, 100),
      dailyGoalBonusBr:
          ((data['dailyGoalBonusBr'] as num?)?.toDouble() ?? 25.0)
              .clamp(0.0, 500.0),
      dailyGoalBonusPt:
          ((data['dailyGoalBonusPt'] as num?)?.toDouble() ?? 12.0)
              .clamp(0.0, 500.0),
      plusEnabled: data['plusEnabled'] as bool? ?? true,
      plusMonthlyPriceBr:
          ((data['plusMonthlyPriceBr'] as num?)?.toDouble() ?? 19.90)
              .clamp(0.0, 500.0),
      plusMonthlyPricePt:
          ((data['plusMonthlyPricePt'] as num?)?.toDouble() ?? 4.99)
              .clamp(0.0, 500.0),
      plusFreeDeliveryMaxKm:
          ((data['plusFreeDeliveryMaxKm'] as num?)?.toDouble() ?? 6.0)
              .clamp(0.0, 50.0),
      plusZeroPlatformFee: data['plusZeroPlatformFee'] as bool? ?? true,
      referralBonusBr:
          ((data['referralBonusBr'] as num?)?.toDouble() ?? 10.0)
              .clamp(0.0, 200.0),
      referralBonusPt:
          ((data['referralBonusPt'] as num?)?.toDouble() ?? 5.0)
              .clamp(0.0, 200.0),
    );
  }
}

class CouponModel {
  const CouponModel({
    required this.id,
    required this.code,
    required this.type,
    required this.value,
    this.description = '',
    this.minOrderValue = 0.0,
    this.maxUses = 0,
    this.usedCount = 0,
    this.active = true,
    this.fundedBy = 'plataforma',
    this.restaurantId,
    this.expiresAt,
  });

  final String id;
  final String code;
  final String type; // percent | fixed | free_shipping
  final double value;
  final String description;
  final double minOrderValue;
  final int maxUses;
  final int usedCount;
  final bool active;
  final String fundedBy;
  final String? restaurantId;
  bool appliesTo(String id) => fundedBy == 'plataforma' || restaurantId == id;
  final DateTime? expiresAt;

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());
  bool get isExhausted => maxUses > 0 && usedCount >= maxUses;
  bool get isUsable => active && !isExpired && !isExhausted;

  double computeDiscount({
    required double subtotal,
    required double deliveryFee,
  }) {
    if (!isUsable || subtotal < minOrderValue) return 0.0;
    if (type == 'percent') {
      return ((subtotal * (value.clamp(0.0, 100.0) / 100.0)) * 100)
              .roundToDouble() /
          100;
    }
    if (type == 'free_shipping') {
      return deliveryFee;
    }
    return value.clamp(0.0, subtotal);
  }

  String get shortBenefitLabel {
    if (type == 'percent') {
      return '${value.toStringAsFixed(0)}% OFF';
    }
    if (type == 'free_shipping') {
      return 'Frete grátis';
    }
    return '${AppServices.region.formatPrice(value)} OFF';
  }

  factory CouponModel.fromMap(String id, Map<String, dynamic> data) {
    final expRaw = data['expiresAt'];
    DateTime? expiresAt;
    if (expRaw is Timestamp) {
      expiresAt = expRaw.toDate();
    } else if (expRaw is DateTime) {
      expiresAt = expRaw;
    }
    return CouponModel(
      id: id,
      code: ((data['code'] as String?) ?? id).trim().toUpperCase(),
      type: (data['type'] as String?) ?? 'fixed',
      value: (data['value'] as num?)?.toDouble() ?? 0.0,
      description: (data['description'] as String?)?.trim() ?? '',
      minOrderValue: (data['minOrderValue'] as num?)?.toDouble() ?? 0.0,
      maxUses: (data['maxUses'] as num?)?.toInt() ?? 0,
      usedCount: (data['usedCount'] as num?)?.toInt() ?? 0,
      active: data['active'] as bool? ?? true,
      fundedBy: (data['fundedBy'] as String?) ?? 'plataforma',
      restaurantId: data['restaurantId'] as String?,
      expiresAt: expiresAt,
    );
  }
}

class AnnouncementModel {
  const AnnouncementModel({
    required this.id,
    required this.title,
    required this.message,
    required this.targetRole,
    required this.severity,
    this.active = true,
    this.createdAt,
  });

  final String id;
  final String title;
  final String message;
  final String targetRole; // todos | cliente | restaurante | motoboy
  final String severity; // info | bonus | alerta
  final bool active;
  final DateTime? createdAt;

  bool appliesToRole(String role) =>
      active && (targetRole == 'todos' || targetRole == role);

  factory AnnouncementModel.fromMap(String id, Map<String, dynamic> data) {
    final createdRaw = data['createdAt'];
    return AnnouncementModel(
      id: id,
      title: (data['title'] as String?)?.trim() ?? '',
      message: (data['message'] as String?)?.trim() ?? '',
      targetRole: (data['targetRole'] as String?) ?? 'todos',
      severity: (data['severity'] as String?) ?? 'info',
      active: data['active'] as bool? ?? true,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }
}


class PayoutModel {
  const PayoutModel({
    required this.id,
    required this.recipientId,
    required this.recipientName,
    required this.recipientRole,
    this.countryCode = 'BR',
    required this.amount,
    required this.periodLabel,
    required this.status,
    this.pixKey,
    this.hasReceipt = false,
    this.notes,
    this.paidAt,
    this.createdAt,
  });

  final String id;
  final String recipientId;
  final String recipientName;
  final String recipientRole;
  final String countryCode;
  final double amount;
  final String periodLabel;
  final String status; // pendente | pago | duplicado
  final String? pixKey;
  final bool hasReceipt;
  final String? notes;
  final DateTime? paidAt;
  final DateTime? createdAt;

  bool get isPaid => status == 'pago';

  factory PayoutModel.fromMap(String id, Map<String, dynamic> data) {
    final paidRaw = data['paidAt'];
    final createdRaw = data['createdAt'];
    return PayoutModel(
      id: id,
      recipientId: data['recipientId'] as String? ?? '',
      recipientName: data['recipientName'] as String? ?? '',
      recipientRole: data['recipientRole'] as String? ?? 'restaurante',
      countryCode: data['countryCode'] == 'PT' ? 'PT' : 'BR',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      periodLabel: data['periodLabel'] as String? ?? '',
      status: data['status'] as String? ?? 'pendente',
      pixKey: data['pixKey'] as String?,
      hasReceipt: data['receipt'] is Map,
      notes: data['notes'] as String?,
      paidAt: paidRaw is Timestamp ? paidRaw.toDate() : null,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
    );
  }
}

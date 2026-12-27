import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/pricing_service.dart';
import '../services/app_services.dart';

class OrderLineItem {
  const OrderLineItem({
    required this.dishId,
    required this.name,
    required this.restaurantName,
    required this.unitPrice,
    required this.quantity,
    this.note = '',
  });

  final String dishId;
  final String name;
  final String restaurantName;
  final double unitPrice;
  final int quantity;
  final String note;
  String get displayName => note.isEmpty ? name : '$name\n$note';

  factory OrderLineItem.fromMap(Map<String, dynamic> data) {
    return OrderLineItem(
      dishId: data['dishId'] as String? ?? '',
      name: data['name'] as String? ?? '',
      restaurantName: data['restaurantName'] as String? ?? '',
      unitPrice: (data['unitPrice'] as num?)?.toDouble() ?? 0.0,
      quantity: (data['quantity'] as num?)?.toInt() ?? 1,
      note: data['note'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'dishId': dishId,
      'name': name,
      'restaurantName': restaurantName,
      'unitPrice': unitPrice,
      'quantity': quantity,
      if (note.isNotEmpty) 'note': note,
    };
  }
}

class OrderStatus {
  OrderStatus._();

  static const String waitingRestaurant = 'aguardando_restaurante';
  static const String accepted = 'aceito';
  static const String preparing = 'preparando';
  static const String readyForDelivery = 'pronto_para_entrega';
  static const String onTheWay = 'a_caminho';
  static const String delivered = 'entregue';
  static const String rejected = 'recusado';
  static const String cancelled = 'cancelado';

  static String label(String status) {
    switch (status) {
      case waitingRestaurant:
        return 'Aguardando estabelecimento';
      case accepted:
        return 'Pedido aceito';
      case preparing:
        return 'Separando pedido';
      case readyForDelivery:
        return 'Aguardando motoboy';
      case onTheWay:
        return 'Saiu para entrega';
      case delivered:
        return 'Entregue';
      case rejected:
        return 'Recusado';
      case cancelled:
        return 'Cancelado';
      default:
        return 'Confirmado';
    }
  }

  static bool isActive(String status) {
    return status == waitingRestaurant ||
        status == accepted ||
        status == preparing ||
        status == readyForDelivery ||
        status == onTheWay;
  }

  static int stepIndex(String status) {
    switch (status) {
      case waitingRestaurant:
        return 0;
      case accepted:
        return 1;
      case preparing:
        return 2;
      case readyForDelivery:
        return 3;
      case onTheWay:
        return 4;
      case delivered:
        return 5;
      default:
        return -1;
    }
  }
}

class PaymentMethod {
  PaymentMethod._();

  static const String pix = 'pix';
  static const String mbway = 'mbway';
  static const String multibanco = 'multibanco';
  static const String creditCard = 'cartao_credito';
  static const String debitCard = 'cartao_debito';
  static const String cash = 'dinheiro';

  static String label(String method) {
    switch (method) {
      case pix:
        return 'PIX';
      case mbway:
        return 'MB WAY';
      case multibanco:
        return 'Multibanco';
      case creditCard:
        return 'Cartão de Crédito';
      case debitCard:
        return 'Cartão de Débito';
      case cash:
        return 'Dinheiro na entrega';
      default:
        return method;
    }
  }

  static String statusLabel(String status) {
    switch (status) {
      case 'pago':
        return 'Pago';
      case 'pendente_entrega':
        return 'Pagar na entrega';
      case 'reembolsado':
        return 'Reembolsado';
      case 'reembolso_pendente':
        return AppServices.i18n.t('stripe_refund_pending');
      default:
        return status;
    }
  }
}

class DeliveryOrder {
  const DeliveryOrder({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerAddress,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantOwnerId,
    required this.items,
    required this.subtotal,
    required this.deliveryFee,
    required this.discount,
    required this.total,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.paymentDetails,
    required this.status,
    required this.createdAt,
    this.distanceKm = DeliveryPricingService.defaultDistanceKm,
    this.customerPlatformFee = 0.0,
    this.restaurantPlatformFee = 0.0,
    this.courierPlatformFee = 0.0,
    this.platformTotalRevenue = 0.0,
    this.restaurantNetPayout = 0.0,
    this.courierNetPayout = 0.0,
    this.notes = '',
    this.couponCode,
    this.rejectionReason,
    this.rating,
    this.courierRating,
    this.positiveTags = const [],
    this.negativeTags = const [],
    this.courierTags = const [],
    this.reviewComment,
    this.restaurantReply,
    this.ratedAt,
    this.courierId,
    this.courierName,
    this.courierVehicle,
    this.courierLat,
    this.courierLng,
    this.courierUpdatedAt,
    this.acceptedAt,
    this.pickedUpAt,
    this.destinationLat,
    this.destinationLng,
    this.deliveryCode,
    this.deliveryCodeConfirmed,
    this.isExternalDispatch = false,
    this.customerPhone,
    this.countryCode = 'BR',
    this.courierTip = 0.0,
    this.cashbackEarned = 0.0,
    this.cashbackUsed = 0.0,
    this.declinedCourierIds = const [],
    this.readyAt,
    this.scheduledFor,
    this.scheduledWindow,
    this.isPlusOrder = false,
    this.deliveryProofImage,
  });

  final String id;
  final String customerId;
  final String customerName;
  final String customerAddress;
  final String restaurantId;
  final String restaurantName;
  final String restaurantOwnerId;
  final List<OrderLineItem> items;
  final double subtotal;
  final double deliveryFee;
  final double discount;
  final double total;
  final double distanceKm;
  final double customerPlatformFee;
  final double restaurantPlatformFee;
  final double courierPlatformFee;
  final double platformTotalRevenue;
  final double restaurantNetPayout;
  final double courierNetPayout;
  final double courierTip;
  final double cashbackEarned;
  final double cashbackUsed;
  final List<String> declinedCourierIds;
  final DateTime? readyAt;
  final DateTime? scheduledFor;
  final String? scheduledWindow;
  final bool isPlusOrder;
  final String? deliveryProofImage;
  final String? couponCode;
  final String paymentMethod;
  final String paymentStatus;
  final String paymentDetails;
  final String notes;
  final String status;
  final String? rejectionReason;
  final double? rating;
  final double? courierRating;
  final List<String> positiveTags;
  final List<String> negativeTags;
  final List<String> courierTags;
  final String? reviewComment;
  final String? restaurantReply;
  final DateTime? ratedAt;
  final String? courierId;
  final String? courierName;
  final String? courierVehicle;
  final double? courierLat;
  final double? courierLng;
  final DateTime? courierUpdatedAt;
  final DateTime? acceptedAt;
  final DateTime? pickedUpAt;
  final double? destinationLat;
  final double? destinationLng;
  final String? deliveryCode;
  final String? deliveryCodeConfirmed;
  final bool isExternalDispatch;
  final String? customerPhone;
  final String countryCode;
  final DateTime createdAt;

  bool get hasCourier => courierId != null && courierId!.isNotEmpty;
  bool get hasCourierLocation => courierLat != null && courierLng != null;
  bool get canWithdraw =>
      status == OrderStatus.delivered &&
      paymentStatus == 'pago' &&
      paymentMethod != PaymentMethod.cash;

  bool get hasDeliveryCode =>
      deliveryCode != null && deliveryCode!.trim().length == 4;
  bool get isRated => rating != null;
  bool get isScheduled =>
      (scheduledWindow?.trim().isNotEmpty ?? false) || scheduledFor != null;
  bool get hasDeliveryProof =>
      deliveryProofImage != null && deliveryProofImage!.trim().isNotEmpty;

  factory DeliveryOrder.fromMap(String id, Map<String, dynamic> data) {
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    final createdAtRaw = data['createdAt'];
    final createdAt =
        createdAtRaw is Timestamp ? createdAtRaw.toDate() : DateTime.now();
    final courierUpdatedRaw = data['courierUpdatedAt'];

    final subtotal = (data['subtotal'] as num?)?.toDouble() ?? 0.0;
    final deliveryFee = (data['deliveryFee'] as num?)?.toDouble() ?? 0.0;
    final discount = (data['discount'] as num?)?.toDouble() ?? 0.0;
    final itemsBase = (subtotal - discount).clamp(0.0, double.infinity);

    final distanceKm = (data['distanceKm'] as num?)?.toDouble() ??
        DeliveryPricingService.defaultDistanceKm;
    final effectiveDeliveryFee = data['deliveryFee'] != null
        ? deliveryFee
        : DeliveryPricingService.calculateDeliveryFee(distanceKm);

    final customerPlatformFee =
        (data['customerPlatformFee'] as num?)?.toDouble() ??
            DeliveryPricingService.round2(
              (itemsBase + effectiveDeliveryFee) *
                  DeliveryPricingService.platformRate,
            );
    final restaurantPlatformFee =
        (data['restaurantPlatformFee'] as num?)?.toDouble() ??
            DeliveryPricingService.round2(
              itemsBase * 0.1,
            );
    final courierPlatformFee =
        (data['courierPlatformFee'] as num?)?.toDouble() ??
            DeliveryPricingService.round2(
              effectiveDeliveryFee * 0.1,
            );
    final platformTotalRevenue =
        (data['platformTotalRevenue'] as num?)?.toDouble() ??
            DeliveryPricingService.round2(
              customerPlatformFee + restaurantPlatformFee + courierPlatformFee,
            );
    final restaurantNetPayout =
        (data['restaurantNetPayout'] as num?)?.toDouble() ??
        (data['restaurantNetAmount'] as num?)?.toDouble() ??
            DeliveryPricingService.round2(
              (itemsBase - restaurantPlatformFee).clamp(0.0, double.infinity),
            );
    final courierTip =
        ((data['courierTip'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 500.0);
    final legacyCourierAmount = (data['courierNetAmount'] as num?)?.toDouble();
    final courierNetPayout =
        (data['courierNetPayout'] as num?)?.toDouble() ??
        DeliveryPricingService.round2(
          (legacyCourierAmount ??
              (effectiveDeliveryFee - courierPlatformFee).clamp(0.0, double.infinity)) +
              courierTip,
        );
    final updatedAtRaw = data['updatedAt'];
    final readyAt = updatedAtRaw is Timestamp
        ? updatedAtRaw.toDate()
        : createdAt;

    return DeliveryOrder(
      id: id,
      customerId: data['customerId'] as String? ??
          data['userId'] as String? ??
          '',
      customerName: data['customerName'] as String? ?? 'Cliente',
      customerAddress: data['customerAddress'] as String? ??
          data['address'] as String? ??
          '',
      restaurantId: data['restaurantId'] as String? ?? '',
      restaurantName: data['restaurantName'] as String? ?? 'Restaurante',
      restaurantOwnerId: data['restaurantOwnerId'] as String? ?? 'demo',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(OrderLineItem.fromMap)
          .toList(),
      subtotal: subtotal,
      deliveryFee: effectiveDeliveryFee,
      discount: discount,
      total: (data['total'] as num?)?.toDouble() ?? 0.0,
      distanceKm: distanceKm,
      customerPlatformFee: customerPlatformFee,
      restaurantPlatformFee: restaurantPlatformFee,
      courierPlatformFee: courierPlatformFee,
      platformTotalRevenue: platformTotalRevenue,
      restaurantNetPayout: restaurantNetPayout,
      courierNetPayout: courierNetPayout,
      courierTip: courierTip,
      cashbackEarned:
          data['checkoutVerifiedAt'] is Timestamp || data['paymentConfirmedAt'] is Timestamp
              ? ((data['cashbackEarned'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 500.0)
              : 0.0,
      cashbackUsed:
          ((data['cashbackUsed'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 10000.0),
      declinedCourierIds: (data['declinedCourierIds'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
      readyAt: readyAt,
      scheduledFor: data['scheduledFor'] is Timestamp
          ? (data['scheduledFor'] as Timestamp).toDate()
          : null,
      scheduledWindow: data['scheduledWindow'] as String?,
      isPlusOrder: data['isPlusOrder'] as bool? ?? false,
      deliveryProofImage: data['deliveryProofImage'] as String?,
      couponCode: data['couponCode'] as String?,
      paymentMethod: data['paymentMethod'] as String? ?? PaymentMethod.pix,
      paymentStatus: data['paymentStatus'] as String? ?? 'pago',
      paymentDetails: () {
        final method = data['paymentMethod'] as String? ?? PaymentMethod.pix;
        final raw = (data['paymentDetails'] as String?)?.trim() ?? '';
        if (raw.isEmpty || raw.toLowerCase().contains('stripe')) {
          return PaymentMethod.label(method);
        }
        return raw;
      }(),
      notes: data['notes'] as String? ?? '',
      status: data['status'] as String? ?? OrderStatus.waitingRestaurant,
      rejectionReason: data['rejectionReason'] as String?,
      rating: (data['rating'] as num?)?.toDouble(),
      courierRating: (data['courierRating'] as num?)?.toDouble(),
      positiveTags: (data['positiveTags'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
      negativeTags: (data['negativeTags'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
      courierTags: (data['courierTags'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
      reviewComment: data['reviewComment'] as String?,
      restaurantReply: data['restaurantReply'] as String?,
      ratedAt: data['ratedAt'] is Timestamp
          ? (data['ratedAt'] as Timestamp).toDate()
          : null,
      acceptedAt: (data['acceptedAt'] as Timestamp?)?.toDate(),
      pickedUpAt: (data['pickedUpAt'] as Timestamp?)?.toDate(),
      courierId: data['courierId'] as String?,
      courierName: data['courierName'] as String?,
      courierVehicle: data['courierVehicle'] as String?,
      courierLat: (data['courierLat'] as num?)?.toDouble(),
      courierLng: (data['courierLng'] as num?)?.toDouble(),
      courierUpdatedAt: courierUpdatedRaw is Timestamp
          ? courierUpdatedRaw.toDate()
          : null,
      destinationLat: (data['destinationLat'] as num?)?.toDouble(),
      destinationLng: (data['destinationLng'] as num?)?.toDouble(),
      deliveryCode: data['deliveryCode'] as String?,
      deliveryCodeConfirmed: data['deliveryCodeConfirmed'] as String?,
      isExternalDispatch: data['isExternalDispatch'] as bool? ?? false,
      customerPhone: data['customerPhone'] as String?,
      countryCode:
          (data['countryCode'] as String?)?.trim().toUpperCase() == 'PT'
              ? 'PT'
              : 'BR',
      createdAt: createdAt,
    );
  }
}

class OrderMessage {
  const OrderMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.text,
    required this.createdAt,
    this.channel = 'loja',
  });

  final String id;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String text;
  final DateTime createdAt;
  final String channel; // 'loja' | 'motoboy'

  factory OrderMessage.fromMap(String id, Map<String, dynamic> data) {
    final createdAtRaw = data['createdAt'];
    final rawChannel = (data['channel'] as String?)?.trim();
    return OrderMessage(
      id: id,
      senderId: data['senderId'] as String? ?? '',
      senderName: data['senderName'] as String? ?? '',
      senderRole: data['senderRole'] as String? ?? 'cliente',
      text: data['text'] as String? ?? '',
      channel: rawChannel == 'motoboy' ? 'motoboy' : 'loja',
      createdAt:
          createdAtRaw is Timestamp ? createdAtRaw.toDate() : DateTime.now(),
    );
  }
}

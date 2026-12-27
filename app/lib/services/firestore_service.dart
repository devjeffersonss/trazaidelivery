import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/catalog_models.dart';
import 'app_services.dart';
import '../models/delivery_address.dart';
import '../models/order_models.dart';
import '../models/platform_models.dart';
import '../models/support_models.dart';

export '../models/order_models.dart';
export '../models/platform_models.dart';
export '../models/support_models.dart';

class CourierKycStatus {
  static const String pendingSubmission = 'pendente_envio';
  static const String underReview = 'em_analise';
  static const String approved = 'aprovado';
  static const String rejected = 'reprovado';

  static String label(String? status) {
    switch (status) {
      case underReview:
        return 'Em análise';
      case approved:
        return 'Aprovado';
      case rejected:
        return 'Reenvio solicitado';
      case pendingSubmission:
      default:
        return 'Pendente de envio';
    }
  }
}

class CourierKycDocuments {
  const CourierKycDocuments({
    required this.uid,
    required this.countryCode,
    required this.fullName,
    required this.nationalTaxId,
    this.identityDocNumber,
    required this.driverLicenseNumber,
    required this.driverLicenseCategory,
    required this.driverLicenseExpiry,
    this.vehiclePlate,
    required this.cnhFrontImage,
    required this.cnhBackOrRgImage,
    required this.selfieWithDocImage,
    required this.vehicleDocImage,
    this.lgpdConsent = true,
    this.submittedAt,
    this.updatedAt,
  });

  final String uid;
  final String countryCode;
  final String fullName;
  final String nationalTaxId;
  final String? identityDocNumber;
  final String driverLicenseNumber;
  final String driverLicenseCategory;
  final String driverLicenseExpiry;
  final String? vehiclePlate;
  final String cnhFrontImage;
  final String cnhBackOrRgImage;
  final String selfieWithDocImage;
  final String vehicleDocImage;
  final bool lgpdConsent;
  final DateTime? submittedAt;
  final DateTime? updatedAt;

  factory CourierKycDocuments.fromMap(String uid, Map<String, dynamic> data) {
    DateTime? parseDate(dynamic raw) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      return null;
    }

    return CourierKycDocuments(
      uid: (data['uid'] as String?) ?? uid,
      countryCode:
          (data['countryCode'] as String?)?.trim().toUpperCase() == 'PT'
              ? 'PT'
              : 'BR',
      fullName: data['fullName'] as String? ?? '',
      nationalTaxId: data['nationalTaxId'] as String? ?? '',
      identityDocNumber: data['identityDocNumber'] as String?,
      driverLicenseNumber: data['driverLicenseNumber'] as String? ?? '',
      driverLicenseCategory: data['driverLicenseCategory'] as String? ?? 'A',
      driverLicenseExpiry: data['driverLicenseExpiry'] as String? ?? '',
      vehiclePlate: data['vehiclePlate'] as String?,
      cnhFrontImage: data['cnhFrontImage'] as String? ?? '',
      cnhBackOrRgImage: data['cnhBackOrRgImage'] as String? ?? '',
      selfieWithDocImage: data['selfieWithDocImage'] as String? ?? '',
      vehicleDocImage: data['vehicleDocImage'] as String? ?? '',
      lgpdConsent: data['lgpdConsent'] as bool? ?? false,
      submittedAt: parseDate(data['submittedAt']),
      updatedAt: parseDate(data['updatedAt']),
    );
  }
}

class PayoutRequest {
  const PayoutRequest({
    required this.id,
    required this.requesterUid,
    required this.requesterRole,
    required this.requesterName,
    required this.countryCode,
    required this.currency,
    required this.amount,
    required this.payoutMethod,
    required this.payoutDestination,
    this.hasReceipt = false,
    required this.status,
    this.note = '',
    this.adminNote = '',
    required this.createdAt,
    this.processedAt,
  });

  final String id;
  final String requesterUid;
  final String requesterRole;
  final String requesterName;
  final String countryCode;
  final String currency;
  final double amount;
  final String payoutMethod;
  final String payoutDestination;
  final bool hasReceipt;
  final String status;
  final String note;
  final String adminNote;
  final DateTime createdAt;
  final DateTime? processedAt;

  factory PayoutRequest.fromMap(String id, Map<String, dynamic> data) {
    DateTime parseDate(dynamic raw) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      return DateTime.now();
    }

    return PayoutRequest(
      id: id,
      requesterUid: data['requesterUid'] as String? ?? '',
      requesterRole: data['requesterRole'] as String? ?? 'restaurante',
      requesterName: data['requesterName'] as String? ?? '',
      countryCode:
          (data['countryCode'] as String?)?.trim().toUpperCase() == 'PT'
              ? 'PT'
              : 'BR',
      currency: data['currency'] as String? ?? 'BRL',
      amount: (data['amount'] as num?)?.toDouble() ?? 0.0,
      payoutMethod: data['payoutMethod'] as String? ?? 'pix',
      payoutDestination: data['payoutDestination'] as String? ?? '',
      hasReceipt: data['receipt'] is Map,
      status: data['status'] as String? ?? 'pendente',
      note: data['note'] as String? ?? '',
      adminNote: data['adminNote'] as String? ?? '',
      createdAt: parseDate(data['createdAt']),
      processedAt: data['processedAt'] is Timestamp
          ? (data['processedAt'] as Timestamp).toDate()
          : null,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.phone,
    required this.selectedAddress,
    required this.savedAddresses,
    required this.favoriteRestaurantIds,
    this.photoUrl,
    this.vehicle,
    this.vehiclePlate,
    this.pixKey,
    this.fcmToken,
    this.isOnline = true,
    this.countryCode = 'BR',
    this.taxId,
    this.legalName,
    this.taxRegime,
    this.stateRegistration,
    this.accountType = 'cliente',
    this.approvalStatus = 'aprovado',
    this.approvalReason,
    this.documentsStatus,
    this.documentsRejectionReason,
    this.cnhExpiryDate,
    this.documentsSubmittedAt,
    this.lastLat,
    this.lastLng,
    this.lastLocationAt,
    this.isPlusMember = false,
    this.plusExpiresAt,
    this.plusStatus,
    this.plusCancelAtPeriodEnd = false,
    this.phoneVerified = false,
    this.referralCode,
    this.referredByCode,
    this.referralBonusBalance = 0.0,
    this.preferredLanguage,
    this.themeMode,
    this.isAnonymous = false,
  });

  final String uid;
  final String name;
  final String email;
  final String phone;
  final String selectedAddress;
  final List<DeliveryAddress> savedAddresses;
  final List<String> favoriteRestaurantIds;
  final String? photoUrl;
  final String? vehicle;
  final String? vehiclePlate;
  final String? pixKey;
  final String? fcmToken;
  final bool isOnline;
  final String countryCode;
  final String? taxId;
  final String? legalName;
  final String? taxRegime;
  final String? stateRegistration;
  final String accountType;
  final String approvalStatus;
  final String? approvalReason;
  final String? documentsStatus;
  final String? documentsRejectionReason;
  final String? cnhExpiryDate;
  final DateTime? documentsSubmittedAt;
  final double? lastLat;
  final double? lastLng;
  final DateTime? lastLocationAt;
  final bool isPlusMember;
  final DateTime? plusExpiresAt;
  final String? plusStatus;
  final bool plusCancelAtPeriodEnd;
  final bool phoneVerified;
  final String? referralCode;
  final String? referredByCode;
  final double referralBonusBalance;
  final String? preferredLanguage;
  final String? themeMode;
  final bool isAnonymous;

  bool get isActivePlusMember =>
      isPlusMember &&
      (plusExpiresAt == null || plusExpiresAt!.isAfter(DateTime.now()));

  String get effectiveReferralCode {
    final saved = (referralCode ?? '').trim().toUpperCase();
    if (saved.isNotEmpty) return saved;
    final cleanUid = uid.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    final suffix = cleanUid.length >= 4
        ? cleanUid.substring(cleanUid.length - 4)
        : cleanUid.padRight(4, 'X');
    return 'TRAZ-$suffix';
  }

  bool get isRestaurant => accountType == 'restaurante';
  bool get isMotoboy => accountType == 'motoboy';
  bool get isApproved => approvalStatus == 'aprovado';
  bool get isPendingApproval => approvalStatus == 'pendente';
  bool get isRejected => approvalStatus == 'recusado';
  bool get isSuspended => approvalStatus == 'suspenso';
  bool get isDocumentsApproved => documentsStatus == CourierKycStatus.approved;
  bool get isDocumentsInReview =>
      documentsStatus == CourierKycStatus.underReview;
  bool get isDocumentsRejected => documentsStatus == CourierKycStatus.rejected;
  bool get needsDocumentSubmission =>
      isMotoboy &&
      (documentsStatus == null ||
          documentsStatus!.isEmpty ||
          documentsStatus == CourierKycStatus.pendingSubmission ||
          documentsStatus == CourierKycStatus.rejected);

  factory UserProfile.fromMap(String uid, Map<String, dynamic> data) {
    final savedAddresses = (data['savedAddresses'] as List? ?? const [])
        .map(DeliveryAddress.fromFirestore)
        .whereType<DeliveryAddress>()
        .toList();
    final selectedAddress = (data['selectedAddress'] as String?)?.trim() ?? '';
    if (selectedAddress.isNotEmpty &&
        !savedAddresses.any((address) => address.label == selectedAddress)) {
      savedAddresses.add(DeliveryAddress.legacy(selectedAddress));
    }
    final favoriteIds = (data['favoriteRestaurantIds'] as List<dynamic>?)
            ?.whereType<String>()
            .toList() ??
        const ['r1', 'r3'];
    final rawAccountType = data['accountType'] as String?;
    final accountType = rawAccountType == 'restaurante'
        ? 'restaurante'
        : rawAccountType == 'motoboy'
            ? 'motoboy'
            : 'cliente';

    return UserProfile(
      uid: uid,
      name: data['name'] as String? ?? 'Cliente',
      email: data['email'] as String? ?? '',
      phone: data['phone'] as String? ?? '',
      selectedAddress: selectedAddress,
      savedAddresses: savedAddresses,
      favoriteRestaurantIds: favoriteIds,
      photoUrl: data['photoUrl'] as String?,
      vehicle: data['vehicle'] as String?,
      vehiclePlate: data['vehiclePlate'] as String?,
      pixKey: data['pixKey'] as String?,
      fcmToken: data['fcmToken'] as String?,
      isOnline: data['isOnline'] as bool? ?? true,
      countryCode:
          (data['countryCode'] as String?)?.trim().toUpperCase() == 'PT'
              ? 'PT'
              : 'BR',
      taxId: data['taxId'] as String?,
      legalName: data['legalName'] as String?,
      taxRegime: data['taxRegime'] as String?,
      stateRegistration: data['stateRegistration'] as String?,
      accountType: accountType,
      approvalStatus: data['approvalStatus'] as String? ?? 'aprovado',
      approvalReason: data['approvalReason'] as String?,
      documentsStatus: data['documentsStatus'] as String?,
      documentsRejectionReason: data['documentsRejectionReason'] as String?,
      cnhExpiryDate: data['cnhExpiryDate'] as String?,
      documentsSubmittedAt: data['documentsSubmittedAt'] is Timestamp
          ? (data['documentsSubmittedAt'] as Timestamp).toDate()
          : null,
      lastLat: (data['lastLat'] as num?)?.toDouble(),
      lastLng: (data['lastLng'] as num?)?.toDouble(),
      lastLocationAt: data['lastLocationAt'] is Timestamp
          ? (data['lastLocationAt'] as Timestamp).toDate()
          : null,
      isPlusMember: data['isPlusMember'] as bool? ?? false,
      plusExpiresAt: data['plusExpiresAt'] is Timestamp
          ? (data['plusExpiresAt'] as Timestamp).toDate()
          : null,
      plusStatus: data['plusStatus'] as String?,
      plusCancelAtPeriodEnd: data['plusCancelAtPeriodEnd'] as bool? ?? false,
      phoneVerified: data['phoneVerified'] as bool? ?? false,
      referralCode: data['referralCode'] as String?,
      referredByCode: data['referredByCode'] as String?,
      referralBonusBalance:
          ((data['referralBonusBalance'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 5000.0),
      preferredLanguage: data['preferredLanguage'] as String?,
      themeMode: data['themeMode'] as String?,
      isAnonymous: data['isAnonymous'] as bool? ?? false,
    );
  }
}

abstract class FirestoreService {
  Future<void> upsertUserProfile(UserProfile profile, {bool isNew = false});

  Future<UserProfile?> getUserProfile(String uid);

  Stream<UserProfile?> streamUserProfile(String uid);

  Future<void> updateSelectedAddress(
    String uid, {
    required String selectedAddress,
    required List<DeliveryAddress> savedAddresses,
    required String countryCode,
  });

  Future<void> updateFavorites(String uid, List<String> favoriteRestaurantIds);

  Future<void> updateUserPhoto(String uid, String? photoUrl);

  Future<void> updateUserPixKey(String uid, String pixKey);

  Future<void> updateUserFcmToken(
    String uid,
    String fcmToken, {
    String? platform,
  });

  Stream<List<PayoutRequest>> streamUserPayoutRequests(String uid);

  Future<void> updateCourierOnlineStatus(String uid, bool isOnline);

  Future<void> updateCourierLivePosition(
    String uid, {
    required double latitude,
    required double longitude,
  });

  Future<void> declineDeliveryOffer(String orderId, String courierId);

  Future<void> updateDishStock(String dishId, int? stockQuantity);

  Future<void> updateUserCountryCode(String uid, String countryCode);

  Future<void> updateUserPreferences(
    String uid, {
    String? preferredLanguage,
    String? themeMode,
  });

  Future<void> updateFiscalSettings(
    String uid, {
    required String taxId,
    required String legalName,
    required String taxRegime,
    String? stateRegistration,
    List<String> restaurantIds = const [],
  });

  // Verificação de documentos KYC de motoboys (subcoleção privada LGPD/RGPD)
  Future<void> submitCourierKycDocuments(
    String uid,
    CourierKycDocuments documents,
  );

  Future<CourierKycDocuments?> getCourierKycDocuments(String uid);

  Stream<CourierKycDocuments?> streamCourierKycDocuments(String uid);

  // Pedidos compartilhados (Cliente <-> Restaurante)


  // Entrega Avulsa (Chamar Motoboy sob demanda pelo Estabelecimento)
  Future<({String orderId, String deliveryCode})> createExternalDispatchOrder(
    DeliveryOrder order,
  );

  Stream<List<DeliveryOrder>> streamCustomerOrders(String customerId);

  Stream<List<DeliveryOrder>> streamRestaurantOwnerOrders(
    String restaurantOwnerId,
  );

  Stream<DeliveryOrder?> streamOrder(String orderId);

  Future<void> cancelOrderByCustomer(
    String orderId, {
    required String currentPaymentStatus,
  });

  Future<void> updateOrderStatusByRestaurant(
    String orderId, {
    required String nextStatus,
    String? rejectionReason,
    String? nextPaymentStatus,
  });

  Future<void> rateOrder(
    String orderId, {
    required double rating,
    double? courierRating,
    double? courierTip,
    List<String> positiveTags = const [],
    List<String> negativeTags = const [],
    List<String> courierTags = const [],
    String? reviewComment,
  });

  // Motoboy (Corridas e GPS ao vivo)
  Stream<List<DeliveryOrder>> streamAvailableDeliveries();

  Stream<List<DeliveryOrder>> streamCourierOrders(String courierId);

  Future<void> markPickedUp(String orderId);

  Future<void> acceptDeliveryByMotoboy(
    String orderId, {
    required String courierId,
    required String courierName,
    required String courierVehicle,
    double? courierLat,
    double? courierLng,
  });

  Future<void> updateMotoboyLocation(
    String orderId, {
    required double latitude,
    required double longitude,
  });

  Future<void> completeDeliveryByMotoboy(
    String orderId, {
    required String currentPaymentStatus,
    String? confirmationCode,
    String? deliveryProofImage,
  });

  // Chat do pedido (Cliente <-> Restaurante / Motoboy)
  Stream<List<OrderMessage>> streamOrderMessages(
    String orderId, {
    String? channel,
  });

  Future<void> sendOrderMessage(
    String orderId, {
    required String senderId,
    required String senderName,
    required String senderRole,
    required String text,
    String channel = 'loja',
  });

  // Restaurantes (Estabelecimentos)
  Stream<List<RestaurantModel>> streamAllRestaurants();

  Stream<List<RestaurantModel>> streamOwnerRestaurants(String ownerId);

  Future<String> createRestaurant(RestaurantModel restaurant);

  Future<void> updateRestaurant(RestaurantModel restaurant);

  Future<void> setRestaurantOpenStatus(
    String restaurantId,
    bool isOpen, {
    bool useManualHours = false,
  });

  Future<void> deleteRestaurant(String restaurantId);

  // Comidas (Pratos)
  Stream<List<DishModel>> streamAllDishes();

  Stream<List<DishModel>> streamRestaurantDishes(String restaurantId);

  Future<String> createDish(DishModel dish);

  Future<void> updateDish(DishModel dish);
  Future<void> setSectionWindow(List<String> dishIds, String? window);

  Future<void> setDishAvailability(String dishId, bool available);

  Future<void> deleteDish(String dishId);

  // Suporte / SAC da Plataforma
  Future<String> createSupportTicket(SupportTicket ticket);

  Stream<List<SupportTicket>> streamUserSupportTickets(String userId);

  Stream<List<SupportMessage>> streamSupportMessages(String ticketId);

  Future<void> sendSupportMessage(
    String ticketId, {
    required String senderId,
    required String senderName,
    required String senderRole,
    required String text,
  });

  // Configurações globais da plataforma, cupons e comunicados em tempo real
  Stream<PlatformConfig> streamPlatformConfig();

  Stream<List<CouponModel>> streamActiveCoupons();
  Stream<List<CouponModel>> streamStoreCoupons(String restaurantId);
  Future<void> createStoreCoupon(RestaurantModel store, String code, String type, double value,
      double minimum, int maxUses);
  Future<void> setStoreCouponActive(String id, bool active);
  Future<void> replyToReview(String id, String reply);



  Stream<List<AnnouncementModel>> streamActiveAnnouncements(String role);

  Stream<List<PayoutModel>> streamUserPayouts(String uid);
}

class CloudFirestoreService implements FirestoreService {
  CloudFirestoreService({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  final FirebaseFirestore? _firestoreOverride;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> get _ordersCol =>
      _db.collection('orders');

  CollectionReference<Map<String, dynamic>> get _restaurantsCol =>
      _db.collection('restaurants');

  CollectionReference<Map<String, dynamic>> get _dishesCol =>
      _db.collection('dishes');

  CollectionReference<Map<String, dynamic>> get _supportCol =>
      _db.collection('support_tickets');

  DocumentReference<Map<String, dynamic>> get _platformConfigDoc =>
      _db.collection('platform_config').doc('default');

  CollectionReference<Map<String, dynamic>> get _couponsCol =>
      _db.collection('coupons');

  CollectionReference<Map<String, dynamic>> get _announcementsCol =>
      _db.collection('announcements');

  CollectionReference<Map<String, dynamic>> get _payoutsCol =>
      _db.collection('payouts');

  @override
  Future<void> upsertUserProfile(
    UserProfile profile, {
    bool isNew = false,
  }) async {
    final now = FieldValue.serverTimestamp();
    final payload = <String, dynamic>{
      'name': profile.name,
      'email': profile.email,
      'phone': profile.phone,
      'selectedAddress': profile.selectedAddress,
      'savedAddresses': profile.savedAddresses.map((a) => a.toFirestore()).toList(),
      'favoriteRestaurantIds': profile.favoriteRestaurantIds,
      'photoUrl': ?profile.photoUrl,
      'vehicle': ?profile.vehicle,
      'vehiclePlate': ?profile.vehiclePlate,
      'pixKey': ?profile.pixKey,
      'fcmToken': ?profile.fcmToken,
      'countryCode': profile.countryCode == 'PT' ? 'PT' : 'BR',
      'accountType': profile.accountType,
      if (isNew) 'approvalStatus': profile.approvalStatus,
      if (isNew && profile.documentsStatus != null)
        'documentsStatus': profile.documentsStatus,
      if (isNew) 'referralCode': profile.effectiveReferralCode,
      if (isNew && profile.referredByCode != null &&
          profile.referredByCode!.trim().isNotEmpty)
        'referredByCode': profile.referredByCode!.trim().toUpperCase(),
      if (profile.preferredLanguage != null &&
          profile.preferredLanguage!.isNotEmpty)
        'preferredLanguage': profile.preferredLanguage,
      if (profile.themeMode != null && profile.themeMode!.isNotEmpty)
        'themeMode': profile.themeMode,
      'isAnonymous': profile.isAnonymous,
      'updatedAt': now,
      if (isNew) 'createdAt': now,
    };

    await _userDoc(profile.uid).set(payload, SetOptions(merge: true));
  }

  @override
  Future<UserProfile?> getUserProfile(String uid) async {
    final snapshot = await _userDoc(uid).get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return UserProfile.fromMap(uid, data);
  }

  @override
  Stream<UserProfile?> streamUserProfile(String uid) {
    return _userDoc(uid).snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) return null;
      return UserProfile.fromMap(uid, data);
    });
  }

  @override
  Future<void> updateSelectedAddress(
    String uid, {
    required String selectedAddress,
    required List<DeliveryAddress> savedAddresses,
    required String countryCode,
  }) async {
    final payload = <String, dynamic>{
      'selectedAddress': selectedAddress,
      'savedAddresses': savedAddresses.map((a) => a.toFirestore()).toList(),
      'countryCode': countryCode,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _userDoc(uid).set(payload, SetOptions(merge: true));
  }

  @override
  Future<void> updateFavorites(
    String uid,
    List<String> favoriteRestaurantIds,
  ) async {
    await _userDoc(uid).set(
      {
        'favoriteRestaurantIds': favoriteRestaurantIds,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateUserPhoto(String uid, String? photoUrl) async {
    await _userDoc(uid).set(
      {
        'photoUrl': photoUrl ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateUserPixKey(String uid, String pixKey) async {
    await _userDoc(uid).set(
      {
        'pixKey': pixKey.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateUserFcmToken(
    String uid,
    String fcmToken, {
    String? platform,
  }) async {
    await _userDoc(uid).set(
      {
        'fcmToken': fcmToken.trim(),
        if (platform != null && platform.trim().isNotEmpty)
          'fcmPlatform': platform.trim(),
        'fcmUpdatedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Stream<List<PayoutRequest>> streamUserPayoutRequests(String uid) {
    return _db
        .collection('payout_requests')
        .where('requesterUid', isEqualTo: uid)
        .snapshots()
        .map((snap) {
          final items = snap.docs
              .map((doc) => PayoutRequest.fromMap(doc.id, doc.data()))
              .toList();
          items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return items;
        });
  }

  @override
  Future<void> updateCourierOnlineStatus(String uid, bool isOnline) async {
    await _userDoc(uid).set(
      {
        'isOnline': isOnline,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateCourierLivePosition(
    String uid, {
    required double latitude,
    required double longitude,
  }) async {
    final now = FieldValue.serverTimestamp();
    await _userDoc(uid).set(
      {
        'lastLat': latitude,
        'lastLng': longitude,
        'lastLocationAt': now,
        'updatedAt': now,
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> declineDeliveryOffer(String orderId, String courierId) async {
    await _ordersCol.doc(orderId).update({
      'declinedCourierIds': FieldValue.arrayUnion([courierId]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> updateDishStock(String dishId, int? stockQuantity) async {
    final payload = <String, dynamic>{
      'stockQuantity': stockQuantity,
      if (stockQuantity != null && stockQuantity <= 0) 'available': false,
      if (stockQuantity != null && stockQuantity > 0) 'available': true,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _dishesCol.doc(dishId).update(payload);
  }

  @override
  Future<void> updateUserCountryCode(String uid, String countryCode) async {
    final normalized = countryCode.trim().toUpperCase() == 'PT' ? 'PT' : 'BR';
    await _userDoc(uid).set(
      {
        'countryCode': normalized,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateUserPreferences(
    String uid, {
    String? preferredLanguage,
    String? themeMode,
  }) async {
    await _userDoc(uid).set(
      {
        if (preferredLanguage != null && preferredLanguage.isNotEmpty)
          'preferredLanguage': preferredLanguage,
        if (themeMode != null && themeMode.isNotEmpty) 'themeMode': themeMode,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateFiscalSettings(
    String uid, {
    required String taxId,
    required String legalName,
    required String taxRegime,
    String? stateRegistration,
    List<String> restaurantIds = const [],
  }) async {
    final now = FieldValue.serverTimestamp();
    final fiscalPayload = <String, dynamic>{
      'taxId': taxId.trim(),
      'legalName': legalName.trim(),
      'taxRegime': taxRegime.trim(),
      'stateRegistration': (stateRegistration ?? '').trim(),
      'updatedAt': now,
    };
    await _userDoc(uid).set(fiscalPayload, SetOptions(merge: true));

    final targetStoreIds = <String>{
      for (final id in restaurantIds)
        if (id.trim().isNotEmpty) id.trim(),
    };
    if (targetStoreIds.isEmpty) {
      try {
        final owned =
            await _restaurantsCol.where('ownerId', isEqualTo: uid).get();
        for (final doc in owned.docs) {
          targetStoreIds.add(doc.id);
        }
      } catch (_) {}
    }

    for (final storeId in targetStoreIds) {
      try {
        await _restaurantsCol.doc(storeId).update(fiscalPayload);
      } catch (_) {}
    }
  }

  @override
  Future<({String orderId, String deliveryCode})> createExternalDispatchOrder(
    DeliveryOrder order,
  ) async {
    final now = FieldValue.serverTimestamp();
    final rng = math.Random.secure();
    final code = order.hasDeliveryCode
        ? order.deliveryCode!.trim()
        : (1000 + rng.nextInt(9000)).toString();
    final trimmedPhone = order.customerPhone?.trim();

    final docRef = await _ordersCol.add({
      'customerId': order.customerId,
      'customerName': order.customerName.trim().isEmpty
          ? 'Cliente (Entrega Avulsa)'
          : order.customerName.trim(),
      'customerAddress': order.customerAddress.trim(),
      if (trimmedPhone != null && trimmedPhone.isNotEmpty)
        'customerPhone': trimmedPhone,
      'isExternalDispatch': true,
      'restaurantId': order.restaurantId,
      'restaurantName': order.restaurantName.trim(),
      'restaurantOwnerId': order.restaurantOwnerId,
      'items': order.items.map((item) => item.toMap()).toList(),
      'subtotal': order.subtotal,
      'deliveryFee': order.deliveryFee,
      'discount': order.discount,
      'total': order.total,
      'distanceKm': order.distanceKm,
      'customerPlatformFee': order.customerPlatformFee,
      'restaurantPlatformFee': order.restaurantPlatformFee,
      'courierPlatformFee': order.courierPlatformFee,
      'platformTotalRevenue': order.platformTotalRevenue,
      'restaurantNetPayout': order.restaurantNetPayout,
      'courierNetPayout': order.courierNetPayout,
      'couponCode': null,
      'paymentMethod': order.paymentMethod,
      'paymentStatus': order.paymentStatus,
      'paymentDetails': order.paymentDetails.trim(),
      'notes': order.notes.trim(),
      'countryCode': order.countryCode == 'PT' ? 'PT' : 'BR',
      'status': OrderStatus.readyForDelivery,
      'deliveryCode': code,
      'rejectionReason': null,
      'rating': null,
      'reviewComment': null,
      'destinationLat': ?order.destinationLat,
      'destinationLng': ?order.destinationLng,
      if (order.scheduledFor != null)
        'scheduledFor': Timestamp.fromDate(order.scheduledFor!),
      if (order.scheduledWindow != null &&
          order.scheduledWindow!.trim().isNotEmpty)
        'scheduledWindow': order.scheduledWindow!.trim(),
      if (order.isPlusOrder) 'isPlusOrder': true,
      'createdAt': now,
      'updatedAt': now,
    });
    return (orderId: docRef.id, deliveryCode: code);
  }

  @override
  Stream<List<DeliveryOrder>> streamCustomerOrders(String customerId) {
    return _ordersCol
        .where('customerId', isEqualTo: customerId)
        .snapshots()
        .map((snapshot) {
      final orders = snapshot.docs
          .map((doc) => DeliveryOrder.fromMap(doc.id, doc.data()))
          .toList();
      orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return orders;
    });
  }

  @override
  Stream<List<DeliveryOrder>> streamRestaurantOwnerOrders(
    String restaurantOwnerId,
  ) {
    return _ordersCol
        .where('restaurantOwnerId', isEqualTo: restaurantOwnerId)
        .snapshots()
        .map((snapshot) {
      final orders = snapshot.docs
          .map((doc) => DeliveryOrder.fromMap(doc.id, doc.data()))
          .toList();
      orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return orders;
    });
  }

  @override
  Stream<DeliveryOrder?> streamOrder(String orderId) {
    return _ordersCol.doc(orderId).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) return null;
      return DeliveryOrder.fromMap(doc.id, data);
    });
  }

  @override
  Future<void> cancelOrderByCustomer(
    String orderId, {
    required String currentPaymentStatus,
  }) async {
    final nextPaymentStatus =
        currentPaymentStatus == 'pago' ? 'reembolso_pendente' : currentPaymentStatus;
    await _ordersCol.doc(orderId).update({
      'status': OrderStatus.cancelled,
      'paymentStatus': nextPaymentStatus,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static String generateDeliveryCode() {
    final value = 1000 + math.Random.secure().nextInt(9000);
    return value.toString();
  }

  @override
  Future<void> updateOrderStatusByRestaurant(
    String orderId, {
    required String nextStatus,
    String? rejectionReason,
    String? nextPaymentStatus,
  }) async {
    final payload = <String, dynamic>{
      'status': nextStatus,
      'rejectionReason': ?rejectionReason,
      'paymentStatus': ?nextPaymentStatus,
      if (nextStatus == OrderStatus.accepted)
        'deliveryCode': generateDeliveryCode(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    await _ordersCol.doc(orderId).update(payload);
  }

  @override
  Future<void> rateOrder(
    String orderId, {
    required double rating,
    double? courierRating,
    double? courierTip,
    List<String> positiveTags = const [],
    List<String> negativeTags = const [],
    List<String> courierTags = const [],
    String? reviewComment,
  }) async {
    final now = FieldValue.serverTimestamp();
    final payload = <String, dynamic>{
      'rating': rating,
      'positiveTags': positiveTags.take(12).toList(),
      'negativeTags': negativeTags.take(12).toList(),
      'courierTags': courierTags.take(12).toList(),
      'reviewComment': reviewComment?.trim() ?? '',
      'ratedAt': now,
      'updatedAt': now,
    };
    if (courierRating != null) {
      payload['courierRating'] = courierRating;
    }
    if (courierTip != null && courierTip > 0) {
      payload['courierTip'] = courierTip;
    }
    await _ordersCol.doc(orderId).update(payload);
  }

  @override
  Stream<List<DeliveryOrder>> streamAvailableDeliveries() {
    return _ordersCol
        .where('status', isEqualTo: OrderStatus.readyForDelivery)
        .snapshots()
        .map((snapshot) {
      final orders = snapshot.docs
          .map((doc) => DeliveryOrder.fromMap(doc.id, doc.data()))
          .where((o) => !o.hasCourier)
          .toList();
      orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return orders;
    });
  }

  @override
  Stream<List<DeliveryOrder>> streamCourierOrders(String courierId) {
    return _ordersCol
        .where('courierId', isEqualTo: courierId)
        .snapshots()
        .map((snapshot) {
      final orders = snapshot.docs
          .map((doc) => DeliveryOrder.fromMap(doc.id, doc.data()))
          .toList();
      orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return orders;
    });
  }

  @override
  Future<void> acceptDeliveryByMotoboy(
    String orderId, {
    required String courierId,
    required String courierName,
    required String courierVehicle,
    double? courierLat,
    double? courierLng,
  }) async {
    final result = await AppServices.backend.acceptDelivery({
      'orderId': orderId, 'courierVehicle': courierVehicle,
      'courierLat': courierLat, 'courierLng': courierLng,
    });
    if (result?['ok'] != true) throw StateError('delivery_unavailable');
  }

  @override
  Future<void> markPickedUp(String orderId) async {
    await _ordersCol.doc(orderId).update({
      'pickedUpAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> updateMotoboyLocation(
    String orderId, {
    required double latitude,
    required double longitude,
  }) async {
    final now = FieldValue.serverTimestamp();
    await _ordersCol.doc(orderId).update({
      'courierLat': latitude,
      'courierLng': longitude,
      'courierUpdatedAt': now,
      'updatedAt': now,
    });
  }

  @override
  Future<void> completeDeliveryByMotoboy(
    String orderId, {
    required String currentPaymentStatus,
    String? confirmationCode,
    String? deliveryProofImage,
  }) async {
    final normalizedCode = confirmationCode?.trim();
    final proof = deliveryProofImage?.trim();
    await _ordersCol.doc(orderId).update({
      'status': OrderStatus.delivered,
      if (currentPaymentStatus == 'pendente_entrega') 'paymentStatus': 'pago',
      if (normalizedCode != null && normalizedCode.isNotEmpty)
        'deliveryCodeConfirmed': normalizedCode,
      if (proof != null && proof.isNotEmpty) 'deliveryProofImage': proof,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<OrderMessage>> streamOrderMessages(
    String orderId, {
    String? channel,
  }) {
    final col = _ordersCol.doc(orderId).collection('messages');
    final Query<Map<String, dynamic>> query = channel == 'motoboy'
        ? col.where('channel', isEqualTo: 'motoboy')
        : col;
    return query.snapshots().map((snapshot) {
      final messages = snapshot.docs
          .map((doc) => OrderMessage.fromMap(doc.id, doc.data()))
          .where((m) => channel == null || m.channel == channel)
          .toList();
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return messages;
    });
  }

  @override
  Future<void> sendOrderMessage(
    String orderId, {
    required String senderId,
    required String senderName,
    required String senderRole,
    required String text,
    String channel = 'loja',
  }) async {
    await _ordersCol.doc(orderId).collection('messages').add({
      'senderId': senderId,
      'senderName': senderName.trim().isEmpty ? 'Usuário' : senderName.trim(),
      'senderRole': senderRole,
      'channel': channel == 'motoboy' ? 'motoboy' : 'loja',
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<RestaurantModel>> streamAllRestaurants() {
    return _restaurantsCol.snapshots().map((snapshot) {
      final items = snapshot.docs
          .map((doc) => RestaurantModel.fromMap(doc.id, doc.data()))
          .toList();
      items.sort(
        (a, b) => (b.createdAt ?? DateTime(2000))
            .compareTo(a.createdAt ?? DateTime(2000)),
      );
      return items;
    });
  }

  @override
  Stream<List<RestaurantModel>> streamOwnerRestaurants(String ownerId) {
    return _restaurantsCol
        .where('ownerId', isEqualTo: ownerId)
        .snapshots()
        .map((snapshot) {
      final items = snapshot.docs
          .map((doc) => RestaurantModel.fromMap(doc.id, doc.data()))
          .toList();
      items.sort(
        (a, b) => (b.createdAt ?? DateTime(2000))
            .compareTo(a.createdAt ?? DateTime(2000)),
      );
      return items;
    });
  }

  @override
  Future<String> createRestaurant(RestaurantModel restaurant) async {
    final now = FieldValue.serverTimestamp();
    final docRef = await _restaurantsCol.add({
      'ownerId': restaurant.ownerId,
      'name': restaurant.name.trim(),
      'category': restaurant.category,
      'description': restaurant.description.trim(),
      'address': restaurant.address.trim(),
      'deliveryTime': restaurant.deliveryTime.trim(),
      'deliveryFee': 0.0,
      'distance': restaurant.distance.trim(),
      'promoTag': restaurant.promoTag.trim(),
      'rating': restaurant.rating,
      'logoUrl': restaurant.logoUrl?.trim() ?? '',
      'latitude': ?restaurant.latitude,
      'longitude': ?restaurant.longitude,
      'isOpen': restaurant.isOpen,
      'openingHours': restaurant.openingHours.trim(),
      'autoScheduleEnabled': restaurant.autoScheduleEnabled,
      'weeklySchedule': {
        for (final entry in restaurant.weeklySchedule.entries)
          entry.key: entry.value.toMap(),
      },
      'cashbackPercent': restaurant.cashbackPercent,
      'countryCode': restaurant.countryCode == 'PT' ? 'PT' : 'BR',
      'taxId': ?restaurant.taxId,
      'legalName': ?restaurant.legalName,
      'taxRegime': ?restaurant.taxRegime,
      'stateRegistration': ?restaurant.stateRegistration,
      'createdAt': now,
      'updatedAt': now,
    });
    return docRef.id;
  }

  @override
  Future<void> updateRestaurant(RestaurantModel restaurant) async {
    await _restaurantsCol.doc(restaurant.id).update({
      'name': restaurant.name.trim(),
      'category': restaurant.category,
      'description': restaurant.description.trim(),
      'address': restaurant.address.trim(),
      'deliveryTime': restaurant.deliveryTime.trim(),
      'deliveryFee': 0.0,
      'distance': restaurant.distance.trim(),
      'promoTag': restaurant.promoTag.trim(),
      'rating': restaurant.rating,
      'logoUrl': restaurant.logoUrl?.trim() ?? '',
      'latitude': restaurant.latitude,
      'longitude': restaurant.longitude,
      'isOpen': restaurant.isOpen,
      'openingHours': restaurant.openingHours.trim(),
      'autoScheduleEnabled': restaurant.autoScheduleEnabled,
      'weeklySchedule': {
        for (final entry in restaurant.weeklySchedule.entries)
          entry.key: entry.value.toMap(),
      },
      'cashbackPercent': restaurant.cashbackPercent,
      'countryCode': restaurant.countryCode == 'PT' ? 'PT' : 'BR',
      if (restaurant.taxId != null) 'taxId': restaurant.taxId!.trim(),
      if (restaurant.legalName != null)
        'legalName': restaurant.legalName!.trim(),
      if (restaurant.taxRegime != null)
        'taxRegime': restaurant.taxRegime!.trim(),
      if (restaurant.stateRegistration != null)
        'stateRegistration': restaurant.stateRegistration!.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> setRestaurantOpenStatus(
    String restaurantId,
    bool isOpen, {
    bool useManualHours = false,
  }) async {
    await _restaurantsCol.doc(restaurantId).update({
      'isOpen': isOpen,
      if (isOpen && useManualHours) 'autoScheduleEnabled': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteRestaurant(String restaurantId) async {
    final dishesSnapshot = await _dishesCol
        .where('restaurantId', isEqualTo: restaurantId)
        .get();
    final batch = _db.batch();
    for (final doc in dishesSnapshot.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_restaurantsCol.doc(restaurantId));
    await batch.commit();
  }

  @override
  Stream<List<DishModel>> streamAllDishes() {
    return _dishesCol.snapshots().map((snapshot) {
      final items = snapshot.docs
          .map((doc) => DishModel.fromMap(doc.id, doc.data()))
          .toList();
      items.sort(
        (a, b) => (b.createdAt ?? DateTime(2000))
            .compareTo(a.createdAt ?? DateTime(2000)),
      );
      return items;
    });
  }

  @override
  Stream<List<DishModel>> streamRestaurantDishes(String restaurantId) {
    return _dishesCol
        .where('restaurantId', isEqualTo: restaurantId)
        .snapshots()
        .map((snapshot) {
      final items = snapshot.docs
          .map((doc) => DishModel.fromMap(doc.id, doc.data()))
          .toList();
      items.sort(
        (a, b) => (b.createdAt ?? DateTime(2000))
            .compareTo(a.createdAt ?? DateTime(2000)),
      );
      return items;
    });
  }

  @override
  Future<String> createDish(DishModel dish) async {
    final now = FieldValue.serverTimestamp();
    final docRef = await _dishesCol.add({
      'ownerId': dish.ownerId,
      'restaurantId': dish.restaurantId,
      'restaurantName': dish.restaurantName.trim(),
      'name': dish.name.trim(),
      'description': dish.description.trim(),
      'category': dish.category,
      'price': dish.price,
      if (dish.originalPrice != null && dish.originalPrice! > 0)
        'originalPrice': dish.originalPrice,
      'isFlashDeal': dish.isFlashDeal,
      'prepTime': dish.prepTime.trim(),
      'rating': dish.rating,
      'imageUrl': dish.imageUrl?.trim() ?? '',
      'available': dish.available,
      'options': dish.options.map((o) => o.toMap()).toList(),
      'optionGroups': dish.optionGroups.map((g) => g.toMap()).toList(),
      'stockQuantity': dish.stockQuantity,
      'saleWindow': dish.saleWindow,
      'createdAt': now,
      'updatedAt': now,
    });
    return docRef.id;
  }

  @override
  Future<void> updateDish(DishModel dish) async {
    await _dishesCol.doc(dish.id).update({
      'restaurantName': dish.restaurantName.trim(),
      'name': dish.name.trim(),
      'description': dish.description.trim(),
      'category': dish.category,
      'price': dish.price,
      'originalPrice': dish.originalPrice,
      'isFlashDeal': dish.isFlashDeal,
      'prepTime': dish.prepTime.trim(),
      'rating': dish.rating,
      'imageUrl': dish.imageUrl?.trim() ?? '',
      'available': dish.available,
      'options': dish.options.map((o) => o.toMap()).toList(),
      'optionGroups': dish.optionGroups.map((g) => g.toMap()).toList(),
      'stockQuantity': dish.stockQuantity,
      'saleWindow': dish.saleWindow,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> setSectionWindow(List<String> dishIds, String? window) async {
    final batch = _db.batch();
    for (final id in dishIds) {
      batch.update(_dishesCol.doc(id), {
        'saleWindow': window,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  @override
  Future<void> setDishAvailability(String dishId, bool available) async {
    await _dishesCol.doc(dishId).update({
      'available': available,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteDish(String dishId) async {
    await _dishesCol.doc(dishId).delete();
  }

  @override
  Future<String> createSupportTicket(SupportTicket ticket) async {
    final now = FieldValue.serverTimestamp();
    final trimmedOrderId = ticket.orderId?.trim();
    final docRef = await _supportCol.add({
      'userId': ticket.userId,
      'userName':
          ticket.userName.trim().isEmpty ? 'Cliente' : ticket.userName.trim(),
      'userEmail': ticket.userEmail.trim(),
      'userRole': ticket.userRole,
      if (trimmedOrderId != null && trimmedOrderId.isNotEmpty)
        'orderId': trimmedOrderId,
      if (ticket.photo != null) 'photo': ticket.photo,
      'category': ticket.category.trim(),
      'subject': ticket.subject.trim(),
      'description': ticket.description.trim(),
      'status': SupportStatus.open,
      'adminReply': null,
      'createdAt': now,
      'updatedAt': now,
    });

    // Registra a descrição inicial também como primeira mensagem do chat SAC
    await docRef.collection('messages').add({
      'senderId': ticket.userId,
      'senderName':
          ticket.userName.trim().isEmpty ? 'Cliente' : ticket.userName.trim(),
      'senderRole': 'usuario',
      'text': ticket.description.trim(),
      'createdAt': now,
    });
    return docRef.id;
  }

  @override
  Stream<List<SupportTicket>> streamUserSupportTickets(String userId) {
    return _supportCol
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final items = snapshot.docs
          .map((doc) => SupportTicket.fromMap(doc.id, doc.data()))
          .toList();
      items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return items;
    });
  }

  @override
  Stream<List<SupportMessage>> streamSupportMessages(String ticketId) {
    return _supportCol
        .doc(ticketId)
        .collection('messages')
        .snapshots()
        .map((snapshot) {
      final messages = snapshot.docs
          .map((doc) => SupportMessage.fromMap(doc.id, doc.data()))
          .toList();
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return messages;
    });
  }

  @override
  Future<void> sendSupportMessage(
    String ticketId, {
    required String senderId,
    required String senderName,
    required String senderRole,
    required String text,
  }) async {
    final now = FieldValue.serverTimestamp();
    await _supportCol.doc(ticketId).collection('messages').add({
      'senderId': senderId,
      'senderName': senderName.trim().isEmpty ? 'Usuário' : senderName.trim(),
      'senderRole': senderRole,
      'text': text.trim(),
      'createdAt': now,
    });
    await _supportCol.doc(ticketId).update({'updatedAt': now});
  }

  @override
  Stream<PlatformConfig> streamPlatformConfig() {
    return _platformConfigDoc.snapshots().map((snapshot) {
      final data = snapshot.data();
      if (!snapshot.exists || data == null) {
        return PlatformConfig.defaults;
      }
      return PlatformConfig.fromMap(data);
    });
  }

  @override
  Stream<List<CouponModel>> streamStoreCoupons(String restaurantId) =>
      _couponsCol.where('restaurantId', isEqualTo: restaurantId).snapshots().map((snapshot) =>
        snapshot.docs.map((d) => CouponModel.fromMap(d.id, d.data())).toList());

  @override
  Future<void> createStoreCoupon(RestaurantModel store, String code, String type, double value,
      double minimum, int maxUses) async {
    final now = FieldValue.serverTimestamp();
    await _couponsCol.add({
      'restaurantId': store.id, 'ownerId': store.ownerId, 'fundedBy': 'restaurante',
      'code': code, 'type': type, 'value': value, 'minOrderValue': minimum,
      'maxUses': maxUses, 'usedCount': 0, 'active': true, 'createdAt': now, 'updatedAt': now,
    });
  }

  @override
  Future<void> setStoreCouponActive(String id, bool active) => _couponsCol.doc(id).update({
    'active': active, 'updatedAt': FieldValue.serverTimestamp(),
  });

  @override
  Future<void> replyToReview(String id, String reply) =>
      _ordersCol.doc(id).update({'restaurantReply': reply.trim()});

  @override
  Stream<List<CouponModel>> streamActiveCoupons() {
    return _couponsCol
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      final coupons = snapshot.docs
          .map((doc) => CouponModel.fromMap(doc.id, doc.data()))
          .where((c) => c.isUsable)
          .toList();
      coupons.sort((a, b) => a.code.compareTo(b.code));
      return coupons;
    });
  }

  @override
  Stream<List<AnnouncementModel>> streamActiveAnnouncements(String role) {
    return _announcementsCol
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
      final items = snapshot.docs
          .map((doc) => AnnouncementModel.fromMap(doc.id, doc.data()))
          .where((a) => a.appliesToRole(role))
          .toList();
      items.sort((a, b) {
        final da = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da);
      });
      return items;
    });
  }

  @override
  Stream<List<PayoutModel>> streamUserPayouts(String uid) {
    return _payoutsCol
        .where('recipientId', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      final items = snapshot.docs
          .map((doc) => PayoutModel.fromMap(doc.id, doc.data()))
          .toList();
      items.sort((a, b) {
        final da = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final db = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return db.compareTo(da);
      });
      return items;
    });
  }

  DocumentReference<Map<String, dynamic>> _courierKycDoc(String uid) =>
      _userDoc(uid).collection('kyc').doc('documents');

  @override
  Future<void> submitCourierKycDocuments(
    String uid,
    CourierKycDocuments documents,
  ) async {
    final now = FieldValue.serverTimestamp();
    final kycPayload = <String, dynamic>{
      'uid': uid,
      'countryCode': documents.countryCode == 'PT' ? 'PT' : 'BR',
      'fullName': documents.fullName.trim(),
      'nationalTaxId': documents.nationalTaxId.trim(),
      'identityDocNumber': (documents.identityDocNumber ?? '').trim(),
      'driverLicenseNumber': documents.driverLicenseNumber.trim(),
      'driverLicenseCategory': documents.driverLicenseCategory.trim(),
      'driverLicenseExpiry': documents.driverLicenseExpiry.trim(),
      'vehiclePlate': (documents.vehiclePlate ?? '').trim(),
      'cnhFrontImage': documents.cnhFrontImage,
      'cnhBackOrRgImage': documents.cnhBackOrRgImage,
      'selfieWithDocImage': documents.selfieWithDocImage,
      'vehicleDocImage': documents.vehicleDocImage,
      'lgpdConsent': documents.lgpdConsent,
      'submittedAt': now,
      'updatedAt': now,
    };

    await _courierKycDoc(uid).set(kycPayload);
    await _userDoc(uid).set(
      {
        'documentsStatus': CourierKycStatus.underReview,
        'documentsRejectionReason': '',
        'cnhExpiryDate': documents.driverLicenseExpiry.trim(),
        'documentsSubmittedAt': now,
        'updatedAt': now,
      },
      SetOptions(merge: true),
    );
  }

  @override
  Future<CourierKycDocuments?> getCourierKycDocuments(String uid) async {
    final snap = await _courierKycDoc(uid).get();
    final data = snap.data();
    if (!snap.exists || data == null) return null;
    return CourierKycDocuments.fromMap(uid, data);
  }

  @override
  Stream<CourierKycDocuments?> streamCourierKycDocuments(String uid) {
    return _courierKycDoc(uid).snapshots().map((snap) {
      final data = snap.data();
      if (!snap.exists || data == null) return null;
      return CourierKycDocuments.fromMap(uid, data);
    });
  }
}

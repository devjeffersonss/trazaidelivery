import 'dart:async';
import 'dart:convert';

import 'package:image/image.dart' as img;
import 'package:app/widgets/app_image.dart';
import 'package:app/widgets/partner_wallet_card.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/main.dart';
import 'package:app/app_settings_page.dart';
import 'package:app/checkout_page.dart';
import 'package:app/services/backend_api_service.dart';
import 'package:app/stripe_payment_page.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:app/homePage.dart';
import 'package:app/restaurant_shell_page.dart';
import 'package:app/motoboy_shell_page.dart';
import 'package:app/restaurants_portal_page.dart';
import 'package:app/order_receipt_page.dart';
import 'package:app/order_tracking_page.dart';
import 'package:app/terms_of_use_page.dart';
import 'package:app/models/delivery_address.dart';
import 'package:app/services/i18n_service.dart';
import 'package:app/services/region_service.dart';
import 'package:app/services/theme_service.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:app/models/catalog_models.dart';
import 'package:app/services/app_services.dart';
import 'package:app/services/auth_service.dart';
import 'package:app/services/firestore_service.dart';
import 'package:app/services/image_picker_service.dart';
import 'package:app/services/location_service.dart';
import 'package:app/services/navigation_service.dart';
import 'package:app/services/order_sound_service.dart';
import 'package:app/services/pricing_service.dart';
import 'package:app/services/push_notification_service.dart';
import 'package:app/services/receipt_service.dart';
import 'package:app/services/routing_service.dart';
import 'package:app/theme/app_motion.dart';

class _CashBackend extends FirebaseBackendApiService {
  _CashBackend(this.store);
  final _FakeFirestoreService store;

  @override
  Future<Map<String, dynamic>?> storeMenu(Map<String, dynamic> data) async => {
    'deliveryFee': 2.5, 'popular': ['menu-cafe'], 'stars': [0, 0, 0, 0, 2],
  };

  @override
  Future<Map<String, dynamic>> stripeCheckout(Map<String, dynamic> data) async {
    if (data['action'] == 'wallet') return {'cards': const []};
    expect(data['paymentMethod'], PaymentMethod.cash);
    final restaurant = store._restaurants.firstWhere((r) => r.id == data['restaurantId']);
    final items = (data['items'] as List).map((row) {
      final dish = store._dishes.firstWhere((item) => item.id == row['dishId']);
      return {...dishToOrder(dish, row['quantity'] as int)};
    }).toList();
    final order = DeliveryOrder.fromMap('', {
      ...data,
      'items': items,
      'subtotal': items.fold<double>(0, (v, row) =>
        v + (row['unitPrice'] as double) * (row['quantity'] as int)),
      'restaurantOwnerId': restaurant.ownerId,
      'restaurantName': restaurant.name,
      'customerId': AppServices.auth.currentUser!.uid,
      'paymentStatus': 'pendente_entrega',
      'total': (data['amountCents'] as int) / 100,
    });
    return {'state': 'placed', 'id': await store.createOrder(order)};
  }

  Map<String, dynamic> dishToOrder(DishModel dish, int quantity) => OrderLineItem(
    dishId: dish.id, name: dish.name, restaurantName: dish.restaurantName,
    unitPrice: dish.price, quantity: quantity,
  ).toMap();
}

class _CheckoutBackend extends FirebaseBackendApiService {
  _CheckoutBackend({this.handler});
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic> data, int count)? handler;
  final calls = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>?> stripeCheckout(Map<String, dynamic> data) async {
    calls.add(data);
    if (handler != null) return handler!(data, calls.length);
    return {'state': calls.length == 1 ? 'pending' : 'paid', 'id': 'order-1'};
  }
}

class _FakeAuthService implements AuthService {
  AuthUser? _user;
  final Map<String, AuthUser> _accountsByEmail = {};
  int _counter = 0;

  @override
  AuthUser? get currentUser => _user;

  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    final existing = _accountsByEmail[normalized];
    if (existing != null) {
      _user = existing;
      return existing;
    }
    _counter++;
    final created = AuthUser(
      uid: 'uid-$_counter',
      displayName: 'Usuário $_counter',
      email: normalized,
    );
    _accountsByEmail[normalized] = created;
    _user = created;
    return created;
  }

  @override
  Future<AuthUser> registerWithEmailAndPassword({
    required String name,
    required String email,
    required String password,
  }) async {
    _counter++;
    final normalized = email.trim().toLowerCase();
    final created = AuthUser(
      uid: 'uid-$_counter',
      displayName: name.trim(),
      email: normalized,
    );
    _accountsByEmail[normalized] = created;
    _user = created;
    return created;
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    _user = const AuthUser(
      uid: 'uid-google',
      displayName: 'Google User',
      email: 'google@saborja.com',
    );
    return _user!;
  }

  @override
  Future<AuthUser> signInWithApple() async {
    _user = const AuthUser(
      uid: 'uid-apple',
      displayName: 'Apple User',
      email: 'apple@saborja.com',
    );
    return _user!;
  }

  @override
  Future<AuthUser> signInAnonymously() async {
    _user = const AuthUser(
      uid: 'uid-guest',
      displayName: 'Visitante',
      isAnonymous: true,
    );
    return _user!;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    _user = null;
  }
}

class _FakeFirestoreService implements FirestoreService {
  final Map<String, UserProfile> _profiles = {};
  final Map<String, CourierKycDocuments> _kycDocs = {};
  final List<DeliveryOrder> _orders = [];
  final transfers = <PayoutModel>[];
  final withdrawals = <PayoutRequest>[];
  final Map<String, List<OrderMessage>> _messages = {};
  final List<RestaurantModel> _restaurants = [];
  bool failStoreUpdate = false;
  final List<DishModel> _dishes = [];
  final List<SupportTicket> _supportTickets = [];
  final Map<String, List<SupportMessage>> _supportMessages = {};

  final StreamController<List<DeliveryOrder>> _ordersController =
      StreamController<List<DeliveryOrder>>.broadcast();
  final StreamController<List<OrderMessage>> _messagesController =
      StreamController<List<OrderMessage>>.broadcast();
  final StreamController<List<RestaurantModel>> _restaurantsController =
      StreamController<List<RestaurantModel>>.broadcast();
  final StreamController<List<DishModel>> _dishesController =
      StreamController<List<DishModel>>.broadcast();
  final StreamController<String> _profilesController =
      StreamController<String>.broadcast();
  final StreamController<String> _kycController =
      StreamController<String>.broadcast();
  final StreamController<List<SupportTicket>> _supportTicketsController =
      StreamController<List<SupportTicket>>.broadcast();
  final StreamController<List<SupportMessage>> _supportMessagesController =
      StreamController<List<SupportMessage>>.broadcast();

  void _emitOrders() =>
      _ordersController.add(List<DeliveryOrder>.from(_orders));
  void _emitRestaurants() =>
      _restaurantsController.add(List<RestaurantModel>.from(_restaurants));
  void _emitDishes() => _dishesController.add(List<DishModel>.from(_dishes));

  void adminApproveUser(
    String uid, {
    String status = 'aprovado',
    String? reason,
  }) {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: current.uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      accountType: current.accountType,
      approvalStatus: status,
      approvalReason: reason,
      isAnonymous: current.isAnonymous,
    );
    _profilesController.add(uid);
  }

  void adminModerateRestaurant(
    String restaurantId, {
    required String status,
    String? reason,
  }) {
    final idx = _restaurants.indexWhere((r) => r.id == restaurantId);
    if (idx < 0) return;
    final current = _restaurants[idx];
    _restaurants[idx] = RestaurantModel(
      id: current.id,
      ownerId: current.ownerId,
      name: current.name,
      category: current.category,
      description: current.description,
      address: current.address,
      deliveryTime: current.deliveryTime,
      deliveryFee: current.deliveryFee,
      distance: current.distance,
      promoTag: current.promoTag,
      rating: current.rating,
      logoUrl: current.logoUrl,
      latitude: current.latitude,
      longitude: current.longitude,
      countryCode: current.countryCode,
      isOpen: current.isOpen,
      openingHours: current.openingHours,
      autoScheduleEnabled: current.autoScheduleEnabled,
      weeklySchedule: current.weeklySchedule,
      cashbackPercent: current.cashbackPercent,
      taxId: current.taxId,
      legalName: current.legalName,
      taxRegime: current.taxRegime,
      stateRegistration: current.stateRegistration,
      approvalStatus: status,
      approvalReason: reason,
      createdAt: current.createdAt,
      isCustom: current.isCustom,
    );
    _emitRestaurants();
  }

  @override
  Future<void> upsertUserProfile(
    UserProfile profile, {
    bool isNew = false,
  }) async {
    _profiles[profile.uid] = profile;
    _profilesController.add(profile.uid);
  }

  @override
  Future<UserProfile?> getUserProfile(String uid) async => _profiles[uid];

  @override
  Stream<UserProfile?> streamUserProfile(String uid) async* {
    yield _profiles[uid];
    yield* _profilesController.stream
        .where((changedUid) => changedUid == uid)
        .map((_) => _profiles[uid]);
  }

  @override
  Future<void> updateSelectedAddress(
    String uid, {
    required String selectedAddress,
    required List<DeliveryAddress> savedAddresses,
    required String countryCode,
  }) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: selectedAddress,
      savedAddresses: savedAddresses,
      countryCode: countryCode,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      accountType: current.accountType,
      isAnonymous: current.isAnonymous,
    );
  }

  @override
  Future<void> submitCourierKycDocuments(
    String uid,
    CourierKycDocuments documents,
  ) async {
    _kycDocs[uid] = CourierKycDocuments(
      uid: uid,
      countryCode: documents.countryCode,
      fullName: documents.fullName,
      nationalTaxId: documents.nationalTaxId,
      identityDocNumber: documents.identityDocNumber,
      driverLicenseNumber: documents.driverLicenseNumber,
      driverLicenseCategory: documents.driverLicenseCategory,
      driverLicenseExpiry: documents.driverLicenseExpiry,
      vehiclePlate: documents.vehiclePlate,
      cnhFrontImage: documents.cnhFrontImage,
      cnhBackOrRgImage: documents.cnhBackOrRgImage,
      selfieWithDocImage: documents.selfieWithDocImage,
      vehicleDocImage: documents.vehicleDocImage,
      lgpdConsent: documents.lgpdConsent,
      submittedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _kycController.add(uid);

    final current = _profiles[uid];
    if (current != null) {
      _profiles[uid] = UserProfile(
        uid: current.uid,
        name: current.name,
        email: current.email,
        phone: current.phone,
        selectedAddress: current.selectedAddress,
        savedAddresses: current.savedAddresses,
        favoriteRestaurantIds: current.favoriteRestaurantIds,
        photoUrl: current.photoUrl,
        vehicle: current.vehicle,
        vehiclePlate: current.vehiclePlate,
        pixKey: current.pixKey,
        fcmToken: current.fcmToken,
        isOnline: current.isOnline,
        countryCode: current.countryCode,
        taxId: current.taxId,
        legalName: current.legalName,
        taxRegime: current.taxRegime,
        stateRegistration: current.stateRegistration,
        accountType: current.accountType,
        approvalStatus: current.approvalStatus,
        approvalReason: current.approvalReason,
        documentsStatus: CourierKycStatus.underReview,
        documentsRejectionReason: '',
        cnhExpiryDate: documents.driverLicenseExpiry,
        documentsSubmittedAt: DateTime.now(),
        isAnonymous: current.isAnonymous,
      );
      _profilesController.add(uid);
    }
  }

  @override
  Future<CourierKycDocuments?> getCourierKycDocuments(String uid) async =>
      _kycDocs[uid];

  @override
  Stream<CourierKycDocuments?> streamCourierKycDocuments(String uid) async* {
    yield _kycDocs[uid];
    await for (final changedUid in _kycController.stream) {
      if (changedUid == uid) yield _kycDocs[uid];
    }
  }

  void adminReviewCourierKyc(
    String uid, {
    required String documentsStatus,
    String? reason,
    String? approvalStatus,
  }) {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: current.uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      pixKey: current.pixKey,
      fcmToken: current.fcmToken,
      isOnline: documentsStatus == CourierKycStatus.rejected
          ? false
          : current.isOnline,
      countryCode: current.countryCode,
      taxId: current.taxId,
      legalName: current.legalName,
      taxRegime: current.taxRegime,
      stateRegistration: current.stateRegistration,
      accountType: current.accountType,
      approvalStatus: approvalStatus ?? current.approvalStatus,
      approvalReason: reason ?? current.approvalReason,
      documentsStatus: documentsStatus,
      documentsRejectionReason: reason,
      cnhExpiryDate: current.cnhExpiryDate,
      documentsSubmittedAt: current.documentsSubmittedAt,
      isAnonymous: current.isAnonymous,
    );
    _profilesController.add(uid);
  }

  @override
  Future<void> updateUserCountryCode(String uid, String countryCode) async {
    final current = _profiles[uid];
    if (current == null) return;
    await updateSelectedAddress(uid, selectedAddress: current.selectedAddress,
        savedAddresses: current.savedAddresses, countryCode: countryCode);
  }

  @override
  Future<void> updateUserPreferences(
    String uid, {
    String? preferredLanguage,
    String? themeMode,
  }) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: current.uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      pixKey: current.pixKey,
      fcmToken: current.fcmToken,
      isOnline: current.isOnline,
      countryCode: current.countryCode,
      taxId: current.taxId,
      legalName: current.legalName,
      taxRegime: current.taxRegime,
      stateRegistration: current.stateRegistration,
      accountType: current.accountType,
      approvalStatus: current.approvalStatus,
      approvalReason: current.approvalReason,
      documentsStatus: current.documentsStatus,
      documentsRejectionReason: current.documentsRejectionReason,
      cnhExpiryDate: current.cnhExpiryDate,
      documentsSubmittedAt: current.documentsSubmittedAt,
      lastLat: current.lastLat,
      lastLng: current.lastLng,
      lastLocationAt: current.lastLocationAt,
      isPlusMember: current.isPlusMember,
      plusExpiresAt: current.plusExpiresAt,
      referralCode: current.referralCode,
      referredByCode: current.referredByCode,
      referralBonusBalance: current.referralBonusBalance,
      preferredLanguage: preferredLanguage ?? current.preferredLanguage,
      themeMode: themeMode ?? current.themeMode,
      isAnonymous: current.isAnonymous,
    );
    _profilesController.add(uid);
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
    final current = _profiles[uid];
    if (current != null) {
      _profiles[uid] = UserProfile(
        uid: current.uid,
        name: current.name,
        email: current.email,
        phone: current.phone,
        selectedAddress: current.selectedAddress,
        savedAddresses: current.savedAddresses,
        favoriteRestaurantIds: current.favoriteRestaurantIds,
        photoUrl: current.photoUrl,
        vehicle: current.vehicle,
        vehiclePlate: current.vehiclePlate,
        pixKey: current.pixKey,
        fcmToken: current.fcmToken,
        isOnline: current.isOnline,
        countryCode: current.countryCode,
        taxId: taxId,
        legalName: legalName,
        taxRegime: taxRegime,
        stateRegistration: stateRegistration,
        accountType: current.accountType,
        approvalStatus: current.approvalStatus,
        approvalReason: current.approvalReason,
        isAnonymous: current.isAnonymous,
      );
      _profilesController.add(uid);
    }
    for (final storeId in restaurantIds) {
      final idx = _restaurants.indexWhere((r) => r.id == storeId);
      if (idx == -1) continue;
      final r = _restaurants[idx];
      _restaurants[idx] = RestaurantModel(
        id: r.id,
        ownerId: r.ownerId,
        name: r.name,
        category: r.category,
        description: r.description,
        address: r.address,
        deliveryTime: r.deliveryTime,
        deliveryFee: r.deliveryFee,
        distance: r.distance,
        promoTag: r.promoTag,
        rating: r.rating,
        logoUrl: r.logoUrl,
        latitude: r.latitude,
        longitude: r.longitude,
        isOpen: r.isOpen,
        openingHours: r.openingHours,
        autoScheduleEnabled: r.autoScheduleEnabled,
        weeklySchedule: r.weeklySchedule,
        cashbackPercent: r.cashbackPercent,
        countryCode: r.countryCode,
        taxId: taxId,
        legalName: legalName,
        taxRegime: taxRegime,
        stateRegistration: stateRegistration,
        approvalStatus: r.approvalStatus,
        approvalReason: r.approvalReason,
        createdAt: r.createdAt,
      );
    }
    _emitRestaurants();
  }

  @override
  Future<void> updateFavorites(
    String uid,
    List<String> favoriteRestaurantIds,
  ) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      accountType: current.accountType,
      isAnonymous: current.isAnonymous,
    );
  }

  @override
  Future<void> updateUserPhoto(String uid, String? photoUrl) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      pixKey: current.pixKey,
      fcmToken: current.fcmToken,
      accountType: current.accountType,
      approvalStatus: current.approvalStatus,
      approvalReason: current.approvalReason,
      isAnonymous: current.isAnonymous,
    );
  }

  @override
  Future<void> updateUserPixKey(String uid, String pixKey) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      pixKey: pixKey,
      fcmToken: current.fcmToken,
      accountType: current.accountType,
      approvalStatus: current.approvalStatus,
      approvalReason: current.approvalReason,
      isAnonymous: current.isAnonymous,
    );
  }

  @override
  Future<void> updateUserFcmToken(
    String uid,
    String fcmToken, {
    String? platform,
  }) async {}

  @override
  Stream<List<PayoutRequest>> streamUserPayoutRequests(String uid) =>
      Stream.value(withdrawals.where((p) => p.requesterUid == uid).toList());

  @override
  Future<void> updateCourierOnlineStatus(String uid, bool isOnline) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: current.uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      pixKey: current.pixKey,
      fcmToken: current.fcmToken,
      isOnline: isOnline,
      countryCode: current.countryCode,
      accountType: current.accountType,
      approvalStatus: current.approvalStatus,
      approvalReason: current.approvalReason,
      documentsStatus: current.documentsStatus,
      documentsRejectionReason: current.documentsRejectionReason,
      cnhExpiryDate: current.cnhExpiryDate,
      lastLat: current.lastLat,
      lastLng: current.lastLng,
      lastLocationAt: current.lastLocationAt,
      isAnonymous: current.isAnonymous,
    );
  }

  @override
  Future<void> updateCourierLivePosition(
    String uid, {
    required double latitude,
    required double longitude,
  }) async {
    final current = _profiles[uid];
    if (current == null) return;
    _profiles[uid] = UserProfile(
      uid: current.uid,
      name: current.name,
      email: current.email,
      phone: current.phone,
      selectedAddress: current.selectedAddress,
      savedAddresses: current.savedAddresses,
      favoriteRestaurantIds: current.favoriteRestaurantIds,
      photoUrl: current.photoUrl,
      vehicle: current.vehicle,
      vehiclePlate: current.vehiclePlate,
      pixKey: current.pixKey,
      fcmToken: current.fcmToken,
      isOnline: current.isOnline,
      countryCode: current.countryCode,
      accountType: current.accountType,
      approvalStatus: current.approvalStatus,
      approvalReason: current.approvalReason,
      documentsStatus: current.documentsStatus,
      documentsRejectionReason: current.documentsRejectionReason,
      cnhExpiryDate: current.cnhExpiryDate,
      lastLat: latitude,
      lastLng: longitude,
      lastLocationAt: DateTime.now(),
      isAnonymous: current.isAnonymous,
    );
  }

  @override
  Future<void> declineDeliveryOffer(String orderId, String courierId) async {
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx == -1) return;
    final o = _orders[idx];
    final nextDeclined = {...o.declinedCourierIds, courierId}.toList();
    _orders[idx] = DeliveryOrder(
      id: o.id,
      customerId: o.customerId,
      customerName: o.customerName,
      customerAddress: o.customerAddress,
      restaurantId: o.restaurantId,
      restaurantName: o.restaurantName,
      restaurantOwnerId: o.restaurantOwnerId,
      items: o.items,
      subtotal: o.subtotal,
      deliveryFee: o.deliveryFee,
      discount: o.discount,
      total: o.total,
      distanceKm: o.distanceKm,
      customerPlatformFee: o.customerPlatformFee,
      restaurantPlatformFee: o.restaurantPlatformFee,
      courierPlatformFee: o.courierPlatformFee,
      platformTotalRevenue: o.platformTotalRevenue,
      restaurantNetPayout: o.restaurantNetPayout,
      courierNetPayout: o.courierNetPayout,
      courierTip: o.courierTip,
      cashbackEarned: o.cashbackEarned,
      cashbackUsed: o.cashbackUsed,
      declinedCourierIds: nextDeclined,
      readyAt: o.readyAt,
      paymentMethod: o.paymentMethod,
      paymentStatus: o.paymentStatus,
      paymentDetails: o.paymentDetails,
      status: o.status,
      countryCode: o.countryCode,
      createdAt: o.createdAt,
    );
    _emitOrders();
  }

  @override
  Future<void> updateDishStock(String dishId, int? stockQuantity) async {
    final idx = _dishes.indexWhere((d) => d.id == dishId);
    if (idx == -1) return;
    final d = _dishes[idx];
    _dishes[idx] = DishModel(
      id: d.id,
      ownerId: d.ownerId,
      restaurantId: d.restaurantId,
      restaurantName: d.restaurantName,
      name: d.name,
      description: d.description,
      category: d.category,
      price: d.price,
      prepTime: d.prepTime,
      rating: d.rating,
      imageUrl: d.imageUrl,
      available: stockQuantity == null ? d.available : stockQuantity > 0,
      options: d.options,
      optionGroups: d.optionGroups,
      stockQuantity: stockQuantity,
      createdAt: d.createdAt,
    );
    _emitDishes();
  }

  @override
  Future<({String orderId, String deliveryCode})> createExternalDispatchOrder(
    DeliveryOrder order,
  ) async {
    final id = 'ext-${_orders.length + 1}';
    final code = order.hasDeliveryCode ? order.deliveryCode! : '7391';
    _orders.insert(
      0,
      DeliveryOrder(
        id: id,
        customerId: order.customerId,
        customerName: order.customerName,
        customerAddress: order.customerAddress,
        customerPhone: order.customerPhone,
        isExternalDispatch: true,
        restaurantId: order.restaurantId,
        restaurantName: order.restaurantName,
        restaurantOwnerId: order.restaurantOwnerId,
        items: order.items,
        subtotal: order.subtotal,
        deliveryFee: order.deliveryFee,
        discount: order.discount,
        total: order.total,
        distanceKm: order.distanceKm,
        customerPlatformFee: order.customerPlatformFee,
        restaurantPlatformFee: order.restaurantPlatformFee,
        courierPlatformFee: order.courierPlatformFee,
        platformTotalRevenue: order.platformTotalRevenue,
        restaurantNetPayout: order.restaurantNetPayout,
        courierNetPayout: order.courierNetPayout,
        paymentMethod: order.paymentMethod,
        paymentStatus: order.paymentStatus,
        paymentDetails: order.paymentDetails,
        notes: order.notes,
        status: OrderStatus.readyForDelivery,
        deliveryCode: code,
        destinationLat: order.destinationLat,
        destinationLng: order.destinationLng,
        createdAt: DateTime.now(),
      ),
    );
    _emitOrders();
    return (orderId: id, deliveryCode: code);
  }

  @override
  Future<void> setRestaurantOpenStatus(
    String restaurantId,
    bool isOpen, {
    bool useManualHours = false,
  }) async {
    if (failStoreUpdate) throw StateError('permission-denied');
    final idx = _restaurants.indexWhere((r) => r.id == restaurantId);
    if (idx < 0) throw StateError('not-found');
    final current = _restaurants[idx];
    _restaurants[idx] = RestaurantModel(
      id: current.id,
      ownerId: current.ownerId,
      name: current.name,
      category: current.category,
      description: current.description,
      address: current.address,
      deliveryTime: current.deliveryTime,
      deliveryFee: current.deliveryFee,
      distance: current.distance,
      promoTag: current.promoTag,
      rating: current.rating,
      logoUrl: current.logoUrl,
      latitude: current.latitude,
      longitude: current.longitude,
      isOpen: isOpen,
      openingHours: current.openingHours,
      autoScheduleEnabled: isOpen && useManualHours
          ? false
          : current.autoScheduleEnabled,
      weeklySchedule: current.weeklySchedule,
      cashbackPercent: current.cashbackPercent,
      countryCode: current.countryCode,
      taxId: current.taxId,
      legalName: current.legalName,
      taxRegime: current.taxRegime,
      stateRegistration: current.stateRegistration,
      approvalStatus: current.approvalStatus,
      approvalReason: current.approvalReason,
      createdAt: current.createdAt,
      isCustom: current.isCustom,
    );
    _emitRestaurants();
  }

  Future<String> createOrder(DeliveryOrder order) async {
    final id = 'order-${_orders.length + 1}';
    _orders.insert(
      0,
      DeliveryOrder(
        id: id,
        customerId: order.customerId,
        customerName: order.customerName,
        customerAddress: order.customerAddress,
        restaurantId: order.restaurantId,
        restaurantName: order.restaurantName,
        restaurantOwnerId: order.restaurantOwnerId,
        items: order.items,
        subtotal: order.subtotal,
        deliveryFee: order.deliveryFee,
        discount: order.discount,
        total: order.total,
        distanceKm: order.distanceKm,
        customerPlatformFee: order.customerPlatformFee,
        restaurantPlatformFee: order.restaurantPlatformFee,
        courierPlatformFee: order.courierPlatformFee,
        platformTotalRevenue: order.platformTotalRevenue,
        restaurantNetPayout: order.restaurantNetPayout,
        courierNetPayout: order.courierNetPayout,
        couponCode: order.couponCode,
        paymentMethod: order.paymentMethod,
        paymentStatus: order.paymentStatus,
        paymentDetails: order.paymentDetails,
        notes: order.notes,
        status: OrderStatus.waitingRestaurant,
        destinationLat: order.destinationLat,
        destinationLng: order.destinationLng,
        countryCode: order.countryCode,
        scheduledFor: order.scheduledFor,
        scheduledWindow: order.scheduledWindow,
        isPlusOrder: order.isPlusOrder,
        deliveryProofImage: order.deliveryProofImage,
        createdAt: order.createdAt,
      ),
    );
    _emitOrders();
    return id;
  }

  @override
  Stream<List<DeliveryOrder>> streamCustomerOrders(String customerId) async* {
    yield _orders.where((o) => o.customerId == customerId).toList();
    yield* _ordersController.stream.map(
      (list) => list.where((o) => o.customerId == customerId).toList(),
    );
  }

  @override
  Stream<List<DeliveryOrder>> streamRestaurantOwnerOrders(
    String restaurantOwnerId,
  ) async* {
    yield _orders
        .where((o) => o.restaurantOwnerId == restaurantOwnerId)
        .toList();
    yield* _ordersController.stream.map(
      (list) =>
          list.where((o) => o.restaurantOwnerId == restaurantOwnerId).toList(),
    );
  }

  @override
  Stream<DeliveryOrder?> streamOrder(String orderId) async* {
    DeliveryOrder? find() {
      for (final o in _orders) {
        if (o.id == orderId) return o;
      }
      return null;
    }

    yield find();
    yield* _ordersController.stream.map((_) => find());
  }

  @override
  Future<void> cancelOrderByCustomer(
    String orderId, {
    required String currentPaymentStatus,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    _orders[index] = DeliveryOrder(
      id: current.id,
      customerId: current.customerId,
      customerName: current.customerName,
      customerAddress: current.customerAddress,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      restaurantOwnerId: current.restaurantOwnerId,
      items: current.items,
      subtotal: current.subtotal,
      deliveryFee: current.deliveryFee,
      discount: current.discount,
      total: current.total,
      distanceKm: current.distanceKm,
      customerPlatformFee: current.customerPlatformFee,
      restaurantPlatformFee: current.restaurantPlatformFee,
      courierPlatformFee: current.courierPlatformFee,
      platformTotalRevenue: current.platformTotalRevenue,
      restaurantNetPayout: current.restaurantNetPayout,
      courierNetPayout: current.courierNetPayout,
      couponCode: current.couponCode,
      paymentMethod: current.paymentMethod,
      paymentStatus: currentPaymentStatus == 'pago'
          ? 'reembolsado'
          : currentPaymentStatus,
      paymentDetails: current.paymentDetails,
      notes: current.notes,
      status: OrderStatus.cancelled,
      createdAt: current.createdAt,
    );
    _emitOrders();
  }

  @override
  Future<void> updateOrderStatusByRestaurant(
    String orderId, {
    required String nextStatus,
    String? rejectionReason,
    String? nextPaymentStatus,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    _orders[index] = DeliveryOrder(
      id: current.id,
      customerId: current.customerId,
      customerName: current.customerName,
      customerAddress: current.customerAddress,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      restaurantOwnerId: current.restaurantOwnerId,
      items: current.items,
      subtotal: current.subtotal,
      deliveryFee: current.deliveryFee,
      discount: current.discount,
      total: current.total,
      distanceKm: current.distanceKm,
      customerPlatformFee: current.customerPlatformFee,
      restaurantPlatformFee: current.restaurantPlatformFee,
      courierPlatformFee: current.courierPlatformFee,
      platformTotalRevenue: current.platformTotalRevenue,
      restaurantNetPayout: current.restaurantNetPayout,
      courierNetPayout: current.courierNetPayout,
      couponCode: current.couponCode,
      paymentMethod: current.paymentMethod,
      paymentStatus: nextPaymentStatus ?? current.paymentStatus,
      paymentDetails: current.paymentDetails,
      notes: current.notes,
      status: nextStatus,
      rejectionReason: rejectionReason ?? current.rejectionReason,
      rating: current.rating,
      reviewComment: current.reviewComment,
      deliveryCode: nextStatus == OrderStatus.accepted
          ? (current.deliveryCode ?? '4829')
          : current.deliveryCode,
      deliveryCodeConfirmed: current.deliveryCodeConfirmed,
      createdAt: current.createdAt,
    );
    _emitOrders();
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
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    _orders[index] = DeliveryOrder(
      id: current.id,
      customerId: current.customerId,
      customerName: current.customerName,
      customerAddress: current.customerAddress,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      restaurantOwnerId: current.restaurantOwnerId,
      items: current.items,
      subtotal: current.subtotal,
      deliveryFee: current.deliveryFee,
      discount: current.discount,
      total: current.total,
      distanceKm: current.distanceKm,
      customerPlatformFee: current.customerPlatformFee,
      restaurantPlatformFee: current.restaurantPlatformFee,
      courierPlatformFee: current.courierPlatformFee,
      platformTotalRevenue: current.platformTotalRevenue,
      restaurantNetPayout: current.restaurantNetPayout,
      courierNetPayout: current.courierNetPayout,
      couponCode: current.couponCode,
      paymentMethod: current.paymentMethod,
      paymentStatus: current.paymentStatus,
      paymentDetails: current.paymentDetails,
      notes: current.notes,
      status: current.status,
      rating: rating,
      courierRating: courierRating,
      positiveTags: positiveTags,
      negativeTags: negativeTags,
      courierTags: courierTags,
      reviewComment: reviewComment,
      ratedAt: DateTime.now(),
      courierId: current.courierId,
      courierName: current.courierName,
      courierVehicle: current.courierVehicle,
      courierLat: current.courierLat,
      courierLng: current.courierLng,
      deliveryCode: current.deliveryCode,
      deliveryCodeConfirmed: current.deliveryCodeConfirmed,
      destinationLat: current.destinationLat,
      destinationLng: current.destinationLng,
      createdAt: current.createdAt,
    );
    _emitOrders();
  }

  @override
  Stream<List<DeliveryOrder>> streamAvailableDeliveries() async* {
    List<DeliveryOrder> filter(List<DeliveryOrder> list) => list
        .where((o) => o.status == OrderStatus.readyForDelivery && !o.hasCourier)
        .toList();
    yield filter(_orders);
    yield* _ordersController.stream.map(filter);
  }

  @override
  Stream<List<DeliveryOrder>> streamCourierOrders(String courierId) async* {
    List<DeliveryOrder> filter(List<DeliveryOrder> list) =>
        list.where((o) => o.courierId == courierId).toList();
    yield filter(_orders);
    yield* _ordersController.stream.map(filter);
  }

  @override
  Future<void> markPickedUp(String orderId) async {}

  @override
  Future<void> acceptDeliveryByMotoboy(
    String orderId, {
    required String courierId,
    required String courierName,
    required String courierVehicle,
    double? courierLat,
    double? courierLng,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    _orders[index] = DeliveryOrder(
      id: current.id,
      customerId: current.customerId,
      customerName: current.customerName,
      customerAddress: current.customerAddress,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      restaurantOwnerId: current.restaurantOwnerId,
      items: current.items,
      subtotal: current.subtotal,
      deliveryFee: current.deliveryFee,
      discount: current.discount,
      total: current.total,
      distanceKm: current.distanceKm,
      customerPlatformFee: current.customerPlatformFee,
      restaurantPlatformFee: current.restaurantPlatformFee,
      courierPlatformFee: current.courierPlatformFee,
      platformTotalRevenue: current.platformTotalRevenue,
      restaurantNetPayout: current.restaurantNetPayout,
      courierNetPayout: current.courierNetPayout,
      couponCode: current.couponCode,
      paymentMethod: current.paymentMethod,
      paymentStatus: current.paymentStatus,
      paymentDetails: current.paymentDetails,
      notes: current.notes,
      status: OrderStatus.onTheWay,
      courierId: courierId,
      courierName: courierName,
      courierVehicle: courierVehicle,
      courierLat: courierLat,
      courierLng: courierLng,
      courierUpdatedAt: DateTime.now(),
      deliveryCode: current.deliveryCode,
      deliveryCodeConfirmed: current.deliveryCodeConfirmed,
      destinationLat: current.destinationLat,
      destinationLng: current.destinationLng,
      scheduledFor: current.scheduledFor,
      scheduledWindow: current.scheduledWindow,
      isPlusOrder: current.isPlusOrder,
      deliveryProofImage: current.deliveryProofImage,
      createdAt: current.createdAt,
    );
    _emitOrders();
  }

  @override
  Future<void> updateMotoboyLocation(
    String orderId, {
    required double latitude,
    required double longitude,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    _orders[index] = DeliveryOrder(
      id: current.id,
      customerId: current.customerId,
      customerName: current.customerName,
      customerAddress: current.customerAddress,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      restaurantOwnerId: current.restaurantOwnerId,
      items: current.items,
      subtotal: current.subtotal,
      deliveryFee: current.deliveryFee,
      discount: current.discount,
      total: current.total,
      distanceKm: current.distanceKm,
      customerPlatformFee: current.customerPlatformFee,
      restaurantPlatformFee: current.restaurantPlatformFee,
      courierPlatformFee: current.courierPlatformFee,
      platformTotalRevenue: current.platformTotalRevenue,
      restaurantNetPayout: current.restaurantNetPayout,
      courierNetPayout: current.courierNetPayout,
      couponCode: current.couponCode,
      paymentMethod: current.paymentMethod,
      paymentStatus: current.paymentStatus,
      paymentDetails: current.paymentDetails,
      notes: current.notes,
      status: current.status,
      courierId: current.courierId,
      courierName: current.courierName,
      courierVehicle: current.courierVehicle,
      courierLat: latitude,
      courierLng: longitude,
      courierUpdatedAt: DateTime.now(),
      deliveryCode: current.deliveryCode,
      deliveryCodeConfirmed: current.deliveryCodeConfirmed,
      destinationLat: current.destinationLat,
      destinationLng: current.destinationLng,
      scheduledFor: current.scheduledFor,
      scheduledWindow: current.scheduledWindow,
      isPlusOrder: current.isPlusOrder,
      deliveryProofImage: current.deliveryProofImage,
      createdAt: current.createdAt,
    );
    _emitOrders();
  }

  @override
  Future<void> completeDeliveryByMotoboy(
    String orderId, {
    required String currentPaymentStatus,
    String? confirmationCode,
    String? deliveryProofImage,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;
    final current = _orders[index];
    if (current.hasDeliveryCode && confirmationCode != current.deliveryCode) {
      throw StateError('Código de entrega inválido');
    }
    _orders[index] = DeliveryOrder(
      id: current.id,
      customerId: current.customerId,
      customerName: current.customerName,
      customerAddress: current.customerAddress,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      restaurantOwnerId: current.restaurantOwnerId,
      items: current.items,
      subtotal: current.subtotal,
      deliveryFee: current.deliveryFee,
      discount: current.discount,
      total: current.total,
      distanceKm: current.distanceKm,
      customerPlatformFee: current.customerPlatformFee,
      restaurantPlatformFee: current.restaurantPlatformFee,
      courierPlatformFee: current.courierPlatformFee,
      platformTotalRevenue: current.platformTotalRevenue,
      restaurantNetPayout: current.restaurantNetPayout,
      courierNetPayout: current.courierNetPayout,
      couponCode: current.couponCode,
      paymentMethod: current.paymentMethod,
      paymentStatus: currentPaymentStatus == 'pendente_entrega'
          ? 'pago'
          : currentPaymentStatus,
      paymentDetails: current.paymentDetails,
      notes: current.notes,
      status: OrderStatus.delivered,
      courierId: current.courierId,
      courierName: current.courierName,
      courierVehicle: current.courierVehicle,
      courierLat: current.courierLat,
      courierLng: current.courierLng,
      courierUpdatedAt: current.courierUpdatedAt,
      deliveryCode: current.deliveryCode,
      deliveryCodeConfirmed: confirmationCode ?? current.deliveryCodeConfirmed,
      scheduledFor: current.scheduledFor,
      scheduledWindow: current.scheduledWindow,
      isPlusOrder: current.isPlusOrder,
      deliveryProofImage: deliveryProofImage ?? current.deliveryProofImage,
      createdAt: current.createdAt,
    );
    _emitOrders();
  }

  @override
  Stream<List<OrderMessage>> streamOrderMessages(
    String orderId, {
    String? channel,
  }) async* {
    List<OrderMessage> filter(List<OrderMessage> list) => channel == null
        ? List<OrderMessage>.from(list)
        : list.where((m) => m.channel == channel).toList();
    yield filter(_messages[orderId] ?? const []);
    yield* _messagesController.stream.map(
      (_) => filter(_messages[orderId] ?? const []),
    );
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
    final list = _messages.putIfAbsent(orderId, () => []);
    list.add(
      OrderMessage(
        id: 'msg-${list.length + 1}',
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        channel: channel,
        text: text,
        createdAt: DateTime.now(),
      ),
    );
    _messagesController.add(List<OrderMessage>.from(list));
  }

  @override
  Stream<List<RestaurantModel>> streamAllRestaurants() async* {
    yield List<RestaurantModel>.from(_restaurants);
    yield* _restaurantsController.stream;
  }

  @override
  Stream<List<RestaurantModel>> streamOwnerRestaurants(String ownerId) async* {
    yield _restaurants.where((r) => r.ownerId == ownerId).toList();
    yield* _restaurantsController.stream.map(
      (list) => list.where((r) => r.ownerId == ownerId).toList(),
    );
  }

  @override
  Future<String> createRestaurant(RestaurantModel restaurant) async {
    final id = 'rest-${_restaurants.length + 1}';
    _restaurants.insert(
      0,
      RestaurantModel(
        id: id,
        ownerId: restaurant.ownerId,
        name: restaurant.name,
        category: restaurant.category,
        description: restaurant.description,
        address: restaurant.address,
        deliveryTime: restaurant.deliveryTime,
        deliveryFee: restaurant.deliveryFee,
        distance: restaurant.distance,
        promoTag: restaurant.promoTag,
        rating: restaurant.rating,
        logoUrl: restaurant.logoUrl,
        latitude: restaurant.latitude,
        longitude: restaurant.longitude,
        isOpen: restaurant.isOpen,
        openingHours: restaurant.openingHours,
        autoScheduleEnabled: restaurant.autoScheduleEnabled,
        weeklySchedule: restaurant.weeklySchedule,
        cashbackPercent: restaurant.cashbackPercent,
        approvalStatus: restaurant.approvalStatus,
        approvalReason: restaurant.approvalReason,
        countryCode: restaurant.countryCode,
        taxId: restaurant.taxId,
        legalName: restaurant.legalName,
        taxRegime: restaurant.taxRegime,
        stateRegistration: restaurant.stateRegistration,
        createdAt: DateTime.now(),
      ),
    );
    _emitRestaurants();
    return id;
  }

  @override
  Future<void> updateRestaurant(RestaurantModel restaurant) async {
    final index = _restaurants.indexWhere((r) => r.id == restaurant.id);
    if (index == -1) return;
    _restaurants[index] = restaurant;
    _emitRestaurants();
  }

  @override
  Future<void> deleteRestaurant(String restaurantId) async {
    _restaurants.removeWhere((r) => r.id == restaurantId);
    _dishes.removeWhere((d) => d.restaurantId == restaurantId);
    _emitRestaurants();
    _emitDishes();
  }

  @override
  Stream<List<DishModel>> streamAllDishes() async* {
    yield List<DishModel>.from(_dishes);
    yield* _dishesController.stream;
  }

  @override
  Stream<List<DishModel>> streamRestaurantDishes(String restaurantId) async* {
    yield _dishes.where((d) => d.restaurantId == restaurantId).toList();
    yield* _dishesController.stream.map(
      (list) => list.where((d) => d.restaurantId == restaurantId).toList(),
    );
  }

  @override
  Future<String> createDish(DishModel dish) async {
    final id = 'dish-${_dishes.length + 1}';
    _dishes.insert(
      0,
      DishModel(
        id: id,
        ownerId: dish.ownerId,
        restaurantId: dish.restaurantId,
        restaurantName: dish.restaurantName,
        name: dish.name,
        description: dish.description,
        category: dish.category,
        price: dish.price,
        prepTime: dish.prepTime,
        rating: dish.rating,
        imageUrl: dish.imageUrl,
        saleWindow: dish.saleWindow,
        available: dish.available,
        createdAt: DateTime.now(),
      ),
    );
    _emitDishes();
    return id;
  }

  @override
  Future<void> updateDish(DishModel dish) async {
    final index = _dishes.indexWhere((d) => d.id == dish.id);
    if (index == -1) return;
    _dishes[index] = dish;
    _emitDishes();
  }

  @override
  Future<void> setSectionWindow(List<String> dishIds, String? window) async {
    for (final id in dishIds) {
      final index = _dishes.indexWhere((d) => d.id == id);
      final current = _dishes[index];
      _dishes[index] = DishModel.fromMap(id, {
        'ownerId': current.ownerId, 'restaurantId': current.restaurantId,
        'restaurantName': current.restaurantName, 'name': current.name,
        'description': current.description, 'category': current.category,
        'price': current.price, 'prepTime': current.prepTime, 'rating': current.rating,
        'imageUrl': current.imageUrl, 'available': current.available,
        'saleWindow': window, 'stockQuantity': current.stockQuantity,
        'originalPrice': current.originalPrice, 'isFlashDeal': current.isFlashDeal,
        'options': current.options.map((o) => o.toMap()).toList(),
        'optionGroups': current.optionGroups.map((g) => g.toMap()).toList(),
      });
    }
    _emitDishes();
  }

  @override
  Future<void> setDishAvailability(String dishId, bool available) async {
    final index = _dishes.indexWhere((d) => d.id == dishId);
    if (index == -1) return;
    final current = _dishes[index];
    _dishes[index] = DishModel(
      id: current.id,
      ownerId: current.ownerId,
      restaurantId: current.restaurantId,
      restaurantName: current.restaurantName,
      name: current.name,
      description: current.description,
      category: current.category,
      price: current.price,
      prepTime: current.prepTime,
      rating: current.rating,
      available: available,
      createdAt: current.createdAt,
    );
    _emitDishes();
  }

  @override
  Future<void> deleteDish(String dishId) async {
    _dishes.removeWhere((d) => d.id == dishId);
    _emitDishes();
  }

  @override
  Future<String> createSupportTicket(SupportTicket ticket) async {
    final id = 'ticket-${_supportTickets.length + 1}';
    final created = SupportTicket(
      id: id,
      userId: ticket.userId,
      userName: ticket.userName,
      userEmail: ticket.userEmail,
      userRole: ticket.userRole,
      orderId: ticket.orderId,
      photo: ticket.photo,
      category: ticket.category,
      subject: ticket.subject,
      description: ticket.description,
      status: SupportStatus.open,
      createdAt: ticket.createdAt,
      updatedAt: ticket.updatedAt,
    );
    _supportTickets.insert(0, created);
    _supportMessages[id] = [
      SupportMessage(
        id: 'smsg-1',
        senderId: ticket.userId,
        senderName: ticket.userName,
        senderRole: 'usuario',
        text: ticket.description,
        createdAt: ticket.createdAt,
      ),
    ];
    _supportTicketsController.add(List<SupportTicket>.from(_supportTickets));
    _supportMessagesController.add(
      List<SupportMessage>.from(_supportMessages[id]!),
    );
    return id;
  }

  @override
  Stream<List<SupportTicket>> streamUserSupportTickets(String userId) async* {
    List<SupportTicket> filter(List<SupportTicket> list) =>
        list.where((t) => t.userId == userId).toList();
    yield filter(_supportTickets);
    yield* _supportTicketsController.stream.map(filter);
  }

  @override
  Stream<List<SupportMessage>> streamSupportMessages(String ticketId) async* {
    yield List<SupportMessage>.from(_supportMessages[ticketId] ?? const []);
    yield* _supportMessagesController.stream.map(
      (_) => List<SupportMessage>.from(_supportMessages[ticketId] ?? const []),
    );
  }

  @override
  Future<void> sendSupportMessage(
    String ticketId, {
    required String senderId,
    required String senderName,
    required String senderRole,
    required String text,
  }) async {
    final list = _supportMessages.putIfAbsent(ticketId, () => []);
    list.add(
      SupportMessage(
        id: 'smsg-${list.length + 1}',
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        text: text,
        createdAt: DateTime.now(),
      ),
    );
    _supportMessagesController.add(List<SupportMessage>.from(list));
  }

  PlatformConfig platformConfig = PlatformConfig.defaults;

  @override
  Stream<PlatformConfig> streamPlatformConfig() =>
      Stream.value(platformConfig);

  final List<CouponModel> seededCoupons = [];

  @override
  Stream<List<CouponModel>> streamActiveCoupons() =>
      Stream.value(List<CouponModel>.unmodifiable(seededCoupons));

  @override
  Stream<List<CouponModel>> streamStoreCoupons(String restaurantId) => Stream.value(const []);
  @override
  Future<void> createStoreCoupon(RestaurantModel store, String code, String type, double value,
      double minimum, int maxUses) async {}
  @override
  Future<void> setStoreCouponActive(String id, bool active) async {}
  @override
  Future<void> replyToReview(String id, String reply) async {}



  @override
  Stream<List<AnnouncementModel>> streamActiveAnnouncements(String role) =>
      Stream.value(const <AnnouncementModel>[]);

  @override
  Stream<List<PayoutModel>> streamUserPayouts(String uid) =>
      Stream.value(transfers.where((p) => p.recipientId == uid).toList());

  void dispose() {
    _ordersController.close();
    _messagesController.close();
    _restaurantsController.close();
    _dishesController.close();
    _profilesController.close();
    _supportTicketsController.close();
    _supportMessagesController.close();
  }
}

class _FakeLocationService implements LocationService {
  _FakeLocationService({
    LatLng? overridePoint,
    DeliveryAddress? overrideAddress,
  })  : _point = overridePoint ?? point,
        _address = overrideAddress ?? address;

  static const point = LatLng(-23.5614, -46.6559);
  static const address = DeliveryAddress(region: AppRegion.br, street: 'Av. Paulista',
      number: '1578', district: 'Bela Vista', city: 'São Paulo', point: point);
  final LatLng _point;
  final DeliveryAddress _address;
  int requests = 0;
  @override
  Future<LocationResult> getCurrentAddress() async {
    requests++;
    return LocationResult(_address, _point);
  }

  @override
  Future<LatLng> currentPoint() async => _point;
  @override
  Future<LocationResult> reverse(LatLng point) async => LocationResult(_address.withPoint(point), point);
  @override
  Future<LocationResult> resolveAddress(DeliveryAddress address) async => LocationResult(address.withPoint(_point), _point);

  @override
  Stream<({double latitude, double longitude})> positionStream() =>
      const Stream.empty();

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _FakeImagePickerService implements ImagePickerService {
  // 1x1 PNG válido em base64
  static const String samplePngDataUrl =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

  @override
  Future<String> importCatalogImage(String url, {required StorageUploadScope scope}) async {
    return samplePngDataUrl;
  }

  StorageUploadScope? lastScope;
  String? lastPrefix;

  @override
  Future<String?> pickImageAsDataUrl({
    required AppImageSource source,
    double maxWidth = 800,
    double maxHeight = 600,
    int imageQuality = 78,
    int maxChars = 220000,
    StorageUploadScope? storageScope,
    String? filePrefix,
  }) async {
    lastScope = storageScope;
    lastPrefix = filePrefix;
    return samplePngDataUrl;
  }
}

class _FakeReceiptService extends DefaultReceiptService {
  int systemPrintCalls = 0;
  int shareCalls = 0;

  @override
  Future<void> printSystemThermalPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) async {
    systemPrintCalls++;
  }

  @override
  Future<void> shareReceiptPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) async {
    shareCalls++;
  }
}

class _FakeSoundService extends AudioOrderSoundService {
  int newOrderAlerts = 0;
  int statusUpdateAlerts = 0;

  @override
  Future<void> playNewOrderAlert({bool force = false}) async {
    if (!enabled && !force) return;
    newOrderAlerts++;
  }

  @override
  Future<void> playStatusUpdateAlert() async {
    if (!enabled) return;
    statusUpdateAlerts++;
  }
}

class _FakeNavigationService implements ExternalNavigationService {
  @override
  CourierNavApp preferredApp = CourierNavApp.waze;

  final List<({CourierNavApp app, String stage, String address})> openedRoutes =
      [];

  int wazeChecks = 0;
  RouteLaunch result = RouteLaunch.app;

  @override
  Future<bool> openWaze() async {
    wazeChecks++;
    return true;
  }

  @override
  Future<RouteLaunch> openRoute({
    required CourierNavApp app,
    required String address,
    double? latitude,
    double? longitude,
    String stageLabel = 'entrega',
  }) async {
    openedRoutes.add((app: app, stage: stageLabel, address: address));
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Catálogo preserva proporção e limita fotos e logotipos', () {
    final vertical = img.encodeJpg(img.Image(width: 600, height: 1200));
    final normalized = prepareCatalogImage(vertical, logo: false);
    final product = img.decodeImage(normalized.bytes)!;
    expect((product.width, product.height), (480, 960));
    final logo = prepareCatalogImage(
      img.encodePng(img.Image(width: 1024, height: 512, numChannels: 4)),
      logo: true,
    );
    final decodedLogo = img.decodeImage(logo.bytes)!;
    expect((decodedLogo.width, decodedLogo.height), (512, 256));
    expect(decodedLogo.hasAlpha, isTrue);
    expect(() => prepareCatalogImage(Uint8List(20), logo: false),
        throwsA(isA<ImagePickFailure>()));
    expect(() => prepareCatalogImage(Uint8List(8 * 1024 * 1024 + 1), logo: false),
        throwsA(isA<ImagePickFailure>()));
  });

  testWidgets('Foto de catálogo cabe inteira em um cartão horizontal', (tester) async {
    final bytes = img.encodePng(img.Image(width: 100, height: 200));
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: AppImage(
          width: 350,
          height: 142,
          imageUrl: 'data:image/png;base64,${base64Encode(bytes)}',
          fallback: const SizedBox.shrink(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final rendered = tester.widget<RawImage>(find.byType(RawImage));
    expect(rendered.fit, BoxFit.contain);
    expect(tester.getSize(find.byType(AppImage)), const Size(350, 142));
    expect(tester.takeException(), isNull);
  });

  const links = MethodChannel('com.llfbandit.app_links/events');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(links, (call) async => null);
  late _FakeAuthService fakeAuth;
  late _FakeFirestoreService fakeFirestore;
  late _FakeReceiptService fakeReceipts;
  late _FakeSoundService fakeSound;
  late _FakeNavigationService fakeNavigation;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    AppMotion.enableAmbientLoops = false;
    fakeAuth = _FakeAuthService();
    fakeFirestore = _FakeFirestoreService();
    fakeReceipts = _FakeReceiptService();
    fakeSound = _FakeSoundService();
    fakeNavigation = _FakeNavigationService();
    AppServices.auth = fakeAuth;
    AppServices.firestore = fakeFirestore;
    AppServices.backend = _CashBackend(fakeFirestore);
    AppServices.location = _FakeLocationService();
    AppServices.images = _FakeImagePickerService();
    AppServices.receipts = fakeReceipts;
    AppServices.sound = fakeSound;
    AppServices.navigation = fakeNavigation;
    AppServices.region = RegionService();
    AppServices.push = NoOpPushNotificationService();
  });

  tearDown(() {
    AppMotion.enableAmbientLoops = true;
    fakeFirestore.dispose();
    AppServices.resetDefaults();
  });

  testWidgets('Mapa do motoboy rejeita GPS fora da região e permite atualizar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final user = await fakeAuth.signInWithEmailAndPassword(
      email: 'motoboy@example.com',
      password: '123456',
    );
    await fakeFirestore.upsertUserProfile(UserProfile(
      uid: user.uid,
      name: 'Motoboy',
      email: user.email!,
      phone: '',
      selectedAddress: '',
      savedAddresses: const [],
      favoriteRestaurantIds: const [],
      accountType: 'motoboy',
      lastLat: 37.421998,
      lastLng: -122.084,
    ));
    AppServices.location = _FakeLocationService(
      overridePoint: const LatLng(37.421998, -122.084),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: const MotoboyShellPage(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mapa de demanda'));
    await tester.pumpAndSettle();
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.text('Atualizar GPS'), findsOneWidget);
    expect((await fakeFirestore.getUserProfile(user.uid))!.lastLocationAt, isNull);

    AppServices.location = _FakeLocationService(
      overridePoint: const LatLng(-15.856644, -48.118074),
    );
    await tester.tap(find.text('Atualizar GPS'));
    await tester.pumpAndSettle();
    expect(tester.widget<FlutterMap>(find.byType(FlutterMap)).options.initialCenter,
        const LatLng(-15.856644, -48.118074));
    Navigator.of(tester.element(find.byType(FlutterMap))).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('Busca sem acento, cardápio e adicionais com observação', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await fakeAuth.signInAnonymously();
    AppServices.region.setRegion(AppRegion.pt);
    final storeId = await fakeFirestore.createRestaurant(RestaurantModel.fromMap('', {
      'ownerId': 'owner', 'name': 'Casa do Açaí', 'countryCode': 'PT',
    }));
    fakeFirestore._dishes.add(DishModel.fromMap('menu-cafe', {
      'restaurantId': storeId, 'restaurantName': 'Casa do Açaí',
      'name': 'Café', 'price': 3, 'category': 'Bebidas',
      'options': [{'name': 'Leite extra', 'extraPrice': 1}],
    }));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const HomePage()));
    await tester.pumpAndSettle();
    final query = find.byType(TextField).first;
    await tester.enterText(query, 'acai');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Casa do Açaí'), findsOneWidget);
    await tester.ensureVisible(find.text('Casa do Açaí'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Casa do Açaí'));
    await tester.pumpAndSettle();
    expect(find.text('Mais pedidos'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('store_menu_search')), 'cafe');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir'));
    await tester.pumpAndSettle();
    final plus = find.byKey(const Key('add_extra_0'));
    await tester.ensureVisible(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dish_note_field')), 'sem açúcar');
    await tester.pumpAndSettle();
    final add = find.byKey(const Key('dish_detail_add_button'));
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 600));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.shopping_bag_outlined).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('2x Leite extra'), findsWidgets);
    expect(find.textContaining('sem açúcar'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Fotos do catálogo cabem no celular com selos e texto ampliado', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await fakeAuth.signInAnonymously();
    AppServices.region.setRegion(AppRegion.pt);
    final storeId = await fakeFirestore.createRestaurant(
      RestaurantModel.fromMap('', {
        'ownerId': 'owner',
        'name': 'Loja de teste',
        'countryCode': 'PT',
        'cashbackPercent': 10,
      }),
    );
    final photos = [(120, 360), (360, 120), (200, 200)];
    for (final (index, size) in photos.indexed) {
      final image = img.Image(width: size.$1, height: size.$2);
      final bytes = img.encodePng(image);
      fakeFirestore._dishes.add(
        DishModel.fromMap('photo-$index', {
          'restaurantId': storeId,
          'restaurantName': 'Loja de teste',
          'name': 'Produto $index',
          'price': 9.99,
          if (index == 0) 'originalPrice': 12.99,
          if (index == 1) 'isFlashDeal': true,
          'imageUrl': 'data:image/png;base64,${base64Encode(bytes)}',
        }),
      );
    }
    for (final width in [320.0, 375.0, 390.0, 1440.0, 430.0]) {
      tester.view.physicalSize = Size(width, width == 320 ? 640 : 844);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: width == 390 ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.3 : 1)),
            child: child!,
          ),
          home: HomePage(key: ValueKey(width)),
        ),
      );
      await tester.pumpAndSettle();
      if (width == 1440) {
        expect(find.byKey(const Key('home_flash_deals_section')), findsOneWidget);
        for (final index in [0, 1, 2]) {
          expect(find.byKey(Key('featured_dish_card_photo-$index')), findsOneWidget);
        }
        await tester.enterText(find.byType(TextField).first, 'Produto 0');
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('home_flash_deals_section')), findsNothing);
        expect(find.byKey(const Key('featured_dish_card_photo-0')), findsOneWidget);
        expect(find.byKey(const Key('featured_dish_card_photo-1')), findsNothing);
        continue;
      }
      for (final (index, size) in photos.indexed.toList().reversed) {
        final card = find.byKey(Key('featured_dish_card_photo-$index'));
        for (var step = 0; step < 6 && card.evaluate().isEmpty; step++) {
          await tester.drag(
            find.byType(CustomScrollView).first,
            const Offset(0, -180),
          );
          await tester.pumpAndSettle();
        }
        expect(card, findsOneWidget);
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        final photo = find.descendant(
          of: card,
          matching: find.byType(RawImage),
        );
        final image = find.descendant(of: card, matching: find.byType(Image));
        final provider = tester.widget<Image>(image).image as ResizeImage;
        expect(provider.policy, ResizeImagePolicy.fit);
        final rendered = tester.widget<RawImage>(photo);
        expect(rendered.fit, BoxFit.contain);
        final frame = tester.getRect(photo);
        final original = Size(size.$1.toDouble(), size.$2.toDouble());
        final fitted = applyBoxFit(rendered.fit!, original, frame.size);
        expect(fitted.source, original);
        expect(
          fitted.destination.aspectRatio,
          closeTo(original.aspectRatio, 0.001),
        );
        final cardBounds = tester.getRect(card);
        expect(cardBounds.intersect(frame), frame);
        expect(tester.takeException(), isNull);
      }
    }
    final firstCard = find.byKey(const Key('featured_dish_card_photo-0'));
    await tester.ensureVisible(firstCard);
    await tester.pumpAndSettle();
    await tester.tap(firstCard);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dish_detail_add_button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Carteira desconta repasses e reservas por país', (tester) async {
    fakeFirestore.transfers.add(const PayoutModel(
      id: 'legacy', recipientId: 'driver', recipientName: 'Parceiro', hasReceipt: true,
      recipientRole: 'motoboy', amount: 10, periodLabel: 'Semana', status: 'pago',
    ));
    for (final (country, status) in [('BR', 'aprovado'), ('BR', 'rejeitado'), ('PT', 'pendente')]) {
      fakeFirestore.withdrawals.add(PayoutRequest.fromMap('$country$status', {
        'requesterUid': 'driver', 'requesterRole': 'motoboy',
        'countryCode': country, 'status': status, 'amount': 5,
      }));
    }
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: PartnerWalletCard(uid: 'driver', role: 'motoboy', totalDeliveredEarnings: 30),
    ))));
    await tester.pumpAndSettle();
    expect(find.text(r'R$ 15,00'), findsOneWidget);
    expect(find.text('Últimas solicitações'), findsOneWidget);
    expect(find.text('Comprovante'), findsOneWidget);
    expect(find.text('Pedidos entregues e pagos online'), findsOneWidget);
    expect(find.text('Aprovado'), findsNWidgets(2));
    expect(find.text(r'R$ 5,00'), findsWidgets);
    expect(find.text('Aprovado, aguardando transferência'), findsOneWidget);
    expect(find.text(r'R$ 0,00'), findsOneWidget);
    expect(find.text('undefined'), findsNothing);
    for (final (language, heading) in const [
      (AppLanguage.ptPt, 'Últimos pedidos'),
      (AppLanguage.en, 'Recent requests'),
    ]) {
      final i18n = LocalizationService()..setLanguage(language);
      expect(i18n.t('payout_recent'), heading);
      expect(i18n.t('payout_review'), isNot(heading));
    }
    expect(find.text(r'R$ 10,00'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open_payout_modal_button')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('payout_amount_field'))).controller!.text, '15,00');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Loja online fora da agenda pode abrir agora sem perder a grade', (tester) async {
    final owner = await fakeAuth.signInWithGoogle();
    AppServices.region.setRegion(AppRegion.pt);
    final id = await fakeFirestore.createRestaurant(
      RestaurantModel.fromMap('', {
        'name': 'Mercearia do Porto',
        'ownerId': owner.uid,
        'countryCode': 'PT',
        'isOpen': true,
        'autoScheduleEnabled': true,
        'weeklySchedule': {
          for (final day in DaySchedule.weekDays)
            day.$1: const DaySchedule(enabled: false).toMap(),
        },
      }),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      home: const RestaurantsPortalPage(),
    ));
    await tester.pumpAndSettle();
    final toggle = find.byKey(Key('store_open_switch_$id'));
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.text('Fora do horário de funcionamento'), findsOneWidget);
    expect(find.textContaining('Hora local da loja'), findsOneWidget);
    expect(find.text('Portugal'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Seguir horários'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(fakeFirestore._restaurants.single.autoScheduleEnabled, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir agora'));
    await tester.pumpAndSettle();
    expect(find.text('Loja aberta para pedidos'), findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    final saved = fakeFirestore._restaurants.single;
    expect(saved.countryCode, 'PT');
    expect(saved.autoScheduleEnabled, isFalse);
    expect(saved.weeklySchedule, hasLength(7));
    expect(saved.weeklySchedule['sun']!.enabled, isFalse);

    await fakeAuth.signInAnonymously();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: const HomePage(),
    ));
    await tester.pumpAndSettle();
    final store = find.text('Mercearia do Porto');
    await tester.scrollUntilVisible(
      store, 180, scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Fechado'), findsNothing);
    await fakeFirestore.setRestaurantOpenStatus(id, false);
    await tester.pumpAndSettle();
    expect(find.text('Fechado'), findsOneWidget);
    await fakeFirestore.setRestaurantOpenStatus(id, true);
    await tester.pumpAndSettle();
    expect(find.text('Fechado'), findsNothing);
    await tester.tap(store);
    await tester.pumpAndSettle();
    expect(find.textContaining('Nenhum produto disponível'), findsOneWidget);
  });

  testWidgets('Falha ao abrir é avisada e moderação não pode ser contornada', (tester) async {
    final owner = await fakeAuth.signInWithGoogle();
    final id = await fakeFirestore.createRestaurant(
      RestaurantModel.fromMap('', {
        'ownerId': owner.uid, 'name': 'Mercado BR', 'isOpen': false,
      }),
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: const RestaurantsPortalPage(),
    ));
    await tester.pumpAndSettle();
    final toggle = find.byKey(Key('store_open_switch_$id'));
    fakeFirestore.failStoreUpdate = true;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text(AppServices.i18n.t('store_save_failed')), findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    fakeFirestore.adminModerateRestaurant(id, status: 'suspenso');
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).onChanged, isNull);
    expect(find.text(AppServices.i18n.t('store_suspended')), findsOneWidget);
  });

  testWidgets('Filtro Aberto agora acompanha a agenda sem alteração no banco', (tester) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await fakeAuth.signInAnonymously();
    AppServices.region.setRegion(AppRegion.pt);
    final now = RestaurantModel.fromMap('', {'countryCode': 'PT'}).localTime();
    String timeAfter(int minutes) {
      final time = now.add(Duration(minutes: minutes));
      return '${time.hour}:${time.minute.toString().padLeft(2, '0')}';
    }
    final schedule = DaySchedule(open: timeAfter(2), close: timeAfter(4));
    await fakeFirestore.createRestaurant(RestaurantModel.fromMap('', {
      'ownerId': 'owner', 'name': 'Loja por horário', 'countryCode': 'PT',
      'autoScheduleEnabled': true,
      'weeklySchedule': {
        for (final day in DaySchedule.weekDays) day.$1: schedule.toMap(),
      },
    }));
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: const HomePage(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Fechado'), findsOneWidget);
    final filter = find.byKey(const Key('quick_filter_open_only'));
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    final store = find.text('Loja por horário');
    expect(store, findsNothing);
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(store, findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(store, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('GPS atrasado não troca o país da loja após seleção da região', () async {
    final result = AppServices.region.detectAndApplyFromGps(AppServices.location);
    AppServices.region.setRegion(AppRegion.pt, manual: true);
    expect(await result, isNull);
    expect(AppServices.region.current, AppRegion.pt);
    expect(AppServices.region.autoDetectByGps, isFalse);
  });

  testWidgets('Loja pausada durante o pagamento não recebe o pedido', (tester) async {
    await fakeAuth.signInAnonymously();
    final id = await fakeFirestore.createRestaurant(
      RestaurantModel.fromMap('', {'name': 'Mercearia', 'ownerId': 'dono'}),
    );
    final original = fakeFirestore._restaurants.single;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: CheckoutPage(
        restaurant: original,
        isStoreOpen: () => fakeFirestore._restaurants.single.effectiveIsOpen(),
        items: const [
          OrderLineItem(
            dishId: 'item', name: 'Café', restaurantName: 'Mercearia',
            unitPrice: 20, quantity: 1,
          ),
        ],
        destination: _FakeLocationService.address,
        customerName: 'Cliente',
      ),
    ));
    await tester.pumpAndSettle();
    await fakeFirestore.setRestaurantOpenStatus(id, false);
    await tester.tap(find.byKey(const Key('confirm_and_pay_button')));
    await tester.pumpAndSettle();
    expect(find.text(AppServices.i18n.t('store_unavailable')), findsOneWidget);
    expect(fakeFirestore._orders, isEmpty);
  });

  testWidgets('Checkout escuro com texto ampliado cabe em 320 px', (tester) async {
    tester.view.physicalSize = const Size(320, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await fakeAuth.signInAnonymously();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.5)),
        child: child!,
      ),
      home: CheckoutPage(
        restaurant: RestaurantModel.fromMap('r', {'name': 'Mercearia', 'ownerId': 'dono'}),
        items: const [OrderLineItem(dishId: 'item', name: 'Café', restaurantName: 'Mercearia',
          unitPrice: 20, quantity: 1)],
        destination: _FakeLocationService.address,
        customerName: 'Cliente',
        availableCashback: 5,
        initialCouponCode: 'PRIMEIRA20',
      ),
    ));
    await tester.pumpAndSettle();
    final cash = find.text(AppServices.i18n.t('cash_delivery'));
    await tester.ensureVisible(cash);
    await tester.tap(cash);
    await tester.pumpAndSettle();
    expect(find.text(AppServices.i18n.t('checkout_cash_change')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Stripe mantém o pedido pendente até confirmação do servidor', (tester) async {
    await fakeAuth.signInAnonymously();
    final uid = fakeAuth.currentUser!.uid;
    final api = _CheckoutBackend();
    AppServices.backend = api;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () => Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => StripePaymentPage(uid: uid, purchase: const {}))),
        child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(api.calls.single['action'], 'create');
    expect(await StripePaymentPage.hasPending(uid), isTrue);
    expect(fakeFirestore._orders, isEmpty);
    await tester.tap(find.text(AppServices.i18n.t('stripe_check')));
    await tester.pumpAndSettle();
    expect(api.calls.last['action'], 'status');
    expect(api.calls.last['attempt'], api.calls.first['attempt']);
    expect(await StripePaymentPage.hasPending(uid), isFalse);
    expect(find.text('Abrir'), findsOneWidget);
  });

  testWidgets('Stripe permite cancelar após erro e exibe motivo de método indisponível', (tester) async {
    await fakeAuth.signInAnonymously();
    final uid = fakeAuth.currentUser!.uid;
    final api = _CheckoutBackend(
      handler: (data, count) async {
        if (data['action'] == 'create') return null;
        if (data['action'] == 'cancel') return {'state': 'expired', 'id': 'order-1'};
        return {'state': 'invalid', 'reason': 'payment_method_unavailable'};
      },
    );
    AppServices.backend = api;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      TextButton(onPressed: () => Navigator.push<String>(context,
        MaterialPageRoute(builder: (_) => StripePaymentPage(uid: uid, purchase: const {}))),
        child: const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text(AppServices.i18n.t('stripe_error')), findsOneWidget);
    expect(find.text(AppServices.i18n.t('stripe_cancel')), findsOneWidget);
    await tester.tap(find.text(AppServices.i18n.t('stripe_cancel')));
    await tester.pumpAndSettle();
    expect(api.calls.last['action'], 'cancel');
    expect(await StripePaymentPage.hasPending(uid), isFalse);
    expect(find.text('Abrir'), findsOneWidget);

    final unavailableApi = _CheckoutBackend(
      handler: (data, count) async =>
          {'state': 'invalid', 'reason': 'payment_method_unavailable'},
    );
    AppServices.backend = unavailableApi;
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(await StripePaymentPage.hasPending(uid), isFalse);
    expect(find.text(AppServices.i18n.t('stripe_method_unavailable')), findsOneWidget);

    // Fluxo embutido dentro do app (PaymentIntent sem redirecionar para checkout.stripe.com)
    final embeddedApi = _CheckoutBackend(
      handler: (data, count) async {
        if (data['action'] == 'create') {
          return {
            'id': 'order-embedded',
            'state': 'requires_payment',
            'clientSecret': 'pi_test_secret_123',
            'amountCents': 2590,
            'currency': 'eur',
            'countryCode': 'PT',
            'paymentMethod': PaymentMethod.multibanco,
            'restaurantName': 'Tasca Lisboa',
            'customerName': 'Cliente PT',
          };
        }
        return {'id': 'order-embedded', 'state': 'paid'};
      },
    );
    AppServices.backend = embeddedApi;
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Tasca Lisboa'), findsOneWidget);
    expect(find.text('Multibanco'), findsOneWidget);
    expect(find.byKey(const Key('in_app_pay_now_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('in_app_pay_now_button')));
    await tester.pumpAndSettle();
    expect(embeddedApi.calls.last['action'], 'status');
    expect(await StripePaymentPage.hasPending(uid), isFalse);
    expect(find.text('Abrir'), findsOneWidget);

    // Trocar de PIX para Cartão após voltar cancela a tentativa PIX anterior e cria cobrança de Cartão
    final switchApi = _CheckoutBackend(
      handler: (data, count) async {
        if (data['action'] == 'cancel') {
          return {'id': 'old-pix', 'state': 'expired'};
        }
        final pm = data['paymentMethod'] as String? ?? PaymentMethod.pix;
        return {
          'id': 'order-$pm',
          'state': 'requires_payment',
          'clientSecret': 'pi_secret_$pm',
          'amountCents': 1049,
          'currency': 'brl',
          'countryCode': 'BR',
          'paymentMethod': pm,
          'restaurantName': 'DW Bebidas',
          'customerName': 'Cliente BR',
        };
      },
    );
    AppServices.backend = switchApi;
    Map<String, dynamic> currentPurchase = {
      'restaurantId': 'dw',
      'countryCode': 'BR',
      'paymentMethod': PaymentMethod.pix,
      'amountCents': 1049,
      'items': [
        {'dishId': 'd1', 'quantity': 1},
      ],
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<String>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      StripePaymentPage(uid: uid, purchase: currentPurchase),
                ),
              ),
              child: const Text('Pagar'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pagar'));
    await tester.pumpAndSettle();
    expect(find.text('PIX'), findsOneWidget);
    // Volta sem cancelar (botão Voltar da AppBar)
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    // Muda para Cartão de Crédito e tenta pagar novamente
    currentPurchase = {
      ...currentPurchase,
      'paymentMethod': PaymentMethod.creditCard,
    };
    await tester.tap(find.text('Pagar'));
    await tester.pumpAndSettle();
    expect(switchApi.calls.any((c) => c['action'] == 'cancel'), isTrue);
    expect(switchApi.calls.last['action'], 'create');
    expect(switchApi.calls.last['paymentMethod'], PaymentMethod.creditCard);
    expect(find.text(AppServices.i18n.t('stripe_card')), findsOneWidget);
    expect(find.text('PIX'), findsNothing);
  });

  testWidgets('A lista reage à troca de país e permite repetir a leitura', (tester) async {
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await fakeAuth.signInAnonymously();
    for (final country in ['BR', 'PT']) {
      await fakeFirestore.createRestaurant(RestaurantModel.fromMap('', {
        'name': 'Loja $country', 'countryCode': country, 'ownerId': 'dono',
      }));
    }
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: const HomePage(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Loja BR'), findsOneWidget);
    expect(find.text('Loja PT'), findsNothing);
    AppServices.region.setRegion(AppRegion.pt);
    await tester.pumpAndSettle();
    expect(find.text('Loja PT'), findsOneWidget);
    expect(find.text('Loja BR'), findsNothing);
    fakeFirestore._restaurantsController.addError(StateError('unavailable'));
    await tester.pumpAndSettle();
    final retry = find.text(AppServices.i18n.t('stores_load_failed'));
    expect(retry, findsOneWidget);
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(retry, findsNothing);
    expect(find.text('Loja PT'), findsOneWidget);
  });

  testWidgets('Raio de entrega usa o destino salvo e não consulta o GPS do aparelho', (tester) async {
    await fakeAuth.signInWithGoogle();
    final store = RestaurantModel.fromMap('loja', {
      'name': 'Loja em São Paulo', 'latitude': -23.5614, 'longitude': -46.6559,
      'distance': '1,0 km', 'countryCode': 'BR',
    });
    const destination = DeliveryAddress(region: AppRegion.br, street: 'Av. Atlântica',
      number: '100', city: 'Rio de Janeiro', point: LatLng(-22.971, -43.182));
    await tester.pumpWidget(MaterialApp(home: CheckoutPage(
      restaurant: store, items: const [], destination: destination, customerName: 'Cliente',
    )));
    await tester.pumpAndSettle();
    expect(find.text(destination.label), findsOneWidget);
    expect((AppServices.location as _FakeLocationService).requests, 0);
    await tester.tap(find.byKey(const Key('confirm_and_pay_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppServices.i18n.t('checkout_radius')), findsOneWidget);
    expect(fakeFirestore._orders, isEmpty);
  });

  testWidgets(
    'Separação completa: conta Restaurante cadastra loja/comida e aceita pedido feito por conta Cliente',
    (WidgetTester tester) async {
      await tester.pumpWidget(const MyApp());

      // Splash -> Login
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pumpAndSettle();

      // 1. Cadastra conta RESTAURANTE
      await tester.ensureVisible(find.text('Cadastre-se'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastre-se'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('account_type_restaurante')));
      await tester.pumpAndSettle();

      final regFields = find.byType(TextFormField);
      await tester.enterText(regFields.at(0), 'Dono da Cantina');
      await tester.enterText(regFields.at(1), 'cantina@saborja.com');
      await tester.enterText(regFields.at(2), '11999999999');
      await tester.enterText(regFields.at(3), '123456');
      await tester.enterText(regFields.at(4), '123456');

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Cadastrar como Estabelecimento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar como Estabelecimento'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Conta restaurante aguarda aprovação do administrador antes de operar
      expect(find.text('Cadastro em análise'), findsOneWidget);
      expect(find.text('Pedidos Recebidos'), findsNothing);

      // Administrador aprova o restaurante -> libera automaticamente em tempo real
      fakeFirestore.adminApproveUser(fakeAuth.currentUser!.uid);
      await tester.pumpAndSettle();

      // Conta restaurante entra no RestaurantShellPage (não vê a tela de compra do cliente)
      expect(find.text('Pedidos Recebidos'), findsOneWidget);
      expect(find.text('ENTREGAR EM'), findsNothing);

      // Vai para aba Lojas e cadastra estabelecimento + comida
      await tester.tap(find.text('Lojas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar estabelecimento'));
      await tester.pumpAndSettle();

      // Estabelecimento não pode definir taxa de entrega (plataforma calcula por km)
      expect(find.text('Taxa de entrega (R\$)'), findsNothing);
      expect(
        find.textContaining('Entrega calculada pela plataforma'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('restaurant_logo_gallery_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nome do estabelecimento'),
        'Cantina da Nonna',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Endereço do estabelecimento'),
        'Rua Bela Cintra, 400',
      );
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -1200),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cadastrar estabelecimento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar estabelecimento'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      await tester.tap(find.text('Cadastrar primeiro produto'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dish_pick_gallery_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nome do produto'),
        'Lasanha da Nonna',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Preço (R\$)'),
        '42,50',
      );
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -1200),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cadastrar produto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar produto'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Sai da conta restaurante
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('Conta Estabelecimento'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Sair da conta'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair da conta'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // 2. Cadastra conta CLIENTE
      await tester.ensureVisible(find.text('Cadastre-se'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastre-se'));
      await tester.pumpAndSettle();

      final clientFields = find.byType(TextFormField);
      await tester.enterText(clientFields.at(0), 'Maria Cliente');
      await tester.enterText(clientFields.at(1), 'maria@saborja.com');
      await tester.enterText(clientFields.at(2), '11988888888');
      await tester.enterText(clientFields.at(3), '123456');
      await tester.enterText(clientFields.at(4), '123456');

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      // Habilita o banner de Motoboy via painel Admin para testar sua exibição
      fakeFirestore.platformConfig = const PlatformConfig(
        showMotoboyBanner: true,
      );
      await tester.ensureVisible(find.text('Cadastrar como Cliente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar como Cliente'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Conta cliente vê somente a tela de compra (sem botão de área do restaurante)
      // e vê o card de cadastro de Motoboy Parceiro na tela inicial
      expect(find.text('ENTREGAR EM'), findsOneWidget);
      expect(find.byIcon(Icons.storefront_rounded), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('home_motoboy_register_card')), 300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('home_motoboy_register_card')),
        findsOneWidget,
      );
      expect(find.text('Seja um Motoboy Parceiro'), findsOneWidget);

      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, 6000));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Lasanha da Nonna');
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is Text && w.data == 'Lasanha da Nonna'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);

      // Faz pedido da Lasanha da Nonna e paga com PIX
      await tester.ensureVisible(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ver sacola').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ir para pagamento'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('use_current_location')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('save_new_address_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_new_address_button')));
      await tester.pumpAndSettle();
      expect((AppServices.location as _FakeLocationService).requests, 1);
      final cash = find.text(AppServices.i18n.t('cash_delivery'));
      await tester.ensureVisible(cash);
      await tester.tap(cash);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_and_pay_button')));
      await tester.pumpAndSettle();
      expect(find.text('Aguardando estabelecimento'), findsOneWidget);
      final submitted = fakeFirestore._orders.first;
      expect(submitted.paymentStatus, 'pendente_entrega');
      expect(submitted.destinationLat, _FakeLocationService.point.latitude);
      expect(submitted.destinationLng, _FakeLocationService.point.longitude);
      expect(submitted.customerAddress, _FakeLocationService.address.label);

      // Cliente define foto de perfil nas configurações e sai da conta
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Área do Restaurante'), findsNothing);
      expect(find.text('Foto de perfil'), findsOneWidget);

      await tester.tap(find.text('Foto de perfil'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile_photo_gallery_option')));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(find.text('Alterar ou remover foto'), findsOneWidget);

      // Cliente acessa Ajuda e SAC nas configurações e abre um chamado
      await tester.ensureVisible(
        find.byKey(const Key('client_settings_support_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('client_settings_support_tile')));
      await tester.pumpAndSettle();
      expect(find.text('Central de Ajuda TrazAi'), findsOneWidget);

      await tester.tap(find.byKey(const Key('open_new_support_ticket_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('support_subject_field')),
        'Dúvida sobre meu pedido',
      );
      await tester.enterText(
        find.byKey(const Key('support_description_field')),
        'Gostaria de confirmar o prazo de entrega com o suporte.',
      );
      await tester.tap(find.byKey(const Key('submit_support_ticket_button')));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      expect(fakeFirestore._supportTickets.length, 1);
      expect(
        fakeFirestore._supportTickets.first.subject,
        'Dúvida sobre meu pedido',
      );

      // Volta para Perfil e sai da conta
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      ScaffoldMessenger.of(tester.element(find.text('Foto de perfil')))
          .clearSnackBars();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Sair da conta'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair da conta'));
      await tester.pumpAndSettle();

      // 3. Dono do restaurante faz login e é direcionado direto para Pedidos Recebidos
      final loginFields = find.byType(TextFormField);
      await tester.enterText(loginFields.at(0), 'cantina@saborja.com');
      await tester.enterText(loginFields.at(1), '123456');
      await tester.ensureVisible(find.text('Entrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();

      expect(find.text('Pedidos Recebidos'), findsOneWidget);
      expect(find.text('Aceitar pedido'), findsOneWidget);

      await tester.tap(find.text('Aceitar pedido'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Em andamento'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido aceito'), findsOneWidget);
      expect(find.text('Iniciar preparo'), findsOneWidget);

      // Abre a Nota do Pedido / Impressora Térmica, imprime e envia ao cliente
      await tester.tap(find.byKey(const Key('restaurant_open_receipt_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Nota do Pedido #'), findsOneWidget);

      await tester.tap(find.text('80mm'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('print_thermal_system_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('print_thermal_system_button')));
      await tester.pumpAndSettle();
      expect(fakeReceipts.systemPrintCalls, 1);

      await tester.ensureVisible(
        find.byKey(const Key('send_receipt_chat_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('send_receipt_chat_button')));
      await tester.pumpAndSettle();
      expect(find.text('Nota do pedido enviada no chat!'), findsOneWidget);

      // Valida split financeiro de 10% (cliente, restaurante e motoboy) e entrega por km
      final sampleOrder = fakeFirestore._orders.first;
      expect(sampleOrder.distanceKm, greaterThanOrEqualTo(1.0));
      expect(sampleOrder.deliveryFee, 9.0); // 2,5 km -> R$ 4,00 + 2,5 * R$ 2,00
      expect(sampleOrder.courierPlatformFee, 0.9); // 10% de R$ 9,00
      expect(sampleOrder.courierNetPayout, 8.1); // 90% de R$ 9,00
      expect(sampleOrder.restaurantPlatformFee, 4.25); // 10% de R$ 42,50
      expect(sampleOrder.restaurantNetPayout, 38.25); // 90% de R$ 42,50
      expect(sampleOrder.customerPlatformFee, 5.15); // 10% de (42,50 + 9,00)
      expect(
        sampleOrder.platformTotalRevenue,
        closeTo(
          sampleOrder.customerPlatformFee +
              sampleOrder.restaurantPlatformFee +
              sampleOrder.courierPlatformFee,
          0.01,
        ),
      );
      expect(
        sampleOrder.total,
        closeTo(
          sampleOrder.restaurantNetPayout +
              sampleOrder.courierNetPayout +
              sampleOrder.platformTotalRevenue,
          0.01,
        ),
      );

      // Valida geração real de bytes ESC/POS (início ESC @ e corte GS V)
      final escPosBytes = fakeReceipts.buildEscPosBytes(sampleOrder);
      expect(escPosBytes.length, greaterThan(50));
      expect(escPosBytes.first, 0x1B);
      expect(escPosBytes[1], 0x40);
      expect(
        fakeReceipts.formatChatReceipt(sampleOrder).length,
        lessThanOrEqualTo(500),
      );

      // Valida geração real do WAV da campainha (cabeçalho RIFF....WAVE)
      final wav = fakeSound.buildNewOrderChimeWav();
      expect(wav.length, greaterThan(1000));
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');

      // Volta para Pedidos Recebidos e simula chegada em tempo real de novo pedido
      await tester.pageBack();
      await tester.pumpAndSettle();
      final alertsBefore = fakeSound.newOrderAlerts;

      await fakeFirestore.createOrder(
        DeliveryOrder(
          id: '',
          customerId: 'uid-2',
          customerName: 'Novo Cliente',
          customerAddress: 'Rua das Palmeiras, 50',
          restaurantId: sampleOrder.restaurantId,
          restaurantName: sampleOrder.restaurantName,
          restaurantOwnerId: sampleOrder.restaurantOwnerId,
          items: sampleOrder.items,
          subtotal: sampleOrder.subtotal,
          deliveryFee: sampleOrder.deliveryFee,
          discount: 0,
          total: sampleOrder.total,
          paymentMethod: PaymentMethod.pix,
          paymentStatus: 'pago',
          paymentDetails: 'PIX Instantâneo',
          status: OrderStatus.waitingRestaurant,
          createdAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeSound.newOrderAlerts, alertsBefore + 1);
      expect(
        find.textContaining('Novo pedido de Novo Cliente'),
        findsOneWidget,
      );

      // 4. Restaurante avança pedido para "Chamar motoboy" (pronto_para_entrega)
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await tester.tap(find.text('Iniciar preparo'));
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await tester.tap(find.text('Chamar motoboy'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Sai da conta restaurante e cadastra conta MOTOBOY
      await tester.tap(find.text('Perfil'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sair da conta'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair da conta'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      await tester.ensureVisible(find.text('Cadastre-se'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastre-se'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('account_type_motoboy')));
      await tester.pumpAndSettle();

      final motoboyFields = find.byType(TextFormField);
      await tester.enterText(motoboyFields.at(0), 'Carlos Motoboy');
      await tester.enterText(motoboyFields.at(1), 'carlos@motoboy.com');
      await tester.enterText(motoboyFields.at(2), '11977777777');
      await tester.enterText(motoboyFields.at(3), 'Moto CG 160');
      await tester.enterText(
        find.byKey(const Key('motoboy_plate_field')),
        'ABC1D23',
      );
      await tester.enterText(motoboyFields.at(5), '123456');
      await tester.enterText(motoboyFields.at(6), '123456');

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Cadastrar como Motoboy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar como Motoboy'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Motoboy aguarda envio de documentos e aprovação do administrador mostrando a placa cadastrada
      expect(find.text('Envie seus documentos'), findsOneWidget);
      expect(
        find.byKey(const Key('partner_gate_send_documents_button')),
        findsOneWidget,
      );
      expect(find.text('Placa ABC-1D23'), findsOneWidget);
      expect(find.text('Entregas Disponíveis'), findsNothing);

      // Administrador aprova o motoboy -> libera automaticamente em tempo real
      fakeFirestore.adminApproveUser(fakeAuth.currentUser!.uid);
      await tester.pumpAndSettle(const Duration(seconds: 5));

      // Motoboy vê a entrega pronta com o valor do ganho
      expect(find.text('Entregas Disponíveis'), findsOneWidget);
      expect(find.textContaining('Ganhe R\$'), findsOneWidget);

      // Motoboy fica offline pelo botão do topo -> pausa novas corridas
      await tester.tap(find.byKey(const Key('motoboy_online_toggle_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('motoboy_offline_state')), findsOneWidget);
      expect(find.text('Você está offline'), findsOneWidget);
      expect(
        fakeFirestore._profiles[fakeAuth.currentUser!.uid]?.isOnline,
        isFalse,
      );

      // Motoboy volta a ficar online -> exibe notificação interativa com arrastar para aceitar
      await tester.tap(find.byKey(const Key('motoboy_go_online_button')));
      await tester.pumpAndSettle();
      expect(
        fakeFirestore._profiles[fakeAuth.currentUser!.uid]?.isOnline,
        isTrue,
      );
      expect(
        find.byKey(const Key('motoboy_incoming_offer_overlay')),
        findsOneWidget,
      );

      // Arraste curto não aceita (volta ao início)
      await tester.drag(
        find.byKey(const Key('motoboy_notification_swipe_slider')),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('motoboy_incoming_offer_overlay')),
        findsOneWidget,
      );

      // Arrasta o dedo até o final no controle da notificação (igual iFood) para aceitar a entrega
      await tester.drag(
        find.byKey(const Key('motoboy_notification_swipe_slider')),
        const Offset(420, 0),
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));

    final acceptedOrder = fakeFirestore._orders.firstWhere(
      (o) => o.id == sampleOrder.id,
    );
    expect(acceptedOrder.courierVehicle, contains('ABC-1D23'));
    expect(
      fakeFirestore._profiles.values.any((p) => p.vehiclePlate == 'ABC-1D23'),
      isTrue,
    );
    expect(find.text('Minhas Entregas'), findsOneWidget);
    expect(find.text('Meus ganhos'), findsWidgets);

    // Ao aceitar a corrida, abre automaticamente o Waze na Etapa 1 (retirada na loja)
    expect(fakeNavigation.openedRoutes.length, 1);
    expect(fakeNavigation.openedRoutes.first.app, CourierNavApp.waze);
    expect(fakeNavigation.openedRoutes.first.stage, 'retirada');

    // Motoboy marca "Já retirei" -> avança para Etapa 2 e abre Waze para o cliente
    await tester.ensureVisible(
      find.byKey(const Key('motoboy_mark_picked_up_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('motoboy_mark_picked_up_button')));
    await tester.pumpAndSettle();
    expect(fakeNavigation.openedRoutes.length, 2);
    expect(fakeNavigation.openedRoutes.last.app, CourierNavApp.waze);
    expect(fakeNavigation.openedRoutes.last.stage, 'entrega');
    expect(find.text('Etapa 2/2 • Entregar ao cliente'), findsOneWidget);
    expect(fakeNavigation.openedRoutes.first.address, 'Rua Bela Cintra, 400, Brasil');
    expect(fakeNavigation.openedRoutes.last.address, sampleOrder.customerAddress);

    fakeNavigation.result = RouteLaunch.failed;
    await tester.ensureVisible(find.text('Waze (Cliente)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Waze (Cliente)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não foi possível abrir o Waze'), findsOneWidget);
    fakeNavigation.result = RouteLaunch.app;
    await tester.tap(find.text('Usar Maps'));
    await tester.pumpAndSettle();
    expect(fakeNavigation.openedRoutes.last.app, CourierNavApp.googleMaps);
    expect(fakeNavigation.openedRoutes.last.stage, 'entrega');

    await tester.ensureVisible(
      find.byKey(const Key('motoboy_refresh_gps_button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('motoboy_refresh_gps_button')));
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(
      tester.element(find.byKey(const Key('motoboy_complete_delivery_button'))),
    ).clearSnackBars();
    await tester.pumpAndSettle();

      // Motoboy tenta confirmar entrega com código errado (bloqueado) e depois com o código correto do cliente
      expect(sampleOrder.deliveryCode, '4829');
      await tester.ensureVisible(
        find.byKey(const Key('motoboy_complete_delivery_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('motoboy_complete_delivery_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Confirmar código de entrega'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('motoboy_delivery_code_input')),
        '0000',
      );
      await tester.tap(
        find.byKey(const Key('motoboy_confirm_code_submit_button')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Código incorreto'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('motoboy_delivery_code_input')),
        '4829',
      );
      await tester.tap(
        find.byKey(const Key('motoboy_confirm_code_submit_button')),
      );
      await tester.pumpAndSettle(const Duration(seconds: 5));

      final finishedOrder = fakeFirestore._orders.firstWhere(
        (o) => o.id == sampleOrder.id,
      );
      expect(finishedOrder.deliveryCodeConfirmed, '4829');
      expect(find.text('Entregue'), findsOneWidget);
      expect(find.text('R\$ 8,10'), findsWidgets);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      final navTile = find.byKey(const Key('motoboy_nav_preference_tile'));
      await tester.ensureVisible(navTile);
      await tester.pumpAndSettle();
      await tester.tap(navTile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Testar Waze'));
      await tester.pumpAndSettle();
      expect(fakeNavigation.wazeChecks, 1);
      expect(fakeNavigation.preferredApp, CourierNavApp.waze);

      // Após o pedido entregue, cliente não vê mais "Chat loja" e vê "Ajuda (SAC)"
      await tester.scrollUntilVisible(
        find.text('Sair da conta'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sair da conta'));
      await tester.pumpAndSettle();

      final clientLoginFields = find.byType(TextFormField);
      await tester.enterText(clientLoginFields.at(0), 'maria@saborja.com');
      await tester.enterText(clientLoginFields.at(1), '123456');
      await tester.ensureVisible(find.text('Entrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pedidos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entregue'));
      await tester.pumpAndSettle();

      expect(find.text('Chat loja'), findsNothing);
      expect(find.byKey(const Key('tracking_sac_help_button')), findsOneWidget);

      // Cliente abre a tela de avaliação com checkboxes + estrelas do estabelecimento e motoboy
      await tester.ensureVisible(
        find.byKey(const Key('open_order_feedback_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_order_feedback_button')));
      await tester.pumpAndSettle();

      expect(find.text('Avaliar Pedido'), findsOneWidget);
      await tester.tap(find.byKey(const Key('feedback_store_star_4')));
      await tester.ensureVisible(find.byKey(const Key('feedback_pos_cb_0')));
      await tester.tap(find.byKey(const Key('feedback_pos_cb_0')));
      await tester.ensureVisible(find.byKey(const Key('feedback_neg_cb_0')));
      await tester.tap(find.byKey(const Key('feedback_neg_cb_0')));
      await tester.ensureVisible(
        find.byKey(const Key('feedback_courier_star_5')),
      );
      await tester.tap(find.byKey(const Key('feedback_courier_star_5')));
      await tester.ensureVisible(
        find.byKey(const Key('feedback_courier_pos_cb_0')),
      );
      await tester.tap(find.byKey(const Key('feedback_courier_pos_cb_0')));
      await tester.ensureVisible(
        find.byKey(const Key('feedback_comment_field')),
      );
      await tester.enterText(
        find.byKey(const Key('feedback_comment_field')),
        'Excelente atendimento e motoboy muito educado!',
      );
      await tester.tap(find.byKey(const Key('feedback_submit_button')));
      await tester.pumpAndSettle();

      final ratedOrder = fakeFirestore._orders.firstWhere(
        (o) => o.id == sampleOrder.id,
      );
      expect(ratedOrder.rating, 4.0);
      expect(ratedOrder.courierRating, 5.0);
      expect(ratedOrder.positiveTags, contains('Produto de qualidade'));
      expect(ratedOrder.negativeTags, contains('Demorou para entregar'));
      expect(ratedOrder.courierTags, contains('Entregador educado'));
      expect(
        ratedOrder.reviewComment,
        'Excelente atendimento e motoboy muito educado!',
      );
      expect(
        find.byKey(const Key('order_feedback_summary_card')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Login com Google e Apple substitui visitante e suspensão em tempo real alerta motoboy e estabelecimento',
    (WidgetTester tester) async {
      // 1. Login mostra Google e Apple e não mostra Visitante
      await tester.pumpWidget(const MyApp());
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(find.text('Entrar como visitante'), findsNothing);
      expect(find.byKey(const Key('login_google_button')), findsOneWidget);
      expect(find.byKey(const Key('login_apple_button')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('login_google_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('login_google_button')));
      await tester.pumpAndSettle();
      expect(find.text('Início'), findsOneWidget);
      expect(find.text('Pedidos'), findsOneWidget);

      // 2. Suspensão em tempo real de Motoboy exibe popup e tela de conta suspensa
      final motoUser = await fakeAuth.registerWithEmailAndPassword(
        name: 'Henrique Moto',
        email: 'henrique@saborja.com',
        password: '123456',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: motoUser.uid,
          name: 'Henrique Moto',
          email: 'henrique@saborja.com',
          phone: '6198771315',
          selectedAddress: 'Rua A',
          savedAddresses: const [DeliveryAddress.legacy('Rua A')],
          favoriteRestaurantIds: const [],
          accountType: 'motoboy',
          vehicle: 'Honda CG 160',
          vehiclePlate: 'ABC-1234',
          approvalStatus: 'aprovado',
        ),
        isNew: true,
      );

      await tester.pumpWidget(const MyApp(key: ValueKey('moto-session')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Entregas Disponíveis'), findsOneWidget);

      fakeFirestore.adminApproveUser(
        motoUser.uid,
        status: 'suspenso',
        reason: 'Revisão cadastral obrigatória',
      );
      await tester.pumpAndSettle();

      expect(find.text('Aviso: Conta suspensa'), findsOneWidget);
      expect(find.text('Revisão cadastral obrigatória'), findsWidgets);
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();

      expect(find.text('Conta suspensa'), findsOneWidget);
      expect(
        find.byKey(const Key('partner_gate_support_button')),
        findsOneWidget,
      );

      // 3. Suspensão em tempo real de Estabelecimento exibe popup e banner no app do restaurante
      final restUser = await fakeAuth.registerWithEmailAndPassword(
        name: 'Dono DW',
        email: 'dw@saborja.com',
        password: '123456',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: restUser.uid,
          name: 'Dono DW',
          email: 'dw@saborja.com',
          phone: '61999990000',
          selectedAddress: 'Rua B',
          savedAddresses: const [DeliveryAddress.legacy('Rua B')],
          favoriteRestaurantIds: const [],
          accountType: 'restaurante',
          approvalStatus: 'aprovado',
        ),
        isNew: true,
      );
      final restId = await fakeFirestore.createRestaurant(
        RestaurantModel(
          id: '',
          ownerId: restUser.uid,
          name: 'DW Bebidas',
          category: 'Bebidas',
          description: 'Bebidas geladas',
          address: 'Av. Principal, 100',
          deliveryTime: '20-30 min',
          deliveryFee: 0,
          distance: '1,2 km',
          promoTag: 'Novo',
          rating: 5.0,
        ),
      );

      await tester.pumpWidget(const MyApp(key: ValueKey('rest-session')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Pedidos Recebidos'), findsOneWidget);

      fakeFirestore.adminModerateRestaurant(
        restId,
        status: 'suspenso',
        reason: 'Pausa administrativa temporária',
      );
      await tester.pumpAndSettle();

      expect(find.text('Aviso: Estabelecimento suspenso'), findsOneWidget);
      expect(find.text('Pausa administrativa temporária'), findsWidgets);
      await tester.tap(find.text('Entendi'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('suspended_store_banner')), findsOneWidget);
      expect(find.textContaining('DW Bebidas'), findsWidgets);
    },
  );

  testWidgets(
    'Detecção automática de país pelo GPS (Portugal € vs Brasil R\$) e Configurações do app',
    (WidgetTester tester) async {
      // Simula aparelho localizado em Lisboa, Portugal
      const lisbonPoint = LatLng(38.7223, -9.1393);
      AppServices.location = _FakeLocationService(
        overridePoint: lisbonPoint,
        overrideAddress: const DeliveryAddress(
          region: AppRegion.pt,
          street: 'Av. da Liberdade',
          number: '100',
          city: 'Lisboa',
          postalCode: '1250-096',
          point: lisbonPoint,
        ),
      );

      await tester.pumpWidget(const MyApp(key: ValueKey('pt-session')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Login fica limpo sem o seletor manual de país
      expect(find.byKey(const Key('region_select_pt')), findsNothing);
      expect(find.byKey(const Key('region_select_br')), findsNothing);

      // País detectado automaticamente pelo GPS em Lisboa -> Portugal (€)
      expect(AppServices.region.current, AppRegion.pt);
      expect(AppServices.region.autoDetectByGps, isTrue);
      expect(AppServices.region.formatPrice(12.5), '€ 12,50');
      expect(AppRegion.pt.isValidVehiclePlate('AA-00-AA'), isTrue);
      expect(AppRegion.pt.isValidVehiclePlate('ABC-1D23'), isFalse);
      expect(AppRegion.br.isValidVehiclePlate('ABC-1D23'), isTrue);

      // Vai para cadastro de Motoboy já adaptado às regras de Portugal
      await tester.ensureVisible(find.text('Cadastre-se'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastre-se'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Motoboy'));
      await tester.pumpAndSettle();
      expect(find.text('Matrícula da moto'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Tiago Lisboa');
      await tester.enterText(fields.at(1), 'tiago@trazai.pt');
      await tester.enterText(fields.at(2), '912345678');
      await tester.enterText(fields.at(3), 'Honda PCX 125');
      await tester.enterText(
        find.byKey(const Key('motoboy_plate_field')),
        'AA00AA',
      );
      await tester.enterText(fields.at(5), '123456');
      await tester.enterText(fields.at(6), '123456');

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Cadastrar como Motoboy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadastrar como Motoboy'));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      final ptProfile = fakeFirestore._profiles[fakeAuth.currentUser!.uid];
      expect(ptProfile?.countryCode, 'PT');
      expect(ptProfile?.vehiclePlate, 'AA-00-AA');
      expect(find.text('Placa AA-00-AA'), findsOneWidget);

      // Aprova motoboy e testa a nova tela de Configurações do Aplicativo
      fakeFirestore.adminApproveUser(fakeAuth.currentUser!.uid);
      await tester.pumpAndSettle(const Duration(seconds: 5));

      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('open_app_settings_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open_app_settings_tile')));
      await tester.pumpAndSettle();

      expect(find.text('Configurações do Aplicativo'), findsOneWidget);
      expect(
        find.byKey(const Key('settings_country_rules_card')),
        findsOneWidget,
      );
      expect(find.textContaining('MB WAY, Multibanco, Cartão'), findsWidgets);

      // Troca manualmente para Brasil (R$) nas Configurações -> aplica regras do Brasil
      await tester.ensureVisible(find.byKey(const Key('settings_country_br')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_country_br')));
      await tester.pumpAndSettle();

      expect(AppServices.region.current, AppRegion.br);
      expect(AppServices.region.autoDetectByGps, isFalse);
      expect(find.textContaining('PIX, Cartão'), findsWidgets);
    },
  );

  for (final desktop in [true, false]) {
    final layout = desktop ? 'desktop' : 'celular';
    testWidgets('Contraste de Perfil & Fiscal ao trocar o tema no $layout', (tester) async {
      tester.view.physicalSize =
          desktop ? const Size(1440, 900) : const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final owner = await fakeAuth.signInWithGoogle();
      await fakeFirestore.createRestaurant(RestaurantModel.fromMap('', {
        'name': 'Mercearia', 'ownerId': owner.uid,
      }));

      Future<void> render(ThemeMode mode) async {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          home: const RestaurantShellPage(),
        ));
        await tester.pumpAndSettle();
      }

      await render(ThemeMode.light);
      await tester.tap(find.text(desktop ? 'Perfil & Fiscal' : 'Perfil'));
      await tester.pumpAndSettle();
      final payouts = find.textContaining('Os repasses lançados');
      final scrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      for (final mode in [ThemeMode.light, ThemeMode.dark, ThemeMode.light]) {
        await render(mode);
        for (final label in [
          find.text('Configurações do aplicativo'),
          find.textContaining('GPS automático'),
          find.textContaining('Configurações fiscais ('),
          payouts,
        ]) {
          if (label == payouts) {
            await tester.scrollUntilVisible(label, 200, scrollable: scrollable);
          } else {
            await tester.ensureVisible(label);
          }
          await tester.pumpAndSettle();
          final card = tester.widget<Card>(
            find.ancestor(of: label, matching: find.byType(Card)),
          );
          final text = tester.widget<RichText>(
            find.descendant(of: label, matching: find.byType(RichText)),
          );
          final background = card.color!;
          expect(background, AppPalette.surfaceOf(tester.element(label)));
          final fg = Color.alphaBlend(
            text.text.style!.color!, background,
          ).computeLuminance();
          final bg = background.computeLuminance();
          final contrast = fg > bg
              ? (fg + 0.05) / (bg + 0.05)
              : (bg + 0.05) / (fg + 0.05);
          expect(contrast, greaterThanOrEqualTo(4.5), reason: '$label em $mode');
        }
        if (!desktop) {
          expect(
            tester.getBottomLeft(payouts).dy,
            lessThan(tester.getTopLeft(find.byType(NavigationBar)).dy),
          );
        }
      }
    });
  }

  testWidgets(
    'Configurações fiscais do estabelecimento validam e salvam CNPJ (BR) e Contribuinte/NIF (PT)',
    (WidgetTester tester) async {
      // Validação matemática real de CNPJ (Brasil) e NIF/Contribuinte (Portugal)
      expect(AppRegion.isValidBrazilianCnpj('11.222.333/0001-81'), isTrue);
      expect(AppRegion.isValidBrazilianCnpj('11.222.333/0001-99'), isFalse);
      expect(AppRegion.isValidPortugueseNif('509442013'), isTrue);
      expect(AppRegion.isValidPortugueseNif('509442010'), isFalse);

      // Cria conta de estabelecimento em Portugal e testa Configurações Fiscais (NIF)
      const lisbonPoint = LatLng(38.7223, -9.1393);
      AppServices.location = _FakeLocationService(
        overridePoint: lisbonPoint,
        overrideAddress: const DeliveryAddress(
          region: AppRegion.pt,
          street: 'Av. da Liberdade',
          number: '100',
          city: 'Lisboa',
          postalCode: '1250-096',
          point: lisbonPoint,
        ),
      );
      final storeUser = await fakeAuth.registerWithEmailAndPassword(
        name: 'Tasca do Chiado',
        email: 'tasca@trazai.pt',
        password: '123456',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: storeUser.uid,
          name: 'Tasca do Chiado',
          email: 'tasca@trazai.pt',
          phone: '912345678',
          selectedAddress: '',
          savedAddresses: const [],
          favoriteRestaurantIds: const [],
          countryCode: 'PT',
          accountType: 'restaurante',
          approvalStatus: 'aprovado',
        ),
        isNew: true,
      );
      final storeId = await fakeFirestore.createRestaurant(
        RestaurantModel(
          id: '',
          ownerId: storeUser.uid,
          name: 'Tasca do Chiado',
          category: 'Alimentação',
          description: 'Cozinha portuguesa',
          address: 'Rua Garrett, 45 - Lisboa',
          deliveryTime: '25-35 min',
          deliveryFee: 0,
          distance: '1,5 km',
          promoTag: 'Novo',
          rating: 5.0,
          countryCode: 'PT',
        ),
      );

      await tester.pumpWidget(const MyApp(key: ValueKey('fiscal-pt-session')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('restaurant_fiscal_settings_tile')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('restaurant_fiscal_settings_tile')));
      await tester.pumpAndSettle();

      expect(find.text('Configurações Fiscais'), findsOneWidget);
      expect(find.textContaining('Nº de Contribuinte (NIF)'), findsWidgets);

      // Testa rejeição de NIF inválido
      await tester.enterText(
        find.byKey(const Key('fiscal_tax_id_field')),
        '509442010',
      );
      await tester.enterText(
        find.byKey(const Key('fiscal_legal_name_field')),
        'Tasca do Chiado Lda.',
      );
      await tester.tap(find.byKey(const Key('fiscal_save_button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('NIF / Contribuinte inválido'), findsOneWidget);

      // Informa NIF português válido e salva
      await tester.enterText(
        find.byKey(const Key('fiscal_tax_id_field')),
        '509442013',
      );
      await tester.enterText(
        find.byKey(const Key('fiscal_state_reg_field')),
        'CAE 56101',
      );
      await tester.tap(find.byKey(const Key('fiscal_save_button')));
      await tester.pumpAndSettle();

      final updatedOwner = fakeFirestore._profiles[storeUser.uid];
      final updatedStore =
          fakeFirestore._restaurants.firstWhere((r) => r.id == storeId);
      expect(updatedOwner?.taxId, '509 442 013');
      expect(updatedOwner?.legalName, 'Tasca do Chiado Lda.');
      expect(updatedStore.taxId, '509 442 013');
      expect(updatedStore.stateRegistration, 'CAE 56101');
    },
  );

  testWidgets(
    'Modo Monitor Web/Desktop (KDS 3 colunas + auto-impressão ao aceitar)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final owner = await fakeAuth.registerWithEmailAndPassword(
        name: 'Balcão Burger',
        email: 'balcao@trazai.com',
        password: '123456',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: owner.uid,
          name: 'Balcão Burger',
          email: 'balcao@trazai.com',
          phone: '11999998888',
          selectedAddress: '',
          savedAddresses: const [],
          favoriteRestaurantIds: const [],
          accountType: 'restaurante',
          approvalStatus: 'aprovado',
        ),
        isNew: true,
      );
      final storeId = await fakeFirestore.createRestaurant(
        RestaurantModel(
          id: '',
          ownerId: owner.uid,
          name: 'Balcão Burger',
          category: 'Alimentação',
          description: 'Lanches artesanais',
          address: 'Av. Paulista, 500 - São Paulo',
          deliveryTime: '20-30 min',
          deliveryFee: 0,
          distance: '1,0 km',
          promoTag: 'Novo',
          rating: 5.0,
        ),
      );
      await fakeFirestore.createOrder(
        DeliveryOrder(
          id: '',
          customerId: 'cliente-kds',
          customerName: 'Lucas Monitor',
          customerAddress: 'Rua Augusta, 120',
          restaurantId: storeId,
          restaurantName: 'Balcão Burger',
          restaurantOwnerId: owner.uid,
          items: const [
            OrderLineItem(
              dishId: 'd-kds',
              name: 'Smash Duplo',
              restaurantName: 'Balcão Burger',
              unitPrice: 32.0,
              quantity: 1,
            ),
          ],
          subtotal: 32.0,
          deliveryFee: 6.0,
          discount: 0,
          total: 41.8,
          paymentMethod: PaymentMethod.pix,
          paymentStatus: 'pago',
          paymentDetails: 'PIX Instantâneo',
          status: OrderStatus.waitingRestaurant,
          createdAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(const MyApp(key: ValueKey('kds-monitor-session')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Verifica sidebar desktop e quadro Kanban de 3 colunas
      expect(find.byKey(const Key('restaurant_desktop_sidebar')), findsOneWidget);
      expect(find.byKey(const Key('restaurant_monitor_kds_board')), findsOneWidget);
      expect(find.text('Novos Pedidos'), findsOneWidget);
      expect(find.text('Em Preparo'), findsOneWidget);
      expect(find.text('Pronto & Em Rota'), findsOneWidget);
      expect(find.text('Smash Duplo'), findsOneWidget);

      // Ativa auto-impressão e aceita o pedido -> imprime automaticamente a comanda
      final printsBefore = fakeReceipts.systemPrintCalls;
      await tester.tap(find.byKey(const Key('toggle_auto_print_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Aceitar pedido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceitar pedido'));
      await tester.pumpAndSettle();

      expect(fakeReceipts.systemPrintCalls, printsBefore + 1);
      expect(find.text('Iniciar preparo'), findsOneWidget);
    },
  );

  testWidgets(
    'Desktop Web: cliente vê barra superior editorial, grade de destaques e lojas sem barra inferior mobile',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = await fakeAuth.registerWithEmailAndPassword(
        name: 'Clara Web',
        email: 'clara@trazai.app',
        password: 'password123',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: client.uid,
          name: 'Clara Web',
          email: 'clara@trazai.app',
          phone: '11988887777',
          selectedAddress: 'Av. Paulista, 1000 - São Paulo',
          savedAddresses: const [],
          favoriteRestaurantIds: const [],
          accountType: 'cliente',
          countryCode: 'BR',
        ),
        isNew: true,
      );

      await tester.pumpWidget(
        const MyApp(key: ValueKey('customer-desktop-web-session')),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Barra superior desktop presente e NavigationBar mobile ausente
      expect(find.byKey(const Key('customer_desktop_topbar')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Destaques para você'), findsOneWidget);
      expect(find.text('Estabelecimentos perto de você'), findsOneWidget);
      expect(find.text('Conveniência'), findsOneWidget);
      expect(find.byKey(const Key('desktop_cart_button')), findsOneWidget);

      // Navega para Pedidos e Perfil pela barra superior desktop
      await tester.tap(find.text('Pedidos'));
      await tester.pumpAndSettle();
      expect(find.text('Seus pedidos aparecerão aqui'), findsOneWidget);

      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      expect(find.text('Meu Perfil'), findsOneWidget);
      expect(find.text('Região ativa'), findsOneWidget);
      expect(find.text('Ajuda e SAC da plataforma'), findsOneWidget);
    },
  );

  testWidgets(
    'Meu Perfil no desktop reúne favoritos, cupons e os atalhos da conta',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await fakeAuth.signInWithGoogle();
      fakeFirestore.seededCoupons.add(
        const CouponModel(
          id: 'cupom_admin_1',
          code: 'BEMVINDO20',
          type: 'percent',
          value: 20,
          minOrderValue: 0,
          active: true,
        ),
      );
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme,
        home: const HomePage(),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perfil'));
      await tester.pumpAndSettle();
      final account = find.text('Minha conta');
      final benefits = find.text('Benefícios');
      expect(tester.getTopLeft(account).dy, tester.getTopLeft(benefits).dy);
      expect(tester.getTopLeft(account).dx, lessThan(tester.getTopLeft(benefits).dx));
      expect(find.byKey(const Key('client_profile_avatar_button')), findsOneWidget);
      expect(find.byKey(const Key('client_settings_support_tile')).hitTestable(), findsOneWidget);
      expect(find.byKey(const Key('profile_referral_whatsapp_button')).hitTestable(), findsOneWidget);

      await tester.tap(find.text('Favoritos').first);
      await tester.pumpAndSettle();
      expect(find.text('Mercado Express 24h'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cupons'));
      await tester.pumpAndSettle();
      expect(find.text('Cupons disponíveis'), findsOneWidget);
      await tester.tap(find.text('Aplicar cupom'));
      await tester.pumpAndSettle();
      expect(find.text('Cupom ativo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('profile_apply_coupon')));
      await tester.pumpAndSettle();
      expect(find.text('Destaques para você'), findsOneWidget);
    },
  );

  testWidgets(
    'Verificação KYC de motoboy: envia RG/CNH/Selfie/CRLV, recebe pedido de reenvio e aprovação',
    (WidgetTester tester) async {
      final courier = await fakeAuth.registerWithEmailAndPassword(
        name: 'Lucas Entregador',
        email: 'lucas.moto@trazai.com',
        password: 'password123',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: courier.uid,
          name: 'Lucas Entregador',
          email: 'lucas.moto@trazai.com',
          phone: '11999997777',
          selectedAddress: '',
          savedAddresses: const [],
          favoriteRestaurantIds: const [],
          vehicle: 'Honda CG 160',
          vehiclePlate: 'ABC-1D23',
          countryCode: 'BR',
          accountType: 'motoboy',
          approvalStatus: 'pendente',
          documentsStatus: CourierKycStatus.pendingSubmission,
        ),
        isNew: true,
      );

      await tester.pumpWidget(
        const MyApp(key: ValueKey('motoboy-kyc-flow-session')),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Gate mostra pedido de envio de documentos (RG/CNH e Selfie)
      expect(find.text('Envie seus documentos'), findsOneWidget);
      expect(
        find.byKey(const Key('partner_gate_send_documents_button')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('partner_gate_send_documents_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('partner_gate_send_documents_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Verificação de Documentos'), findsOneWidget);

      // Preenche CPF válido, RG, CNH (11 dígitos), validade e placa
      await tester.enterText(
        find.byKey(const Key('kyc_tax_id_field')),
        '52998224725',
      );
      await tester.enterText(
        find.byKey(const Key('kyc_identity_doc_field')),
        '12.345.678-9',
      );
      await tester.enterText(
        find.byKey(const Key('kyc_driver_license_field')),
        '01234567890',
      );
      await tester.enterText(
        find.byKey(const Key('kyc_license_expiry_field')),
        '10/2029',
      );

      // Anexa as 4 fotos obrigatórias via galeria simulada
      for (final slot in const [
        ('kyc_pick_cnh_front', 'cnh_front'),
        ('kyc_pick_cnh_back', 'cnh_back'),
        ('kyc_pick_selfie', 'selfie'),
        ('kyc_pick_vehicle_doc', 'vehicle_doc'),
      ]) {
        await tester.ensureVisible(find.byKey(Key(slot.$1)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key(slot.$1)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('kyc_source_gallery_${slot.$2}')));
        await tester.pumpAndSettle();
      }

      // Aceita LGPD e envia
      await tester.ensureVisible(
        find.byKey(const Key('kyc_lgpd_consent_checkbox')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('kyc_lgpd_consent_checkbox')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('submit_courier_kyc_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('submit_courier_kyc_button')));
      await tester.pumpAndSettle();

      // Verifica persistência privada dos documentos e status 'em_analise'
      final savedKyc = await fakeFirestore.getCourierKycDocuments(courier.uid);
      expect(savedKyc, isNotNull);
      expect(savedKyc!.nationalTaxId, '529.982.247-25');
      expect(savedKyc.driverLicenseNumber, '01234567890');
      expect(savedKyc.lgpdConsent, isTrue);
      expect(find.text('2. Documentos enviados'), findsOneWidget);

      // Admin solicita reenvio com motivo -> Gate mostra o motivo ao vivo
      fakeFirestore.adminReviewCourierKyc(
        courier.uid,
        documentsStatus: CourierKycStatus.rejected,
        reason: 'Foto da CNH borrada',
        approvalStatus: 'pendente',
      );
      await tester.pumpAndSettle();
      expect(find.text('Reenvie seus documentos'), findsOneWidget);
      expect(find.textContaining('Foto da CNH borrada'), findsOneWidget);

      // Admin aprova documentos e libera motoboy -> abre MotoboyShellPage
      fakeFirestore.adminReviewCourierKyc(
        courier.uid,
        documentsStatus: CourierKycStatus.approved,
        reason: '',
        approvalStatus: 'aprovado',
      );
      await tester.pumpAndSettle();
      expect(find.text('Entregas Disponíveis'), findsOneWidget);
    },
  );

  testWidgets(
    'Pacote avançado (Itens 1, 2, 4, 5, 6, 7 e 8): grupos obrigatórios, gorjeta 100%, cashback, estoque, horários, financeiro e CNH/meta diária',
    (WidgetTester tester) async {
      // 1) Verifica split de gorjeta 100% para o motoboy (0% taxa plataforma sobre gorjeta)
      final pricingWithTip = DeliveryPricingService.calculateBreakdown(
        subtotal: 50.0,
        distanceKm: 3.0,
        courierTip: 5.0,
      );
      final pricingNoTip = DeliveryPricingService.calculateBreakdown(
        subtotal: 50.0,
        distanceKm: 3.0,
      );
      expect(pricingWithTip.platformTotalRevenue, pricingNoTip.platformTotalRevenue);
      expect(
        DeliveryPricingService.round2(
          pricingWithTip.courierNetPayout - pricingNoTip.courierNetPayout,
        ),
        5.0,
      );
      expect(
        DeliveryPricingService.round2(
          pricingWithTip.customerTotal - pricingNoTip.customerTotal,
        ),
        5.0,
      );

      // 2) Verifica horários automáticos por dia da semana
      final mondayClosedStore = RestaurantModel(
        id: 'sched-1',
        ownerId: 'owner-1',
        name: 'Loja Agendada',
        category: 'Mercado',
        description: '',
        address: 'Rua A, 10',
        deliveryTime: '20-30 min',
        deliveryFee: 0,
        distance: '1,0 km',
        promoTag: '',
        rating: 4.9,
        autoScheduleEnabled: true,
        weeklySchedule: const {
          'mon': DaySchedule(enabled: false, open: '09:00', close: '18:00'),
          'tue': DaySchedule(enabled: true, open: '09:00', close: '18:00'),
        },
        cashbackPercent: 5.0,
      );
      expect(
        mondayClosedStore.effectiveIsOpen(DateTime(2026, 12, 21, 12, 0)), // Segunda
        isFalse,
      );
      expect(
        mondayClosedStore.effectiveIsOpen(DateTime(2026, 12, 22, 12, 0)), // Terça 12h
        isTrue,
      );
      expect(
        mondayClosedStore.effectiveIsOpen(DateTime(2026, 12, 22, 20, 0)), // Terça 20h
        isFalse,
      );

      // 3) Verifica alerta automático de vencimento de CNH (<= 30 dias e vencida)
      final soonInfo = CnhExpiryHelper.evaluate(
        '01/01/2027',
        now: DateTime(2026, 12, 20),
      );
      expect(soonInfo.isExpiringSoon, isTrue);
      final expiredInfo = CnhExpiryHelper.evaluate(
        '11/2026',
        now: DateTime(2026, 12, 20),
      );
      expect(expiredInfo.isExpired, isTrue);

      // 4) Dashboard financeiro da loja (Item 6)
      final owner = await fakeAuth.registerWithEmailAndPassword(
        name: 'Mercado Central',
        email: 'fin@trazai.com',
        password: 'password123',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: owner.uid,
          name: 'Mercado Central',
          email: 'fin@trazai.com',
          phone: '11999991111',
          selectedAddress: '',
          savedAddresses: const [],
          favoriteRestaurantIds: const [],
          accountType: 'restaurante',
          approvalStatus: 'aprovado',
        ),
        isNew: true,
      );
      await fakeFirestore.createOrder(
        DeliveryOrder(
          id: '',
          customerId: 'cli-fin',
          customerName: 'Ana Cliente',
          customerAddress: 'Rua B, 50',
          restaurantId: 'r-fin',
          restaurantName: 'Mercado Central',
          restaurantOwnerId: owner.uid,
          items: const [
            OrderLineItem(
              dishId: 'd-fin',
              name: 'Combo Família',
              restaurantName: 'Mercado Central',
              unitPrice: 80.0,
              quantity: 1,
            ),
          ],
          subtotal: 80.0,
          deliveryFee: 6.0,
          discount: 0.0,
          total: 94.6,
          restaurantNetPayout: 72.0,
          restaurantPlatformFee: 8.0,
          paymentMethod: PaymentMethod.pix,
          paymentStatus: 'pago',
          paymentDetails: 'PIX',
          status: OrderStatus.delivered,
          createdAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        const MyApp(key: ValueKey('merchant-finance-session')),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Financeiro'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('restaurant_finance_dashboard')),
        findsOneWidget,
      );
      expect(find.text('Combo Família'), findsOneWidget);
      expect(find.byKey(const Key('restaurant_finance_export_csv')), findsOneWidget);

      // 5) Motoboy vê banner de CNH prestes a vencer + Meta Diária de Entregas
      await fakeAuth.signOut();
      final moto = await fakeAuth.registerWithEmailAndPassword(
        name: 'Pedro Rápido',
        email: 'pedro.moto@trazai.com',
        password: 'password123',
      );
      await fakeFirestore.upsertUserProfile(
        UserProfile(
          uid: moto.uid,
          name: 'Pedro Rápido',
          email: 'pedro.moto@trazai.com',
          phone: '11988886666',
          selectedAddress: '',
          savedAddresses: const [],
          favoriteRestaurantIds: const [],
          vehicle: 'Honda CG 160',
          vehiclePlate: 'XYZ-9A88',
          accountType: 'motoboy',
          approvalStatus: 'aprovado',
          documentsStatus: CourierKycStatus.approved,
          cnhExpiryDate: '31/12/2026',
        ),
        isNew: true,
      );

      await tester.pumpWidget(
        const MyApp(key: ValueKey('motoboy-goals-cnh-session')),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('motoboy_cnh_expiry_banner')),
        findsOneWidget,
      );
      await tester.tap(find.text('Em rota').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('motoboy_daily_goal_card')), findsOneWidget);
    },
  );

  testWidgets(
    'Roteamento real pelas ruas atualiza frete no Checkout e desenha polilinha + ETA no Rastreio',
    (WidgetTester tester) async {
      final fakeFirestore = _FakeFirestoreService();
      final fakeAuth = _FakeAuthService();
      AppServices.auth = fakeAuth;
      AppServices.firestore = fakeFirestore;
      AppServices.region = RegionService();
      AppServices.routing = _FakeRoadRoutingService(
        const RouteResult(
          distanceKm: 4.2,
          durationMinutes: 12,
          polylinePoints: [
            LatLng(-15.7939, -47.8828),
            LatLng(-15.7975, -47.8890),
            LatLng(-15.8012, -47.8960),
            LatLng(-15.8050, -47.9010),
          ],
          isRealRoadRoute: true,
          providerName: 'OSRM',
        ),
      );
      addTearDown(AppServices.resetDefaults);

      // 1) Checkout recebe rota real de 4,2 km e ~12 min
      const store = RestaurantModel(
        id: 'store-route',
        name: 'Mercado Rota Real',
        category: 'Mercado',
        description: 'Entrega rápida',
        ownerId: 'owner-1',
        deliveryTime: '20-30 min',
        deliveryFee: 5.0,
        rating: 4.9,
        distance: '4,2 km',
        promoTag: '',
        address: 'SCS Quadra 1, Brasília - DF',
        latitude: -15.7939,
        longitude: -47.8828,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: CheckoutPage(
            restaurant: store,
            items: const [
              OrderLineItem(
                dishId: 'd-1',
                name: 'Água Mineral 5L',
                restaurantName: 'Mercado Rota Real',
                unitPrice: 20.0,
                quantity: 1,
              ),
            ],
            destination: const DeliveryAddress(
              street: 'SQS 308 Bloco B',
              city: 'Brasília',
              region: AppRegion.br,
              point: LatLng(-15.8050, -47.9010),
            ),
            customerName: 'Cliente Rota',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('checkout_route_eta_label')), findsOneWidget);
      expect(find.textContaining('Rota real: 4,2 km (~12 min em trânsito)'),
          findsOneWidget);
      // Frete 4,2 km = R$ 4,00 base + 4,2 * R$ 2,00 = R$ 12,40
      expect(find.textContaining('Entrega (4,2 km)'), findsOneWidget);

      // 2) OrderTrackingPage desenha os 4 pontos reais da rua + badge de ETA ao vivo
      final orderId = await fakeFirestore.createOrder(
        DeliveryOrder(
          id: '',
          customerId: 'cust-1',
          customerName: 'Cliente Rota',
          customerAddress: 'SQS 308 Bloco B',
          restaurantId: store.id,
          restaurantName: store.name,
          restaurantOwnerId: store.ownerId,
          items: const [
            OrderLineItem(
              dishId: 'd-1',
              name: 'Água Mineral 5L',
              restaurantName: 'Mercado Rota Real',
              unitPrice: 20.0,
              quantity: 1,
            ),
          ],
          subtotal: 20.0,
          deliveryFee: 12.4,
          discount: 0,
          total: 35.64,
          distanceKm: 4.2,
          paymentMethod: PaymentMethod.pix,
          paymentStatus: 'pago',
          paymentDetails: 'PIX',
          status: OrderStatus.onTheWay,
          courierId: 'moto-1',
          courierName: 'Carlos Moto',
          courierVehicle: 'CG 160',
          courierLat: -15.7939,
          courierLng: -47.8828,
          destinationLat: -15.8050,
          destinationLng: -47.9010,
          createdAt: DateTime.now(),
        ),
      );
      await fakeFirestore.acceptDeliveryByMotoboy(
        orderId,
        courierId: 'moto-1',
        courierName: 'Carlos Moto',
        courierVehicle: 'CG 160',
        courierLat: -15.7939,
        courierLng: -47.8828,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OrderTrackingPage(orderId: orderId),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      expect(find.byKey(const Key('tracking_live_eta_badge')), findsOneWidget);
      expect(find.text('Chega em ~12 min • 4,2 km'), findsOneWidget);

      final polyLayer =
          tester.widget<PolylineLayer>(find.byType(PolylineLayer));
      expect(polyLayer.polylines.length, 2); // casing branco + traçado vermelho
      expect(polyLayer.polylines.last.points.length, 4);
    },
  );

  testWidgets(
    'Fatura / Nota do Pedido exibe dados fiscais do restaurante (CNPJ/NIF, Razão Social e Regime)',
    (WidgetTester tester) async {
      final fakeFirestore = _FakeFirestoreService();
      final fakeAuth = _FakeAuthService();
      AppServices.auth = fakeAuth;
      AppServices.firestore = fakeFirestore;
      AppServices.receipts = const DefaultReceiptService();
      AppServices.region = RegionService();
      addTearDown(AppServices.resetDefaults);

      final storeId = await fakeFirestore.createRestaurant(
        const RestaurantModel(
          id: '',
          ownerId: 'owner-fiscal',
          name: 'DW Bebidas',
          category: 'Bebidas',
          description: 'Bebidas geladas',
          address: 'Rua das Flores, 100 - Centro',
          deliveryTime: '20-30 min',
          deliveryFee: 5.0,
          distance: '2,0 km',
          promoTag: '',
          rating: 5.0,
          countryCode: 'BR',
          taxId: '11.222.333/0001-81',
          legalName: 'DW Bebidas Ltda',
          taxRegime: 'Simples Nacional',
          stateRegistration: '123.456.789',
        ),
      );

      final order = DeliveryOrder(
        id: 'order-fiscal-1',
        customerId: 'cust-1',
        customerName: 'Jefferson Souza',
        customerAddress: 'SQS 308 Bloco B',
        restaurantId: storeId,
        restaurantName: 'DW Bebidas',
        restaurantOwnerId: 'owner-fiscal',
        items: const [
          OrderLineItem(
            dishId: 'd-1',
            name: 'Coca cola 1,5',
            restaurantName: 'DW Bebidas',
            unitPrice: 6.99,
            quantity: 2,
          ),
        ],
        subtotal: 13.98,
        deliveryFee: 6.0,
        discount: 0,
        total: 21.98,
        distanceKm: 1.0,
        customerPlatformFee: 2.0,
        paymentMethod: PaymentMethod.pix,
        paymentStatus: 'pago',
        paymentDetails: 'PIX',
        status: OrderStatus.accepted,
        countryCode: 'BR',
        createdAt: DateTime(2026, 12, 20, 20, 15),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OrderReceiptPage(order: order, isRestaurant: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('CNPJ: 11.222.333/0001-81'), findsOneWidget);
      expect(find.textContaining('DW BEBIDAS LTDA'), findsOneWidget);
      expect(find.textContaining('IE: 123.456.789'), findsOneWidget);
      expect(find.textContaining('Regime: Simples Nacional'), findsOneWidget);
      expect(
        find.textContaining('Dados fiscais do emissor'),
        findsOneWidget,
      );

      // Valida também formato Portugal (NIF + €) no texto, ESC/POS, chat e PDF
      final ptOrder = DeliveryOrder(
        id: 'order-pt-99',
        customerId: 'cust-pt',
        customerName: 'Ana Silva',
        customerAddress: 'Av. da Liberdade, 10 - Lisboa',
        restaurantId: 'pt-store',
        restaurantName: 'Tasca Lisboa',
        restaurantOwnerId: 'owner-pt',
        items: const [
          OrderLineItem(
            dishId: 'p-1',
            name: 'Pastel de Nata',
            restaurantName: 'Tasca Lisboa',
            unitPrice: 1.50,
            quantity: 4,
          ),
        ],
        subtotal: 6.0,
        deliveryFee: 3.0,
        discount: 0,
        total: 9.9,
        distanceKm: 1.5,
        customerPlatformFee: 0.9,
        paymentMethod: PaymentMethod.mbway,
        paymentStatus: 'pago',
        paymentDetails: 'MB WAY',
        status: OrderStatus.accepted,
        countryCode: 'PT',
        createdAt: DateTime(2026, 12, 20, 20, 15),
      );
      const ptFiscal = ReceiptFiscalInfo(
        taxId: '501234567',
        legalName: 'Tasca Lisboa Lda',
        taxRegime: 'Regime Normal de IVA',
        stateRegistration: '56101',
      );
      final ptPlain = AppServices.receipts.formatPlainReceipt(
        ptOrder,
        fiscalInfo: ptFiscal,
      );
      expect(ptPlain, contains('NIF: 501234567'));
      expect(ptPlain, contains('CAE/REG: 56101'));
      expect(ptPlain, contains('TASCA LISBOA LDA'));
      expect(ptPlain, contains('€'));

      final ptChat = AppServices.receipts.formatChatReceipt(
        ptOrder,
        fiscalInfo: ptFiscal,
      );
      expect(ptChat, contains('NIF: 501234567'));

      final ptEscPos = String.fromCharCodes(
        AppServices.receipts.buildEscPosBytes(ptOrder, fiscalInfo: ptFiscal),
      );
      expect(ptEscPos, contains('NIF: 501234567'));

      final ptPdf = await AppServices.receipts.buildThermalPdf(
        ptOrder,
        fiscalInfo: ptFiscal,
      );
      expect(ptPdf.length, greaterThan(500));
    },
  );

  testWidgets(
    'Termos de Uso e Privacidade (LGPD/RGPD) alternam abas e permitem aceite',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: TermsOfUsePage(showAcceptAction: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Termos e Privacidade'), findsOneWidget);
      expect(find.textContaining('Frete por KM, Taxas (10% × 3)'), findsOneWidget);
      expect(
        find.byKey(const Key('terms_accept_and_return_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('terms_tab_privacidade')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Conformidade LGPD (Brasil) e RGPD (Portugal)'),
        findsOneWidget,
      );
    },
  );

  test(
    'Modalidades de ganho editáveis pelo Admin (percent, fixed, percent_plus_fixed, free)',
    () {
      final regional = PlatformConfig.fromMap(const {
        'baseDeliveryFee': 6, 'minOrderValue': 25,
        'baseDeliveryFeePt': 2, 'perKmFeePt': 0.95, 'minOrderValuePt': 0,
      });
      expect(DeliveryPricingService.calculateDeliveryFee(3, config: regional, region: AppRegion.pt), 4.85);
      expect(DeliveryPricingService.calculateDeliveryFee(3, config: regional, region: AppRegion.br), 12);
      expect(regional.tariffFor('PT').minOrder, 0);
      final cfg = PlatformConfig.fromMap(const {
        'customerFeeMode': 'free',
        'customerFeePercent': 10,
        'customerFeeFixed': 0,
        'restaurantFeeMode': 'fixed',
        'restaurantFeePercent': 0,
        'restaurantFeeFixed': 4.5,
        'courierFeeMode': 'percent_plus_fixed',
        'courierFeePercent': 5,
        'courierFeeFixed': 1.0,
        'baseDeliveryFee': 4.0,
        'perKmFee': 2.0,
        'minDeliveryFee': 5.0,
      });

      final breakdown = DeliveryPricingService.calculateBreakdown(
        subtotal: 100.0,
        distanceKm: 3.0,
        config: cfg,
      );

      expect(breakdown.deliveryFee, 10.0);
      expect(breakdown.customerPlatformFee, 0.0);
      expect(breakdown.restaurantPlatformFee, 4.5);
      expect(breakdown.restaurantNetPayout, 95.5);
      expect(breakdown.courierPlatformFee, 1.5);
      expect(breakdown.courierNetPayout, 8.5);
      expect(breakdown.platformTotalRevenue, 6.0);
      expect(breakdown.customerTotal, 110.0);
      expect(
        DeliveryPricingService.customerFeeLabel(cfg),
        'Taxa da plataforma (Isenta)',
      );
    },
  );

  test(
    'Pacote 1-8 (Unit): Preço riscado, TrazAi Plus (frete grátis + taxa zero), Endereço com apelido/portaria e i18n (pt-BR / pt-PT / en)',
    () {
      // 1) Preço riscado & desconto percentual
      const promoDish = DishModel(
        id: 'promo-1',
        ownerId: 'own-1',
        restaurantId: 'rest-1',
        restaurantName: 'Mercado Central',
        name: 'Azeite Extra Virgem',
        description: '500ml',
        category: 'Mercado',
        price: 30.0,
        originalPrice: 40.0,
        isFlashDeal: true,
        prepTime: '20 min',
        rating: 4.9,
      );
      expect(promoDish.hasPromo, isTrue);
      expect(promoDish.discountPercent, 25);

      // 3) Endereço com apelido e instruções de portaria (round-trip Firestore)
      const addr = DeliveryAddress(
        region: AppRegion.br,
        street: 'Av. Paulista',
        number: '1000',
        city: 'São Paulo',
        nickname: 'Trabalho',
        deliveryInstructions: 'Deixar na recepção torre B',
      );
      final roundTrip = DeliveryAddress.fromFirestore(addr.toFirestore());
      expect(roundTrip, isNotNull);
      expect(roundTrip!.nickname, 'Trabalho');
      expect(roundTrip.deliveryInstructions, 'Deixar na recepção torre B');

      // 4) TrazAi Plus zera frete (até 8km) e taxa de serviço sem afetar repasse do motoboy
      final plusPricing = DeliveryPricingService.calculateBreakdown(
        subtotal: 60.0,
        distanceKm: 3.0,
        isPlusMember: true,
      );
      expect(plusPricing.deliveryFee, 10.0); // valor base da corrida preservado
      expect(plusPricing.customerPlatformFee, 0.0);
      expect(plusPricing.customerTotal, 60.0); // frete grátis + taxa zero!
      expect(plusPricing.courierNetPayout, 9.0); // motoboy continua recebendo!

      // 8) Idiomas pt-BR, pt-PT e en
      final i18n = LocalizationService();
      expect(i18n.t('bag'), 'Sacola');
      i18n.setLanguage(AppLanguage.ptPt, manual: true);
      expect(i18n.t('bag'), 'Cesto');
      expect(i18n.t('courier_role'), 'Estafeta');
      i18n.setLanguage(AppLanguage.en, manual: true);
      expect(i18n.t('bag'), 'Bag');
      expect(i18n.t('nav_home'), 'Home');
      expect(i18n.t('flash_deals'), "Today's Deals");
    },
  );

  testWidgets(
    'Pacote 1-8 (UI): Ofertas de Hoje, Agendamento + Plus no Checkout, Chat Motoboy + Foto Comprovante, Modo Escuro e Idiomas (PT-BR / PT-PT / EN)',
    (WidgetTester tester) async {
      final fakeFirestore = _FakeFirestoreService();
      final fakeAuth = _FakeAuthService();
      AppServices.auth = fakeAuth;
      AppServices.firestore = fakeFirestore;
      AppServices.region = RegionService();
      AppServices.i18n = LocalizationService();
      AppServices.theme = ThemeService();
      addTearDown(AppServices.resetDefaults);

      // 1) Configurações: alternar Modo Escuro + Inglês + PT-PT
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: Listenable.merge([AppServices.theme, AppServices.i18n]),
          builder: (_, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: AppServices.theme.current,
            home: const AppSettingsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settings_theme_dark')));
      await tester.pumpAndSettle();
      expect(AppServices.theme.isDark, isTrue);

      await tester.tap(find.byKey(const Key('settings_lang_en')));
      await tester.pumpAndSettle();
      expect(AppServices.i18n.current, AppLanguage.en);
      expect(find.text('App Settings'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_lang_pt_pt')));
      await tester.pumpAndSettle();
      expect(AppServices.i18n.current, AppLanguage.ptPt);
      expect(find.text('Definições da aplicação'), findsOneWidget);

      AppServices.i18n.setLanguage(AppLanguage.ptBr, manual: false);
      AppServices.theme.setMode(ThemeMode.light);

      // 2) Checkout com TrazAi Plus, agendamento e instruções auto-preenchidas
      const store = RestaurantModel(
        id: 'store-plus',
        name: 'Empório Plus',
        category: 'Mercado',
        description: 'Entrega rápida',
        ownerId: 'owner-plus',
        deliveryTime: '20-30 min',
        deliveryFee: 0.0,
        rating: 4.9,
        distance: '2,0 km',
        promoTag: '',
        address: 'Rua Augusta, 100',
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: CheckoutPage(
            restaurant: store,
            items: [
              OrderLineItem(
                dishId: 'd-1',
                name: 'Café Gourmet',
                restaurantName: 'Empório Plus',
                unitPrice: 50.0,
                quantity: 1,
              ),
            ],
            destination: DeliveryAddress(
              street: 'Rua Oscar Freire',
              number: '200',
              city: 'São Paulo',
              region: AppRegion.br,
              nickname: 'Casa',
              deliveryInstructions: 'Interfone 402',
            ),
            customerName: 'Cliente Plus',
            isPlusMember: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('checkout_plus_benefit_banner')), findsOneWidget);
      expect(find.text('Interfone 402'), findsOneWidget);
      expect(find.text('Grátis (TrazAi Plus)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('checkout_schedule_later')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('checkout_schedule_tomorrow')), findsOneWidget);

      // 3) OrderTracking com badge agendado, chat exclusivo motoboy e foto comprovante
      final orderId = await fakeFirestore.createOrder(
        DeliveryOrder(
          id: '',
          customerId: 'cust-1',
          customerName: 'Cliente Plus',
          customerAddress: 'Rua Oscar Freire, 200',
          restaurantId: store.id,
          restaurantName: store.name,
          restaurantOwnerId: store.ownerId,
          items: const [
            OrderLineItem(
              dishId: 'd-1',
              name: 'Café Gourmet',
              restaurantName: 'Empório Plus',
              unitPrice: 50.0,
              quantity: 1,
            ),
          ],
          subtotal: 50.0,
          deliveryFee: 8.0,
          discount: 0,
          total: 50.0,
          paymentMethod: PaymentMethod.pix,
          paymentStatus: 'pago',
          paymentDetails: 'PIX',
          status: OrderStatus.readyForDelivery,
          scheduledFor: DateTime.now().add(const Duration(hours: 2)),
          scheduledWindow: 'Hoje • 19:00 - 20:00',
          isPlusOrder: true,
          createdAt: DateTime.now(),
        ),
      );
      await fakeFirestore.acceptDeliveryByMotoboy(
        orderId,
        courierId: 'moto-1',
        courierName: 'Lucas Moto',
        courierVehicle: 'Honda CG 160',
        courierLat: -23.561,
        courierLng: -46.656,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: OrderTrackingPage(orderId: orderId),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tracking_scheduled_badge')), findsOneWidget);
      expect(find.byKey(const Key('tracking_chat_courier_button')), findsOneWidget);

      // Finaliza com foto comprovante -> fecha modal automático de avaliação e exibe card de comprovante no rastreio
      await fakeFirestore.completeDeliveryByMotoboy(
        orderId,
        currentPaymentStatus: 'pago',
        deliveryProofImage: 'https://example.com/comprovante.jpg',
      );
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tracking_delivery_proof_card')), findsOneWidget);
    },
  );

  test(
    'Firebase Storage: buildStorageObjectPath alinha caminhos 1:1 com storage.rules',
    () {
      expect(
        buildStorageObjectPath(
          scope: StorageUploadScope.avatar,
          uid: 'user-123',
          extension: 'jpg',
          filePrefix: 'Client Avatar!',
          timestampMs: 1700000000000,
        ),
        'users/user-123/avatar/client_avatar__1700000000000.jpg',
      );
      expect(
        buildStorageObjectPath(
          scope: StorageUploadScope.restaurantLogo,
          uid: 'owner-45',
          extension: 'png',
          filePrefix: 'store_logo',
          timestampMs: 1700000000001,
        ),
        'restaurants/owner-45/logos/store_logo_1700000000001.png',
      );
      expect(
        buildStorageObjectPath(
          scope: StorageUploadScope.dishPhoto,
          uid: 'owner-45',
          extension: 'webp',
          filePrefix: 'dish',
          timestampMs: 1700000000002,
        ),
        'dishes/owner-45/photos/dish_1700000000002.webp',
      );
      expect(
        buildStorageObjectPath(
          scope: StorageUploadScope.courierKyc,
          uid: 'moto-77',
          extension: 'jpg',
          filePrefix: 'cnh_front',
          timestampMs: 1700000000003,
        ),
        'kyc/moto-77/cnh_front_1700000000003.jpg',
      );
      expect(
        buildStorageObjectPath(
          scope: StorageUploadScope.deliveryProof,
          uid: 'moto-77',
          extension: 'jpg',
          filePrefix: 'delivery_proof',
          timestampMs: 1700000000004,
        ),
        'orders/moto-77/proofs/delivery_proof_1700000000004.jpg',
      );
    },
  );

  test(
    'PlatformConfig e DeliveryPricingService mantêm tarifas BR e PT 100% independentes no cálculo de frete e ganho do motoboy',
    () {
      final config = PlatformConfig.fromMap({
        'baseDeliveryFee': 5.0,
        'perKmFee': 2.5,
        'minDeliveryFee': 7.0,
        'maxDeliveryKm': 30.0,
        'surgeMultiplier': 1.5,
        'surgeLabel': 'Chuva SP',
        'plusFreeDeliveryMaxKm': 8.0,
        'customerFeeMode': 'fixed',
        'customerFeeFixed': 3.5,
        'restaurantFeeMode': 'percent',
        'restaurantFeePercent': 12.0,
        'courierFeeMode': 'fixed',
        'courierFeeFixed': 1.5,
        'baseDeliveryFeePt': 2.0,
        'perKmFeePt': 1.0,
        'minDeliveryFeePt': 3.0,
        'maxDeliveryKmPt': 15.0,
        'surgeMultiplierPt': 1.0,
        'surgeLabelPt': '',
        'plusFreeDeliveryMaxKmPt': 4.0,
        'customerFeeModePt': 'percent_plus_fixed',
        'customerFeePercentPt': 5.0,
        'customerFeeFixedPt': 0.5,
        'restaurantFeeModePt': 'percent',
        'restaurantFeePercentPt': 8.0,
        'courierFeeModePt': 'free',
        'courierFeePercentPt': 0.0,
        'courierFeeFixedPt': 0.0,
      });

      final br = DeliveryPricingService.calculateBreakdown(
        subtotal: 100,
        distanceKm: 4,
        courierTip: 5,
        config: config,
        countryCode: 'BR',
      );
      expect(br.deliveryFee, 22.5);
      expect(br.customerPlatformFee, 3.5);
      expect(br.restaurantPlatformFee, 12.0);
      expect(br.courierPlatformFee, 1.5);
      expect(br.courierNetPayout, 26.0);

      final pt = DeliveryPricingService.calculateBreakdown(
        subtotal: 100,
        distanceKm: 4,
        courierTip: 2,
        config: config,
        countryCode: 'PT',
      );
      expect(pt.deliveryFee, 6.0);
      expect(pt.courierPlatformFee, 0.0);
      expect(pt.courierNetPayout, 8.0);
      expect(pt.restaurantPlatformFee, 8.0);
      expect(pt.customerPlatformFee, 5.8);
    },
  );
}

class _FakeRoadRoutingService implements RoutingService {
  const _FakeRoadRoutingService(this.result);
  final RouteResult result;

  @override
  Future<RouteResult> calculateRoute({
    required LatLng origin,
    required LatLng destination,
  }) async =>
      result;
}

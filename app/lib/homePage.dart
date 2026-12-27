// ignore_for_file: file_names

import 'dart:async';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings_page.dart';
import 'checkout_page.dart';
import 'plus_subscription_page.dart';
import 'stripe_payment_page.dart';
import 'login_page.dart';
import 'models/catalog_models.dart';
import 'models/delivery_address.dart';
import 'order_feedback_page.dart';
import 'order_tracking_page.dart';
import 'register_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/i18n_service.dart';
import 'services/image_picker_service.dart';
import 'services/pricing_service.dart';
import 'services/region_service.dart';
import 'services/push_notification_service.dart';
import 'support_page.dart';
import 'theme/app_motion.dart';
import 'widgets/address_picker.dart';
import 'widgets/app_image.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/desktop_profile.dart';
import 'widgets/liquid_glass_ui.dart';
import 'widgets/platform_live_widgets.dart';
import 'widgets/region_selector.dart';
import 'widgets/store_hours_builder.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  StreamSubscription<List<RestaurantModel>>? _restaurantsSub;
  StreamSubscription<List<DishModel>>? _dishesSub;
  StreamSubscription<PlatformConfig>? _platformConfigSub;
  StreamSubscription<List<CouponModel>>? _couponsSub;
  PlatformConfig _platformConfig = DeliveryPricingService.currentConfig;
  List<CouponModel> _activeCoupons = const [];

  int _selectedNavIndex = 0;
  String _selectedCategory = 'Todos';
  DeliveryAddress? _destination;
  String get _selectedAddress =>
      _destination?.label ?? AppServices.i18n.t('choose_address');
  String _searchQuery = '';
  String _restaurantSort =
      'relevancia'; // relevancia | distancia | avaliacao | tempo
  bool _filterFreeDelivery = false;
  bool _filterCoupon = false;
  bool _filterOpenOnly = false;
  bool _filterTopRated = false;
  bool _filterFastDelivery = false;
  bool _filterCashback = false;
  bool _filterBudget = false;
  StreamSubscription<Uri>? _links;
  String? _pendingStore;
  bool _catalogReady = false;
  bool _filterOffers = false;
  RangeValues? _priceRange;
  double _availableCashbackBalance = 0.0;
  bool _couponApplied = false;
  List<String> _recentSearches = const [];
  List<DeliveryOrder> _recentDeliveredOrders = const [];
  StreamSubscription<ForegroundPushNotice>? _pushNoticeSub;

  String _userName = 'Cliente';
  String _userEmail = '';
  String? _userPhotoUrl;
  bool _isAnonymousUser = false;
  bool _isUpdatingPhoto = false;
  bool _isPlusMember = false;
  DateTime? _plusExpiresAt;
  String _referralCode = '';
  double _referralBonusBalance = 0.0;

  final Set<String> _favoriteRestaurantIds = {'r1', 'r3'};
  final Map<String, _CartItem> _cart = {};

  List<RestaurantModel> _firestoreRestaurants = const [];
  bool _storesLoadFailed = false;
  List<DishModel> _firestoreDishes = const [];
  StreamSubscription<List<DeliveryOrder>>? _customerOrdersSub;
  final Map<String, String> _knownOrderStatuses = {};
  final Set<String> _feedbackPromptedOrderIds = {};
  bool _initializedOrderWatcher = false;

  List<DeliveryAddress> _savedAddresses = const [];
  bool _addressesReady = false;
  bool _profileReadFailed = false;

  final List<DishModel> _defaultDishes = const [
    DishModel(
      id: 'd1',
      ownerId: 'demo',
      restaurantId: 'r1',
      restaurantName: 'Mercado Express 24h',
      name: 'Kit Café da Manhã Completo',
      category: 'Mercado',
      price: 39.90,
      originalPrice: 49.90,
      isFlashDeal: true,
      prepTime: '20-30 min',
      rating: 4.9,
      description: 'Pão artesanal, café torrado, manteiga, queijo minas e frutas frescas.',
      isCustom: false,
    ),
    DishModel(
      id: 'd2',
      ownerId: 'demo',
      restaurantId: 'r2',
      restaurantName: 'Drogaria Saúde Já',
      name: 'Kit Vitamina C + Protetor FPS 50',
      category: 'Farmácia',
      price: 64.90,
      originalPrice: 79.90,
      isFlashDeal: true,
      prepTime: '15-25 min',
      rating: 4.9,
      description:
          'Suplemento Vitamina C efervescente e protetor solar toque seco.',
      isCustom: false,
    ),
    DishModel(
      id: 'd3',
      ownerId: 'demo',
      restaurantId: 'r3',
      restaurantName: 'Adega & Gelada Express',
      name: 'Pack Água com Gás + Isotônico (6 un)',
      category: 'Bebidas',
      price: 29.50,
      prepTime: '15-25 min',
      rating: 4.8,
      description: 'Combo gelado entregue na temperatura ideal para o seu dia.',
      isCustom: false,
    ),
    DishModel(
      id: 'd4',
      ownerId: 'demo',
      restaurantId: 'r4',
      restaurantName: 'Bistrô Urbano',
      name: 'Combo Executivo Artesanal',
      category: 'Alimentação',
      price: 42.90,
      prepTime: '25-35 min',
      rating: 4.8,
      description:
          'Refeição completa preparada na hora com ingredientes frescos.',
      isCustom: false,
    ),
    DishModel(
      id: 'd5',
      ownerId: 'demo',
      restaurantId: 'r5',
      restaurantName: 'Amigo Pet Delivery',
      name: 'Ração Premium 3kg + Petisco',
      category: 'Pet Shop',
      price: 78.90,
      prepTime: '25-35 min',
      rating: 4.9,
      description:
          'Alimento completo para cães adultos acompanhado de snack natural.',
      isCustom: false,
    ),
    DishModel(
      id: 'd6',
      ownerId: 'demo',
      restaurantId: 'r6',
      restaurantName: 'Ponto 24h Conveniência',
      name: 'Cabo USB-C Turbo 2m + Snacks',
      category: 'Conveniência',
      price: 34.50,
      prepTime: '15-20 min',
      rating: 4.8,
      description: 'Conveniência expressa 24 horas: acessórios, gelo e itens essenciais.',
      isCustom: false,
    ),
  ];

  final List<RestaurantModel> _defaultRestaurants = const [
    RestaurantModel(
      id: 'r1',
      ownerId: 'demo',
      name: 'Mercado Express 24h',
      category: 'Mercado',
      description: 'Hortifruti, mercearia, padaria e itens essenciais do dia.',
      address: 'Av. Paulista, 800',
      rating: 4.9,
      deliveryTime: '20-30 min',
      deliveryFee: 0.0,
      distance: '1,2 km',
      promoTag: 'Entrega Rápida',
      isCustom: false,
    ),
    RestaurantModel(
      id: 'r2',
      ownerId: 'demo',
      name: 'Drogaria Saúde Já',
      category: 'Farmácia',
      description:
          'Medicamentos, higiene pessoal, dermocosméticos e vitaminas.',
      address: 'Rua Augusta, 1250',
      rating: 4.9,
      deliveryTime: '15-25 min',
      deliveryFee: 5.90,
      distance: '1,4 km',
      promoTag: '24 horas',
      isCustom: false,
    ),
    RestaurantModel(
      id: 'r3',
      ownerId: 'demo',
      name: 'Adega & Gelada Express',
      category: 'Bebidas',
      description: 'Bebidas geladas, gelo, águas, energéticos e conveniência.',
      address: 'Rua dos Pinheiros, 310',
      rating: 4.8,
      deliveryTime: '15-25 min',
      deliveryFee: 0.0,
      distance: '1,8 km',
      promoTag: 'Super Loja',
      isCustom: false,
    ),
    RestaurantModel(
      id: 'r4',
      ownerId: 'demo',
      name: 'Bistrô Urbano',
      category: 'Alimentação',
      description: 'Refeições, lanches artesanais e marmitas executivas.',
      address: 'Rua Haddock Lobo, 420',
      rating: 4.8,
      deliveryTime: '25-35 min',
      deliveryFee: 4.50,
      distance: '0,9 km',
      promoTag: 'Mais pedido',
      isCustom: false,
    ),
    RestaurantModel(
      id: 'r5',
      ownerId: 'demo',
      name: 'Amigo Pet Delivery',
      category: 'Pet Shop',
      description: 'Rações, petiscos, areia higiênica e acessórios para pets.',
      address: 'Alameda Santos, 980',
      rating: 4.9,
      deliveryTime: '25-35 min',
      deliveryFee: 3.90,
      distance: '1,1 km',
      promoTag: 'Oferta Pet',
      isCustom: false,
    ),
    RestaurantModel(
      id: 'r6',
      ownerId: 'demo',
      name: 'Ponto 24h Conveniência',
      category: 'Conveniência',
      description:
          'Itens do dia a dia, carregadores, pilhas, snacks e bebidas.',
      address: 'Rua Oscar Freire, 600',
      rating: 4.8,
      deliveryTime: '10-20 min',
      deliveryFee: 0.0,
      distance: '0,7 km',
      promoTag: 'Express',
      isCustom: false,
    ),
  ];

  @override
  void initState() {
    super.initState();
    AppServices.region.addListener(_onRegionChanged);
    _searchFocusNode.addListener(_onSearchFocus);
    _loadRecentSearches();
    if (kIsWeb) {
      _readStoreLink(Uri.base);
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      _links = AppLinks().uriLinkStream.listen(_readStoreLink, onError: (_) {});
    }
    _pushNoticeSub = AppServices.push.foregroundNotices.listen((notice) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              notice.body.isNotEmpty
                  ? '${notice.title} • ${notice.body}'
                  : notice.title,
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
    });
    _loadUserData();
    _subscribeCatalog();
  }

  void _onSearchFocus() {
    if (mounted) setState(() {});
  }

  Future<void> _loadRecentSearches() async {
    try {
      final list = await SharedPreferencesAsync().getStringList(
        'trazai_recent_searches',
      );
      if (mounted && list != null && list.isNotEmpty) {
        setState(() => _recentSearches = list.take(6).toList());
      }
    } catch (_) {}
  }

  Future<void> _recordSearchQuery(String raw) async {
    final term = raw.trim();
    if (term.length < 2) return;
    final next = [
      term,
      ..._recentSearches.where((s) => catalogSearchKey(s) != catalogSearchKey(term)),
    ].take(6).toList();
    if (mounted) setState(() => _recentSearches = next);
    try {
      await SharedPreferencesAsync().setStringList(
        'trazai_recent_searches',
        next,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    AppServices.region.removeListener(_onRegionChanged);
    _pushNoticeSub?.cancel();
    _restaurantsSub?.cancel();
    _dishesSub?.cancel();
    _platformConfigSub?.cancel();
    _couponsSub?.cancel();
    _customerOrdersSub?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _links?.cancel();
    super.dispose();
  }

  void _onRegionChanged() {
    setState(() {
      if (_destination?.region != AppServices.region.current) {
        _destination = null;
      }
    });
  }

  void _subscribeCatalog() {
    final currentUser = AppServices.auth.currentUser;
    if (currentUser != null) {
      _customerOrdersSub = AppServices.firestore
          .streamCustomerOrders(currentUser.uid)
          .listen((orders) {
            final earned = orders
                .where(
                  (o) =>
                      o.status == OrderStatus.delivered &&
                      o.countryCode == AppServices.region.code,
                )
                .fold<double>(0.0, (s, o) => s + o.cashbackEarned);
            final spent = orders
                .where(
                  (o) =>
                      o.status != OrderStatus.cancelled &&
                      o.status != OrderStatus.rejected &&
                      o.countryCode == AppServices.region.code,
                )
                .fold<double>(0.0, (s, o) => s + o.cashbackUsed);
            final nextCashback = DeliveryPricingService.round2(
              (earned - spent).clamp(0.0, 99999.0),
            );
            final deliveredForRegion = orders
                .where(
                  (o) =>
                      o.status == OrderStatus.delivered &&
                      o.countryCode == AppServices.region.code &&
                      o.items.isNotEmpty,
                )
                .take(5)
                .toList();
            if (mounted &&
                ((nextCashback - _availableCashbackBalance).abs() > 0.009 ||
                    deliveredForRegion.length !=
                        _recentDeliveredOrders.length)) {
              setState(() {
                _availableCashbackBalance = nextCashback;
                _recentDeliveredOrders = deliveredForRegion;
              });
            }
            if (!_initializedOrderWatcher) {
              for (final o in orders) {
                _knownOrderStatuses[o.id] = o.status;
              }
              _initializedOrderWatcher = true;
              return;
            }
            DeliveryOrder? newlyDelivered;
            for (final o in orders) {
              final prev = _knownOrderStatuses[o.id];
              _knownOrderStatuses[o.id] = o.status;
              if (prev != null &&
                  prev != OrderStatus.delivered &&
                  o.status == OrderStatus.delivered &&
                  !o.isRated &&
                  !_feedbackPromptedOrderIds.contains(o.id)) {
                newlyDelivered ??= o;
              }
            }
            if (newlyDelivered != null && mounted) {
              final targetOrder = newlyDelivered;
              _feedbackPromptedOrderIds.add(targetOrder.id);
              final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? false;
              if (isCurrentRoute) {
                Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => OrderFeedbackPage(order: targetOrder),
                  ),
                );
              }
            }
          }, onError: (_) {});
    }
    _platformConfigSub = AppServices.firestore.streamPlatformConfig().listen((
      cfg,
    ) {
      DeliveryPricingService.currentConfig = cfg;
      if (mounted) setState(() => _platformConfig = cfg);
    }, onError: (_) {});

    _couponsSub = AppServices.firestore.streamActiveCoupons().listen((coupons) {
      if (mounted) {
        setState(
          () => _activeCoupons = coupons
              .where((c) => c.fundedBy == 'plataforma')
              .toList(),
        );
      }
    }, onError: (_) {});

    _listenToStores();

    _dishesSub = AppServices.firestore.streamAllDishes().listen((items) {
      if (!mounted) return;
      setState(() => _firestoreDishes = items);
    }, onError: (_) {});
  }

  void _readStoreLink(Uri uri) {
    final id = uri.queryParameters['store'];
    if (id == null || !RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) return;
    _pendingStore = id;
    _openLinkedStore();
  }

  void _openLinkedStore() {
    if (!_catalogReady || !_addressesReady || _pendingStore == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _pendingStore == null ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      final id = _pendingStore;
      _pendingStore = null;
      final match = _firestoreRestaurants
          .where((r) => r.id == id && r.isApproved)
          .firstOrNull;
      if (match == null ||
          (_cart.isNotEmpty && match.countryCode != AppServices.region.code)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppServices.i18n.t('store_unavailable'))),
        );
        return;
      }
      AppServices.region.setRegion(
        match.countryCode == 'PT' ? AppRegion.pt : AppRegion.br,
      );
      setState(() => _selectedNavIndex = 0);
      _openRestaurantSheet(match);
    });
  }

  void _listenToStores() {
    _restaurantsSub?.cancel();
    _restaurantsSub = AppServices.firestore.streamAllRestaurants().listen(
      (items) {
        if (!mounted) return;
        setState(() {
          _firestoreRestaurants = items;
          _catalogReady = true;
          _storesLoadFailed = false;
        });
        _openLinkedStore();
      },
      onError: (Object error) {
        if (mounted) setState(() => _storesLoadFailed = true);
      },
    );
  }

  Future<void> _loadUserData() async {
    final user = AppServices.auth.currentUser;
    if (user == null) {
      _addressesReady = true;
      return;
    }

    setState(() {
      _userName = (user.displayName?.trim().isNotEmpty ?? false)
          ? user.displayName!.trim()
          : (user.isAnonymous ? 'Visitante' : 'Cliente');
      _userEmail = user.email ?? '';
      _isAnonymousUser = user.isAnonymous;
    });

    try {
      final profile = await AppServices.firestore
          .getUserProfile(user.uid)
          .timeout(const Duration(seconds: 10));
      if (!mounted || profile == null) return;
      setState(() {
        if (profile.name.trim().isNotEmpty) {
          _userName = profile.name;
        }
        if (profile.email.trim().isNotEmpty) {
          _userEmail = profile.email;
        }
        if (profile.photoUrl != null && profile.photoUrl!.trim().isNotEmpty) {
          _userPhotoUrl = profile.photoUrl;
        }
        _savedAddresses = profile.savedAddresses;
        _destination = _savedAddresses
            .where(
              (a) =>
                  a.region == AppServices.region.current &&
                  a.label == profile.selectedAddress,
            )
            .firstOrNull;
        _favoriteRestaurantIds
          ..clear()
          ..addAll(profile.favoriteRestaurantIds);
        _isPlusMember = profile.isActivePlusMember;
        _plusExpiresAt = profile.plusExpiresAt;
        _referralCode = profile.effectiveReferralCode;
        _referralBonusBalance = profile.countryCode == AppServices.region.code
            ? profile.referralBonusBalance
            : 0;
      });
      if (profile.preferredLanguage != null &&
          profile.preferredLanguage!.isNotEmpty) {
        AppServices.i18n.setLanguage(
          AppLanguage.fromCode(profile.preferredLanguage),
          manual: true,
        );
      }
      if (profile.themeMode != null && profile.themeMode!.isNotEmpty) {
        AppServices.theme.setModeFromCode(profile.themeMode);
      }
    } catch (_) {
      // Do not overwrite an address book that we could not read.
      _profileReadFailed = true;
    } finally {
      if (mounted) setState(() => _addressesReady = true);
      _openLinkedStore();
    }
  }

  List<RestaurantModel> get _approvedFirestoreRestaurants =>
      _firestoreRestaurants
          .where(
            (r) => r.isApproved && r.countryCode == AppServices.region.code,
          )
          .toList();

  List<DishModel> get _allAvailableDishes {
    final stores = {for (final store in _approvedFirestoreRestaurants) store.id: store};
    final now = clock.now().toUtc();
    return [
      ..._firestoreDishes.where(
        (d) => stores.containsKey(d.restaurantId) && d.isOnMenu(stores[d.restaurantId]!, now),
      ),
      if (AppServices.region.isBrazil) ..._defaultDishes,
    ];
  }

  List<RestaurantModel> get _allRestaurants => [
    ..._approvedFirestoreRestaurants,
    if (AppServices.region.isBrazil) ..._defaultRestaurants,
  ];

  bool _matchesBenefits(RestaurantModel store) {
    final coupons = _usableCoupons.where((c) => c.appliesTo(store.id));
    if (_filterCoupon && coupons.isEmpty) return false;
    if (!_filterFreeDelivery) return true;
    final km = _distanceTo(store);
    return DeliveryPricingService.calculateDeliveryFee(km) == 0 ||
        (_isPlusMember &&
            _platformConfig.plusEnabled &&
            km <=
                _platformConfig
                    .tariffFor(store.countryCode)
                    .plusFreeDeliveryMaxKm) ||
        coupons.any((c) => c.type == 'free_shipping' && c.minOrderValue == 0);
  }

  List<DishModel> get _filteredDishes {
    return _allAvailableDishes.where((dish) {
      final matchesCategory =
          _selectedCategory == 'Todos' || dish.category == _selectedCategory;
      final query = catalogSearchKey(_searchQuery);
      final matchesQuery =
          query.isEmpty ||
          catalogSearchKey(dish.name).contains(query) ||
          catalogSearchKey(dish.restaurantName).contains(query) ||
          catalogSearchKey(dish.category).contains(query);
      final budgetCap = AppServices.region.isPortugal ? 15.0 : 30.0;
      final matchesBudget = !_filterBudget || dish.price <= budgetCap;
      final range = _priceRange;
      final store = _currentStore(dish.restaurantId);
      return store != null &&
          _matchesBenefits(store) &&
          matchesCategory &&
          matchesQuery &&
          matchesBudget &&
          (range == null ||
              (dish.price >= range.start && dish.price <= range.end)) &&
          (!_filterOffers || dish.isFlashDeal || dish.hasPromo) &&
          (!_filterCashback || store.hasCashback) &&
          (!_filterFastDelivery || _fastStore(store)) &&
          (!_filterTopRated || store.rating >= 4.5);
    }).toList();
  }

  ({List<DishModel> highlights, List<DishModel> deals}) get _homeDishSections {
    final highlights = <DishModel>[];
    final deals = <DishModel>[];
    final searching = _searchQuery.trim().isNotEmpty;
    for (final dish in _filteredDishes) {
      if (!searching && (dish.hasPromo || dish.isFlashDeal)) {
        deals.add(dish);
      } else {
        highlights.add(dish);
      }
    }
    return (highlights: highlights, deals: deals);
  }

  double _distanceTo(RestaurantModel restaurant) =>
      DeliveryPricingService.calculateDistanceKm(
        restaurantLat: restaurant.latitude,
        restaurantLng: restaurant.longitude,
        customerLat: _destination?.point?.latitude,
        customerLng: _destination?.point?.longitude,
        fallbackDistanceText: restaurant.distance,
      );

  bool _fastStore(RestaurantModel store) {
    final minutes = RegExp(r'\d+')
        .allMatches(store.deliveryTime)
        .map((m) => int.parse(m.group(0)!));
    return minutes.isNotEmpty && minutes.last <= 30;
  }

  List<RestaurantModel> get _filteredRestaurants {
    final matchingStores = _filteredDishes.map((d) => d.restaurantId).toSet();
    final featured = _platformConfig.featuredRestaurantIds;
    final now = clock.now().toUtc();
    final openIds = <String>{};
    int parseMinutes(String t) {
      final m = RegExp(r'(\d+)').firstMatch(t);
      return m != null ? (int.tryParse(m.group(1)!) ?? 30) : 30;
    }

    final list = _allRestaurants.where((restaurant) {
      final matchesCategory =
          _selectedCategory == 'Todos' ||
          restaurant.category == _selectedCategory;
      final query = catalogSearchKey(_searchQuery);
      final matchesQuery =
          query.isEmpty ||
          catalogSearchKey(restaurant.name).contains(query) ||
          catalogSearchKey(restaurant.category).contains(query);
      if (!matchesCategory ||
          (!matchesQuery && !matchingStores.contains(restaurant.id))) {
        return false;
      }
      if ((_filterOffers || _filterBudget || _priceRange != null) &&
          !matchingStores.contains(restaurant.id)) {
        return false;
      }
      if (restaurant.effectiveIsOpen(now)) {
        openIds.add(restaurant.id);
      } else if (_filterOpenOnly) {
        return false;
      }
      if (!_matchesBenefits(restaurant)) return false;
      if (_filterTopRated && restaurant.rating < 4.5) return false;
      if (_filterFastDelivery && parseMinutes(restaurant.deliveryTime) > 30) {
        return false;
      }
      if (_filterCashback && !restaurant.hasCashback) return false;
      return true;
    }).toList();

    list.sort((a, b) {
      final aOpen = openIds.contains(a.id);
      final bOpen = openIds.contains(b.id);
      if (aOpen != bOpen) return aOpen ? -1 : 1;

      if (_restaurantSort == 'distancia') {
        return _distanceTo(a).compareTo(_distanceTo(b));
      }
      if (_restaurantSort == 'avaliacao') {
        return b.rating.compareTo(a.rating);
      }
      if (_restaurantSort == 'tempo') {
        return parseMinutes(a.deliveryTime)
            .compareTo(parseMinutes(b.deliveryTime));
      }

      if (featured.isNotEmpty) {
        final aIdx = featured.indexOf(a.id);
        final bIdx = featured.indexOf(b.id);
        if (aIdx >= 0 && bIdx >= 0) return aIdx.compareTo(bIdx);
        if (aIdx >= 0) return -1;
        if (bIdx >= 0) return 1;
      }
      return 0;
    });
    return list;
  }

  void _reorderPreviousOrder(DeliveryOrder order) {
    final store = _currentStore(order.restaurantId);
    if (store == null || order.countryCode != AppServices.region.code) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loja indisponível nesta região.')),
      );
      return;
    }
    if (!_checkStoreOpen(store)) return;

    setState(() {
      _cart.clear();
      for (final item in order.items) {
        final dish = DishModel(
          id: item.dishId,
          ownerId: order.restaurantOwnerId,
          restaurantId: order.restaurantId,
          restaurantName: order.restaurantName,
          name: item.name,
          description: '',
          category: store.category,
          price: item.unitPrice,
          prepTime: store.deliveryTime,
          rating: store.rating,
        );
        final line = _CartItem(dish: dish, quantity: item.quantity, note: item.note);
        _cart[line.key] = line;
      }
      _selectedNavIndex = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Itens de ${order.restaurantName} adicionados à sacola!'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    _openCartSheet();
  }

  int get _totalCartItems =>
      _cart.values.fold(0, (sum, item) => sum + item.quantity);

  double get _cartSubtotal => _cart.values.fold(
    0.0,
    (sum, item) => sum + (item.dish.price * item.quantity),
  );

  List<CouponModel> get _usableCoupons =>
      _activeCoupons.where((c) => c.isUsable).toList();

  CouponModel? get _featuredCoupon =>
      _usableCoupons.isEmpty ? null : _usableCoupons.first;

  double get _cartDiscount {
    final coupon = _featuredCoupon;
    if (!_couponApplied || coupon == null || coupon.type == 'free_shipping') {
      return 0.0;
    }
    return coupon.computeDiscount(subtotal: _cartSubtotal, deliveryFee: 0.0);
  }

  double get _cartTotal =>
      (_cartSubtotal - _cartDiscount).clamp(0.0, double.infinity);

  String _formatPrice(double value) {
    return AppServices.region.formatPrice(value);
  }

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month às $hour:$minute';
  }

  RestaurantModel? _currentStore(String id) =>
      _allRestaurants.where((r) => r.id == id).firstOrNull;

  bool _checkStoreOpen(RestaurantModel? store) {
    if (store != null && store.effectiveIsOpen()) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppServices.i18n.t('store_unavailable')),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return false;
  }

  Future<void> _addToCart(DishModel dish, {int quantity = 1, String note = ''}) async {
    final store = _currentStore(dish.restaurantId);
    if (!_checkStoreOpen(store)) return;
    if (!dish.isOnMenu(store!)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppServices.i18n.t('menu_unavailable'))));
      return;
    }
    if (_cart.isNotEmpty) {
      final currentRestaurantId = _cart.values.first.dish.restaurantId;
      final currentRestaurantName = _cart.values.first.dish.restaurantName;
      if (currentRestaurantId != dish.restaurantId) {
        final shouldReplace = await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Limpar sacola atual?'),
              content: Text(
                'Sua sacola já tem itens de "$currentRestaurantName". Deseja limpar para pedir em "${dish.restaurantName}"?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Manter sacola'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEA1D2C),
                  ),
                  child: const Text('Limpar e adicionar'),
                ),
              ],
            );
          },
        );
        if (shouldReplace != true || !mounted) return;
        setState(() => _cart.clear());
      }
    }

    setState(() {
      final line = _CartItem(dish: dish, quantity: quantity, note: note);
      final existing = _cart[line.key];
      if (existing != null) {
        _cart[line.key] = existing.copyWith(quantity: existing.quantity + quantity);
      } else {
        _cart[line.key] = line;
      }
    });

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${dish.name} adicionado à sacola'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          persist: false,
          action: SnackBarAction(
            label: 'Ver sacola',
            onPressed: _openCartSheet,
          ),
        ),
      );
  }

  void _updateCartQuantity(String dishId, int delta) {
    setState(() {
      final existing = _cart[dishId];
      if (existing == null) return;
      final nextQty = existing.quantity + delta;
      if (nextQty <= 0) {
        _cart.remove(dishId);
      } else {
        _cart[dishId] = existing.copyWith(quantity: nextQty);
      }
    });
  }

  Future<void> _toggleFavorite(String restaurantId) async {
    setState(() {
      if (_favoriteRestaurantIds.contains(restaurantId)) {
        _favoriteRestaurantIds.remove(restaurantId);
      } else {
        _favoriteRestaurantIds.add(restaurantId);
      }
    });

    final user = AppServices.auth.currentUser;
    if (user != null) {
      try {
        await AppServices.firestore.updateFavorites(
          user.uid,
          _favoriteRestaurantIds.toList(),
        );
      } catch (_) {}
    }
  }

  Future<void> _goToCheckout(BuildContext cartContext) async {
    await _startCheckout(closeSheetContext: cartContext);
  }

  Future<void> _startCheckout({BuildContext? closeSheetContext}) async {
    if (_cart.isEmpty) return;
    if (_destination == null) {
      await _openAddressPicker();
      if (!mounted || _cart.isEmpty || _destination == null) return;
    }
    if (closeSheetContext != null &&
        (!closeSheetContext.mounted ||
            ModalRoute.of(closeSheetContext)?.isCurrent != true)) {
      return;
    }
    final destination = _destination!;
    final restaurant = _currentStore(_cart.values.first.dish.restaurantId);
    if (restaurant == null ||
        destination.region?.code != restaurant.countryCode) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loja indisponível para este endereço.')),
      );
      return;
    }
    if (!_checkStoreOpen(restaurant)) return;

    final items = _cart.values
        .map(
          (item) => OrderLineItem(
            dishId: item.dish.id,
            name: item.dish.name,
            note: item.note,
            restaurantName: item.dish.restaurantName,
            unitPrice: item.dish.price,
            quantity: item.quantity,
          ),
        )
        .toList();

    if (closeSheetContext != null) {
      Navigator.pop(closeSheetContext);
    }

    final orderId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => CheckoutPage(
          restaurant: restaurant,
          isStoreOpen: () =>
              _currentStore(restaurant.id)?.effectiveIsOpen() ?? false,
          items: items,
          destination: destination,
          customerName: _userName,
          initialCouponCode:
              (_couponApplied && _featuredCoupon != null)
                  ? _featuredCoupon!.code
                  : null,
          availableCashback: DeliveryPricingService.round2(
            _availableCashbackBalance + _referralBonusBalance,
          ),
          isPlusMember: _isPlusMember,
        ),
      ),
    );

    if (!mounted || orderId == null) return;

    setState(() {
      _cart.clear();
      _selectedNavIndex = 1;
    });

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderTrackingPage(orderId: orderId),
      ),
    );
  }

  Future<void> _updateProfilePhoto(String? photoUrl) async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() => _isUpdatingPhoto = true);
    try {
      await AppServices.firestore.updateUserPhoto(user.uid, photoUrl);
      if (!mounted) return;
      setState(() => _userPhotoUrl = photoUrl);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              photoUrl == null || photoUrl.isEmpty
                  ? 'Foto de perfil removida.'
                  : 'Foto de perfil atualizada!',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível salvar a foto de perfil.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingPhoto = false);
    }
  }

  Future<void> _openProfilePhotoOptions() async {
    if (_isUpdatingPhoto) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Foto de perfil',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                ListTile(
                  key: const Key('profile_photo_gallery_option'),
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppPalette.selectedChipOf(context),
                    child: const Icon(
                      Icons.photo_library_outlined,
                      color: Color(0xFFEA1D2C),
                    ),
                  ),
                  title: const Text('Escolher da galeria'),
                  onTap: () => Navigator.of(sheetContext).pop('gallery'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppPalette.selectedChipOf(context),
                    child: const Icon(
                      Icons.camera_alt_outlined,
                      color: Color(0xFFEA1D2C),
                    ),
                  ),
                  title: const Text('Tirar foto com a câmera'),
                  onTap: () => Navigator.of(sheetContext).pop('camera'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: AppPalette.selectedChipOf(context),
                    child: const Icon(
                      Icons.link_rounded,
                      color: Color(0xFFEA1D2C),
                    ),
                  ),
                  title: const Text('Usar link de imagem (URL)'),
                  onTap: () => Navigator.of(sheetContext).pop('url'),
                ),
                if (_userPhotoUrl != null && _userPhotoUrl!.isNotEmpty)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: AppPalette.subtleSurfaceOf(context),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppPalette.crimson,
                      ),
                    ),
                    title: Text(
                      'Remover foto atual',
                      style: TextStyle(color: AppPalette.crimsonTextOf(context)),
                    ),
                    onTap: () => Navigator.of(sheetContext).pop('remove'),
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;

    if (action == 'remove') {
      await _updateProfilePhoto(null);
      return;
    }

    if (action == 'url') {
      final url = await showImageUrlInputDialog(
        context,
        title: 'Link da foto de perfil',
        initialUrl: _userPhotoUrl,
      );
      if (!mounted || url == null) return;
      await _updateProfilePhoto(url);
      return;
    }

    try {
      final dataUrl = await AppServices.images.pickImageAsDataUrl(
        source: action == 'camera'
            ? AppImageSource.camera
            : AppImageSource.gallery,
        maxWidth: 480,
        maxHeight: 480,
        imageQuality: 78,
        maxChars: 240000,
        storageScope: StorageUploadScope.avatar,
        filePrefix: 'client_avatar',
      );
      if (!mounted || dataUrl == null) return;
      await _updateProfilePhoto(dataUrl);
    } on ImagePickFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _signOut() async {
    try {
      await AppServices.auth.signOut();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  Future<void> _openAddressPicker() async {
    if (!_addressesReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A carregar os endereços. Tente novamente em instantes.',
          ),
        ),
      );
      return;
    }
    final result = await showModalBottomSheet<AddressSelection>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (_) => AddressPicker(
        selected: _destination,
        saved: _savedAddresses,
        region: AppServices.region.current,
        lockRegion: _cart.isNotEmpty,
      ),
    );
    if (!mounted || result == null) return;

    final next = result.selected?.region ?? AppServices.region.current;
    AppServices.region.setRegion(next);
    setState(() {
      _destination = result.selected;
      _savedAddresses = result.saved;
    });
    unawaited(_saveAddresses(result, next.code));
  }

  Future<void> _saveAddresses(
    AddressSelection result,
    String countryCode,
  ) async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;
    if (_profileReadFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Perfil indisponível. A alteração vale apenas nesta sessão.',
          ),
        ),
      );
      return;
    }
    try {
      await AppServices.firestore
          .updateSelectedAddress(
            user.uid,
            selectedAddress: result.selected?.label ?? '',
            savedAddresses: result.saved,
            countryCode: countryCode,
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível confirmar a sincronização dos endereços com a conta.',
          ),
        ),
      );
    }
  }

  void _openRestaurantSheet(RestaurantModel restaurant) {
    if (!_checkStoreOpen(_currentStore(restaurant.id))) return;
    final items =
        [..._firestoreDishes, if (!restaurant.isCustom) ..._defaultDishes]
            .where(
              (dish) => dish.restaurantId == restaurant.id && dish.isInStock,
            )
            .toList();
    final point = _destination?.point;
    final summary = restaurant.isCustom
        ? AppServices.backend.storeMenu({
            'restaurantId': restaurant.id,
            'destinationLat': point?.latitude,
            'destinationLng': point?.longitude,
          })
        : Future<Map<String, dynamic>?>.value();
    final t = AppServices.i18n.t;
    String? selected;
    String query = '';
    final sections = {for (final item in items) item.menuSection};

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (sheetContext) {
        return StoreHoursBuilder(
          active: true,
          builder: (_) => FutureBuilder<Map<String, dynamic>?>(
            future: summary,
            builder: (context, snapshot) => StatefulBuilder(
              builder: (context, updateMenu) {
                final data = snapshot.data;
                final stars = (data?['stars'] as List? ?? [])
                    .whereType<num>()
                    .toList();
                final count = stars.fold<num>(0, (a, b) => a + b);
                final rating = count == 0
                    ? restaurant.rating
                    : stars.indexed.fold<num>(
                            0,
                            (a, b) => a + (b.$1 + 1) * b.$2,
                          ) /
                          count;
                final fee = data?['deliveryFee'] as num?;
                final menuItems = items
                    .where(
                      (dish) =>
                          dish.isOnMenu(restaurant) &&
                          (selected == null || selected == dish.menuSection) &&
                          catalogSearchKey('${dish.name} ${dish.description}')
                              .contains(query),
                    )
                    .toList();
                final ranked = (data?['popular'] as List? ?? [])
                    .whereType<String>()
                    .toList();
                final popular = [
                  for (final id in ranked)
                    ...menuItems.where((dish) => dish.id == id),
                ].take(5).toList();
                return AppLiquidGlassSheet(
                  borderRadius: 26,
                  child: SafeArea(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        14,
                        20,
                        20 + MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: restaurant.brandColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: AppImage(
                                  imageUrl: restaurant.logoUrl,
                                  width: 52,
                                  height: 52,
                                  maxCacheDimension: 160,
                                  borderRadius: BorderRadius.circular(14),
                                  fallback: Icon(
                                    restaurant.icon,
                                    color: restaurant.brandColor,
                                    size: 28,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      restaurant.name,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 10,
                                      children: [
                                        Text(restaurant.deliveryTime),
                                        Text(
                                          data?['outsideRadius'] == true
                                              ? t('outside_radius')
                                              : fee == null
                                              ? t('menu_fee_pending')
                                              : fee == 0
                                              ? t('filter_free_delivery')
                                              : _formatPrice(fee.toDouble()),
                                        ),
                                        TextButton.icon(
                                          icon: const Icon(
                                            Icons.star_rounded,
                                            size: 18,
                                          ),
                                          label: Text(
                                            rating.toStringAsFixed(1),
                                          ),
                                          onPressed: () => showDialog<void>(
                                            context: context,
                                            builder: (context) => AlertDialog(
                                              title: Text(t('store_reviews')),
                                              content: count == 0
                                                  ? Text(t('store_no_reviews'))
                                                  : Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        for (
                                                          int i =
                                                              stars.length - 1;
                                                          i >= 0;
                                                          i--
                                                        )
                                                          Row(
                                                            children: [
                                                              Text(
                                                                (i + 1)
                                                                    .toString(),
                                                              ),
                                                              const Icon(
                                                                Icons
                                                                    .star_rounded,
                                                                size: 16,
                                                              ),
                                                              const SizedBox(
                                                                width: 8,
                                                              ),
                                                              Expanded(
                                                                child: LinearProgressIndicator(
                                                                  value:
                                                                      stars[i] /
                                                                      count,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                width: 8,
                                                              ),
                                                              Text(
                                                                stars[i]
                                                                    .toString(),
                                                              ),
                                                            ],
                                                          ),
                                                      ],
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (restaurant.description.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              restaurant.description,
                              style: TextStyle(
                                fontSize: 13,
                                color: AppPalette.inkOf(context),
                              ),
                            ),
                          ],
                          if (restaurant.address.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 15,
                                  color: AppPalette.mutedOf(context),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    restaurant.address,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppPalette.mutedOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 18),
                          TextField(
                            key: const Key('store_menu_search'),
                            onChanged: (value) => updateMenu(
                              () => query = catalogSearchKey(value),
                            ),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search_rounded),
                              hintText: t('menu_search'),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final section in [null, ...sections])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(t(section ?? 'menu_all')),
                                      selected: selected == section,
                                      onSelected: (_) =>
                                          updateMenu(() => selected = section),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (query.isEmpty &&
                              selected == null &&
                              menuItems.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              t(
                                popular.isEmpty ? 'highlights' : 'menu_popular',
                              ),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final dish
                                      in (popular.isEmpty ? menuItems : popular)
                                          .take(5))
                                    Padding(
                                      padding: const EdgeInsets.only(right: 12),
                                      child: ActionChip(
                                        avatar: _buildCartItemThumbnail(
                                          context,
                                          dish,
                                          size: 36,
                                        ),
                                        label: Text(dish.name),
                                        onPressed: () =>
                                            _openDishDetailSheet(dish),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          if (menuItems.isEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: AppPalette.subtleSurfaceOf(context),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppPalette.borderOf(context),
                                ),
                              ),
                              child: Text(
                                t('menu_empty'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppPalette.mutedOf(context),
                                ),
                              ),
                            )
                          else
                            ...menuItems.map((dish) {
                              final hasImage =
                                  dish.imageUrl != null &&
                                  dish.imageUrl!.trim().isNotEmpty;
                              return InkWell(
                                onTap: () {
                                  _openDishDetailSheet(dish);
                                },
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppPalette.surfaceOf(context),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: AppPalette.borderOf(context),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.03,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 64,
                                        height: 64,
                                        padding: const EdgeInsets.all(4),
                                        clipBehavior: Clip.antiAlias,
                                        decoration: BoxDecoration(
                                          color: hasImage
                                              ? Colors.white
                                              : dish.accentColor.withValues(
                                                  alpha: 0.08,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: AppPalette.borderOf(context)
                                                .withValues(alpha: 0.7),
                                          ),
                                        ),
                                        child: AppImage(
                                          imageUrl: dish.imageUrl,
                                          width: 56,
                                          height: 56,
                                          fit: BoxFit.contain,
                                          maxCacheDimension: 180,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          fallback: Icon(
                                            dish.icon,
                                            color: dish.accentColor,
                                            size: 28,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              dish.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                                color: AppPalette.inkOf(
                                                  context,
                                                ),
                                              ),
                                            ),
                                            if (dish
                                                .description
                                                .isNotEmpty) ...[
                                              const SizedBox(height: 3),
                                              Text(
                                                dish.description,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: AppPalette.mutedOf(
                                                    context,
                                                  ),
                                                  height: 1.3,
                                                ),
                                              ),
                                            ],
                                            const SizedBox(height: 6),
                                            Row(
                                              children: [
                                                Text(
                                                  _formatPrice(dish.price),
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15,
                                                    color:
                                                        AppPalette.crimsonTextOf(
                                                          context,
                                                        ),
                                                    letterSpacing: -0.2,
                                                  ),
                                                ),
                                                if (dish.hasPromo) ...[
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    _formatPrice(
                                                      dish.originalPrice!,
                                                    ),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color:
                                                          Colors.grey.shade500,
                                                      decoration: TextDecoration
                                                          .lineThrough,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 6,
                                                          vertical: 2,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xFFB45309,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            6,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '-${dish.discountPercent}%',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      FilledButton(
                                        onPressed: () {
                                          _openDishDetailSheet(dish);
                                        },
                                        style: FilledButton.styleFrom(
                                          backgroundColor:
                                              AppPalette.crimsonDark,
                                          minimumSize: const Size(44, 38),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          t('menu_order'),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildCartItemThumbnail(
    BuildContext context,
    DishModel dish, {
    double size = 48,
  }) {
    final hasImage = dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;
    final isDark = AppPalette.isDark(context);
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: hasImage
            ? Colors.white
            : dish.accentColor.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(size >= 46 ? 13 : 11),
        border: Border.all(
          color: hasImage
              ? Colors.black.withValues(alpha: 0.08)
              : dish.accentColor.withValues(alpha: 0.28),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(hasImage ? 4 : 0),
        child: AppImage(
          imageUrl: dish.imageUrl,
          width: size - 8,
          height: size - 8,
          fit: BoxFit.contain,
          maxCacheDimension: 140,
          borderRadius: BorderRadius.circular(size >= 46 ? 9 : 8),
          fallback: Center(
            child: Icon(dish.icon, size: size * 0.48, color: dish.accentColor),
          ),
        ),
      ),
    );
  }

  Widget _bagSuggestions(BuildContext context, StateSetter refresh) {
    final t = AppServices.i18n.t;
    final store = _currentStore(_cart.values.first.dish.restaurantId);
    if (store == null || !store.effectiveIsOpen()) {
      return const SizedBox.shrink();
    }
    final suggested = _allAvailableDishes
        .where(
          (d) =>
              d.restaurantId == store.id &&
              !_cart.containsKey(d.id) &&
              d.isInStock &&
              !d.hasRequiredOptionGroups &&
              d.options.isEmpty &&
              d.optionGroups.isEmpty,
        )
        .toList();
    int rank(DishModel dish) {
      final complementary = RegExp(
        'bebida|drink|acompanhamento|side|suco|refrigerante|água|batata|sobremesa|dessert|bolo|pudim|gelado|sorvete|doce',
        caseSensitive: false,
      ).hasMatch('${dish.category} ${dish.name}');
      return (complementary ? 2 : 0) +
          (dish.hasPromo || dish.isFlashDeal ? 1 : 0);
    }

    suggested.sort((a, b) => rank(b).compareTo(rank(a)));
    final min = _platformConfig.tariffFor(AppServices.region.code).minOrder;
    final remaining = (min - _cartSubtotal).clamp(0.0, double.infinity);
    final free =
        _activeCoupons
            .where(
              (c) =>
                  c.type == 'free_shipping' &&
                  c.isUsable &&
                  c.fundedBy == 'plataforma' &&
                  c.appliesTo(store.id),
            )
            .toList()
          ..sort((a, b) => a.minOrderValue.compareTo(b.minOrderValue));
    final goal = remaining > 0
        ? min
        : free.isEmpty
        ? min
        : free.first.minOrderValue;
    final difference = (goal - _cartSubtotal).clamp(0.0, double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (goal > 0 || free.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            difference > 0
                ? '${_formatPrice(difference)} • ${t(remaining > 0 ? 'bag_minimum' : 'bag_delivery_goal')}'
                : t(free.isEmpty ? 'bag_minimum_met' : 'bag_delivery_met'),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: goal == 0 ? 1 : (_cartSubtotal / goal).clamp(0.0, 1.0),
            borderRadius: BorderRadius.circular(8),
            minHeight: 7,
          ),
        ],
        if (suggested.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(t('bag_suggest'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SizedBox(
            height: 110,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: suggested.length.clamp(0, 5),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final item = suggested[index];
                return SizedBox(
                  width: 165,
                  child: Material(
                    color: AppPalette.subtleSurfaceOf(context),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        if (_cart.containsKey(item.id)) return;
                        await _addToCart(item);
                        if (context.mounted) refresh(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _buildCartItemThumbnail(
                                  context,
                                  item,
                                  size: 36,
                                ),
                                const Spacer(),
                                const Icon(
                                  Icons.add_circle_rounded,
                                  color: AppPalette.crimson,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _formatPrice(item.price),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _selectPriceRange() async {
    final limit = _allAvailableDishes
        .fold<double>(100, (v, d) => d.price > v ? d.price : v)
        .ceilToDouble();
    var range = _priceRange ?? RangeValues(0, limit);
    final selection = await showModalBottomSheet<RangeValues>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${_formatPrice(range.start)} – ${_formatPrice(range.end)}',
                ),
                RangeSlider(
                  values: range,
                  max: limit,
                  divisions: 100,
                  onChanged: (v) => update(() => range = v),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, range),
                  child: Text(AppServices.i18n.t('filter_apply')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && selection != null) setState(() => _priceRange = selection);
  }

  void _openCartSheet() {
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final items = _cart.values.toList();
            return AppLiquidGlassSheet(
              borderRadius: 26,
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppServices.i18n.t('your_bag'),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (items.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                setState(() => _cart.clear());
                                setModalState(() {});
                              },
                              child: Text(AppServices.i18n.t('clear')),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Column(
                              children: [
                                Icon(
                                  Icons.shopping_bag_outlined,
                                  size: 48,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  AppServices.i18n.t('empty_bag'),
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else ...[
                        ...items.map((item) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                _buildCartItemThumbnail(
                                  context,
                                  item.dish,
                                  size: 48,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.dish.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: AppPalette.inkOf(context),
                                        ),
                                      ),
                                      if (item.note.isNotEmpty)
                                        Text(item.note, style: TextStyle(color: AppPalette.mutedOf(context))),
                                      Text(
                                        _formatPrice(
                                          item.dish.price * item.quantity,
                                        ),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: AppPalette.mutedOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    _updateCartQuantity(item.key, -1);
                                    setModalState(() {});
                                  },
                                  icon: Icon(
                                    Icons.remove_circle_outline,
                                    color: AppPalette.inkOf(context),
                                  ),
                                ),
                                Text(
                                  '${item.quantity}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppPalette.inkOf(context),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    _updateCartQuantity(item.key, 1);
                                    setModalState(() {});
                                  },
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    color: Color(0xFFEA1D2C),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        _bagSuggestions(context, setModalState),
                        const Divider(height: 24),
                        if (_couponApplied && _featuredCoupon != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Desconto (${_featuredCoupon!.code})',
                                  style: const TextStyle(color: Color(0xFF2E7D32)),
                                ),
                                Text(
                                  '- ${_formatPrice(_cartDiscount)}',
                                  style: const TextStyle(
                                    color: Color(0xFF2E7D32),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              _formatPrice(_cartTotal),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFEA1D2C),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: () => _goToCheckout(context),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFEA1D2C),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              AppServices.i18n.t('go_to_checkout'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 900;
    final isHomeTab = _selectedNavIndex == 0;
    final i18n = AppServices.i18n;
    final bgColor = AppPalette.canvasOf(context);

    if (isWide) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: bgColor,
          body: Column(
            children: [
              _buildDesktopTopBar(screenWidth),
              Expanded(
                child: isHomeTab
                    ? _buildCatalog(desktopWidth: screenWidth)
                    : _selectedNavIndex == 1
                    ? _buildOrdersTab(isWide: true)
                    : _buildProfileTab(isWide: true),
              ),
            ],
          ),
        ),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Scaffold(
        backgroundColor: bgColor,
        extendBody: true,
        body: isHomeTab
            ? _buildCatalog()
            : _selectedNavIndex == 1
            ? _buildOrdersTab()
            : _buildProfileTab(),
        bottomNavigationBar: BackdropGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_totalCartItems > 0 && _selectedNavIndex == 0)
                _buildFloatingCartBar(),
              AppLiquidGlassNavBar(
                selectedIndex: _selectedNavIndex,
                useBackdropGroup: true,
                onDestinationSelected: (index) {
                  setState(() => _selectedNavIndex = index);
                  _searchFocusNode.unfocus();
                },
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon: const Icon(Icons.home_rounded),
                    label: i18n.t('nav_home'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.receipt_long_outlined),
                    selectedIcon: const Icon(Icons.receipt_long_rounded),
                    label: i18n.t('nav_orders'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.person_outline_rounded),
                    selectedIcon: const Icon(Icons.person_rounded),
                    label: i18n.t('nav_profile'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopTopBar(double screenWidth) {
    final isCompactDesktop = screenWidth < 1140;
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          key: const Key('customer_desktop_topbar'),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                const Color(0xFF0F1117).withValues(alpha: 0.90),
                const Color(0xFF1B2030).withValues(alpha: 0.86),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.14),
                width: 0.9,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1440),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => setState(() => _selectedNavIndex = 0),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Image.asset(
                              'assets/brand/trazai-horizontal.png',
                              width: 122,
                              height: 36,
                              fit: BoxFit.contain,
                              semanticLabel: 'TrazAi',
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                ),
                              ),
                              child: Text(
                                AppServices.region.code,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white70,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Container(
                      width: 1,
                      height: 28,
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                    const SizedBox(width: 14),
                    InkWell(
                      onTap: _openAddressPicker,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: screenWidth < 1000
                              ? 150
                              : (isCompactDesktop ? 185 : 255),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const MotionPulseDot(
                              color: Color(0xFFFF5C67),
                              size: 6,
                            ),
                            const SizedBox(width: 7),
                            const Icon(
                              Icons.location_on_rounded,
                              size: 16,
                              color: Color(0xFFFF5C67),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                _selectedAddress,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: Color(0xFFFF5C67),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: SizedBox(
                            height: 44,
                            child: TextField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              onSubmitted: _recordSearchQuery,
                              onChanged: (value) {
                                setState(() {
                                  _searchQuery = value;
                                  if (_selectedNavIndex != 0 &&
                                      value.trim().isNotEmpty) {
                                    _selectedNavIndex = 0;
                                  }
                                });
                              },
                              style: TextStyle(
                                fontSize: 13.5,
                                color: AppPalette.inkOf(context),
                              ),
                              decoration: InputDecoration(
                                hintText: AppServices.i18n.t(
                                  screenWidth < 1210
                                      ? 'search_short'
                                      : 'search_desktop',
                                ),
                                hintStyle: TextStyle(
                                  color: AppPalette.mutedOf(context),
                                  fontSize: 13,
                                ),
                                prefixIcon: const Icon(
                                  Icons.search_rounded,
                                  color: AppPalette.crimson,
                                  size: 20,
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      )
                                    : null,
                                filled: true,
                                fillColor: AppPalette.surfaceOf(context),
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide(
                                    color: AppPalette.borderOf(context),
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: const BorderSide(
                                    color: AppPalette.crimson,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    _buildDesktopNavButton(
                      icon: Icons.home_rounded,
                      label: AppServices.i18n.t('nav_home'),
                      selected: _selectedNavIndex == 0,
                      compact: isCompactDesktop,
                      onTap: () => setState(() => _selectedNavIndex = 0),
                    ),
                    const SizedBox(width: 4),
                    _buildDesktopNavButton(
                      icon: Icons.receipt_long_rounded,
                      label: AppServices.i18n.t('nav_orders'),
                      selected: _selectedNavIndex == 1,
                      compact: isCompactDesktop,
                      onTap: () => setState(() => _selectedNavIndex = 1),
                    ),
                    const SizedBox(width: 4),
                    _buildDesktopNavButton(
                      icon: Icons.person_rounded,
                      label: AppServices.i18n.t('nav_profile'),
                      selected: _selectedNavIndex == 2,
                      compact: isCompactDesktop,
                      onTap: () => setState(() => _selectedNavIndex = 2),
                    ),
                    const SizedBox(width: 12),
                    if (_totalCartItems > 0)
                      FilledButton.icon(
                        key: const Key('desktop_cart_button'),
                        onPressed: _openCartSheet,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.crimsonDark,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 15,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: Text(
                          '$_totalCartItems • ${_formatPrice(_cartTotal)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        key: const Key('desktop_cart_button'),
                        onPressed: _openCartSheet,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        icon: const Icon(
                          Icons.shopping_bag_outlined,
                          size: 18,
                          color: Color(0xFFFF5C67),
                        ),
                        label: Text(
                          AppServices.i18n.t('bag'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopNavButton({
    required IconData icon,
    required String label,
    required bool selected,
    required bool compact,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: AppMotion.quick,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 13,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppPalette.crimson.withValues(alpha: 0.24)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppPalette.crimson.withValues(alpha: 0.45)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (MediaQuery.sizeOf(context).width >= 1000) ...[
              Icon(
                icon,
                size: 18,
                color: selected ? const Color(0xFFFF5C67) : Colors.white70,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatalog({double? desktopWidth}) => StoreHoursBuilder(
    active: _firestoreDishes.any((dish) => dish.saleWindow != null) || _approvedFirestoreRestaurants.any(
      (r) => r.isOpen && r.usesSchedule,
    ),
    builder: (_) => desktopWidth == null
        ? _buildHomeContent()
        : _buildDesktopHomeContent(desktopWidth),
  );

  Widget _buildStoreRetry() => TextButton.icon(
    onPressed: _listenToStores,
    icon: const Icon(Icons.refresh_rounded),
    label: Text(AppServices.i18n.t('stores_load_failed')),
  );

  Widget _buildDesktopHomeContent(double screenWidth) {
    final (highlights: dishes, :deals) = _homeDishSections;
    final restaurants = _filteredRestaurants;
    final i18n = AppServices.i18n;
    final containerWidth = screenWidth.clamp(900.0, 1360.0) - 56;
    final maxDishCols = containerWidth >= 1180
        ? 5
        : containerWidth >= 900
        ? 4
        : 3;
    final dishColumns = dishes.length <= 2 ? 2 : maxDishCols;
    final maxStoreCols = containerWidth >= 1020 ? 3 : 2;
    final storeColumns = restaurants.length <= 2 ? 2 : maxStoreCols;
    final showRightHeroCard =
        screenWidth >= 1060 &&
        (_platformConfig.plusEnabled || _platformConfig.showMotoboyBanner);

    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 18, 28, 44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PlatformAnnouncementsStrip(
                  role: 'cliente',
                  padding: EdgeInsets.only(bottom: 12),
                ),

                // 1. Categorias limpas e soltas no topo (estilo Uber Eats / DoorDash)
                _buildDesktopCategoriesSection(),
                if (_searchFocusNode.hasFocus || _recentSearches.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildRecentSearchesStrip(),
                ],
                const SizedBox(height: 18),

                // 6. Estabelecimentos perto de você (aberto, sem caixa pesada)
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 10,
                  spacing: 16,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          i18n.t('stores_near_you'),
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.45,
                            color: AppPalette.inkOf(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${restaurants.length} ${i18n.t('locals_suffix')}',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppPalette.mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final opt in [
                          ('relevancia', i18n.t('sort_relevance')),
                          ('distancia', i18n.t('sort_nearest')),
                          ('avaliacao', i18n.t('sort_top_rated')),
                          ('tempo', i18n.t('sort_fastest')),
                        ])
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              opt.$2,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _restaurantSort == opt.$1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            selected: _restaurantSort == opt.$1,
                            selectedColor: AppPalette.selectedChipOf(context),
                            onSelected: (_) =>
                                setState(() => _restaurantSort = opt.$1),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildQuickFilterChips(),
                const SizedBox(height: 16),
                if (_storesLoadFailed) _buildStoreRetry(),
                if (restaurants.isEmpty && !_storesLoadFailed)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 36,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.surfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppPalette.borderOf(context)),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          size: 44,
                          color: AppPalette.mutedOf(context),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Nenhum resultado encontrado',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _allRestaurants.isEmpty
                              ? 'Ainda não há lojas disponíveis em ${AppServices.region.current.countryName}.'
                              : 'Tente buscar outro produto ou limpar o filtro de categoria.',
                          style: TextStyle(color: AppPalette.mutedOf(context)),
                        ),
                      ],
                    ),
                  )
                else if (restaurants.isNotEmpty)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: (restaurants.length == 1 &&
                            _platformConfig.showPartnerBanner)
                        ? 2
                        : restaurants.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: storeColumns,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: 255,
                    ),
                    itemBuilder: (context, index) {
                      if (index < restaurants.length) {
                        return _buildDesktopRestaurantCard(restaurants[index]);
                      }
                      return _buildDesktopPartnerStoreCtaCard();
                    },
                  ),

                if (_platformConfig.showHeroBanner || showRightHeroCard) ...[
                  const SizedBox(height: 24),
                  if (_platformConfig.showHeroBanner && showRightHeroCard)
                    IntrinsicHeight(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 242),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 7,
                              child: _buildDesktopPromoBanner(compact: false),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              flex: 3,
                              child: _platformConfig.plusEnabled
                                  ? _buildDesktopPlusHeroCard()
                                  : _buildDesktopMotoboyCard(),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_platformConfig.showHeroBanner)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 240),
                      child: _buildDesktopPromoBanner(compact: true),
                    )
                  else
                    _platformConfig.plusEnabled
                        ? _buildDesktopPlusHeroCard()
                        : _buildDesktopMotoboyCard(wide: true),
                ],

                // 3. Pedir novamente (com foto real do produto e visual limpo)
                if (_recentDeliveredOrders.isNotEmpty &&
                    _searchQuery.isEmpty) ...[
                  const SizedBox(height: 28),
                  _buildQuickReorderStrip(isDesktop: true),
                ],

                // 4. Ofertas de Hoje (aberto no canvas, sem caixa laranja pesada)
                if (deals.isNotEmpty) ...[
                  const SizedBox(height: 30),
                  Row(
                    key: const Key('home_flash_deals_section'),
                    children: [
                      const Icon(
                        Icons.local_fire_department_rounded,
                        color: Color(0xFFEA580C),
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        i18n.t('flash_deals'),
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.45,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEA580C)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${deals.length} ${i18n.t('deals_count_suffix')}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFFB923C),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: deals.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: deals.length <= 2
                          ? 2
                          : maxDishCols,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: deals.length <= 2 ? 116 : 244,
                    ),
                    itemBuilder: (context, index) =>
                        deals.length <= 2
                        ? _buildDesktopWideDishCard(
                            deals[index],
                            index: index,
                          )
                        : _buildDishCard(
                            deals[index],
                            index: index,
                          ),
                  ),
                ],

                // 5. Destaques para você (grade larga 4-5 colunas)
                if (dishes.isNotEmpty) ...[
                  const SizedBox(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            i18n.t('highlights'),
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.45,
                              color: AppPalette.inkOf(context),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${dishes.length}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _selectedCategory = 'Todos';
                            _searchQuery = '';
                            _searchController.clear();
                          });
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppPalette.crimsonTextOf(context),
                        ),
                        child: Text(
                          _selectedCategory == 'Todos'
                              ? i18n.t('see_all')
                              : i18n.t('clear_filter'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: dishes.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: dishColumns,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: dishes.length <= 2 ? 116 : 244,
                    ),
                    itemBuilder: (context, index) => dishes.length <= 2
                        ? _buildDesktopWideDishCard(dishes[index], index: index)
                        : _buildDishCard(
                            dishes[index],
                            index: index,
                          ),
                  ),
                ],

                // Faixa discreta de cadastro Motoboy (quando Plus ocupou o slot do Hero)
                if (_platformConfig.showMotoboyBanner &&
                    _platformConfig.plusEnabled) ...[
                  const SizedBox(height: 28),
                  _buildDesktopMotoboySlimBanner(),
                ],

                const SizedBox(height: 32),
                Divider(color: AppPalette.borderOf(context), height: 1),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'TrazAi • ${AppServices.region.current.countryName} (${AppServices.region.current.currencySymbol})',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton.icon(
                          onPressed: _openClientAppSettings,
                          style: TextButton.styleFrom(
                            foregroundColor: AppPalette.mutedOf(context),
                          ),
                          icon: const Icon(Icons.public_rounded, size: 15),
                          label: Text(
                            AppServices.region.code,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const SupportPage(userRole: 'cliente'),
                              ),
                            );
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: AppPalette.inkOf(context),
                          ),
                          icon: const Icon(
                            Icons.support_agent_rounded,
                            size: 16,
                            color: AppPalette.crimson,
                          ),
                          label: Text(
                            i18n.t('help_support_btn'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopPlusHeroCard() {
    final i18n = AppServices.i18n;
    final plusPrice = _platformConfig.plusMonthlyPriceFor(
      AppServices.region.code,
    );
    final activeTariff = _platformConfig.tariffFor(AppServices.region.code);
    final benefit = i18n
        .t('plus_short_sub')
        .replaceAll(
          '{km}',
          activeTariff.plusFreeDeliveryMaxKm.toStringAsFixed(2),
        );
    return MotionHoverLift(
      liftY: -2,
      builder: (context, hovered) => AppLiquidGlass(
        borderRadius: 24,
        tone: AppGlassTone.gold,
        frost: 14,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _openTrazAiPlusSheet,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B)
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_rounded,
                          color: Color(0xFFFBBF24),
                          size: 22,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _isPlusMember
                              ? 'ATIVO'
                              : '${_formatPrice(plusPrice)}/mês',
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TrazAi Plus',
                        style: TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        benefit,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        _isPlusMember
                            ? 'Gerenciar plano'
                            : 'Conhecer benefícios',
                        style: const TextStyle(
                          color: Color(0xFFFBBF24),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        color: Color(0xFFFBBF24),
                        size: 15,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopMotoboySlimBanner() {
    return InkWell(
      key: const Key('home_motoboy_register_card'),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const RegisterPage(initialAccountType: 'motoboy'),
          ),
        );
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          color: AppPalette.surfaceOf(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.borderOf(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.two_wheeler_rounded,
                color: AppPalette.crimson,
                size: 21,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppServices.i18n.t('motoboy_banner_title'),
                    style: TextStyle(
                      color: AppPalette.inkOf(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    AppServices.i18n.t('motoboy_banner_sub'),
                    style: TextStyle(
                      color: AppPalette.mutedOf(context),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const RegisterPage(initialAccountType: 'motoboy'),
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: AppPalette.crimsonTextOf(context),
                side: BorderSide(
                  color: AppPalette.crimson.withValues(alpha: 0.4),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              child: Text(
                AppServices.i18n.t('motoboy_banner_cta'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopWideDishCard(DishModel dish, {required int index}) {
    final hasImage = dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;
    final cartQty = _cart[dish.id]?.quantity ?? 0;
    final isDark = AppPalette.isDark(context);

    return MotionStagger(
      index: index,
      child: MotionHoverLift(
        builder: (context, hovered) => MotionPressScale(
          child: AppLiquidGlassSurface(
            borderRadius: 20,
            highlighted: cartQty > 0 || hovered,
            padding: const EdgeInsets.all(12),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                key: Key('featured_dish_card_${dish.id}'),
                onTap: () => _openDishDetailSheet(dish),
                borderRadius: BorderRadius.circular(20),
                child: Row(
                  children: [
                    Container(
                      width: 96,
                      height: 96,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        gradient: hasImage
                            ? const LinearGradient(
                                colors: [Color(0xFFFFFFFF), Color(0xFFF3F5FA)],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              )
                            : null,
                        color: hasImage
                            ? null
                            : dish.accentColor.withValues(
                                alpha: isDark ? 0.18 : 0.12,
                              ),
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: hasImage
                              ? Colors.black.withValues(alpha: 0.05)
                              : dish.accentColor.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(6),
                            child: AppImage(
                              imageUrl: dish.imageUrl,
                              width: 84,
                              height: 84,
                              fit: BoxFit.contain,
                              maxCacheDimension: 260,
                              borderRadius: BorderRadius.circular(10),
                              fallback: Center(
                                child: Icon(
                                  dish.icon,
                                  size: 34,
                                  color: dish.accentColor,
                                ),
                              ),
                            ),
                          ),
                          if (dish.hasPromo)
                            Positioned(
                              bottom: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEA580C),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  '-${dish.discountPercent}%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            dish.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                              color: AppPalette.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${dish.restaurantName} • ${dish.prepTime}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppPalette.mutedOf(context),
                            ),
                          ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (dish.hasPromo)
                                    Text(
                                      _formatPrice(dish.originalPrice!),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppPalette.mutedOf(context),
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                  Text(
                                    _formatPrice(dish.price),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                      color: AppPalette.inkOf(context),
                                    ),
                                  ),
                                ],
                              ),
                              if (cartQty > 0 && !dish.hasRequiredOptionGroups)
                                Container(
                                  decoration: BoxDecoration(
                                    color: AppPalette.crimson,
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      InkWell(
                                        onTap: () =>
                                            _updateCartQuantity(dish.id, -1),
                                        borderRadius: BorderRadius.circular(10),
                                        child: const Padding(
                                          padding: EdgeInsets.all(6),
                                          child: Icon(
                                            Icons.remove_rounded,
                                            color: Colors.white,
                                            size: 15,
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        child: Text(
                                          '$cartQty',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () => _addToCart(dish),
                                        borderRadius: BorderRadius.circular(10),
                                        child: const Padding(
                                          padding: EdgeInsets.all(6),
                                          child: Icon(
                                            Icons.add_rounded,
                                            color: Colors.white,
                                            size: 15,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                InkWell(
                                  onTap: () => dish.hasRequiredOptionGroups
                                      ? _openDishDetailSheet(dish)
                                      : _addToCart(dish),
                                  borderRadius: BorderRadius.circular(11),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppPalette.crimsonDark,
                                      borderRadius: BorderRadius.circular(11),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppPalette.crimson.withValues(
                                            alpha: 0.3,
                                          ),
                                          blurRadius: 8,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.add_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                        if (cartQty > 0) ...[
                                          const SizedBox(width: 4),
                                          Text(
                                            '${cartQty}x',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopRestaurantCard(RestaurantModel restaurant) =>
      _buildRestaurantCard(restaurant, desktop: true);

  Widget _buildDesktopPartnerStoreCtaCard() {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const RegisterPage(initialAccountType: 'restaurante'),
          ),
        );
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppPalette.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppPalette.crimson.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.storefront_rounded,
                color: AppPalette.crimson,
                size: 28,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Tem uma loja ou restaurante?',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppPalette.inkOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cadastre seu catálogo no TrazAi e alcance novos clientes na região.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppPalette.mutedOf(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.arrow_forward_rounded,
              color: AppPalette.crimson,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopPromoBanner({required bool compact}) {
    final i18n = AppServices.i18n;
    final useLocalizedDefaultTitle =
        _platformConfig.heroTitle.trim().isEmpty ||
        _platformConfig.heroTitle.trim() ==
            'Entrega turbo com rastreio ao vivo';
    final useLocalizedDefaultSub =
        _platformConfig.heroSubtitle.trim().isEmpty ||
        _platformConfig.heroSubtitle.trim() ==
            'Use cupons ativos e acompanhe seu pedido com código seguro.';
    final heroTitle = useLocalizedDefaultTitle
        ? i18n.t('hero_default_title')
        : _platformConfig.heroTitle;
    final heroSub = useLocalizedDefaultSub
        ? i18n.t('hero_default_sub')
        : _platformConfig.heroSubtitle;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: const Color(0xFF0E1118),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Fotografia full-bleed sem emenda vertical
          Positioned.fill(
            child: Image.asset(
              'assets/brand/hero-delivery.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(0.45, -0.2),
              excludeFromSemantics: true,
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF0C0F16),
                    const Color(0xFF140D12).withValues(alpha: 0.94),
                    const Color(0xFF1C0C12).withValues(alpha: 0.62),
                    const Color(0xFF0C0F16).withValues(alpha: 0.12),
                  ],
                  stops: const [0.0, 0.36, 0.62, 1.0],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 24 : 30,
              vertical: 22,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  (_activeCoupons.isNotEmpty
                          ? 'CUPOM ${_activeCoupons.first.code}'
                          : _platformConfig.heroBadge)
                      .toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFFFF6873),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Text(
                    heroTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 24 : 27,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.7,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    _platformConfig.tariffFor(AppServices.region.code).surgeMultiplier > 1.0
                        ? '$heroSub • ${_platformConfig.tariffFor(AppServices.region.code).surgeMultiplier.toStringAsFixed(1)}x'
                        : heroSub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 13,
                    ),
                  ),
                ),
                if (_featuredCoupon != null) ...[
                  const SizedBox(height: 16),
                  MotionPressScale(
                    child: FilledButton(
                      onPressed: () {
                        final code = _featuredCoupon!.code;
                        setState(() => _couponApplied = true);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Cupom $code aplicado à sua sacola!',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.surfaceOf(context),
                        foregroundColor: AppPalette.crimsonTextOf(context),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        _couponApplied
                            ? i18n.t('coupon_applied_btn')
                            : i18n.t('apply_coupon'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopMotoboyCard({bool wide = false}) {
    final ctaButton = Container(
      width: wide ? null : double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: wide ? 20 : 12,
        vertical: wide ? 11 : 9,
      ),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: Text(
        AppServices.i18n.t('motoboy_banner_cta'),
        style: TextStyle(
          color: AppPalette.crimsonTextOf(context),
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    return MotionPressScale(
      child: InkWell(
        key: const Key('home_motoboy_register_card'),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const RegisterPage(initialAccountType: 'motoboy'),
            ),
          );
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: wide ? 20 : 16,
            vertical: wide ? 14 : 16,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: [Color(0xFF10131C), Color(0xFF1F2536)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: wide
              ? Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppPalette.crimson,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.two_wheeler_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppServices.i18n.t('motoboy_banner_title'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppServices.i18n.t('motoboy_banner_sub'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    ctaButton,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppPalette.crimson,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.two_wheeler_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            AppServices.i18n.t('motoboy_banner_title'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppServices.i18n.t('motoboy_banner_sub'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ctaButton,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildDesktopCategoriesSection() => _categoryStrip(desktop: true);

  Widget _categoryStrip({required bool desktop}) {
    final t = AppServices.i18n.t;
    const categories = AppCategories.allWithTodos;
    Widget chip(CategoryStyle category) {
      final selected = _selectedCategory == category.label;
      final accent = AppPalette.isDark(context)
          ? const Color(0xFFFF8892)
          : AppPalette.crimsonDark;
      return Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected
              ? AppPalette.selectedChipOf(context)
              : AppPalette.surfaceOf(context),
          shape: StadiumBorder(
            side: BorderSide(
              color: selected
                  ? AppPalette.crimson.withValues(alpha: .5)
                  : AppPalette.borderOf(context),
            ),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => setState(() => _selectedCategory = category.label),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 7, 14, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: selected
                        ? AppPalette.crimson
                        : AppPalette.subtleSurfaceOf(context),
                    child: Icon(
                      category.icon,
                      size: 19,
                      color: selected
                          ? (AppPalette.isDark(context)
                                ? AppPalette.inkOf(context)
                                : Theme.of(context).colorScheme.onPrimary)
                          : AppPalette.inkOf(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    tCategory(category.label),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: selected ? accent : AppPalette.inkOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!desktop)
          _buildSectionTitle(
            title: t('home_categories'),
            actionLabel: t('see_all'),
            onActionTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (ctx) => SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 10,
                    children: [
                      for (final category in categories)
                        ActionChip(
                          avatar: Icon(category.icon),
                          label: Text(tCategory(category.label)),
                          onPressed: () {
                            setState(() => _selectedCategory = category.label);
                            Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: desktop ? 0 : 20),
          child: Row(
            children: [
              for (int i = 0; i < categories.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                chip(categories[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String tCategory(String name) => AppServices.i18n.categoryLabel(name);

  Widget _buildHomeContent() {
    final (highlights: dishes, :deals) = _homeDishSections;
    final restaurants = _filteredRestaurants;
    final t = AppServices.i18n.t;
    final searching = _searchQuery.trim().isNotEmpty;
    final limit = _showAllStores || searching || _selectedCategory != 'Todos'
        ? restaurants.length
        : restaurants.length.clamp(0, 3);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _buildHeader()),
        const SliverToBoxAdapter(
          child: PlatformAnnouncementsStrip(
            role: 'cliente',
            padding: EdgeInsets.symmetric(horizontal: 20),
          ),
        ),
        if (_searchFocusNode.hasFocus)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _buildRecentSearchesStrip(),
            ),
          ),
        SliverToBoxAdapter(child: _categoryStrip(desktop: false)),
        if (searching && dishes.isNotEmpty) ...[
          SliverToBoxAdapter(child: _buildSectionTitle(title: t('highlights'))),
          SliverToBoxAdapter(child: _buildFeaturedDishesList(dishes)),
        ],
        SliverToBoxAdapter(
          child: _buildSectionTitle(
            title: t('home_nearby'),
            actionLabel:
                restaurants.length > 3 &&
                    !searching &&
                    _selectedCategory == 'Todos'
                ? t(_showAllStores ? 'home_show_less' : 'see_all')
                : null,
            onActionTap: () => setState(() => _showAllStores = !_showAllStores),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            scrollDirection: Axis.horizontal,
            child: _buildQuickFilterChips(mobile: true),
          ),
        ),
        if (_storesLoadFailed) SliverToBoxAdapter(child: _buildStoreRetry()),
        if (restaurants.isEmpty && !_storesLoadFailed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                t('home_no_stores'),
                style: TextStyle(color: AppPalette.mutedOf(context)),
              ),
            ),
          ),
        if (restaurants.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.separated(
              itemCount: limit,
              separatorBuilder: (_, _) => const SizedBox(height: 22),
              itemBuilder: (_, index) =>
                  _buildRestaurantCard(restaurants[index]),
            ),
          ),
        if (!searching && _recentDeliveredOrders.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: _buildQuickReorderStrip(isDesktop: false),
            ),
          ),
        if (!searching && dishes.isNotEmpty) ...[
          SliverToBoxAdapter(child: _buildSectionTitle(title: t('highlights'))),
          SliverToBoxAdapter(child: _buildFeaturedDishesList(dishes)),
        ],
        if (deals.isNotEmpty) ...[
          SliverToBoxAdapter(
            key: const Key('home_flash_deals_section'),
            child: _buildSectionTitle(title: t('flash_deals')),
          ),
          SliverToBoxAdapter(child: _buildFeaturedDishesList(deals)),
        ],
        if (!searching) ...[
          if (_platformConfig.showHeroBanner)
            SliverToBoxAdapter(child: _buildPromoBanner()),
          if (_platformConfig.showMotoboyBanner)
            SliverToBoxAdapter(child: _buildMotoboyPartnerCard()),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 136)),
      ],
    );
  }

  bool _showAllStores = false;

  Widget _buildHeader() {
    final t = AppServices.i18n.t;
    final name = _userName.trim().split(RegExp(r'\s+')).first;
    final accent = AppPalette.isDark(context)
        ? const Color(0xFFFF8892)
        : AppPalette.crimsonDark;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Image.asset(
                    'assets/brand/trazai-icone.png',
                    width: 44,
                    height: 44,
                    semanticLabel: 'TrazAi',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    onTap: _openAddressPicker,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('deliver_to'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: accent,
                              letterSpacing: .5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  _selectedAddress,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.inkOf(context),
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: accent,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  onPressed: _openCartSheet,
                  tooltip: t('bag'),
                  style: IconButton.styleFrom(
                    backgroundColor: AppPalette.obsidianSoft,
                    foregroundColor: AppPalette.isDark(context)
                        ? AppPalette.inkOf(context)
                        : Theme.of(context).colorScheme.onPrimary,
                    minimumSize: const Size.square(46),
                  ),
                  icon: Badge(
                    isLabelVisible: _totalCartItems > 0,
                    label: Text('$_totalCartItems'),
                    backgroundColor: AppPalette.crimsonDark,
                    child: const Icon(Icons.shopping_bag_outlined),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              _isAnonymousUser || name.isEmpty
                  ? t('home_hello')
                  : '${t('home_hello')}, $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 21,
                letterSpacing: -.4,
                color: AppPalette.inkOf(context),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onTap: () => setState(() {}),
              onChanged: (value) => setState(() => _searchQuery = value),
              onSubmitted: _recordSearchQuery,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: t('home_search'),
                hintStyle: TextStyle(
                  color: AppPalette.mutedOf(context),
                  fontSize: 13,
                ),
                prefixIcon: Icon(Icons.search_rounded, color: accent),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: t('clear'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                filled: true,
                fillColor: AppPalette.subtleSurfaceOf(context),
                contentPadding: const EdgeInsets.symmetric(vertical: 17),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: AppPalette.borderOf(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                  borderSide: BorderSide(color: AppPalette.borderOf(context)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      child: Interactive3DTiltCard(
        borderRadius: 22,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(
              colors: [Color(0xFF0F1117), Color(0xFF280D13), Color(0xFFEA1D2C)],
              stops: [0.0, 0.45, 1.0],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEA1D2C).withValues(alpha: 0.25),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: Text(
                        _activeCoupons.isNotEmpty
                            ? 'CUPOM: ${_activeCoupons.first.code}'
                            : _platformConfig.heroBadge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _platformConfig.heroTitle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _platformConfig.tariffFor(AppServices.region.code).surgeMultiplier > 1.0
                          ? '${_platformConfig.heroSubtitle} • Dinâmica ${_platformConfig.tariffFor(AppServices.region.code).surgeMultiplier.toStringAsFixed(1)}x'
                          : _platformConfig.heroSubtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    if (_featuredCoupon != null) ...[
                      const SizedBox(height: 12),
                      MotionPressScale(
                        child: FilledButton(
                          onPressed: () {
                            final code = _featuredCoupon!.code;
                            setState(() => _couponApplied = true);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Cupom $code aplicado à sua sacola!',
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFFEA1D2C),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            _couponApplied
                                ? '${AppServices.i18n.t('coupon_applied_btn')} ✓'
                                : AppServices.i18n.t('apply_coupon'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 96,
                height: 104,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/brand/hero-delivery.jpg',
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMotoboyPartnerCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      child: MotionPressScale(
        child: InkWell(
          key: const Key('home_motoboy_register_card'),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    const RegisterPage(initialAccountType: 'motoboy'),
              ),
            );
          },
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                colors: [Color(0xFF0F1117), Color(0xFF232836)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEA1D2C),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.two_wheeler_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppServices.i18n.t('motoboy_banner_title'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        AppServices.i18n.t('motoboy_banner_sub'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Cadastrar',
                    style: TextStyle(
                      color: Color(0xFFEA1D2C),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle({
    required String title,
    String? actionLabel,
    VoidCallback? onActionTap,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppPalette.inkOf(context),
              ),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onActionTap,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.only(left: 8),
                minimumSize: const Size(44, 44),
              ),
              child: Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: onActionTap != null
                      ? (AppPalette.isDark(context)
                            ? const Color(0xFFFF8892)
                            : AppPalette.crimsonDark)
                      : AppPalette.mutedOf(context),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickFilterChips({bool mobile = false}) {
    final i18n = AppServices.i18n;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (mobile)
          PopupMenuButton<String>(
            tooltip: i18n.t('home_sort'),
            initialValue: _restaurantSort,
            onSelected: (v) => setState(() => _restaurantSort = v),
            itemBuilder: (_) => [
              for (final opt in [
                ('relevancia', i18n.t('sort_relevance')),
                ('distancia', i18n.t('sort_nearest')),
                ('avaliacao', i18n.t('sort_top_rated')),
                ('tempo', i18n.t('sort_fastest')),
              ])
                PopupMenuItem(value: opt.$1, child: Text(opt.$2)),
            ],
            icon: const Icon(Icons.tune_rounded),
          ),
        for (final (key, icon, enabled, change) in [
          (
            'filter_free_delivery',
            Icons.delivery_dining_rounded,
            _filterFreeDelivery,
            (bool v) => _filterFreeDelivery = v,
          ),
          (
            'filter_active_coupon',
            Icons.local_offer_outlined,
            _filterCoupon,
            (bool v) => _filterCoupon = v,
          ),
          (
            'sort_nearest',
            Icons.near_me_outlined,
            _restaurantSort == 'distancia',
            (bool v) => _restaurantSort = v ? 'distancia' : 'relevancia',
          ),
        ])
          FilterChip(
            key: Key('quick_$key'),
            avatar: Icon(icon, size: 16),
            label: Text(i18n.t(key), style: const TextStyle(fontSize: 12)),
            selected: enabled,
            selectedColor: AppPalette.selectedChipOf(context),
            onSelected: (v) => setState(() => change(v)),
          ),
        FilterChip(
          key: const Key('quick_filter_open_only'),
          avatar: const Icon(Icons.storefront_outlined, size: 15),
          label: Text(
            i18n.t('filter_open_now'),
            style: const TextStyle(fontSize: 12),
          ),
          selected: _filterOpenOnly,
          selectedColor: AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFDCFCE7),
            dark: const Color(0xFF143A26),
          ),
          onSelected: (v) => setState(() => _filterOpenOnly = v),
        ),
        FilterChip(
          key: const Key('quick_filter_top_rated'),
          avatar: const Icon(
            Icons.star_rounded,
            size: 15,
            color: Color(0xFFF59E0B),
          ),
          label: Text(
            i18n.t('filter_rating_45'),
            style: const TextStyle(fontSize: 12),
          ),
          selected: _filterTopRated,
          selectedColor: AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFFEF3C7),
            dark: const Color(0xFF423110),
          ),
          onSelected: (v) => setState(() => _filterTopRated = v),
        ),
        FilterChip(
          key: const Key('quick_filter_fast_delivery'),
          avatar: const Icon(Icons.bolt_rounded, size: 15),
          label: Text(
            i18n.t('filter_under_30'),
            style: const TextStyle(fontSize: 12),
          ),
          selected: _filterFastDelivery,
          selectedColor: AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFE0F2FE),
            dark: const Color(0xFF10314B),
          ),
          onSelected: (v) => setState(() => _filterFastDelivery = v),
        ),
        FilterChip(
          key: const Key('quick_filter_cashback'),
          avatar: const Icon(
            Icons.savings_outlined,
            size: 15,
            color: Color(0xFF22C55E),
          ),
          label: Text(
            _availableCashbackBalance > 0
                ? 'Cashback (${_formatPrice(_availableCashbackBalance)})'
                : i18n.t('filter_cashback'),
            style: const TextStyle(fontSize: 12),
          ),
          selected: _filterCashback,
          selectedColor: AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFDCFCE7),
            dark: const Color(0xFF143A26),
          ),
          onSelected: (v) => setState(() => _filterCashback = v),
        ),
        FilterChip(
          key: const Key('quick_filter_offers'),
          label: Text(i18n.t('filter_offers')),
          selected: _filterOffers,
          selectedColor: AppPalette.selectedChipOf(context),
          onSelected: (v) => setState(() => _filterOffers = v),
        ),
        FilterChip(
          key: const Key('quick_filter_price'),
          label: Text(
            _priceRange == null
                ? i18n.t('filter_range')
                : '${_formatPrice(_priceRange!.start)} – ${_formatPrice(_priceRange!.end)}',
          ),
          selected: _priceRange != null,
          selectedColor: AppPalette.selectedChipOf(context),
          onSelected: (v) =>
              v ? _selectPriceRange() : setState(() => _priceRange = null),
        ),
        FilterChip(
          key: const Key('quick_filter_budget'),
          avatar: const Icon(
            Icons.sell_outlined,
            size: 15,
            color: Color(0xFFEA1D2C),
          ),
          label: Text(
            i18n.t('filter_under_30_price'),
            style: const TextStyle(fontSize: 12),
          ),
          selected: _filterBudget,
          selectedColor: AppPalette.selectedChipOf(context),
          onSelected: (v) => setState(() => _filterBudget = v),
        ),
      ],
    );
  }

  Widget _buildRecentSearchesStrip() {
    final query = catalogSearchKey(_searchQuery);
    final recent = _recentSearches
        .where((s) => catalogSearchKey(s).contains(query))
        .toList();
    final seen = recent.map(catalogSearchKey).toSet();
    final suggestions = _searchFocusNode.hasFocus
        ? [
            ..._filteredDishes.map((d) => d.name),
            ..._filteredRestaurants.map((r) => r.name),
          ].where((name) => seen.add(catalogSearchKey(name))).take(4)
        : const <String>[];
    if (recent.isEmpty && suggestions.isEmpty) return const SizedBox.shrink();
    final muted = AppPalette.mutedOf(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (recent.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_rounded, size: 15, color: muted),
              const SizedBox(width: 4),
              Text(
                AppServices.i18n.t('recent_searches'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: muted,
                ),
              ),
            ],
          ),
        for (final term in [...recent, ...suggestions])
          ActionChip(
            visualDensity: VisualDensity.compact,
            backgroundColor: AppPalette.surfaceOf(context),
            side: BorderSide(color: AppPalette.borderOf(context)),
            label: Text(
              term,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppPalette.inkOf(context),
              ),
            ),
            onPressed: () {
              _searchFocusNode.unfocus();
              _recordSearchQuery(term);
              _searchController.text = term;
              setState(() => _searchQuery = term);
            },
          ),
      ],
    );
  }

  Widget _buildQuickReorderStrip({required bool isDesktop}) {
    final surface = AppPalette.surfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final dishById = {for (final d in _allAvailableDishes) d.id: d};

    return Column(
      key: const Key('home_quick_reorder_strip'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.replay_rounded,
              color: AppPalette.crimsonTextOf(context),
              size: 19,
            ),
            const SizedBox(width: 8),
            Text(
              AppServices.i18n.t('order_again_title'),
              style: TextStyle(
                fontSize: isDesktop ? 19 : 16.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.35,
                color: ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _recentDeliveredOrders.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final order = _recentDeliveredOrders[index];
              final firstItem = order.items.first;
              final matchedDish = dishById[firstItem.dishId];
              final more = order.items.length > 1
                  ? ' +${order.items.length - 1}'
                  : '';
              return MotionHoverLift(
                liftY: -2,
                builder: (context, hovered) => InkWell(
                  onTap: () => _reorderPreviousOrder(order),
                  borderRadius: BorderRadius.circular(18),
                  child: AnimatedContainer(
                    duration: AppMotion.quick,
                    width: isDesktop ? 312 : 272,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: hovered
                            ? AppPalette.crimson.withValues(alpha: 0.45)
                            : border,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (matchedDish != null)
                          _buildCartItemThumbnail(
                            context,
                            matchedDish,
                            size: 54,
                          )
                        else
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              color: AppPalette.subtleSurfaceOf(context),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              Icons.shopping_bag_outlined,
                              color: muted,
                              size: 22,
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${firstItem.quantity}x ${firstItem.name}$more',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${order.restaurantName} • ${_formatPrice(order.total)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: muted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: hovered
                                ? AppPalette.crimson
                                : AppPalette.subtleSurfaceOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: hovered ? AppPalette.crimson : border,
                            ),
                          ),
                          child: Text(
                            AppServices.i18n.t('repeat_btn'),
                            style: TextStyle(
                              color: hovered ? Colors.white : ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _optionCounter(
    DishOption option,
    int index,
    List<int> chosen,
    int limit,
    StateSetter update, {
    int? group,
  }) {
    final count = chosen.where((i) => i == index).length;
    final id = group == null ? 'extra_$index' : 'group_${group}_$index';
    return Row(
      children: [
        Expanded(
          child: Text('${option.name} · ${_formatPrice(option.extraPrice)}'),
        ),
        IconButton(
          key: Key('remove_$id'),
          tooltip: AppServices.i18n.t('item_decrease'),
          onPressed: count == 0
              ? null
              : () => update(() => chosen.remove(index)),
          icon: const Icon(Icons.remove_rounded),
        ),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.w800)),
        IconButton(
          key: Key('add_$id'),
          tooltip: AppServices.i18n.t('item_increase'),
          onPressed: (group == null ? count : chosen.length) >= limit
              ? null
              : () => update(() => chosen.add(index)),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    );
  }

  void _openDishDetailSheet(DishModel dish) {
    final restaurant = _currentStore(dish.restaurantId);
    int quantity = 1;
    String note = '';
    final List<int> selectedOptionIndices = [];
    String encodeOptions(List<int> values) => values
        .toSet()
        .map((index) {
          final count = values.where((i) => i == index).length;
          return count == 1 ? '$index' : '${index}x$count';
        })
        .join('-');
    String optionName(DishOption option, int count) =>
        count == 1 ? option.name : '${count}x ${option.name}';
    final Map<int, List<int>> selectedGroupItems = {
      for (int gi = 0; gi < dish.optionGroups.length; gi++) gi: <int>[],
    };

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      constraints: const BoxConstraints(maxWidth: 580),
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final flatExtra = selectedOptionIndices.fold<double>(
              0.0,
              (sum, i) => sum + dish.options[i].extraPrice,
            );
            var groupsExtra = 0.0;
            for (int gi = 0; gi < dish.optionGroups.length; gi++) {
              final g = dish.optionGroups[gi];
              for (final ii in selectedGroupItems[gi] ?? const <int>[]) {
                groupsExtra += g.items[ii].extraPrice;
              }
            }
            var allRequiredSatisfied = true;
            for (int gi = 0; gi < dish.optionGroups.length; gi++) {
              final g = dish.optionGroups[gi];
              if (g.isRequired &&
                  (selectedGroupItems[gi]?.length ?? 0) < g.minSelect) {
                allRequiredSatisfied = false;
                break;
              }
            }
            final extraPerUnit = flatExtra + groupsExtra;
            final effectiveUnitPrice = dish.price + extraPerUnit;
            final lineTotal = effectiveUnitPrice * quantity;
            return AppLiquidGlassSheet(
              borderRadius: 28,
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    14,
                    20,
                    22 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              runSpacing: 6,
                              children: [
                                Text(
                                  tCategory(dish.category),
                                  style: TextStyle(
                                    color: AppPalette.inkOf(context),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  dish.prepTime,
                                  style: TextStyle(
                                    color: AppPalette.mutedOf(context),
                                    fontSize: 13,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFFFA000),
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(dish.rating.toStringAsFixed(1)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: MaterialLocalizations.of(context)
                                .closeButtonTooltip,
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ProductPhoto(
                        imageUrl: dish.imageUrl,
                        accentColor: dish.accentColor,
                        fallback: Center(
                          child: Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(26),
                              boxShadow: [
                                BoxShadow(
                                  color: dish.accentColor.withValues(
                                    alpha: 0.14,
                                  ),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              dish.icon,
                              size: 46,
                              color: dish.accentColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              dish.name,
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: AppPalette.inkOf(context),
                                height: 1.15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _formatPrice(effectiveUnitPrice),
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: AppPalette.crimsonTextOf(context),
                                ),
                              ),
                              if (dish.hasPromo)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _formatPrice(dish.originalPrice!),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade500,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '-${dish.discountPercent}% OFF',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFFEA580C),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                      if (dish.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          dish.description,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppPalette.mutedOf(context),
                            height: 1.45,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.subtleSurfaceOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppPalette.borderOf(context),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: AppPalette.surfaceOf(context),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(
                                  color: AppPalette.borderOf(context),
                                ),
                              ),
                              child: AppImage(
                                imageUrl: restaurant?.logoUrl,
                                width: 30,
                                height: 30,
                                maxCacheDimension: 96,
                                borderRadius: BorderRadius.circular(9),
                                fallback: const Icon(
                                  Icons.storefront_rounded,
                                  size: 16,
                                  color: AppPalette.crimson,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                dish.restaurantName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.inkOf(context),
                                ),
                              ),
                            ),
                            if (restaurant != null)
                              TextButton(
                                onPressed: () {
                                  Navigator.pop(sheetContext);
                                  _openRestaurantSheet(restaurant);
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: AppPalette.crimsonTextOf(
                                    context,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                child: const Text(
                                  'Ver loja',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (dish.optionGroups.isNotEmpty) ...[
                        for (
                          int gi = 0;
                          gi < dish.optionGroups.length;
                          gi++
                        ) ...[
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  dish.optionGroups[gi].name,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.inkOf(context),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: dish.optionGroups[gi].isRequired
                                      ? AppPalette.selectedChipOf(context)
                                      : AppPalette.subtleSurfaceOf(context),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  dish.optionGroups[gi].isRequired
                                      ? 'Obrigatório (${selectedGroupItems[gi]!.length}/${dish.optionGroups[gi].maxSelect})'
                                      : 'Opcional (até ${dish.optionGroups[gi].maxSelect})',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: dish.optionGroups[gi].isRequired
                                        ? AppPalette.crimsonTextOf(context)
                                        : AppPalette.mutedOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (dish.optionGroups[gi].maxSelect > 1)
                            for (final entry
                                in dish.optionGroups[gi].items.asMap().entries)
                              _optionCounter(
                                entry.value,
                                entry.key,
                                selectedGroupItems[gi]!,
                                dish.optionGroups[gi].maxSelect,
                                setModalState,
                                group: gi,
                              )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: dish.optionGroups[gi].items
                                  .asMap()
                                  .entries
                                  .map((entry) {
                                    final ii = entry.key;
                                    final opt = entry.value;
                                    final chosen = selectedGroupItems[gi]!;
                                    final selected = chosen.contains(ii);
                                    final extraLabel = opt.extraPrice > 0
                                        ? ' (+${_formatPrice(opt.extraPrice)})'
                                        : '';
                                    return FilterChip(
                                      key: Key('dish_group_${gi}_item_$ii'),
                                      label: Text('${opt.name}$extraLabel'),
                                      selected: selected,
                                      selectedColor: AppPalette.selectedChipOf(
                                        context,
                                      ),
                                      onSelected: (val) {
                                        setModalState(() {
                                          if (val) {
                                            if (dish
                                                    .optionGroups[gi]
                                                    .maxSelect ==
                                                1) {
                                              chosen
                                                ..clear()
                                                ..add(ii);
                                            } else if (chosen.length <
                                                dish
                                                    .optionGroups[gi]
                                                    .maxSelect) {
                                              chosen.add(ii);
                                            }
                                          } else {
                                            chosen.remove(ii);
                                          }
                                        });
                                      },
                                    );
                                  })
                                  .toList(),
                            ),
                        ],
                      ],
                      if (dish.options.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'Variações e Adicionais',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.inkOf(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final entry in dish.options.asMap().entries)
                          _optionCounter(
                            entry.value,
                            entry.key,
                            selectedOptionIndices,
                            10,
                            setModalState,
                          ),
                      ],
                      const SizedBox(height: 16),
                      TextField(
                        key: const Key('dish_note_field'),
                        maxLength: 180,
                        maxLines: 2,
                        onChanged: (value) => note = value,
                        decoration: InputDecoration(
                          labelText: AppServices.i18n.t('item_note'),
                          hintText: AppServices.i18n.t('item_note_example'),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: AppPalette.subtleSurfaceOf(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppPalette.borderOf(context),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: quantity > 1
                                      ? () => setModalState(() => quantity--)
                                      : null,
                                  icon: Icon(
                                    Icons.remove_rounded,
                                    color: quantity > 1
                                        ? AppPalette.inkOf(context)
                                        : AppPalette.mutedOf(context),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    '$quantity',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppPalette.inkOf(context),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      setModalState(() => quantity++),
                                  icon: const Icon(
                                    Icons.add_rounded,
                                    color: AppPalette.crimson,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: FilledButton(
                                key: const Key('dish_detail_add_button'),
                                onPressed: !allRequiredSatisfied
                                    ? null
                                    : () {
                                        Navigator.pop(sheetContext);
                                        final chosenNames = <String>[
                                          for (
                                            int gi = 0;
                                            gi < dish.optionGroups.length;
                                            gi++
                                          )
                                            for (final ii
                                                in selectedGroupItems[gi]!
                                                    .toSet())
                                              optionName(
                                                dish.optionGroups[gi].items[ii],
                                                selectedGroupItems[gi]!
                                                    .where((i) => i == ii)
                                                    .length,
                                              ),
                                          for (final i
                                              in selectedOptionIndices.toSet())
                                            optionName(
                                              dish.options[i],
                                              selectedOptionIndices
                                                  .where((j) => j == i)
                                                  .length,
                                            ),
                                        ];
                                        final groupSuffix = [
                                          for (
                                            int gi = 0;
                                            gi < dish.optionGroups.length;
                                            gi++
                                          )
                                            if (selectedGroupItems[gi]!
                                                .isNotEmpty)
                                              'g${gi}_${encodeOptions(selectedGroupItems[gi]!)}',
                                          if (selectedOptionIndices.isNotEmpty)
                                            'o_${encodeOptions(selectedOptionIndices)}',
                                        ].join('_');
                                        final customized = chosenNames.isEmpty
                                            ? dish
                                            : DishModel(
                                                id: '${dish.id}_$groupSuffix',
                                                ownerId: dish.ownerId,
                                                restaurantId: dish.restaurantId,
                                                restaurantName:
                                                    dish.restaurantName,
                                                name:
                                                    '${dish.name} (${chosenNames.join(", ")})',
                                                description: dish.description,
                                                category: dish.category,
                                                price: effectiveUnitPrice,
                                                prepTime: dish.prepTime,
                                                rating: dish.rating,
                                                imageUrl: dish.imageUrl,
                                                available: dish.available,
                                                options: dish.options,
                                                optionGroups: dish.optionGroups,
                                                stockQuantity:
                                                    dish.stockQuantity,
                                                saleWindow: dish.saleWindow,
                                              );
                                        _addToCart(
                                          customized,
                                          quantity: quantity,
                                          note: note.trim(),
                                        );
                                      },
                                child: Text(
                                  !allRequiredSatisfied
                                      ? 'Selecione os itens obrigatórios'
                                      : 'Adicionar • ${_formatPrice(lineTotal)}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFeaturedDishesList(List<DishModel> dishes) {
    final width = (MediaQuery.sizeOf(context).width * .48).clamp(156.0, 192.0);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final photoHeight = width * .8;
    return SizedBox(
      height: photoHeight + 124 + 60 * (textScale - 1).clamp(0.0, 1.0),
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: dishes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) => SizedBox(
          width: width,
          child: _buildDishCard(
            dishes[index],
            index: index,
            photoHeight: photoHeight,
          ),
        ),
      ),
    );
  }

  Widget _buildDishCard(
    DishModel dish, {
    required int index,
    double? photoHeight,
  }) {
    final hasImage = dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;
    final cartQty = _cart[dish.id]?.quantity ?? 0;
    final isDark = AppPalette.isDark(context);

    return MotionStagger(
      index: index,
      child: MotionHoverLift(
        builder: (context, hovered) => MotionPressScale(
          child: AppLiquidGlassSurface(
            borderRadius: 22,
            highlighted: cartQty > 0 || hovered,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                key: Key('featured_dish_card_${dish.id}'),
                onTap: () => _openDishDetailSheet(dish),
                borderRadius: BorderRadius.circular(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(9, 9, 9, 0),
                      child: Container(
                        width: double.infinity,
                        height: photoHeight ?? 128,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: hasImage
                              ? Colors.white
                              : dish.accentColor.withValues(
                                  alpha: isDark ? 0.16 : 0.1,
                                ),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(
                            color: hasImage
                                ? Colors.black.withValues(alpha: 0.05)
                                : dish.accentColor.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CatalogPhoto(
                              imageUrl: dish.imageUrl,
                              maxCacheDimension: 340,
                              insets: EdgeInsets.fromLTRB(
                                6,
                                32,
                                6,
                                dish.hasPromo ? 28 : 6,
                              ),
                              fallback: Center(
                                child: Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: AppPalette.surfaceOf(context),
                                    borderRadius: BorderRadius.circular(17),
                                    boxShadow: [
                                      BoxShadow(
                                        color: dish.accentColor.withValues(
                                          alpha: 0.18,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    dish.icon,
                                    size: 28,
                                    color: dish.accentColor,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 7,
                              left: 7,
                              child: AppLiquidGlassPill(
                                darkOverlay: true,
                                borderRadius: 10,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3.5,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 12.5,
                                      color: Color(0xFFFBBF24),
                                    ),
                                    const SizedBox(width: 2.5),
                                    Text(
                                      dish.rating.toStringAsFixed(1),
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (dish.hasPromo)
                              Positioned(
                                bottom: 7,
                                left: 7,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFB45309),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '-${dish.discountPercent}% OFF',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ),
                            if (cartQty > 0)
                              Positioned(
                                top: 7,
                                right: 7,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppPalette.crimsonDark,
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Text(
                                    '${cartQty}x',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dish.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                letterSpacing: -0.2,
                                color: AppPalette.inkOf(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${dish.restaurantName} • ${dish.prepTime}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AppPalette.mutedOf(context),
                              ),
                            ),
                            const Spacer(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (dish.hasPromo)
                                        Text(
                                          _formatPrice(dish.originalPrice!),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: AppPalette.mutedOf(context),
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                      Text(
                                        _formatPrice(dish.price),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15.5,
                                          letterSpacing: -0.3,
                                          color: AppPalette.inkOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (cartQty > 0 &&
                                    !dish.hasRequiredOptionGroups)
                                  Container(
                                    decoration: BoxDecoration(
                                      color: AppPalette.crimsonDark,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          onTap: () =>
                                              _updateCartQuantity(dish.id, -1),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.all(6),
                                            child: Icon(
                                              Icons.remove_rounded,
                                              color: Colors.white,
                                              size: 14,
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          child: Text(
                                            '$cartQty',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                        InkWell(
                                          onTap: () => _addToCart(dish),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.all(6),
                                            child: Icon(
                                              Icons.add_rounded,
                                              color: Colors.white,
                                              size: 14,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  InkWell(
                                    onTap: () => dish.hasRequiredOptionGroups
                                        ? _openDishDetailSheet(dish)
                                        : _addToCart(dish),
                                    borderRadius: BorderRadius.circular(11),
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: AppPalette.crimsonDark,
                                        borderRadius: BorderRadius.circular(11),
                                        boxShadow: [
                                          BoxShadow(
                                            color: AppPalette.crimson
                                                .withValues(alpha: 0.32),
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.add_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRestaurantCard(
    RestaurantModel restaurant, {
    bool desktop = false,
  }) {
    final t = AppServices.i18n.t;
    final favorite = _favoriteRestaurantIds.contains(restaurant.id);
    final open = restaurant.effectiveIsOpen();
    final km = _distanceTo(restaurant);
    final fee = DeliveryPricingService.calculateDeliveryFee(km);
    final accent = AppPalette.isDark(context)
        ? const Color(0xFFFF8892)
        : AppPalette.crimsonDark;
    final featured = _allAvailableDishes
        .where(
          (d) =>
              d.restaurantId == restaurant.id &&
              d.isInStock &&
              d.imageUrl?.trim().isNotEmpty == true,
        )
        .firstOrNull;
    final demo =
        !restaurant.isCustom && RegExp(r'^r[1-6]$').hasMatch(restaurant.id);
    final image = demo
        ? Image.asset(
            'assets/catalog/${restaurant.id}.jpg',
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          )
        : ColoredBox(
            color: featured == null
                ? AppPalette.subtleSurfaceOf(context)
                : Colors.white,
            child: CatalogPhoto(
              imageUrl: featured?.imageUrl,
              insets: EdgeInsets.fromLTRB(
                58,
                6,
                58,
                restaurant.hasCashback && open ? 42 : 6,
              ),
              fallback: Center(
                child: AppImage(
                  imageUrl: restaurant.logoUrl,
                  width: 82,
                  height: 82,
                  borderRadius: BorderRadius.circular(18),
                  fallback: Icon(
                    restaurant.icon,
                    color: AppPalette.mutedOf(context),
                    size: 40,
                  ),
                ),
              ),
            ),
          );
    Widget detail(IconData icon, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: accent),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: AppPalette.inkOf(context),
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ],
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openRestaurantSheet(restaurant),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, bounds) => SizedBox(
                height: desktop
                    ? 154
                    : CatalogPhoto.storeHeight(bounds.maxWidth),
                width: double.infinity,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      image,
                      if (!open)
                        ColoredBox(
                          color: AppPalette.obsidian.withValues(alpha: .38),
                        ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: IconButton.filledTonal(
                          tooltip: t(
                            favorite ? 'home_unfavorite' : 'home_favorite',
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: AppPalette.surfaceOf(context),
                            foregroundColor: favorite
                                ? accent
                                : AppPalette.inkOf(context),
                            minimumSize: const Size.square(48),
                          ),
                          onPressed: () => _toggleFavorite(restaurant.id),
                          icon: Icon(
                            favorite
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            size: 20,
                          ),
                        ),
                      ),
                      if (restaurant.hasCashback && open)
                        Positioned(
                          bottom: 10,
                          left: 10,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppPalette.surfaceOf(context),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              child: Text(
                                '${restaurant.cashbackPercent.toStringAsFixed(0)}% cashback',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.inkOf(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    restaurant.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.3,
                      color: AppPalette.inkOf(context),
                    ),
                  ),
                ),
                if (!open)
                  Text(
                    t('closed_label'),
                    style: TextStyle(
                      color: AppPalette.mutedOf(context),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '${tCategory(restaurant.category)} • ${DeliveryPricingService.formatKm(km)}',
              style: TextStyle(
                fontSize: 13,
                color: AppPalette.mutedOf(context),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 7,
              children: [
                detail(
                  Icons.star_outline_rounded,
                  restaurant.rating.toStringAsFixed(1),
                ),
                detail(Icons.delivery_dining_rounded, _formatPrice(fee)),
                detail(Icons.schedule_rounded, restaurant.deliveryTime),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingCartBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: AppLiquidGlass(
        borderRadius: 20,
        tone: AppGlassTone.crimson,
        frost: 10,
        useBackdropGroup: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _openCartSheet,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '$_totalCartItems',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Ver sacola',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    _formatPrice(_cartTotal),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildObsidianTabHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    Widget? trailing,
    Widget? bottomChild,
  }) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppPalette.obsidian, Color(0xFF1B2030)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppPalette.crimson.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppPalette.crimson.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(icon, color: const Color(0xFFFF5C67), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
              if (bottomChild != null) ...[
                const SizedBox(height: 16),
                bottomChild,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopPageHeading({
    required String title,
    required String subtitle,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: AppPalette.inkOf(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppPalette.mutedOf(context),
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _buildOrdersTab({bool isWide = false}) {
    final user = AppServices.auth.currentUser;
    if (user == null) {
      return _buildEmptyOrdersView(isWide: isWide);
    }

    return FutureBuilder<bool>(
      future: StripePaymentPage.hasPending(user.uid),
      builder: (context, pending) {
        final orders = _ordersList(user.uid, isWide);
        if (pending.data != true) return orders;
        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: TextButton.icon(
                icon: const Icon(Icons.payment_rounded),
                label: Text(AppServices.i18n.t('stripe_resume')),
                onPressed: () async {
                  final id = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => StripePaymentPage(uid: user.uid),
                    ),
                  );
                  if (!mounted || !context.mounted) return;
                  setState(() {});
                  if (id != null) {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => OrderTrackingPage(orderId: id),
                      ),
                    );
                  }
                },
              ),
            ),
            Expanded(child: orders),
          ],
        );
      },
    );
  }

  Widget _ordersList(String uid, bool isWide) {
    return StreamBuilder<List<DeliveryOrder>>(
      stream: AppServices.firestore.streamCustomerOrders(uid),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return Column(
            children: [
              if (!isWide)
                _buildObsidianTabHeader(
                  title: AppServices.i18n.t('my_orders'),
                  subtitle: AppServices.i18n.t('orders_subtitle'),
                  icon: Icons.receipt_long_rounded,
                ),
              const Expanded(
                child: Center(
                  child: CircularProgressIndicator(color: AppPalette.crimson),
                ),
              ),
            ],
          );
        }

        if (snapshot.hasError) {
          return Column(
            children: [
              if (!isWide)
                _buildObsidianTabHeader(
                  title: AppServices.i18n.t('my_orders'),
                  subtitle: AppServices.i18n.t('orders_subtitle'),
                  icon: Icons.receipt_long_rounded,
                ),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Não foi possível carregar seus pedidos.',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final orders = snapshot.data ?? const [];
        if (orders.isEmpty) {
          return _buildEmptyOrdersView(isWide: isWide);
        }

        final activeCount = orders
            .where((o) => OrderStatus.isActive(o.status))
            .length;

        Widget buildOrderCard(int index) {
          final order = orders[index];
          final isClosed =
              order.status == OrderStatus.cancelled ||
              order.status == OrderStatus.rejected;
          final isDelivered = order.status == OrderStatus.delivered;
          final isActive = OrderStatus.isActive(order.status);

          return MotionStagger(
            index: index,
            child: MotionPressScale(
              child: InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderTrackingPage(orderId: order.id),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppPalette.surfaceOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive
                          ? AppPalette.crimson.withValues(alpha: 0.3)
                          : AppPalette.borderOf(context),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.045),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? AppPalette.selectedChipOf(context)
                                        : isDelivered
                                        ? AppPalette.selectedChipOf(
                                            context,
                                            light: AppPalette.emeraldSoft,
                                            dark: const Color(0xFF143A26),
                                          )
                                        : AppPalette.subtleSurfaceOf(context),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    isActive
                                        ? Icons.delivery_dining_rounded
                                        : isDelivered
                                        ? Icons.check_circle_rounded
                                        : Icons.storefront_rounded,
                                    size: 20,
                                    color: isActive
                                        ? AppPalette.crimson
                                        : isDelivered
                                        ? (AppPalette.isDark(context)
                                              ? const Color(0xFF4ADE80)
                                              : AppPalette.emerald)
                                        : AppPalette.mutedOf(context),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        order.restaurantName,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: AppPalette.inkOf(context),
                                        ),
                                      ),
                                      Text(
                                        _formatDate(order.createdAt),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppPalette.mutedOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isClosed
                                  ? AppPalette.subtleSurfaceOf(context)
                                  : isDelivered
                                  ? AppPalette.selectedChipOf(
                                      context,
                                      light: AppPalette.emeraldSoft,
                                      dark: const Color(0xFF143A26),
                                    )
                                  : AppPalette.selectedChipOf(context),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isActive) ...[
                                  const MotionPulseDot(
                                    color: AppPalette.crimson,
                                    size: 7,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Text(
                                  AppServices.i18n.orderStatusLabel(
                                    order.status,
                                    OrderStatus.label(order.status),
                                  ),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isClosed
                                        ? AppPalette.mutedOf(context)
                                        : isDelivered
                                        ? (AppPalette.isDark(context)
                                              ? const Color(0xFF4ADE80)
                                              : AppPalette.emerald)
                                        : AppPalette.crimson,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (!isClosed &&
                          !isDelivered &&
                          order.hasDeliveryCode) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.selectedChipOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppPalette.crimson.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                size: 14,
                                color: AppPalette.crimson,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Código de entrega: ${order.deliveryCode}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.crimsonTextOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ...order.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Text(
                                '${item.quantity}x ',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.crimsonTextOf(context),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  item.displayName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w500,
                                    color: AppPalette.inkOf(context),
                                  ),
                                ),
                              ),
                              Text(
                                _formatPrice(item.unitPrice * item.quantity),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppPalette.mutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Divider(height: 18, color: AppPalette.borderOf(context)),
                      Row(
                        children: [
                          Icon(
                            Icons.payments_outlined,
                            size: 16,
                            color: AppPalette.mutedOf(context),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${PaymentMethod.label(order.paymentMethod)} • ${PaymentMethod.statusLabel(order.paymentStatus)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppPalette.mutedOf(context),
                              ),
                            ),
                          ),
                          Text(
                            _formatPrice(order.total),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppPalette.crimsonTextOf(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (order.status == OrderStatus.delivered) ...[
                        const SizedBox(height: 10),
                        if (!order.isRated)
                          InkWell(
                            key: Key('home_rate_order_${order.id}'),
                            onTap: () {
                              Navigator.of(context).push<bool>(
                                MaterialPageRoute<bool>(
                                  builder: (_) =>
                                      OrderFeedbackPage(order: order),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: AppPalette.selectedChipOf(
                                  context,
                                  light: const Color(0xFFFFFBEB),
                                  dark: const Color(0xFF2B2112),
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFF59E0B).withValues(
                                    alpha: AppPalette.isDark(context)
                                        ? 0.4
                                        : 0.55,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF59E0B)
                                          .withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.star_rounded,
                                      size: 15,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      order.hasCourier
                                          ? 'Avaliar estabelecimento e motoboy'
                                          : 'Avaliar estabelecimento',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                        color: AppPalette.isDark(context)
                                            ? const Color(0xFFFDE68A)
                                            : const Color(0xFFB45309),
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 16,
                                    color: AppPalette.isDark(context)
                                        ? const Color(0xFFFBBF24)
                                        : const Color(0xFFD97706),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.selectedChipOf(
                                context,
                                light: const Color(0xFFF0FDF4),
                                dark: const Color(0xFF132E1E),
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF22C55E)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  size: 15,
                                  color: Color(0xFFF59E0B),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  order.courierRating != null
                                      ? 'Avaliado: Loja ${order.rating!.toStringAsFixed(0)}/5 • Motoboy ${order.courierRating!.toStringAsFixed(0)}/5'
                                      : 'Avaliado: ${order.rating!.toStringAsFixed(0)}/5 estrelas',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppPalette.isDark(context)
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 6),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          if (!isActive && order.items.isNotEmpty)
                            TextButton.icon(
                              key: Key('reorder_button_${order.id}'),
                              onPressed: () => _reorderPreviousOrder(order),
                              style: TextButton.styleFrom(
                                foregroundColor: AppPalette.crimsonTextOf(context),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: const Icon(Icons.replay_rounded, size: 16),
                              label: Text(
                                AppServices.i18n.t('order_again'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            )
                          else
                            const SizedBox.shrink(),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isActive
                                    ? AppServices.i18n.t('track_order')
                                    : AppServices.i18n.t(
                                        'view_details_receipt',
                                      ),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.inkOf(context),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: AppPalette.crimson,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (isWide) {
          final pairCount = (orders.length / 2).ceil();
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1440),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
                itemCount: pairCount + 1,
                separatorBuilder: (_, idx) =>
                    SizedBox(height: idx == 0 ? 4 : 14),
                itemBuilder: (context, rowIndex) {
                  if (rowIndex == 0) {
                    return _buildDesktopPageHeading(
                      title: AppServices.i18n.t('my_orders'),
                      subtitle: activeCount > 0
                          ? '$activeCount pedido${activeCount > 1 ? 's' : ''} em andamento'
                          : AppServices.i18n.t('orders_subtitle'),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.surfaceOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppPalette.borderOf(context),
                          ),
                        ),
                        child: Text(
                          '${orders.length} ${orders.length == 1 ? 'pedido' : 'pedidos'}',
                          style: TextStyle(
                            color: AppPalette.inkOf(context),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  }
                  final leftIndex = (rowIndex - 1) * 2;
                  final rightIndex = leftIndex + 1;
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: buildOrderCard(leftIndex)),
                      const SizedBox(width: 16),
                      Expanded(
                        child: rightIndex < orders.length
                            ? buildOrderCard(rightIndex)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        }

        final ordersList = ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
          itemCount: orders.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, index) => buildOrderCard(index),
        );

        return Column(
          children: [
            _buildObsidianTabHeader(
              title: AppServices.i18n.t('my_orders'),
              subtitle: activeCount > 0
                  ? '$activeCount pedido${activeCount > 1 ? 's' : ''} em andamento'
                  : AppServices.i18n.t('orders_subtitle'),
              icon: Icons.receipt_long_rounded,
              trailing: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Text(
                  '${orders.length} ${orders.length == 1 ? 'pedido' : 'pedidos'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Expanded(child: ordersList),
          ],
        );
      },
    );
  }

  Widget _buildEmptyOrdersView({bool isWide = false}) {
    final emptyBody = Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: MotionEntrance(
          offsetY: 14,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: const BoxDecoration(
                    color: AppPalette.crimsonSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    size: 44,
                    color: AppPalette.crimson,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  AppServices.i18n.t('no_orders_title'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkOf(context),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  AppServices.i18n.t('no_orders_sub'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppPalette.mutedOf(context)),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => setState(() => _selectedNavIndex = 0),
                  child: const Text('Explorar estabelecimentos'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (isWide) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 40),
              decoration: BoxDecoration(
                color: AppPalette.surfaceOf(context),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppPalette.borderOf(context)),
              ),
              child: emptyBody,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        _buildObsidianTabHeader(
          title: 'Meus pedidos',
          subtitle: 'Acompanhe suas entregas em tempo real',
          icon: Icons.receipt_long_rounded,
        ),
        Expanded(child: emptyBody),
      ],
    );
  }

  Widget _buildProfileIdentityCard() {
    return Interactive3DTiltCard(
      maxTilt: 0.05,
      borderRadius: 22,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            colors: [Color(0xFF1A1F2E), Color(0xFF33111B), AppPalette.crimson],
            stops: [0.0, 0.55, 1.0],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Row(
          children: [
            GestureDetector(
              key: const Key('client_profile_avatar_button'),
              onTap: _openProfilePhotoOptions,
              child: Stack(
                children: [
                  AppAvatar(
                    photoUrl: _userPhotoUrl,
                    fallbackIcon: Icons.person_rounded,
                    radius: 30,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: AppPalette.crimson,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: _isUpdatingPhoto
                          ? const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.camera_alt_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Olá, $_userName!',
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _userEmail.isNotEmpty
                        ? _userEmail
                        : (_isAnonymousUser
                              ? 'Sessão de visitante'
                              : _selectedAddress),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _effectiveReferralCode {
    if (_referralCode.trim().isNotEmpty) return _referralCode.trim();
    final uid = AppServices.auth.currentUser?.uid ?? 'TRAZAI';
    final clean = uid.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    final suffix = clean.length >= 6
        ? clean.substring(0, 6)
        : clean.padRight(6, 'X');
    return 'TRAZ-$suffix';
  }

  Future<void> _openTrazAiPlusSheet() async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PlusSubscriptionPage(platformConfig: _platformConfig),
      ),
    );
    await _loadUserData();
  }

  Widget _buildTrazAiPlusCard() {
    if (!_platformConfig.plusEnabled) return const SizedBox.shrink();
    final price = _platformConfig.plusMonthlyPriceFor(AppServices.region.code);
    final t = AppServices.i18n.t;
    final activeTariff = _platformConfig.tariffFor(AppServices.region.code);
    final benefit = t('profile_plus_info').replaceAll(
      '{km}',
      activeTariff.plusFreeDeliveryMaxKm.toStringAsFixed(2),
    );
    final expiry = _isPlusMember ? _plusExpiresAt : null;
    return InkWell(
      key: const Key('profile_trazai_plus_card'),
      onTap: _openTrazAiPlusSheet,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0F1117), Color(0xFF2B1C0E)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: Color(0xFFFBBF24),
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          AppServices.i18n.t('plus_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppPalette.darkInk,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _isPlusMember
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFFFBBF24),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _isPlusMember
                              ? AppServices.i18n.t('plus_active')
                              : '${_formatPrice(price)}${t('profile_month')}',
                          style: const TextStyle(
                            color: AppPalette.obsidian,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    expiry == null
                        ? benefit
                        : '$benefit ${t('profile_valid_until')} ${expiry.day.toString().padLeft(2, '0')}/${expiry.month.toString().padLeft(2, '0')}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFFFBBF24)),
          ],
        ),
      ),
    );
  }

  Widget _buildReferralCard() {
    final code = _effectiveReferralCode;
    final t = AppServices.i18n.t;
    final bonus = _formatPrice(
      _platformConfig.referralBonusFor(AppServices.region.code),
    );
    final green = AppPalette.selectedChipOf(
      context,
      light: const Color(0xFF116B3A),
      dark: const Color(0xFF68E3A4),
    );
    final greenTint = green.withValues(alpha: 0.12);
    return Container(
      key: const Key('profile_referral_card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: greenTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.card_giftcard_rounded,
                  color: green,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppServices.i18n.t('referral_title'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      t('profile_invite').replaceAll('{bonus}', bonus),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (_referralBonusBalance > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: greenTint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${t('profile_balance')} ${_formatPrice(_referralBonusBalance)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: green,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(
              left: 14,
              right: 4,
              top: 3,
              bottom: 3,
            ),
            decoration: BoxDecoration(
              color: AppPalette.subtleSurfaceOf(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppPalette.borderOf(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    code,
                    key: const Key('profile_referral_code_text'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: AppPalette.inkOf(context),
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('profile_referral_copy_button'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppPalette.inkOf(context),
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(t('profile_copied')),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: Text(AppServices.i18n.t('referral_copy')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('profile_referral_whatsapp_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: green,
                backgroundColor: greenTint,
                side: BorderSide(color: green.withValues(alpha: .28)),
                minimumSize: const Size(44, 44),
              ),
              onPressed: () async {
                final msg = Uri.encodeComponent(
                  t('profile_invite_message')
                      .replaceAll('{code}', code)
                      .replaceAll('{bonus}', bonus),
                );
                final uri = Uri.parse('https://wa.me/?text=$msg');
                try {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                } catch (_) {}
              },
              icon: const Icon(Icons.share_rounded, size: 17),
              label: Text(AppServices.i18n.t('referral_share')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileSettingsCard({
    required List<RestaurantModel> favorites,
    required List<String> coupons,
  }) {
    final surface = AppPalette.surfaceOf(context);
    final border = AppPalette.borderOf(context);
    final i18n = AppServices.i18n;
    return Card(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: border),
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: Text(i18n.t('profile_photo')),
            subtitle: Text(
              (_userPhotoUrl?.isNotEmpty ?? false)
                  ? i18n.t('profile_photo_edit')
                  : i18n.t('profile_photo_add'),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openProfilePhotoOptions,
          ),
          const Divider(height: 1),
          if (_cart.isEmpty)
            RegionSettingsTile(
              onRegionChanged: (region) {
                if (mounted) {
                  setState(() {
                    if (_destination?.region != region) _destination = null;
                  });
                }
              },
            )
          else
            ListTile(
              leading: const Icon(Icons.public),
              title: Text(i18n.countryName(AppServices.region.current)),
              subtitle: const Text('Esvazie a sacola para mudar de país.'),
            ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.location_on_outlined),
            title: Text(i18n.t('saved_addresses')),
            subtitle: Text(_selectedAddress),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openAddressPicker,
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('client_profile_favorites_tile'),
            leading: const Icon(Icons.favorite_outline_rounded),
            title: Text(
              '${i18n.t('favorites')} (${favorites.length})',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showProfileFavorites(favorites),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('client_profile_coupons_tile'),
            leading: const Icon(Icons.local_offer_outlined),
            title: Text(i18n.t('coupons')),
            subtitle: Text(
              coupons.isEmpty
                  ? 'Nenhum cupom disponível no momento'
                  : (_couponApplied && _featuredCoupon != null)
                      ? '${_featuredCoupon!.code} ${i18n.t('coupon_applied_btn')}'
                      : coupons.length == 1
                          ? i18n.t('coupon_one_available')
                          : '${coupons.length} ${i18n.t('available_coupons').toLowerCase()}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showProfileCoupons(coupons),
          ),
          const Divider(height: 1),
          ListTile(
            key: const Key('client_settings_support_tile'),
            leading: const Icon(
              Icons.support_agent_rounded,
              color: Color(0xFF1565C0),
            ),
            title: Text(i18n.t('help_sac')),
            subtitle: Text(i18n.t('help_sac_sub')),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SupportPage(userRole: 'cliente'),
                ),
              );
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(
              Icons.logout_rounded,
              color: AppPalette.crimson,
            ),
            title: Text(
              i18n.t('sign_out'),
              style: TextStyle(
                color: AppPalette.crimsonTextOf(context),
                fontWeight: FontWeight.w700,
              ),
            ),
            onTap: _signOut,
          ),
        ],
      ),
    );
  }

  Future<void> _openClientAppSettings() async {
    if (_cart.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppServices.i18n.t('profile_cart_region')),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final before = AppServices.region.current;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const AppSettingsPage(userRole: 'cliente'),
      ),
    );
    if (!mounted) return;
    final after = AppServices.region.current;
    setState(() {
      if (after != before && _destination?.region != after) {
        _destination = null;
      }
    });
  }

  void _showProfileCoupons(List<String> codes) {
    final t = AppServices.i18n.t;
    final usable = _usableCoupons;
    final featuredCode = _featuredCoupon?.code;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            t('available_coupons'),
            style: Theme.of(sheet).textTheme.titleLarge?.copyWith(
              color: AppPalette.inkOf(sheet),
            ),
          ),
          const SizedBox(height: 12),
          if (codes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  Icon(
                    Icons.local_offer_outlined,
                    size: 40,
                    color: AppPalette.mutedOf(sheet),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Nenhum cupom disponível no momento.',
                    style: TextStyle(
                      color: AppPalette.mutedOf(sheet),
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final code in codes) ...[
              Builder(
                builder: (ctx) {
                  final match = usable
                      .where((c) => c.code == code)
                      .cast<CouponModel?>()
                      .firstOrNull;
                  final subtitle = match != null
                      ? '${match.shortBenefitLabel}${match.minOrderValue > 0 ? ' • mín. ${_formatPrice(match.minOrderValue)}' : ''}'
                      : t('profile_checkout_offer');
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.confirmation_number_outlined,
                      color: AppPalette.crimson,
                    ),
                    title: Text(
                      code,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppPalette.inkOf(sheet),
                      ),
                    ),
                    subtitle: Text(
                      subtitle,
                      style: TextStyle(color: AppPalette.mutedOf(sheet)),
                    ),
                    trailing: code == featuredCode
                        ? TextButton(
                            onPressed: () {
                              Navigator.pop(sheet);
                              _applyProfileCoupon();
                            },
                            child: Text(
                              t(_couponApplied ? 'profile_shop' : 'apply_coupon'),
                            ),
                          )
                        : TextButton(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: code));
                              Navigator.pop(sheet);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('$code • ${t('profile_copied')}'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            child: Text(t('referral_copy')),
                          ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }

  void _applyProfileCoupon() {
    final featured = _featuredCoupon;
    if (featured == null) {
      setState(() => _selectedNavIndex = 0);
      return;
    }
    if (_couponApplied) {
      setState(() => _selectedNavIndex = 0);
      return;
    }
    setState(() => _couponApplied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${featured.code} • ${AppServices.i18n.t('coupon_applied_btn')}',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showProfileFavorites(List<RestaurantModel> favorites) {
    final t = AppServices.i18n.t;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            t('favorites'),
            style: Theme.of(sheet).textTheme.titleLarge?.copyWith(
              color: AppPalette.inkOf(sheet),
            ),
          ),
          const SizedBox(height: 12),
          if (favorites.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  Icon(
                    Icons.favorite_outline_rounded,
                    size: 40,
                    color: AppPalette.mutedOf(sheet),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t('profile_shop'),
                    style: TextStyle(
                      color: AppPalette.mutedOf(sheet),
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(sheet);
                      setState(() => _selectedNavIndex = 0);
                    },
                    child: Text(t('nav_home')),
                  ),
                ],
              ),
            )
          else
            for (final store in favorites)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(store.icon, color: store.brandColor),
                title: Text(
                  store.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppPalette.inkOf(sheet),
                  ),
                ),
                subtitle: Text(
                  store.effectiveIsOpen()
                      ? AppServices.i18n.categoryLabel(store.category)
                      : t('closed_label'),
                  style: TextStyle(color: AppPalette.mutedOf(sheet)),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(sheet);
                  _openRestaurantSheet(store);
                },
              ),
        ],
      ),
    );
  }

  Widget _buildProfileTab({bool isWide = false}) {
    final favorites = _allRestaurants
        .where((r) => _favoriteRestaurantIds.contains(r.id))
        .toList();
    final coupons = {
      for (final coupon in _usableCoupons) coupon.code,
    }.toList();

    if (isWide) {
      return DesktopProfile(
        name: _userName,
        email: _userEmail,
        photo: _userPhotoUrl,
        uploading: _isUpdatingPhoto,
        address: _selectedAddress,
        addressCount: _savedAddresses.length,
        favorites: favorites.map((r) => r.name).toList(),
        couponCount: coupons.length,
        featuredCouponCode: _featuredCoupon?.code,
        couponApplied: _couponApplied,
        plus: _platformConfig.plusEnabled ? _buildTrazAiPlusCard() : null,
        referral: _buildReferralCard(),
        onPhoto: _openProfilePhotoOptions,
        onAddresses: _openAddressPicker,
        onOrders: () => setState(() => _selectedNavIndex = 1),
        onSettings: _openClientAppSettings,
        onFavorites: () => _showProfileFavorites(favorites),
        onSupport: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const SupportPage(userRole: 'cliente'),
          ),
        ),
        onCoupon: _applyProfileCoupon,
        onCoupons: () => _showProfileCoupons(coupons),
        onSignOut: _signOut,
      );
    }

    return Column(
      children: [
        _buildObsidianTabHeader(
          title: AppServices.i18n.t('my_profile'),
          subtitle: AppServices.i18n.t('profile_subtitle'),
          icon: Icons.person_rounded,
          bottomChild: MotionEntrance(
            offsetY: 12,
            child: _buildProfileIdentityCard(),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
            children: [
              _buildProfileSettingsCard(
                favorites: favorites,
                coupons: coupons,
              ),
              const SizedBox(height: 14),
              _buildTrazAiPlusCard(),
              if (_platformConfig.plusEnabled) const SizedBox(height: 14),
              _buildReferralCard(),
            ],
          ),
        ),
      ],
    );
  }
}

class _CartItem {
  const _CartItem({required this.dish, required this.quantity, this.note = ''});
  final String note;
  String get key => note.isEmpty ? dish.id : '${dish.id}\u0000$note';

  final DishModel dish;
  final int quantity;

  _CartItem copyWith({int? quantity}) {
    return _CartItem(dish: dish, quantity: quantity ?? this.quantity, note: note);
  }
}

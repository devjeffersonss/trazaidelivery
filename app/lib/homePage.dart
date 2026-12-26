// ignore_for_file: file_names

import 'dart:async';

import 'package:clock/clock.dart';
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
  String _restaurantSort = 'relevancia'; // relevancia | distancia | avaliacao | tempo
  bool _filterOpenOnly = false;
  bool _filterTopRated = false;
  bool _filterFastDelivery = false;
  bool _filterCashback = false;
  bool _filterBudget = false;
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
    _loadRecentSearches();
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
      ..._recentSearches.where((s) => s.toLowerCase() != term.toLowerCase()),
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
            .where((o) =>
                o.status == OrderStatus.delivered &&
                o.countryCode == AppServices.region.code)
            .fold<double>(0.0, (s, o) => s + o.cashbackEarned);
        final spent = orders
            .where((o) =>
                o.status != OrderStatus.cancelled &&
                o.status != OrderStatus.rejected &&
                o.countryCode == AppServices.region.code)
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
                deliveredForRegion.length != _recentDeliveredOrders.length)) {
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
      if (mounted) setState(() => _activeCoupons = coupons);
    }, onError: (_) {});

    _listenToStores();

    _dishesSub = AppServices.firestore.streamAllDishes().listen((items) {
      if (!mounted) return;
      setState(() => _firestoreDishes = items);
    }, onError: (_) {});
  }

  void _listenToStores() {
    _restaurantsSub?.cancel();
    _restaurantsSub = AppServices.firestore.streamAllRestaurants().listen(
      (items) {
        if (!mounted) return;
        setState(() {
          _firestoreRestaurants = items;
          _storesLoadFailed = false;
        });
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
      final profile = await AppServices.firestore.getUserProfile(user.uid)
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
        _destination = _savedAddresses.where((a) =>
            a.region == AppServices.region.current && a.label == profile.selectedAddress).firstOrNull;
        _favoriteRestaurantIds
          ..clear()
          ..addAll(profile.favoriteRestaurantIds);
        _isPlusMember = profile.isActivePlusMember;
        _plusExpiresAt = profile.plusExpiresAt;
        _referralCode = profile.effectiveReferralCode;
        _referralBonusBalance = profile.countryCode == AppServices.region.code
            ? profile.referralBonusBalance : 0;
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
    }
  }

  List<RestaurantModel> get _approvedFirestoreRestaurants =>
      _firestoreRestaurants.where((r) => r.isApproved && r.countryCode == AppServices.region.code).toList();

  List<DishModel> get _allAvailableDishes {
    final activeIds = _approvedFirestoreRestaurants
        .where((r) => r.effectiveIsOpen())
        .map((r) => r.id)
        .toSet();
    return [
      ..._firestoreDishes.where(
        (d) => d.isInStock && activeIds.contains(d.restaurantId),
      ),
      if (AppServices.region.isBrazil) ..._defaultDishes,
    ];
  }

  List<RestaurantModel> get _allRestaurants => [
    ..._approvedFirestoreRestaurants,
    if (AppServices.region.isBrazil) ..._defaultRestaurants,
  ];

  List<DishModel> get _filteredDishes {
    return _allAvailableDishes.where((dish) {
      final matchesCategory =
          _selectedCategory == 'Todos' || dish.category == _selectedCategory;
      final query = _searchQuery.trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          dish.name.toLowerCase().contains(query) ||
          dish.restaurantName.toLowerCase().contains(query) ||
          dish.category.toLowerCase().contains(query);
      final budgetCap = AppServices.region.isPortugal ? 15.0 : 30.0;
      final matchesBudget = !_filterBudget || dish.price <= budgetCap;
      return matchesCategory && matchesQuery && matchesBudget;
    }).toList();
  }

  List<DishModel> get _flashDealDishes =>
      _filteredDishes.where((d) => d.hasPromo || d.isFlashDeal).toList();

  double _distanceTo(RestaurantModel restaurant) =>
      DeliveryPricingService.calculateDistanceKm(
        restaurantLat: restaurant.latitude,
        restaurantLng: restaurant.longitude,
        customerLat: _destination?.point?.latitude,
        customerLng: _destination?.point?.longitude,
        fallbackDistanceText: restaurant.distance,
      );

  List<RestaurantModel> get _filteredRestaurants {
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
      final query = _searchQuery.trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          restaurant.name.toLowerCase().contains(query) ||
          restaurant.category.toLowerCase().contains(query);
      if (!matchesCategory || !matchesQuery) return false;
      if (restaurant.effectiveIsOpen(now)) {
        openIds.add(restaurant.id);
      } else if (_filterOpenOnly) {
        return false;
      }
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Loja indisponível nesta região.'),
      ));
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
        _cart[item.dishId] = _CartItem(dish: dish, quantity: item.quantity);
      }
      _selectedNavIndex = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Itens de ${order.restaurantName} adicionados à sacola!',
        ),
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

  double get _cartDiscount => _couponApplied ? _cartSubtotal * 0.20 : 0.0;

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

  Future<void> _addToCart(DishModel dish) async {
    if (!_checkStoreOpen(_currentStore(dish.restaurantId))) return;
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
      final existing = _cart[dish.id];
      if (existing != null) {
        _cart[dish.id] = existing.copyWith(quantity: existing.quantity + 1);
      } else {
        _cart[dish.id] = _CartItem(dish: dish, quantity: 1);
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
    if (restaurant == null || destination.region?.code != restaurant.countryCode) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Loja indisponível para este endereço.'),
      ));
      return;
    }
    if (!_checkStoreOpen(restaurant)) return;

    final items = _cart.values
        .map(
          (item) => OrderLineItem(
            dishId: item.dish.id,
            name: item.dish.name,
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
          isStoreOpen: () => _currentStore(restaurant.id)?.effectiveIsOpen() ?? false,
          items: items,
          destination: destination,
          customerName: _userName,
          initialCouponCode: _couponApplied ? 'PRIMEIRA20' : null,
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
                    title: const Text(
                      'Remover foto atual',
                      style: TextStyle(color: AppPalette.crimson),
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
        maxWidth: 200,
        maxHeight: 200,
        imageQuality: 40,
        maxChars: 70000,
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('A carregar os endereços. Tente novamente em instantes.'),
      ));
      return;
    }
    final result = await showModalBottomSheet<AddressSelection>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (_) => AddressPicker(
        selected: _destination, saved: _savedAddresses,
        region: AppServices.region.current, lockRegion: _cart.isNotEmpty,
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

  Future<void> _saveAddresses(AddressSelection result, String countryCode) async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;
    if (_profileReadFailed) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Perfil indisponível. A alteração vale apenas nesta sessão.'),
      ));
      return;
    }
    try {
      await AppServices.firestore.updateSelectedAddress(
        user.uid, selectedAddress: result.selected?.label ?? '',
        savedAddresses: result.saved, countryCode: countryCode,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Não foi possível confirmar a sincronização dos endereços com a conta.'),
      ));
    }
  }

  void _openRestaurantSheet(RestaurantModel restaurant) {
    if (!_checkStoreOpen(_currentStore(restaurant.id))) return;
    final exactMenuItems = _allAvailableDishes
        .where((dish) => dish.restaurantId == restaurant.id)
        .toList();
    final menuItems = exactMenuItems.isNotEmpty || restaurant.isCustom
        ? exactMenuItems
        : _defaultDishes
              .where((dish) => dish.category == restaurant.category)
              .toList();

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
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
                        color: restaurant.brandColor.withValues(alpha: 0.14),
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
                          Text(
                            '${restaurant.category} • ★ ${restaurant.rating.toStringAsFixed(1)} • ${restaurant.deliveryTime}',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppPalette.mutedOf(context),
                            ),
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
                Text(
                  'Catálogo de produtos',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.inkOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                if (menuItems.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppPalette.subtleSurfaceOf(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppPalette.borderOf(context)),
                    ),
                    child: Text(
                      'Nenhum produto disponível neste estabelecimento no momento.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppPalette.mutedOf(context)),
                    ),
                  )
                else
                  ...menuItems.map((dish) {
                    final hasImage =
                        dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;
                    return InkWell(
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openDishDetailSheet(dish);
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppPalette.surfaceOf(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppPalette.borderOf(context)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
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
                                    : dish.accentColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppPalette.hairline.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ),
                              child: AppImage(
                                imageUrl: dish.imageUrl,
                                width: 56,
                                height: 56,
                                fit: BoxFit.contain,
                                maxCacheDimension: 180,
                                borderRadius: BorderRadius.circular(10),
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
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dish.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: AppPalette.inkOf(context),
                                    ),
                                  ),
                                  if (dish.description.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      dish.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppPalette.muted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Text(
                                        _formatPrice(dish.price),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: AppPalette.crimson,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                      if (dish.hasPromo) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          _formatPrice(dish.originalPrice!),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade500,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEA580C),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '-${dish.discountPercent}%',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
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
                                Navigator.pop(sheetContext);
                                _addToCart(dish);
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: AppPalette.crimson,
                                minimumSize: const Size(44, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'Pedir',
                                style: TextStyle(fontWeight: FontWeight.w700),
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
            child: Icon(
              dish.icon,
              size: size * 0.48,
              color: dish.accentColor,
            ),
          ),
        ),
      ),
    );
  }

  void _openCartSheet() {
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final items = _cart.values.toList();
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.dish.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.inkOf(context),
                                      ),
                                    ),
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
                                  _updateCartQuantity(item.dish.id, -1);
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
                                  _updateCartQuantity(item.dish.id, 1);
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
                      const Divider(height: 24),
                      if (_couponApplied)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Desconto (PRIMEIRA20)',
                                style: TextStyle(color: Color(0xFF2E7D32)),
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
    return Container(
      key: const Key('customer_desktop_topbar'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F1117), Color(0xFF1B2030)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
                      maxWidth: screenWidth < 1000 ? 150 : (isCompactDesktop ? 185 : 255),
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
                              screenWidth < 1210 ? 'search_short' : 'search_desktop',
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
                              borderSide: BorderSide(color: AppPalette.borderOf(context)),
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
                      backgroundColor: AppPalette.crimson,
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
    active: _approvedFirestoreRestaurants.any((r) => r.isOpen && r.usesSchedule),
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
    final dishes = _filteredDishes;
    final restaurants = _filteredRestaurants;
    final showRightSidebar = screenWidth >= 1040;
    final sidebarWidth = screenWidth >= 1240 ? 310.0 : 276.0;
    final mainWidth = showRightSidebar
        ? (screenWidth.clamp(1040.0, 1440.0) - 48 - sidebarWidth - 20)
        : (screenWidth.clamp(900.0, 1440.0) - 48);
    final maxDishCols = mainWidth >= 960
        ? 4
        : mainWidth >= 680
        ? 3
        : 2;
    final dishColumns = dishes.length <= 2 ? 2 : maxDishCols;
    final maxStoreCols = mainWidth >= 920 ? 3 : 2;
    final storeColumns = restaurants.length <= 2 ? 2 : maxStoreCols;

    final mainCatalog = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PlatformAnnouncementsStrip(
          role: 'cliente',
          padding: EdgeInsets.only(bottom: 14),
        ),
        if (!showRightSidebar && _platformConfig.showMotoboyBanner)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 7,
                  child: _buildDesktopPromoBanner(compact: true),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 4,
                  child: _buildDesktopMotoboyCard(),
                ),
              ],
            ),
          )
        else
          _buildDesktopPromoBanner(compact: showRightSidebar),
        const SizedBox(height: 16),
        _buildDesktopCategoriesSection(),
        if (_recentSearches.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildRecentSearchesStrip(),
        ],
        if (_recentDeliveredOrders.isNotEmpty && _searchQuery.isEmpty) ...[
          const SizedBox(height: 18),
          _buildQuickReorderStrip(isDesktop: true),
        ],
        if (_flashDealDishes.isNotEmpty) ...[
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppPalette.surfaceOf(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFEA580C).withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  key: const Key('home_flash_deals_section'),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.local_fire_department_rounded,
                        color: Color(0xFFEA580C),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        AppServices.i18n.t('flash_deals'),
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_flashDealDishes.length} ofertas',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFEA580C),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _flashDealDishes.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _flashDealDishes.length <= 2
                        ? 2
                        : maxDishCols,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: _flashDealDishes.length <= 2 ? 120 : 238,
                  ),
                  itemBuilder: (context, index) => _flashDealDishes.length <= 2
                      ? _buildDesktopWideDishCard(
                          _flashDealDishes[index],
                          index: index,
                        )
                      : _buildDishCard(
                          _flashDealDishes[index],
                          index: index,
                          isDesktop: true,
                        ),
                ),
              ],
            ),
          ),
        ],
        if (dishes.isNotEmpty) ...[
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppServices.i18n.t('highlights'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                      color: AppPalette.inkOf(context),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.subtleSurfaceOf(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppPalette.borderOf(context)),
                    ),
                    child: Text(
                      '${dishes.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.mutedOf(context),
                      ),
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
                  foregroundColor: AppPalette.crimson,
                ),
                child: Text(
                  _selectedCategory == 'Todos' ? 'Ver tudo' : 'Limpar filtro',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: dishes.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: dishColumns,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: dishes.length <= 2 ? 120 : 238,
            ),
            itemBuilder: (context, index) => dishes.length <= 2
                ? _buildDesktopWideDishCard(dishes[index], index: index)
                : _buildDishCard(dishes[index], index: index, isDesktop: true),
          ),
        ],
        const SizedBox(height: 26),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppPalette.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 10,
                spacing: 14,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppServices.i18n.t('stores_near_you'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.subtleSurfaceOf(context),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppPalette.borderOf(context),
                          ),
                        ),
                        child: Text(
                          '${restaurants.length} ${AppServices.i18n.t('locals_suffix')}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.mutedOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final opt in [
                        ('relevancia', AppServices.i18n.t('sort_relevance')),
                        ('distancia', AppServices.i18n.t('sort_nearest')),
                        ('avaliacao', AppServices.i18n.t('sort_top_rated')),
                        ('tempo', AppServices.i18n.t('sort_fastest')),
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
              const SizedBox(height: 10),
              _buildQuickFilterChips(),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_storesLoadFailed) _buildStoreRetry(),
        if (restaurants.isEmpty && !_storesLoadFailed)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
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
            itemCount: restaurants.length == 1 ? 2 : restaurants.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: storeColumns,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 138,
            ),
            itemBuilder: (context, index) {
              if (index < restaurants.length) {
                return _buildDesktopRestaurantCard(restaurants[index]);
              }
              return _buildDesktopPartnerStoreCtaCard();
            },
          ),
        const SizedBox(height: 28),
        Divider(color: AppPalette.borderOf(context), height: 1),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'TrazAi • Delivery em tempo real (${AppServices.region.current.countryName})',
              style: TextStyle(
                fontSize: 12.5,
                color: AppPalette.mutedOf(context),
              ),
            ),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SupportPage(userRole: 'cliente'),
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
              label: const Text(
                'Ajuda e SAC',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
            child: showRightSidebar
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: mainCatalog),
                      const SizedBox(width: 20),
                      SizedBox(
                        width: sidebarWidth,
                        child: _buildDesktopRightSidebar(),
                      ),
                    ],
                  )
                : mainCatalog,
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopRightSidebar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildDesktopMiniCartCard(),
        if (_platformConfig.plusEnabled) ...[
          const SizedBox(height: 14),
          _buildDesktopPlusSidebarCard(),
        ],
        if (_platformConfig.showMotoboyBanner) ...[
          const SizedBox(height: 14),
          _buildDesktopMotoboyCard(),
        ],
        const SizedBox(height: 14),
        _buildDesktopRegionSidebarCard(),
      ],
    );
  }

  Widget _buildDesktopMiniCartCard() {
    final isDark = AppPalette.isDark(context);
    final entries = _cart.values.toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _totalCartItems > 0
              ? AppPalette.crimson.withValues(alpha: 0.4)
              : AppPalette.borderOf(context),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppPalette.selectedChipOf(context),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  size: 19,
                  color: AppPalette.crimson,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppServices.i18n.t('your_bag'),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                    Text(
                      _totalCartItems > 0
                          ? '$_totalCartItems ${_totalCartItems == 1 ? 'item' : 'itens'}'
                          : _selectedAddress,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (_totalCartItems > 0)
                Text(
                  _formatPrice(_cartTotal),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.crimson,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppPalette.subtleSurfaceOf(context),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.local_offer_outlined,
                    size: 18,
                    color: _couponApplied
                        ? const Color(0xFF16A34A)
                        : AppPalette.crimson,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      _couponApplied
                          ? 'Cupom PRIMEIRA20 ativo na sacola'
                          : 'Adicione itens para fechar seu pedido no app',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _couponApplied = true);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Cupom PRIMEIRA20 aplicado à sua sacola!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: _couponApplied
                    ? const Color(0xFF16A34A)
                    : AppPalette.crimson,
                side: BorderSide(
                  color: _couponApplied
                      ? const Color(0xFF16A34A).withValues(alpha: 0.4)
                      : AppPalette.crimson.withValues(alpha: 0.35),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: Icon(
                _couponApplied
                    ? Icons.check_circle_rounded
                    : Icons.confirmation_number_outlined,
                size: 16,
              ),
              label: Text(
                _couponApplied ? 'PRIMEIRA20 ativo' : 'Ativar PRIMEIRA20',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ] else ...[
            Divider(color: AppPalette.borderOf(context), height: 1),
            const SizedBox(height: 10),
            for (final item in entries.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    _buildCartItemThumbnail(context, item.dish, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.dish.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.inkOf(context),
                            ),
                          ),
                          Text(
                            _formatPrice(item.dish.price * item.quantity),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppPalette.mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AppPalette.subtleSurfaceOf(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppPalette.borderOf(context)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () => _updateCartQuantity(item.dish.id, -1),
                            borderRadius: BorderRadius.circular(8),
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Icon(Icons.remove_rounded, size: 15),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '${item.quantity}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppPalette.inkOf(context),
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => _updateCartQuantity(item.dish.id, 1),
                            borderRadius: BorderRadius.circular(8),
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Icon(
                                Icons.add_rounded,
                                size: 15,
                                color: AppPalette.crimson,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (entries.length > 4)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '+ ${entries.length - 4} itens na sacola',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppPalette.mutedOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: FilledButton(
                onPressed: () => _startCheckout(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.crimson,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Ir para pagamento • ${_formatPrice(_cartTotal)}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDesktopPlusSidebarCard() {
    final plusPrice = _platformConfig.plusMonthlyPriceFor(
      AppServices.region.code,
    );
    return InkWell(
      onTap: _openTrazAiPlusSheet,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF131722), Color(0xFF2B1C0E)],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: Color(0xFFFBBF24),
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text(
                        'TrazAi Plus',
                        style: TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _isPlusMember
                              ? 'ATIVO'
                              : '${_formatPrice(plusPrice)}/mês',
                          style: const TextStyle(
                            color: Color(0xFF111827),
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Entrega grátis até ${_platformConfig.plusFreeDeliveryMaxKm.toStringAsFixed(0)} km e taxa zero.',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFFFBBF24),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopRegionSidebarCard() {
    final region = AppServices.region.current;
    return Container(
      padding: const EdgeInsets.all(15),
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
              const Icon(
                Icons.public_rounded,
                size: 18,
                color: AppPalette.crimson,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${region.countryName} (${region.currencySymbol})',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkOf(context),
                  ),
                ),
              ),
              TextButton(
                onPressed: _openClientAppSettings,
                style: TextButton.styleFrom(
                  foregroundColor: AppPalette.crimson,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 30),
                ),
                child: const Text(
                  'Ajustar',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            region.acceptedPaymentsLabel,
            style: TextStyle(
              fontSize: 12,
              color: AppPalette.mutedOf(context),
            ),
          ),
        ],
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
          child: Material(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              key: Key('featured_dish_card_${dish.id}'),
              onTap: () => _openDishDetailSheet(dish),
              borderRadius: BorderRadius.circular(20),
              child: AnimatedContainer(
                duration: AppMotion.quick,
                curve: AppMotion.snappy,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: cartQty > 0
                        ? AppPalette.crimson.withValues(alpha: 0.65)
                        : hovered
                        ? AppPalette.crimson.withValues(
                            alpha: isDark ? 0.55 : 0.35,
                          )
                        : AppPalette.borderOf(context),
                    width: (cartQty > 0 || hovered) ? 1.4 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: hovered
                          ? AppPalette.crimson.withValues(
                              alpha: isDark ? 0.16 : 0.1,
                            )
                          : Colors.black.withValues(
                              alpha: isDark ? 0.22 : 0.045,
                            ),
                      blurRadius: hovered ? 22 : 12,
                      offset: Offset(0, hovered ? 8 : 4),
                    ),
                  ],
                ),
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
                                      color: AppPalette.crimson,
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

  Widget _buildDesktopRestaurantCard(RestaurantModel restaurant) {
    final isFavorite = _favoriteRestaurantIds.contains(restaurant.id);
    final isOpenNow = restaurant.effectiveIsOpen();
    final isDark = AppPalette.isDark(context);
    final estimatedKm = _distanceTo(restaurant);
    final estimatedFee = DeliveryPricingService.calculateDeliveryFee(
      estimatedKm,
    );

    return MotionHoverLift(
      builder: (context, hovered) => MotionPressScale(
        child: InkWell(
          onTap: () => _openRestaurantSheet(restaurant),
          borderRadius: BorderRadius.circular(22),
          child: Opacity(
            opacity: isOpenNow ? 1.0 : 0.68,
            child: AnimatedContainer(
              duration: AppMotion.quick,
              curve: AppMotion.snappy,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppPalette.surfaceOf(context),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: hovered
                      ? AppPalette.crimson.withValues(
                          alpha: isDark ? 0.52 : 0.35,
                        )
                      : AppPalette.borderOf(context),
                  width: hovered ? 1.4 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: hovered
                        ? AppPalette.crimson.withValues(
                            alpha: isDark ? 0.14 : 0.09,
                          )
                        : Colors.black.withValues(
                            alpha: isDark ? 0.22 : 0.045,
                          ),
                    blurRadius: hovered ? 22 : 14,
                    offset: Offset(0, hovered ? 8 : 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: restaurant.brandColor.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: restaurant.brandColor.withValues(alpha: 0.3),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: restaurant.brandColor.withValues(alpha: 0.16),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: AppImage(
                      imageUrl: restaurant.logoUrl,
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      maxCacheDimension: 180,
                      borderRadius: BorderRadius.circular(17),
                      fallback: Icon(
                        restaurant.icon,
                        color: restaurant.brandColor,
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                restaurant.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.25,
                                  color: AppPalette.inkOf(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2B210B)
                                    : const Color(0xFFFFF8E1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 13.5,
                                    color: Color(0xFFF59E0B),
                                  ),
                                  const SizedBox(width: 2.5),
                                  Text(
                                    restaurant.rating.toStringAsFixed(1),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? const Color(0xFFFCD34D)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => _toggleFavorite(restaurant.id),
                              child: Icon(
                                isFavorite
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 20,
                                color: isFavorite
                                    ? AppPalette.crimson
                                    : AppPalette.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${restaurant.category} • ${DeliveryPricingService.formatKm(estimatedKm)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppPalette.mutedOf(context),
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 13.5,
                                    color: AppPalette.mutedOf(context),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      '${restaurant.deliveryTime} • ${_formatPrice(estimatedFee)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppPalette.inkOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!isOpenNow)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.subtleSurfaceOf(context),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  AppServices.i18n.t('closed_label'),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.mutedOf(context),
                                  ),
                                ),
                              )
                            else if (restaurant.hasCashback)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFDCFCE7),
                                    dark: const Color(0xFF143A26),
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${restaurant.cashbackPercent.toInt()}% cashback',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFF15803D),
                                  ),
                                ),
                              )
                            else if (restaurant.promoTag.isNotEmpty)
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 112,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppPalette.selectedChipOf(context),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    restaurant.promoTag,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? const Color(0xFFFF7A85)
                                          : AppPalette.crimson,
                                    ),
                                  ),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFECFDF3),
                                    dark: const Color(0xFF112D1E),
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF22C55E),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Aberto',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFF15803D),
                                      ),
                                    ),
                                  ],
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
    );
  }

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
          border: Border.all(
            color: AppPalette.crimson.withValues(alpha: 0.25),
          ),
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
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFF0C0F16), Color(0xFF210C13), Color(0xFFB91421)],
          stops: [0.0, 0.56, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEA1D2C).withValues(alpha: 0.22),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: compact ? 0.44 : 0.48,
                heightFactor: 1.0,
                child: ShaderMask(
                  shaderCallback: (rect) => const LinearGradient(
                    colors: [Colors.transparent, Colors.black, Colors.black],
                    stops: [0.0, 0.38, 1.0],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ).createShader(rect),
                  blendMode: BlendMode.dstIn,
                  child: Image.asset(
                    'assets/brand/hero-delivery.jpg',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF0C0F16).withValues(alpha: 0.94),
                    const Color(0xFF1F0C13).withValues(alpha: 0.78),
                    const Color(0xFF0C0F16).withValues(alpha: 0.22),
                  ],
                  stops: const [0.0, 0.54, 1.0],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 24 : 30,
              vertical: compact ? 22 : 26,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  flex: 6,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.crimson,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: AppPalette.crimson.withValues(
                                    alpha: 0.45,
                                  ),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.local_offer_rounded,
                                  color: Colors.white,
                                  size: 12,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _activeCoupons.isNotEmpty
                                      ? 'CUPOM: ${_activeCoupons.first.code}'
                                      : _platformConfig.heroBadge,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _buildHeroMetaPill(
                            Icons.my_location_rounded,
                            'GPS ao vivo',
                          ),
                          _buildHeroMetaPill(
                            Icons.verified_user_outlined,
                            'Pagamento no app',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _platformConfig.heroTitle,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: compact ? 25 : 29,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.7,
                          height: 1.08,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Text(
                          _platformConfig.isSurgeActive
                              ? '${_platformConfig.heroSubtitle} • Dinâmica ${_platformConfig.surgeMultiplier.toStringAsFixed(1)}x'
                              : _platformConfig.heroSubtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.84),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          MotionPressScale(
                            child: FilledButton.icon(
                              onPressed: () {
                                setState(() => _couponApplied = true);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Cupom PRIMEIRA20 aplicado à sua sacola!',
                                    ),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppPalette.crimson,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                              icon: Icon(
                                _couponApplied
                                    ? Icons.check_circle_rounded
                                    : Icons.confirmation_number_rounded,
                                size: 17,
                              ),
                              label: Text(
                                _couponApplied
                                    ? AppServices.i18n.t('coupon_applied_btn')
                                    : AppServices.i18n.t('apply_coupon'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.36),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                MotionPulseDot(
                                  color: Color(0xFF22C55E),
                                  size: 7,
                                ),
                                SizedBox(width: 7),
                                Text(
                                  'Código seguro de 4 dígitos',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!compact) const Spacer(flex: 3),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroMetaPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopMotoboyCard() {
    return MotionPressScale(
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
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: [Color(0xFF10131C), Color(0xFF1F2536)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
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
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: Text(
                  AppServices.i18n.t('motoboy_banner_cta'),
                  style: const TextStyle(
                    color: AppPalette.crimson,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopCategoriesSection() {
    const categories = AppCategories.allWithTodos;
    final isDark = AppPalette.isDark(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppPalette.borderOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.035),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final canFitAll = constraints.maxWidth >= categories.length * 80;
          Widget buildTile(int index) {
            final category = categories[index];
            final isSelected = _selectedCategory == category.label;
            return MotionHoverLift(
              liftY: -2.0,
              builder: (context, hovered) => MotionPressScale(
                child: InkWell(
                  onTap: () =>
                      setState(() => _selectedCategory = category.label),
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedContainer(
                    duration: AppMotion.quick,
                    curve: AppMotion.snappy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppPalette.selectedChipOf(context)
                          : hovered
                          ? AppPalette.subtleSurfaceOf(context)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isSelected
                            ? AppPalette.crimson.withValues(alpha: 0.4)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: AppMotion.quick,
                          curve: AppMotion.snappy,
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppPalette.crimson
                                : isDark
                                ? category.accentColor.withValues(alpha: 0.16)
                                : category.backgroundColor,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: AppPalette.crimson.withValues(
                                        alpha: 0.36,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Icon(
                            category.icon,
                            color: isSelected
                                ? Colors.white
                                : category.accentColor,
                            size: 22,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          AppServices.i18n.categoryLabel(category.label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isSelected
                                ? (isDark
                                      ? const Color(0xFFFF7A85)
                                      : AppPalette.crimson)
                                : AppPalette.inkOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          if (canFitAll) {
            return Row(
              children: [
                for (int i = 0; i < categories.length; i++)
                  Expanded(child: buildTile(i)),
              ],
            );
          }

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < categories.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  SizedBox(width: 82, child: buildTile(i)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHomeContent() {
    final dishes = _filteredDishes;
    final restaurants = _filteredRestaurants;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _buildHeader()),
        const SliverToBoxAdapter(
          child: PlatformAnnouncementsStrip(
            role: 'cliente',
            padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
          ),
        ),
        SliverToBoxAdapter(child: _buildSearchBar()),
        SliverToBoxAdapter(child: _buildPromoBanner()),
        if (_platformConfig.showMotoboyBanner)
          SliverToBoxAdapter(child: _buildMotoboyPartnerCard()),
        SliverToBoxAdapter(child: _buildCategoriesSection()),
        if (_recentSearches.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
              child: _buildRecentSearchesStrip(),
            ),
          ),
        if (_recentDeliveredOrders.isNotEmpty && _searchQuery.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
              child: _buildQuickReorderStrip(isDesktop: false),
            ),
          ),
        if (dishes.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _buildSectionTitle(
              title: AppServices.i18n.t('highlights'),
              actionLabel: _selectedCategory == 'Todos'
                  ? AppServices.i18n.t('see_all')
                  : AppServices.i18n.t('clear_filter'),
              onActionTap: () {
                setState(() {
                  _selectedCategory = 'Todos';
                  _searchQuery = '';
                  _searchController.clear();
                });
              },
            ),
          ),
          SliverToBoxAdapter(child: _buildFeaturedDishesList(dishes)),
        ],
        if (_flashDealDishes.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              key: const Key('home_flash_deals_section'),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_fire_department_rounded,
                    color: Color(0xFFEA580C),
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    AppServices.i18n.t('flash_deals'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _buildFeaturedDishesList(_flashDealDishes),
          ),
        ],
        SliverToBoxAdapter(
          child: _buildSectionTitle(
            title: AppServices.i18n.t('stores_near_you'),
            actionLabel:
                '${restaurants.length} ${AppServices.i18n.t('locals_suffix')}',
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(
              children: [
                for (final opt in [
                  ('relevancia', AppServices.i18n.t('sort_relevance')),
                  ('distancia', AppServices.i18n.t('sort_nearest')),
                  ('avaliacao', AppServices.i18n.t('sort_top_rated')),
                  ('tempo', AppServices.i18n.t('sort_fastest')),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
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
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: _buildQuickFilterChips(),
          ),
        ),
        if (_storesLoadFailed)
          SliverToBoxAdapter(child: _buildStoreRetry()),
        if (restaurants.isEmpty && !_storesLoadFailed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.search_off_rounded,
                      size: 48,
                      color: AppPalette.mutedOf(context),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Nenhum resultado encontrado',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _allRestaurants.isEmpty
                          ? 'Ainda não há lojas disponíveis em ${AppServices.region.current.countryName}.'
                          : 'Tente buscar outro produto ou categoria.',
                      style: TextStyle(color: AppPalette.mutedOf(context)),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (restaurants.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 112),
            sliver: SliverList.separated(
              itemCount: restaurants.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) =>
                  _buildRestaurantCard(restaurants[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildHeader() {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0F1117), Color(0xFF1B2030)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/brand/trazai-icone.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.cover,
                    semanticLabel: 'TrazAi',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: _openAddressPicker,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const MotionPulseDot(
                                color: Color(0xFFFF5C67),
                                size: 6,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                AppServices.i18n.t('deliver_to'),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: Colors.white.withValues(alpha: 0.65),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                size: 18,
                                color: Color(0xFFFF5C67),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  _selectedAddress,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: Color(0xFFFF5C67),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                MotionPressScale(
                  child: IconButton.filledTonal(
                    onPressed: _openCartSheet,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                      foregroundColor: Colors.white,
                    ),
                    icon: Badge(
                      isLabelVisible: _totalCartItems > 0,
                      label: Text('$_totalCartItems'),
                      backgroundColor: const Color(0xFFEA1D2C),
                      child: const Icon(Icons.shopping_bag_outlined),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: (value) => setState(() => _searchQuery = value),
              onSubmitted: _recordSearchQuery,
              style: TextStyle(fontSize: 14, color: AppPalette.inkOf(context)),
              decoration: InputDecoration(
                hintText: AppServices.i18n.t('search_hint'),
                hintStyle: TextStyle(color: AppPalette.mutedOf(context)),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFFEA1D2C),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: AppPalette.mutedOf(context),
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppPalette.surfaceOf(context),
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return const SizedBox.shrink();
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
                      _platformConfig.isSurgeActive
                          ? '${_platformConfig.heroSubtitle} • Dinâmica ${_platformConfig.surgeMultiplier.toStringAsFixed(1)}x'
                          : _platformConfig.heroSubtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    MotionPressScale(
                      child: FilledButton(
                        onPressed: () {
                          setState(() => _couponApplied = true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Cupom PRIMEIRA20 aplicado à sua sacola!',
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
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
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

  Widget _buildCategoriesSection() {
    const categories = AppCategories.allWithTodos;
    return SizedBox(
      height: 98,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isSelected = _selectedCategory == category.label;
          return MotionPressScale(
            child: GestureDetector(
              onTap: () => setState(() => _selectedCategory = category.label),
              child: SizedBox(
                width: 72,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: AppMotion.quick,
                      curve: AppMotion.snappy,
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFEA1D2C)
                            : category.backgroundColor,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFEA1D2C)
                                      .withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        category.icon,
                        color: isSelected ? Colors.white : category.accentColor,
                        size: 28,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppServices.i18n.categoryLabel(category.label),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w600,
                        color: isSelected
                            ? const Color(0xFFEA1D2C)
                            : AppPalette.inkOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionTitle({
    required String title,
    String? actionLabel,
    VoidCallback? onActionTap,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppPalette.inkOf(context),
            ),
          ),
          if (actionLabel != null)
            GestureDetector(
              onTap: onActionTap,
              child: Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: onActionTap != null
                      ? const Color(0xFFEA1D2C)
                      : AppPalette.mutedOf(context),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickFilterChips() {
    final i18n = AppServices.i18n;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilterChip(
          key: const Key('quick_filter_open_only'),
          avatar: const Icon(Icons.storefront_rounded, size: 15),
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
    final muted = AppPalette.mutedOf(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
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
        for (final term in _recentSearches)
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
              _searchController.text = term;
              setState(() => _searchQuery = term);
            },
          ),
      ],
    );
  }

  Widget _buildQuickReorderStrip({required bool isDesktop}) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);

    return Column(
      key: const Key('home_quick_reorder_strip'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(context),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.replay_rounded,
                color: AppPalette.crimson,
                size: 16,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              AppServices.i18n.t('order_again_title'),
              style: TextStyle(
                fontSize: isDesktop ? 18 : 16.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: ink,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _recentDeliveredOrders.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final order = _recentDeliveredOrders[index];
              final firstItem = order.items.first;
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
                    width: isDesktop ? 290 : 268,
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
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.2 : 0.04,
                          ),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppPalette.selectedChipOf(context),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            Icons.shopping_bag_rounded,
                            color: AppPalette.crimson,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                order.restaurantName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              Text(
                                '${firstItem.quantity}x ${firstItem.name}$more',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11.5, color: muted),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _formatPrice(order.total),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.crimson,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.crimson,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text(
                            'Repetir',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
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

  void _openDishDetailSheet(DishModel dish) {
    final restaurant = _currentStore(dish.restaurantId);
    int quantity = 1;
    final Set<int> selectedOptionIndices = {};
    final Map<int, Set<int>> selectedGroupItems = {
      for (int gi = 0; gi < dish.optionGroups.length; gi++) gi: <int>{},
    };

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 580),
      backgroundColor: AppPalette.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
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
              for (final ii in selectedGroupItems[gi] ?? const <int>{}) {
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
            final hasImage =
                dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 220,
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: hasImage
                            ? Colors.white
                            : dish.accentColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: AppPalette.hairline.withValues(alpha: 0.85),
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                            child: AppImage(
                              imageUrl: dish.imageUrl,
                              width: double.infinity,
                              height: 180,
                              fit: BoxFit.contain,
                              maxCacheDimension: 460,
                              borderRadius: BorderRadius.circular(14),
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
                          ),
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppPalette.hairline,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 15,
                                    color: Color(0xFFFFA000),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    dish.rating.toStringAsFixed(1),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppPalette.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: InkWell(
                              onTap: () => Navigator.pop(sheetContext),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF4F5F9),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppPalette.hairline,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: AppPalette.ink,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: dish.accentColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                dish.category,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: dish.accentColor,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF4F5F9),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 13.5,
                                    color: AppPalette.muted,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    dish.prepTime,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppPalette.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                color: AppPalette.crimson,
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
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppPalette.muted,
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
                        border: Border.all(color: AppPalette.borderOf(context)),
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
                                foregroundColor: AppPalette.crimson,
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
                      for (int gi = 0; gi < dish.optionGroups.length; gi++) ...[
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
                                    ? AppPalette.crimsonSoft
                                    : const Color(0xFFF3F4F6),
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
                                      ? AppPalette.crimson
                                      : AppPalette.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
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
                              selectedColor: AppPalette.selectedChipOf(context),
                              onSelected: (val) {
                                setModalState(() {
                                  if (val) {
                                    if (dish.optionGroups[gi].maxSelect == 1) {
                                      chosen
                                        ..clear()
                                        ..add(ii);
                                    } else if (chosen.length <
                                        dish.optionGroups[gi].maxSelect) {
                                      chosen.add(ii);
                                    }
                                  } else {
                                    chosen.remove(ii);
                                  }
                                });
                              },
                            );
                          }).toList(),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: dish.options.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final opt = entry.value;
                          final selected = selectedOptionIndices.contains(idx);
                          final extraLabel = opt.extraPrice > 0
                              ? ' (+${_formatPrice(opt.extraPrice)})'
                              : '';
                          return FilterChip(
                            label: Text('${opt.name}$extraLabel'),
                            selected: selected,
                            selectedColor: AppPalette.selectedChipOf(context),
                            onSelected: (val) {
                              setModalState(() {
                                if (val) {
                                  selectedOptionIndices.add(idx);
                                } else {
                                  selectedOptionIndices.remove(idx);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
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
                                        for (int gi = 0;
                                            gi < dish.optionGroups.length;
                                            gi++)
                                          for (final ii
                                              in selectedGroupItems[gi]!)
                                            dish.optionGroups[gi].items[ii].name,
                                        for (final i in selectedOptionIndices)
                                          dish.options[i].name,
                                      ];
                                      final groupSuffix = [
                                        for (int gi = 0;
                                            gi < dish.optionGroups.length;
                                            gi++)
                                          if (selectedGroupItems[gi]!
                                              .isNotEmpty)
                                            'g${gi}_${selectedGroupItems[gi]!.join("-")}',
                                        if (selectedOptionIndices.isNotEmpty)
                                          'o_${selectedOptionIndices.join("-")}',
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
                                              stockQuantity: dish.stockQuantity,
                                            );
                                      for (int i = 0; i < quantity; i++) {
                                        _addToCart(customized);
                                      }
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
            );
          },
        );
      },
    );
  }

  Widget _buildFeaturedDishesList(List<DishModel> dishes) {
    return SizedBox(
      height: 244,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: dishes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, index) => SizedBox(
          width: 184,
          child: _buildDishCard(dishes[index], index: index),
        ),
      ),
    );
  }

  Widget _buildDishCard(
    DishModel dish, {
    required int index,
    bool isDesktop = false,
  }) {
    final hasImage = dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;
    final cartQty = _cart[dish.id]?.quantity ?? 0;
    final isDark = AppPalette.isDark(context);

    return MotionStagger(
      index: index,
      child: MotionHoverLift(
        builder: (context, hovered) => MotionPressScale(
          child: Material(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              key: Key('featured_dish_card_${dish.id}'),
              onTap: () => _openDishDetailSheet(dish),
              borderRadius: BorderRadius.circular(22),
              child: AnimatedContainer(
                duration: AppMotion.quick,
                curve: AppMotion.snappy,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: cartQty > 0
                        ? AppPalette.crimson.withValues(alpha: 0.65)
                        : hovered
                        ? AppPalette.crimson.withValues(
                            alpha: isDark ? 0.55 : 0.35,
                          )
                        : AppPalette.borderOf(context),
                    width: (cartQty > 0 || hovered) ? 1.4 : 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: hovered
                          ? AppPalette.crimson.withValues(
                              alpha: isDark ? 0.16 : 0.1,
                            )
                          : Colors.black.withValues(
                              alpha: isDark ? 0.24 : 0.045,
                            ),
                      blurRadius: hovered ? 22 : 14,
                      offset: Offset(0, hovered ? 8 : 5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(9, 9, 9, 0),
                      child: Container(
                        width: double.infinity,
                        height: isDesktop ? 128 : 124,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          gradient: hasImage
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFFFFFFFF),
                                    Color(0xFFF3F5FA),
                                  ],
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                )
                              : null,
                          color: hasImage
                              ? null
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
                            Padding(
                              padding: const EdgeInsets.all(6),
                              child: Center(
                                child: AppImage(
                                  imageUrl: dish.imageUrl,
                                  width: double.infinity,
                                  height: isDesktop ? 114 : 110,
                                  fit: BoxFit.contain,
                                  maxCacheDimension: 340,
                                  borderRadius: BorderRadius.circular(10),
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
                              ),
                            ),
                            Positioned(
                              top: 7,
                              left: 7,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F1117).withValues(
                                    alpha: 0.86,
                                  ),
                                  borderRadius: BorderRadius.circular(9),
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
                                    color: const Color(0xFFEA580C),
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
                                    color: AppPalette.crimson,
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
                                      color: AppPalette.crimson,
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
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: AppPalette.crimson,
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

  Widget _buildRestaurantCard(RestaurantModel restaurant) {
    final isFavorite = _favoriteRestaurantIds.contains(restaurant.id);
    final isOpenNow = restaurant.effectiveIsOpen();
    final estimatedKm = _distanceTo(restaurant);
    final estimatedFee = DeliveryPricingService.calculateDeliveryFee(
      estimatedKm,
    );

    return InkWell(
      onTap: () => _openRestaurantSheet(restaurant),
      borderRadius: BorderRadius.circular(18),
      child: Opacity(
        opacity: isOpenNow ? 1.0 : 0.62,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppPalette.borderOf(context)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
        child: Row(
          children: [
            Container(
              width: 64,
              height: 64,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: restaurant.brandColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: AppImage(
                imageUrl: restaurant.logoUrl,
                width: 64,
                height: 64,
                maxCacheDimension: 180,
                borderRadius: BorderRadius.circular(16),
                fallback: Icon(
                  restaurant.icon,
                  color: restaurant.brandColor,
                  size: 32,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                restaurant.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (!isOpenNow) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.subtleSurfaceOf(context),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  AppServices.i18n.t('closed_label'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.mutedOf(context),
                                  ),
                                ),
                              ),
                            ] else if (restaurant.hasCashback) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${restaurant.cashbackPercent.toInt()}% cashback',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ] else if (_platformConfig.featuredRestaurantIds
                                .contains(restaurant.id)) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'Destaque',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _toggleFavorite(restaurant.id),
                        child: Icon(
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 22,
                          color: isFavorite
                              ? const Color(0xFFEA1D2C)
                              : Colors.grey.shade400,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 16,
                        color: Color(0xFFFFA000),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        restaurant.rating.toStringAsFixed(1),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFF8F00),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          ' • ${restaurant.category} • ${DeliveryPricingService.formatKm(estimatedKm)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppPalette.mutedOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${restaurant.deliveryTime} • Entrega ${_formatPrice(estimatedFee)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppPalette.inkOf(context),
                          ),
                        ),
                      ),
                      if (restaurant.promoTag.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.selectedChipOf(context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            restaurant.promoTag,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEA1D2C),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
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
        return Column(children: [
          SafeArea(bottom: false, child: TextButton.icon(
            icon: const Icon(Icons.payment_rounded),
            label: Text(AppServices.i18n.t('stripe_resume')),
            onPressed: () async {
              final id = await Navigator.of(context).push<String>(
                MaterialPageRoute(builder: (_) => StripePaymentPage(uid: user.uid)),
              );
              if (!mounted || !context.mounted) return;
              setState(() {});
              if (id != null) {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => OrderTrackingPage(orderId: id),
                ));
              }
            },
          )),
          Expanded(child: orders),
        ]);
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
                              color: AppPalette.crimsonSoft,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppPalette.crimson.withValues(
                                  alpha: 0.25,
                                ),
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
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.crimson,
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
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.crimson,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    item.name,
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
                            const Icon(
                              Icons.payments_outlined,
                              size: 16,
                              color: AppPalette.muted,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${PaymentMethod.label(order.paymentMethod)} • ${PaymentMethod.statusLabel(order.paymentStatus)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.muted,
                                ),
                              ),
                            ),
                            Text(
                              _formatPrice(order.total),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppPalette.crimson,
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
                                  color: const Color(0xFF22C55E).withValues(
                                    alpha: 0.35,
                                  ),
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
                                  foregroundColor: AppPalette.crimson,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(
                                  Icons.replay_rounded,
                                  size: 16,
                                ),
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
                                      : AppServices.i18n
                                          .t('view_details_receipt'),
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
            colors: [
              Color(0xFF1A1F2E),
              Color(0xFF33111B),
              AppPalette.crimson,
            ],
            stops: [0.0, 0.55, 1.0],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
          ),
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
                        border: Border.all(
                          color: Colors.white,
                          width: 2,
                        ),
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
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                    ),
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
    final suffix = clean.length >= 6 ? clean.substring(0, 6) : clean.padRight(6, 'X');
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
    final benefit = t('profile_plus_info').replaceAll(
      '{km}', _platformConfig.plusFreeDeliveryMaxKm.toStringAsFixed(0),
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
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFFFBBF24),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReferralCard() {
    final code = _effectiveReferralCode;
    final t = AppServices.i18n.t;
    final bonus = _formatPrice(_platformConfig.referralBonusFor(AppServices.region.code));
    final green = AppPalette.selectedChipOf(context,
        light: const Color(0xFF116B3A), dark: const Color(0xFF68E3A4));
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
            padding: const EdgeInsets.only(left: 14, right: 4, top: 3, bottom: 3),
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

  Widget _buildProfileSettingsCard() {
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
            leading: const Icon(Icons.favorite_outline_rounded),
            title: Text('${i18n.t('favorites')} (${_favoriteRestaurantIds.length})'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => setState(() => _selectedNavIndex = 0),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.local_offer_outlined),
            title: Text(i18n.t('coupons')),
            subtitle: Text(
              _couponApplied
                  ? 'PRIMEIRA20 ${i18n.t('coupon_applied_btn')}'
                  : i18n.t('coupon_one_available'),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => setState(() => _selectedNavIndex = 0),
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
              style: const TextStyle(
                color: AppPalette.crimson,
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
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(t('available_coupons'), style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 12),
          for (final code in codes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.confirmation_number_outlined),
              title: Text(code),
              subtitle: Text(t(code == 'PRIMEIRA20'
                  ? 'profile_coupon_desc'
                  : 'profile_checkout_offer')),
              trailing: code == 'PRIMEIRA20'
                  ? TextButton(
                      onPressed: () {
                        Navigator.pop(sheet);
                        _applyProfileCoupon();
                      },
                      child: Text(t(_couponApplied ? 'profile_shop' : 'apply_coupon')),
                    )
                  : null,
            ),
        ],
      ),
    );
  }

  void _applyProfileCoupon() {
    if (_couponApplied) {
      setState(() => _selectedNavIndex = 0);
      return;
    }
    setState(() => _couponApplied = true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('PRIMEIRA20 • ${AppServices.i18n.t('coupon_applied_btn')}'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _showProfileFavorites(List<RestaurantModel> favorites) {
    if (favorites.isEmpty) {
      setState(() => _selectedNavIndex = 0);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(AppServices.i18n.t('favorites'),
              style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 12),
          for (final store in favorites)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(store.icon, color: store.brandColor),
              title: Text(store.name),
              subtitle: Text(store.effectiveIsOpen()
                  ? AppServices.i18n.categoryLabel(store.category)
                  : AppServices.i18n.t('closed_label')),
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
    if (isWide) {
      final favorites = _allRestaurants
          .where((r) => _favoriteRestaurantIds.contains(r.id))
          .toList();
      // A sacola oferece PRIMEIRA20. Os outros códigos ficam no checkout.
      final coupons = {
        'PRIMEIRA20',
        for (final coupon in _activeCoupons)
          if (coupon.isUsable) coupon.code,
      }.toList();
      return DesktopProfile(
        name: _userName,
        email: _userEmail,
        photo: _userPhotoUrl,
        uploading: _isUpdatingPhoto,
        address: _selectedAddress,
        addressCount: _savedAddresses.length,
        favorites: favorites.map((r) => r.name).toList(),
        couponCount: coupons.length,
        couponApplied: _couponApplied,
        plus: _platformConfig.plusEnabled ? _buildTrazAiPlusCard() : null,
        referral: _buildReferralCard(),
        onPhoto: _openProfilePhotoOptions,
        onAddresses: _openAddressPicker,
        onOrders: () => setState(() => _selectedNavIndex = 1),
        onSettings: _openClientAppSettings,
        onFavorites: () => _showProfileFavorites(favorites),
        onSupport: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const SupportPage(userRole: 'cliente'),
        )),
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
              _buildProfileSettingsCard(),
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
  const _CartItem({required this.dish, required this.quantity});

  final DishModel dish;
  final int quantity;

  _CartItem copyWith({int? quantity}) {
    return _CartItem(dish: dish, quantity: quantity ?? this.quantity);
  }
}



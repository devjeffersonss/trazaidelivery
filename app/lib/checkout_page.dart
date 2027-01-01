import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'models/catalog_models.dart';
import 'models/delivery_address.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/pricing_service.dart';
import 'services/routing_service.dart';
import 'theme/app_motion.dart';
import 'stripe_payment_page.dart';
import 'widgets/liquid_glass_ui.dart';
import 'widgets/trazai_map_layer.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    super.key,
    required this.restaurant,
    required this.items,
    required this.destination,
    required this.customerName,
    this.isStoreOpen,
    this.initialCouponCode,
    this.availableCashback = 0.0,
    this.isPlusMember = false,
  });

  final RestaurantModel restaurant;
  // A tela anterior continua ouvindo as alterações da loja durante o pagamento.
  final bool Function()? isStoreOpen;
  final List<OrderLineItem> items;
  final DeliveryAddress destination;
  String get deliveryAddress => destination.label;
  final String customerName;
  final String? initialCouponCode;
  final double availableCashback;
  final bool isPlusMember;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _changeForController = TextEditingController();

  String _paymentMethod = AppServices.region.current.defaultPaymentMethod;
  bool _saveCard = false;
  List<Map<String, dynamic>> _cards = const [];
  Map<String, dynamic>? _selectedCard;

  String _cardLabel(Map<String, dynamic> card) {
    final brand = card['brand'] as String;
    return '${brand[0].toUpperCase()}${brand.substring(1)} •••• ${card['last4']}';
  }

  Future<void> _loadCards() async {
    final user = AppServices.auth.currentUser;
    if (user == null || user.isAnonymous) return;
    final response = await AppServices.backend.stripeCheckout({
      'action': 'wallet',
    });
    if (!mounted || AppServices.auth.currentUser?.uid != user.uid) return;
    final cards = response?['cards'];
    if (cards is List) {
      setState(
        () => _cards = cards
            .whereType<Map<String, dynamic>>()
            .where(
              (card) =>
                  card['brand'] is String &&
                  (card['brand'] as String).isNotEmpty &&
                  card['id'] is String &&
                  RegExp(r'^\d{4}$').hasMatch('${card['last4']}'),
            )
            .toList(),
      );
    }
  }

  Future<void> _removeCard(Map<String, dynamic> card) async {
    final cardId = card['id'] as String?;
    if (cardId == null || cardId.isEmpty) return;
    final res = await AppServices.backend.stripeCheckout({
      'action': 'wallet_detach',
      'cardId': cardId,
    });
    if (!mounted) return;
    if (res?['detached'] == true) {
      setState(() {
        _cards = _cards.where((c) => c['id'] != cardId).toList();
        if (_selectedCard?['id'] == cardId) {
          _selectedCard = null;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppServices.i18n.t('wallet_removed'))),
      );
    }
  }

  String? _couponCode;
  CouponModel? _selectedCoupon;
  List<CouponModel> _availableCoupons = const [];
  PlatformConfig _platformConfig = DeliveryPricingService.currentConfig;
  String get _effectiveCountryCode => widget.restaurant.countryCode.isNotEmpty
      ? widget.restaurant.countryCode
      : AppServices.region.code;
  CountryTariff get _tariff => _platformConfig.tariffFor(_effectiveCountryCode);
  StreamSubscription<List<CouponModel>>? _couponsSub;
  StreamSubscription<PlatformConfig>? _configSub;
  double _courierTip = 0.0;
  bool _useCashback = false;
  bool _isScheduled = false;
  bool _scheduleForTomorrow = false;
  String _selectedScheduleWindow = '19:00 - 20:00';
  bool _isSubmitting = false;

  static const List<String> _scheduleWindows = [
    '12:00 - 13:00',
    '14:00 - 15:00',
    '18:00 - 19:00',
    '19:00 - 20:00',
    '20:00 - 21:00',
  ];

  late double _distanceKm;
  RouteResult? _roadRoute;
  Future<void>? _routeFuture;

  @override
  void initState() {
    super.initState();
    _loadCards();
    if (!AppServices.region.current.acceptedPaymentMethods.contains(
      _paymentMethod,
    )) {
      _paymentMethod = AppServices.region.current.defaultPaymentMethod;
    }
    if (widget.destination.hasDeliveryInstructions) {
      _notesController.text = widget.destination.deliveryInstructions;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
      }
    });
    _couponCode = widget.initialCouponCode?.trim().isNotEmpty == true
        ? widget.initialCouponCode!.trim().toUpperCase()
        : null;
    _distanceKm = DeliveryPricingService.calculateDistanceKm(
      restaurantLat: widget.restaurant.latitude,
      restaurantLng: widget.restaurant.longitude,
      customerLat: widget.destination.point?.latitude,
      customerLng: widget.destination.point?.longitude,
      fallbackDistanceText: widget.restaurant.distance,
    );
    _routeFuture = _loadRealRoadRoute();
    _configSub = AppServices.firestore.streamPlatformConfig().listen((cfg) {
      DeliveryPricingService.currentConfig = cfg;
      if (mounted) setState(() => _platformConfig = cfg);
    }, onError: (_) {});
    _couponsSub = AppServices.firestore.streamActiveCoupons().listen((list) {
      if (!mounted) return;
      setState(() {
        _availableCoupons = list
            .where((c) => c.appliesTo(widget.restaurant.id))
            .toList();
        if (_couponCode != null) {
          for (final c in _availableCoupons) {
            if (c.code == _couponCode) {
              _selectedCoupon = c;
              break;
            }
          }
        }
      });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _couponsSub?.cancel();
    _configSub?.cancel();
    _notesController.dispose();

    _changeForController.dispose();
    super.dispose();
  }

  Future<void> _loadRealRoadRoute() async {
    final destPt = widget.destination.point;
    final storeLat = widget.restaurant.latitude;
    final storeLng = widget.restaurant.longitude;
    if (destPt == null || storeLat == null || storeLng == null) return;

    final route = await AppServices.routing.calculateRoute(
      origin: LatLng(storeLat, storeLng),
      destination: destPt,
    );
    if (!mounted) return;
    setState(() {
      _roadRoute = route;
      if (route.isRealRoadRoute) {
        _distanceKm = route.distanceKm;
      }
    });
  }

  double get _subtotal => widget.items.fold(
    0.0,
    (sum, item) => sum + (item.unitPrice * item.quantity),
  );

  bool get _isFreeShippingCoupon =>
      _selectedCoupon != null &&
      _selectedCoupon!.type == 'free_shipping' &&
      _selectedCoupon!.isUsable &&
      _subtotal >= _selectedCoupon!.minOrderValue;

  double get _couponDiscount {
    if (_selectedCoupon != null) {
      if (_selectedCoupon!.type == 'free_shipping') return 0.0;
      return _selectedCoupon!.computeDiscount(
        subtotal: _subtotal,
        deliveryFee: 0.0,
      );
    }
    return 0.0;
  }

  double get _cashbackUsed {
    if (!_useCashback || widget.availableCashback <= 0) return 0.0;
    final remaining = (_subtotal - _couponDiscount).clamp(0.0, _subtotal);
    return DeliveryPricingService.round2(
      widget.availableCashback.clamp(0.0, remaining),
    );
  }

  double get _discount =>
      DeliveryPricingService.round2(_couponDiscount + _cashbackUsed);

  double get _cashbackEarned {
    if (!widget.restaurant.hasCashback) return 0.0;
    final eligible = (_subtotal - _discount).clamp(0.0, _subtotal);
    return DeliveryPricingService.round2(
      eligible * (widget.restaurant.cashbackPercent / 100.0),
    );
  }

  bool get _isPlusFreeDelivery =>
      widget.isPlusMember &&
      _platformConfig.plusEnabled &&
      _distanceKm <= _tariff.plusFreeDeliveryMaxKm;

  bool get _isPlusZeroFee =>
      widget.isPlusMember &&
      _platformConfig.plusEnabled &&
      _platformConfig.plusZeroPlatformFee;

  PricingBreakdown get _pricing => DeliveryPricingService.calculateBreakdown(
    subtotal: _subtotal,
    discount: _discount,
    restaurantDiscount: _selectedCoupon?.fundedBy == 'restaurante'
        ? _couponDiscount
        : 0,
    distanceKm: _distanceKm,
    courierTip: _courierTip,
    config: _platformConfig,
    freeShipping: _isFreeShippingCoupon,
    isPlusMember: widget.isPlusMember,
    countryCode: _effectiveCountryCode,
  );

  double get _deliveryFee => (_isFreeShippingCoupon || _isPlusFreeDelivery)
      ? 0.0
      : _pricing.deliveryFee;

  DateTime? get _computedScheduledFor {
    if (!_isScheduled) return null;
    final now = DateTime.now();
    final day = _scheduleForTomorrow ? now.add(const Duration(days: 1)) : now;
    final startHour =
        int.tryParse(_selectedScheduleWindow.split(':').first) ?? 19;
    return DateTime(day.year, day.month, day.day, startHour, 0);
  }

  String get _computedScheduledWindowLabel {
    if (!_isScheduled) return '';
    final dayLabel = _scheduleForTomorrow ? 'Amanhã' : 'Hoje';
    return '$dayLabel • $_selectedScheduleWindow';
  }

  double get _total => _pricing.customerTotal;

  String _formatPrice(double value) {
    return AppServices.region.formatPrice(value);
  }

  Future<void> _confirmAndPay() async {
    if (_isSubmitting) return;
    final i18n = AppServices.i18n;

    final user = AppServices.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(i18n.t('checkout_login')),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!(widget.isStoreOpen?.call() ?? widget.restaurant.effectiveIsOpen())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppServices.i18n.t('store_unavailable')),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_tariff.minOrder > 0 &&
        _subtotal < _tariff.minOrder) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${i18n.t('checkout_min')} • ${_formatPrice(_tariff.minOrder)}.',
          ),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_distanceKm > _tariff.maxDeliveryKm) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${i18n.t('checkout_radius')} (${DeliveryPricingService.formatKm(_tariff.maxDeliveryKm)}).',
          ),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (_routeFuture != null) {
        await _routeFuture;
        if (!mounted) return;
      }
      if (_distanceKm > _tariff.maxDeliveryKm) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${i18n.t('checkout_radius')} (${DeliveryPricingService.formatKm(_tariff.maxDeliveryKm)}).',
            ),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final pricing = _pricing;

      final orderId = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => StripePaymentPage(
            uid: user.uid,
            purchase: {
              'restaurantId': widget.restaurant.id,
              'countryCode': AppServices.region.code,
              'items': [
                for (final item in widget.items)
                  {'dishId': item.dishId, 'quantity': item.quantity, if (item.note.isNotEmpty) 'note': item.note},
              ],
              'customerName': widget.customerName,
              'customerAddress': widget.deliveryAddress,
              'destinationLat': widget.destination.point?.latitude,
              'destinationLng': widget.destination.point?.longitude,
              'paymentMethod': _paymentMethod,
              if (_paymentMethod == PaymentMethod.creditCard &&
                  _selectedCard != null) ...{
                'savedCardId': _selectedCard!['id'],
                'savedCardLabel': _cardLabel(_selectedCard!),
              },
              if (_paymentMethod == PaymentMethod.creditCard &&
                  _selectedCard == null &&
                  _saveCard)
                'saveCard': true,
              if (_paymentMethod == PaymentMethod.cash)
                'changeFor': _changeForController.text.trim(),
              'amountCents': (pricing.customerTotal * 100).round(),
              'courierTip': _courierTip,
              'cashbackUsed': _cashbackUsed,
              'couponId': _selectedCoupon?.id,
              'couponCode': _couponCode,
              'notes': _notesController.text.trim(),
              'scheduledFor': _computedScheduledFor?.millisecondsSinceEpoch,
              'scheduledWindow': _computedScheduledWindowLabel,
            },
          ),
        ),
      );
      if (mounted && orderId != null) Navigator.pop(context, orderId);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(i18n.t('checkout_error')),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = AppServices.i18n;
    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(title: Text(i18n.t('checkout_title'))),
      bottomNavigationBar: AppLiquidGlassSurface(
        useBackdropBlur: true,
        blurSigma: 20,
        borderRadius: 0,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Center(
              heightFactor: 1.0,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 52,
                    minWidth: double.infinity,
                  ),
                  child: MotionPressScale(
                    child: FilledButton(
                      key: const Key('confirm_and_pay_button'),
                      onPressed: _isSubmitting ? null : _confirmAndPay,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFEA1D2C),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              '${i18n.t(_paymentMethod == PaymentMethod.cash ? 'checkout_cash_order' : 'confirm_and_pay')} • ${_formatPrice(_total)}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCard(
                  title: i18n.t('deliver_in'),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppPalette.selectedChipOf(context),
                        child: const Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFFEA1D2C),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.destination.hasNickname) ...[
                              Container(
                                margin: const EdgeInsets.only(bottom: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(context),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  widget.destination.nickname,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.crimsonTextOf(context),
                                  ),
                                ),
                              ),
                            ],
                            Text(
                              widget.deliveryAddress,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            if (widget.destination.point == null ||
                                widget.restaurant.latitude == null ||
                                widget.restaurant.longitude == null)
                              const Text(
                                'Distância e taxa estimadas sem localização exata.',
                                style: TextStyle(fontSize: 12),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              _roadRoute?.isRealRoadRoute == true
                                  ? 'Rota real: ${_roadRoute!.formattedDistance} (${_roadRoute!.formattedEta} em trânsito) • Previsão ${widget.restaurant.deliveryTime}'
                                  : 'Previsão: ${widget.restaurant.deliveryTime}',
                              key: const Key('checkout_route_eta_label'),
                              style: TextStyle(
                                fontSize: 12,
                                color: _roadRoute?.isRealRoadRoute == true
                                    ? (AppPalette.isDark(context)
                                          ? const Color(0xFF4ADE80)
                                          : const Color(0xFF15803D))
                                    : AppPalette.mutedOf(context),
                                fontWeight: _roadRoute?.isRealRoadRoute == true
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                            if (widget.destination.point != null &&
                                widget.restaurant.latitude != null &&
                                widget.restaurant.longitude != null) ...[
                              const SizedBox(height: 10),
                              _buildCheckoutRouteMiniMap(
                                origin: LatLng(
                                  widget.restaurant.latitude!,
                                  widget.restaurant.longitude!,
                                ),
                                destination: widget.destination.point!,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _buildCard(
                  title: i18n.t('when_receive'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            key: const Key('checkout_schedule_now'),
                            avatar: const Icon(Icons.bolt_rounded, size: 16),
                            label: Text(i18n.t('deliver_now')),
                            selected: !_isScheduled,
                            onSelected: (_) =>
                                setState(() => _isScheduled = false),
                          ),
                          ChoiceChip(
                            key: const Key('checkout_schedule_later'),
                            avatar: const Icon(
                              Icons.schedule_rounded,
                              size: 16,
                            ),
                            label: Text(i18n.t('schedule_delivery')),
                            selected: _isScheduled,
                            onSelected: (_) =>
                                setState(() => _isScheduled = true),
                          ),
                        ],
                      ),
                      if (_isScheduled) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              key: const Key('checkout_schedule_today'),
                              label: Text(i18n.t('today')),
                              selected: !_scheduleForTomorrow,
                              onSelected: (_) =>
                                  setState(() => _scheduleForTomorrow = false),
                            ),
                            ChoiceChip(
                              key: const Key('checkout_schedule_tomorrow'),
                              label: Text(i18n.t('tomorrow')),
                              selected: _scheduleForTomorrow,
                              onSelected: (_) =>
                                  setState(() => _scheduleForTomorrow = true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: _scheduleWindows.map((w) {
                            return ChoiceChip(
                              key: Key(
                                'checkout_window_${w.replaceAll(' ', '')}',
                              ),
                              label: Text(w),
                              selected: _selectedScheduleWindow == w,
                              onSelected: (_) =>
                                  setState(() => _selectedScheduleWindow = w),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.isPlusMember && _platformConfig.plusEnabled) ...[
                  const SizedBox(height: 14),
                  AppLiquidGlassSurface(
                    key: const Key('checkout_plus_benefit_banner'),
                    borderRadius: 18,
                    padding: const EdgeInsets.all(14),
                    tintColor: const Color(0xFF1B1610).withValues(alpha: 0.94),
                    accentBorderColor: const Color(0xFFF59E0B),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.workspace_premium_rounded,
                          color: Color(0xFFFBBF24),
                          size: 26,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Benefício TrazAi Plus ativo',
                                style: TextStyle(
                                  color: Color(0xFFFDE68A),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _isPlusFreeDelivery
                                    ? 'Entrega GRÁTIS aplicada (até ${_tariff.plusFreeDeliveryMaxKm.toStringAsFixed(2)} km)${_isPlusZeroFee ? ' + Taxa de serviço zerada!' : '.'}'
                                    : _isPlusZeroFee
                                    ? 'Taxa de serviço zerada neste pedido!'
                                    : 'Membro Plus verificado.',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _buildCard(
                  title: widget.restaurant.name,
                  child: Column(
                    children: [
                      ...widget.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Text(
                                '${item.quantity}x ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFEA1D2C),
                                ),
                              ),
                              Expanded(child: Text(item.displayName)),
                              Text(
                                _formatPrice(item.unitPrice * item.quantity),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _notesController,
                        maxLength: 200,
                        decoration: InputDecoration(
                          hintText: i18n.t('notes_hint'),
                          counterText: '',
                          prefixIcon: const Icon(Icons.edit_note_rounded),
                          filled: true,
                          fillColor: AppPalette.subtleSurfaceOf(context),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_availableCoupons.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildCard(
                    title: i18n.t('available_coupons'),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ..._availableCoupons.map((coupon) {
                          final meetsMin = _subtotal >= coupon.minOrderValue;
                          final isSelected = _selectedCoupon?.id == coupon.id;
                          return ChoiceChip(
                            label: Text(
                              '${coupon.code} • ${coupon.shortBenefitLabel}${coupon.minOrderValue > 0 ? ' (mín. ${_formatPrice(coupon.minOrderValue)})' : ''}',
                            ),
                            selected: isSelected,
                            selectedColor: AppPalette.selectedChipOf(context),
                            onSelected: meetsMin
                                ? (selected) {
                                    setState(() {
                                      _selectedCoupon = selected ? coupon : null;
                                      _couponCode = selected ? coupon.code : null;
                                    });
                                  }
                                : null,
                          );
                        }),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _buildCard(
                  title:
                      '${i18n.t('payment_method')} (${i18n.countryName(AppServices.region.current)})',
                  child: Column(
                    children: [
                      if (AppServices.region.isPortugal) ...[
                        _buildPaymentOption(
                          value: PaymentMethod.mbway,
                          icon: Icons.phone_android_rounded,
                          title: 'MB WAY',
                          subtitle: i18n.t('stripe_info'),
                        ),
                        if (AppServices.region.current.acceptedPaymentMethods
                            .contains(PaymentMethod.multibanco))
                          _buildPaymentOption(
                            value: PaymentMethod.multibanco,
                            icon: Icons.account_balance_rounded,
                            title: 'Multibanco',
                            subtitle: i18n.t('stripe_info'),
                          ),
                      ] else
                        _buildPaymentOption(
                          value: PaymentMethod.pix,
                          icon: Icons.pix_rounded,
                          title: 'PIX',
                          subtitle: i18n.t('stripe_info'),
                        ),
                      _buildPaymentOption(
                        value: PaymentMethod.creditCard,
                        icon: Icons.credit_card_rounded,
                        title: i18n.t('stripe_card'),
                        subtitle: i18n.t('stripe_info'),
                      ),
                      if (_paymentMethod == PaymentMethod.creditCard &&
                          AppServices.auth.currentUser?.isAnonymous ==
                              false) ...[
                        for (final card in _cards)
                          ListTile(
                            selected: _selectedCard == card,
                            leading: const Icon(Icons.credit_card_rounded),
                            title: Text(_cardLabel(card)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  key: ValueKey('remove_card_${card['id']}'),
                                  tooltip: i18n.t('wallet_remove'),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: AppPalette.mutedOf(context),
                                  ),
                                  onPressed: () => _removeCard(card),
                                ),
                                Icon(
                                  _selectedCard == card
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                ),
                              ],
                            ),
                            onTap: () => setState(() {
                              _selectedCard = _selectedCard == card
                                  ? null
                                  : card;
                              _saveCard = false;
                            }),
                          ),
                        if (_selectedCard == null)
                          CheckboxListTile(
                            value: _saveCard,
                            title: Text(i18n.t('wallet_save')),
                            contentPadding: EdgeInsets.zero,
                            onChanged: (v) =>
                                setState(() => _saveCard = v == true),
                          ),
                      ],
                      _buildPaymentOption(
                        value: PaymentMethod.cash,
                        icon: Icons.payments_outlined,
                        title: i18n.t('cash_delivery'),
                        subtitle: i18n.t('cash_info'),
                      ),
                      if (_paymentMethod == PaymentMethod.cash) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: _changeForController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: i18n.t('checkout_cash_change'),
                            hintText: _formatPrice(100),
                            prefixIcon: const Icon(Icons.attach_money_rounded),
                            filled: true,
                            fillColor: AppPalette.subtleSurfaceOf(context),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _buildCard(
                  title: i18n.t('courier_tip_title'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i18n.t('courier_tip_sub'),
                        style: TextStyle(
                          fontSize: 12,
                          color: AppPalette.mutedOf(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            (AppServices.region.isPortugal
                                    ? const [0.0, 1.0, 2.0, 5.0]
                                    : const [0.0, 2.0, 5.0, 10.0])
                                .map((amount) {
                                  final selected =
                                      (_courierTip - amount).abs() < 0.01;
                                  return ChoiceChip(
                                    key: Key('checkout_tip_${amount.toInt()}'),
                                    label: Text(
                                      amount == 0
                                          ? i18n.t('no_tip')
                                          : '+ ${_formatPrice(amount)}',
                                      style: TextStyle(
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    selected: selected,
                                    selectedColor: AppPalette.selectedChipOf(
                                      context,
                                      light: const Color(0xFFDCFCE7),
                                      dark: const Color(0xFF143A26),
                                    ),
                                    onSelected: (_) =>
                                        setState(() => _courierTip = amount),
                                  );
                                })
                                .toList(),
                      ),
                    ],
                  ),
                ),
                if (widget.availableCashback > 0) ...[
                  const SizedBox(height: 14),
                  AppLiquidGlassSurface(
                    borderRadius: 18,
                    tintColor: AppPalette.selectedChipOf(
                      context,
                      light: const Color(0xFFF0FDF4),
                      dark: const Color(0xFF143A26),
                    ),
                    accentBorderColor: const Color(0xFF4ADE80),
                    child: Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        key: const Key('checkout_use_cashback_switch'),
                        value: _useCashback,
                        onChanged: (v) => setState(() => _useCashback = v),
                        activeTrackColor: AppPalette.emerald,
                        secondary: const Icon(
                          Icons.savings_rounded,
                          color: Color(0xFF15803D),
                        ),
                        title: Text(
                          '${i18n.t('checkout_cashback')} (${_formatPrice(widget.availableCashback)})',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: AppPalette.inkOf(context),
                          ),
                        ),
                        subtitle: Text(
                          _useCashback
                              ? '${i18n.t('checkout_saved')} • - ${_formatPrice(_cashbackUsed)}'
                              : i18n.t('checkout_cashback_help'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _buildCard(
                  title: i18n.t('summary_title'),
                  child: Column(
                    children: [
                      _buildPriceRow(
                        i18n.t('items_subtotal'),
                        _formatPrice(_subtotal),
                      ),
                      if (_couponDiscount > 0) ...[
                        const SizedBox(height: 6),
                        _buildPriceRow(
                          '${i18n.t('checkout_saved')} ($_couponCode)',
                          '- ${_formatPrice(_couponDiscount)}',
                          valueColor: const Color(0xFF2E7D32),
                        ),
                      ],
                      if (_cashbackUsed > 0) ...[
                        const SizedBox(height: 6),
                        _buildPriceRow(
                          i18n.t('checkout_credit'),
                          '- ${_formatPrice(_cashbackUsed)}',
                          valueColor: const Color(0xFF15803D),
                        ),
                      ],
                      const SizedBox(height: 6),
                      _buildPriceRow(
                        '${i18n.t('checkout_delivery')} (${DeliveryPricingService.formatKm(_distanceKm)})${_tariff.surgeMultiplier > 1.0 ? ' • ${_tariff.surgeMultiplier.toStringAsFixed(2)}x' : ''}',
                        _isFreeShippingCoupon
                            ? '${i18n.t('checkout_free')} ($_couponCode)'
                            : _isPlusFreeDelivery
                            ? '${i18n.t('checkout_free')} (TrazAi Plus)'
                            : _formatPrice(_deliveryFee),
                        valueColor:
                            (_isFreeShippingCoupon || _isPlusFreeDelivery)
                            ? const Color(0xFF2E7D32)
                            : null,
                      ),
                      const SizedBox(height: 6),
                      _buildPriceRow(
                        DeliveryPricingService.customerFeeLabel(
                          _platformConfig,
                          countryCode: _effectiveCountryCode,
                        ),
                        _pricing.customerPlatformFee <= 0
                            ? (_isPlusZeroFee
                                  ? '${i18n.t('checkout_free')} (Plus)'
                                  : i18n.t('checkout_free'))
                            : _formatPrice(_pricing.customerPlatformFee),
                        valueColor: _isPlusZeroFee
                            ? const Color(0xFF2E7D32)
                            : null,
                      ),
                      if (_courierTip > 0) ...[
                        const SizedBox(height: 6),
                        _buildPriceRow(
                          i18n.t('checkout_tip'),
                          '+ ${_formatPrice(_courierTip)}',
                          valueColor: const Color(0xFF15803D),
                        ),
                      ],
                      const Divider(height: 20),
                      _buildPriceRow(
                        i18n.t('total_label'),
                        _formatPrice(_total),
                        isBold: true,
                        valueColor: const Color(0xFFEA1D2C),
                      ),
                      if (_cashbackEarned > 0) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.selectedChipOf(
                              context,
                              light: const Color(0xFFF0FDF4),
                              dark: const Color(0xFF143A26),
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.savings_outlined,
                                size: 16,
                                color: Color(0xFF15803D),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${i18n.t('checkout_earned')} • +${_formatPrice(_cashbackEarned)} (${widget.restaurant.cashbackPercent.toInt()}%)',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (_tariff.surgeMultiplier > 1.0) ...[
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppPalette.selectedChipOf(
                              context,
                              light: const Color(0xFFFFF7ED),
                              dark: const Color(0xFF462C19),
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFFDBA74)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.bolt_rounded,
                                size: 16,
                                color: Color(0xFFC2410C),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${i18n.t('checkout_surge')} (${_tariff.surgeMultiplier.toStringAsFixed(2)}x)${_tariff.surgeLabel.isNotEmpty ? ' • ${_tariff.surgeLabel}' : ''}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFC2410C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      Text(
                        '${i18n.t('checkout_rate')} (${_formatPrice(_tariff.base)} + ${_formatPrice(_tariff.perKm)}/km)',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppPalette.mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard({required String title, required Widget child}) {
    return MotionEntrance(
      offsetY: 12,
      child: AppLiquidGlassSurface(
        borderRadius: 20,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppPalette.inkOf(context),
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentOption({
    required String value,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = _paymentMethod == value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => setState(() {
          _paymentMethod = value;
          _selectedCard = null;
          _saveCard = false;
        }),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: AppMotion.quick,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? AppPalette.selectedChipOf(context)
                : AppPalette.subtleSurfaceOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? AppPalette.crimson
                  : AppPalette.borderOf(context),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: selected
                    ? AppPalette.crimson.withValues(alpha: 0.16)
                    : AppPalette.surfaceOf(context),
                child: Icon(
                  icon,
                  size: 20,
                  color: selected
                      ? AppPalette.crimson
                      : AppPalette.mutedOf(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected
                    ? AppPalette.crimson
                    : AppPalette.mutedOf(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCheckoutRouteMiniMap({
    required LatLng origin,
    required LatLng destination,
  }) {
    final pts = (_roadRoute != null && _roadRoute!.polylinePoints.length >= 2)
        ? _roadRoute!.polylinePoints
        : <LatLng>[origin, destination];
    final isReal = _roadRoute?.isRealRoadRoute == true;

    return SizedBox(
      key: const Key('checkout_route_minimap'),
      height: 146,
      width: double.infinity,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: FlutterMap(
                key: ValueKey(
                  '${origin.latitude},${origin.longitude}->${destination.latitude},${destination.longitude}',
                ),
                options: MapOptions(
                  initialCenter: destination,
                  initialZoom: 14,
                  initialCameraFit: CameraFit.coordinates(
                    coordinates: pts,
                    padding: const EdgeInsets.fromLTRB(34, 38, 34, 28),
                    maxZoom: 16,
                  ),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: [
                  TrazAiMapLayer(
                    showAttribution: false,
                    overlays: [
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: pts,
                            pattern: isReal
                                ? const StrokePattern.solid()
                                : StrokePattern.dashed(segments: [7, 7]),
                            strokeWidth: 6.5,
                            color: Colors.white,
                          ),
                          Polyline(
                            points: pts,
                            pattern: isReal
                                ? const StrokePattern.solid()
                                : StrokePattern.dashed(segments: [7, 7]),
                            strokeWidth: 4.0,
                            color: AppPalette.crimson,
                          ),
                        ],
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: origin,
                            width: 34,
                            height: 34,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppPalette.obsidian,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.storefront_rounded,
                                color: Color(0xFFFF6873),
                                size: 17,
                              ),
                            ),
                          ),
                          Marker(
                            point: destination,
                            width: 36,
                            height: 36,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppPalette.emerald,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.2,
                                ),
                              ),
                              child: const Icon(
                                Icons.home_rounded,
                                color: Colors.white,
                                size: 18,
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
            Positioned(
              left: 8,
              top: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppPalette.obsidian.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4.5,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.route_rounded,
                        size: 13,
                        color: Color(0xFFFF6873),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isReal
                            ? '${_roadRoute!.formattedDistance} • ${_roadRoute!.formattedEta}'
                            : DeliveryPricingService.formatKm(_distanceKm),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceRow(
    String label,
    String value, {
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: isBold ? 16 : 14,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: isBold ? 17 : 14,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: valueColor != null && AppPalette.isDark(context)
                  ? (isBold ? const Color(0xFFFF6873) : const Color(0xFF86EFAC))
                  : valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'courier_documents_page.dart';
import 'login_page.dart';
import 'models/catalog_models.dart';
import 'order_tracking_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/image_picker_service.dart';
import 'services/navigation_service.dart';
import 'services/pricing_service.dart';
import 'services/region_service.dart';
import 'theme/app_motion.dart';
import 'widgets/trazai_map_layer.dart';
import 'widgets/app_image.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';
import 'widgets/partner_wallet_card.dart';
import 'widgets/platform_live_widgets.dart';
import 'widgets/region_selector.dart';

class MotoboyShellPage extends StatefulWidget {
  const MotoboyShellPage({super.key});

  @override
  State<MotoboyShellPage> createState() => _MotoboyShellPageState();
}

class _MotoboyShellPageState extends State<MotoboyShellPage> {
  StreamSubscription<List<DeliveryOrder>>? _availableAlertSub;
  StreamSubscription<List<RestaurantModel>>? _restaurantsSub;
  StreamSubscription<PlatformConfig>? _configSub;
  StreamSubscription<({double latitude, double longitude})>? _gpsSub;
  PlatformConfig _platformConfig = DeliveryPricingService.currentConfig;
  double? _courierLat;
  double? _courierLng;
  final Map<String, RestaurantModel> _restaurantsById = {};
  final Set<String> _pickedUpOrderIds = {};
  List<DeliveryOrder> _activeOrders = const [];
  StreamSubscription<List<DeliveryOrder>>? _courierOrdersSub;
  final Set<String> _knownAvailableIds = {};
  final Set<String> _dismissedOfferIds = {};
  List<DeliveryOrder> _latestAvailableOrders = const [];
  DeliveryOrder? _incomingOfferOrder;
  bool _initializedAvailable = false;
  bool _isOnline = true;
  int _statementDays = 1;
  bool _isTogglingOnline = false;

  int _selectedIndex = 0;
  String _courierName = 'Motoboy';
  String _courierEmail = '';
  String _courierVehicle = 'Moto';
  String _courierPlate = '';
  String _courierPixKey = '';
  String? _courierPhotoUrl;
  UserProfile? _courierProfile;
  final Set<String> _trackingOrderIds = {};
  String? _trackingOrderId;
  bool _isUpdatingPhoto = false;
  DateTime? _lastGpsPush;

  @override
  void initState() {
    super.initState();
    _loadCourierProfile();
    _listenRestaurants();
    _listenAvailableDeliveries();
    final uid = AppServices.auth.currentUser?.uid;
    if (uid != null) {
      _courierOrdersSub = AppServices.firestore.streamCourierOrders(uid).listen((orders) {
        if (!mounted) return;
        final active = orders.where((o) => o.status == OrderStatus.onTheWay).toList()
          ..sort((a, b) => (a.acceptedAt ?? a.createdAt).compareTo(b.acceptedAt ?? b.createdAt));
        setState(() {
          _activeOrders = active;
          _pickedUpOrderIds.retainAll(active.map((o) => o.id));
          _pickedUpOrderIds.addAll(active.where((o) => o.pickedUpAt != null).map((o) => o.id));
          if (active.length >= 2) _incomingOfferOrder = null;
        });
      });
    }
    _configSub = AppServices.firestore.streamPlatformConfig().listen((cfg) {
      DeliveryPricingService.currentConfig = cfg;
      if (mounted) setState(() => _platformConfig = cfg);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _courierOrdersSub?.cancel();
    _availableAlertSub?.cancel();
    _restaurantsSub?.cancel();
    _configSub?.cancel();
    _gpsSub?.cancel();
    super.dispose();
  }

  void _listenRestaurants() {
    _restaurantsSub = AppServices.firestore.streamAllRestaurants().listen(
      (restaurants) {
        if (!mounted) return;
        setState(() {
          _restaurantsById
            ..clear()
            ..addEntries(restaurants.map((r) => MapEntry(r.id, r)));
        });
      },
      onError: (_) {},
    );
  }

  Future<void> _loadCourierProfile() async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() {
      _courierName = (user.displayName?.trim().isNotEmpty ?? false)
          ? user.displayName!.trim()
          : 'Motoboy';
      _courierEmail = user.email ?? '';
    });

    try {
      final profile = await AppServices.firestore.getUserProfile(user.uid);
      if (!mounted || profile == null) return;
      setState(() {
        _courierProfile = profile;
        if (profile.name.trim().isNotEmpty) _courierName = profile.name;
        if (profile.email.trim().isNotEmpty) _courierEmail = profile.email;
        if (profile.vehicle != null && profile.vehicle!.trim().isNotEmpty) {
          _courierVehicle = profile.vehicle!.trim();
        }
        if (profile.vehiclePlate != null &&
            profile.vehiclePlate!.trim().isNotEmpty) {
          _courierPlate = profile.vehiclePlate!.trim().toUpperCase();
        }
        if (profile.photoUrl != null && profile.photoUrl!.trim().isNotEmpty) {
          _courierPhotoUrl = profile.photoUrl;
        }
        if (profile.pixKey != null && profile.pixKey!.trim().isNotEmpty) {
          _courierPixKey = profile.pixKey!.trim();
        }
        final cnhInfo = CnhExpiryHelper.evaluate(profile.cnhExpiryDate);
        _isOnline = cnhInfo.isExpired ? false : profile.isOnline;
        final lat = profile.lastLat;
        final lng = profile.lastLng;
        final valid = lat != null && lng != null && _inRegion(lat, lng);
        _courierLat = valid ? lat : null;
        _courierLng = valid ? lng : null;
        if (!_isOnline) {
          _incomingOfferOrder = null;
        }
      });
      if (_isOnline) {
        unawaited(_refreshCourierPosition(user.uid));
      }
    } catch (_) {}
  }

  bool _inRegion(double lat, double lng) =>
      AppRegion.detectFromCoordinates(lat, lng) == AppServices.region.current;

  Future<LatLng?> _readCourierPosition() async {
    final point = await AppServices.location.currentPoint();
    if (!mounted) return null;
    final valid = _inRegion(point.latitude, point.longitude);
    setState(() {
      _courierLat = valid ? point.latitude : null;
      _courierLng = valid ? point.longitude : null;
    });
    return valid ? point : null;
  }

  Future<void> _refreshCourierPosition(String uid) async {
    try {
      final pt = await _readCourierPosition();
      if (pt == null || !_isOnline) return;
      await AppServices.firestore.updateCourierLivePosition(
        uid,
        latitude: pt.latitude,
        longitude: pt.longitude,
      );
    } catch (_) {}
  }

  Future<void> _toggleOnlineStatus([bool? targetValue]) async {
    if (_isTogglingOnline) return;
    final next = targetValue ?? !_isOnline;
    if (next == _isOnline) return;

    final cnhInfo = CnhExpiryHelper.evaluate(_courierProfile?.cnhExpiryDate);
    if (next && cnhInfo.isExpired) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Sua ${AppServices.region.current.driverLicenseShort} está vencida (${_courierProfile?.cnhExpiryDate}). Atualize seus documentos para ficar online.',
            ),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isOnline = next;
      _isTogglingOnline = true;
      if (!next) {
        _incomingOfferOrder = null;
      }
    });

    final user = AppServices.auth.currentUser;
    if (user != null) {
      try {
        await AppServices.firestore.updateCourierOnlineStatus(user.uid, next);
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() => _isTogglingOnline = false);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            next
                ? 'Você está ONLINE e pronto para receber novas entregas!'
                : 'Você está OFFLINE. Novas corridas foram pausadas.',
          ),
          backgroundColor: next ? const Color(0xFF16A34A) : AppPalette.obsidian,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );

    if (next && user != null) unawaited(_refreshCourierPosition(user.uid));
    if (next && _incomingOfferOrder == null) {
      DeliveryOrder? pending;
      for (final o in _regionalOffers(_latestAvailableOrders)) {
        if (!_dismissedOfferIds.contains(o.id)) {
          pending = o;
          break;
        }
      }
      if (pending != null && mounted) {
        AppServices.sound.playNewOrderAlert();
        setState(() => _incomingOfferOrder = pending);
      }
    }
  }

  Future<void> _editCourierPixKey() async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;
    final region = AppServices.region.current;
    final ctrl = TextEditingController(text: _courierPixKey);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${region.payoutMethodLabel} para repasses'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: region.payoutHint,
            prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Salvar dados'),
          ),
        ],
      ),
    );
    if (saved == null || !mounted) return;
    try {
      await AppServices.firestore.updateUserPixKey(user.uid, saved);
      if (!mounted) return;
      setState(() => _courierPixKey = saved);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${region.payoutMethodLabel} salvo com sucesso!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {}
  }

  Future<void> _navigate(
    DeliveryOrder order, {
    required bool pickup,
    CourierNavApp? appOverride,
  }) async {
    final app = appOverride ?? AppServices.navigation.preferredApp;
    final automatic = appOverride == null;
    final status = automatic ? (pickup ? 'Entrega aceita! ' : 'Pedido retirado! ') : '';
    if (app == CourierNavApp.manual) {
      _navigationNotice(status.trim());
      return;
    }

    final store = _restaurantsById[order.restaurantId];
    final storeAddress = store?.address.trim() ?? '';
    final address = pickup
        ? (storeAddress.isEmpty ? order.restaurantName : storeAddress)
        : order.customerAddress;
    final country = AppRegion.fromCode(order.countryCode).countryName;
    final query = address.trim();
    final result = await AppServices.navigation.openRoute(
      app: app,
      address: query.isEmpty || query.toLowerCase().endsWith(country.toLowerCase())
          ? query
          : '$query, $country',
      latitude: pickup ? store?.latitude : order.destinationLat,
      longitude: pickup ? store?.longitude : order.destinationLng,
      stageLabel: pickup ? 'retirada' : 'entrega',
    );
    if (!mounted) return;
    switch (result) {
      case RouteLaunch.app:
        if (automatic) _navigationNotice(status.trim());
      case RouteLaunch.webLink:
        _navigationNotice('${status}O app ${app.shortName} não abriu diretamente. O link foi enviado ao sistema.');
      case RouteLaunch.failed:
        _navigationNotice(
          '${status}Não foi possível abrir o ${app.shortName}. Verifique se está instalado e configurado.',
          action: app == CourierNavApp.waze
              ? SnackBarAction(
                  label: 'Usar Maps',
                  onPressed: () => _navigate(order, pickup: pickup, appOverride: CourierNavApp.googleMaps),
                )
              : null,
        );
    }
  }

  void _navigationNotice(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        action: action,
        duration: const Duration(seconds: 4),
        persist: false,
        behavior: SnackBarBehavior.floating,
      ));
  }

  Future<void> _markPickedUpAndNavigate(DeliveryOrder order) async {
    HapticFeedback.mediumImpact();
    try {
      await AppServices.firestore.markPickedUp(order.id);
    } catch (_) {
      if (mounted) _navigationNotice(AppServices.i18n.t('error'));
      return;
    }
    if (!mounted) return;
    setState(() => _pickedUpOrderIds.add(order.id));
    final nextPickup = _activeOrders
        .where((o) => !_pickedUpOrderIds.contains(o.id))
        .firstOrNull;
    await _navigate(
      nextPickup ?? _activeOrders.firstOrNull ?? order,
      pickup: nextPickup != null,
    );
  }

  Future<void> _selectPreferredNavApp() async {
    final chosen = await showModalBottomSheet<CourierNavApp>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final current = AppServices.navigation.preferredApp;
        return AppLiquidGlassSheet(
          borderRadius: 24,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Navegação automática ao aceitar',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Escolha qual app abrir automaticamente ao aceitar a corrida (retirada) e ao retirar o pedido (entrega).',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppPalette.mutedOf(sheetCtx),
                  ),
                ),
                const SizedBox(height: 12),
                for (final option in CourierNavApp.values)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      option == CourierNavApp.waze
                          ? Icons.navigation_rounded
                          : option == CourierNavApp.googleMaps
                              ? Icons.map_rounded
                              : Icons.touch_app_rounded,
                      color: option == current
                          ? (AppPalette.isDark(sheetCtx)
                              ? const Color(0xFF4ADE80)
                              : AppPalette.emerald)
                          : AppPalette.mutedOf(sheetCtx),
                    ),
                    title: Text(
                      option.label,
                      style: TextStyle(
                        fontWeight: option == current
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    trailing: option == current
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: AppPalette.isDark(sheetCtx)
                                ? const Color(0xFF4ADE80)
                                : AppPalette.emerald,
                          )
                        : null,
                    onTap: () => Navigator.of(sheetCtx).pop(option),
                  ),
                const Divider(),
                Text(
                  'Antes da primeira corrida, abra o Waze e conclua a configuração até aparecer o mapa.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppPalette.mutedOf(sheetCtx),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('test_waze_button'),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Testar Waze'),
                  onPressed: () async {
                    Navigator.of(sheetCtx).pop();
                    final opened = await AppServices.navigation.openWaze();
                    if (mounted && !opened) {
                      _navigationNotice('Não foi possível abrir o Waze. Verifique se está instalado.');
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
    if (chosen == null || !mounted) return;
    setState(() => AppServices.navigation.preferredApp = chosen);
  }

  Future<void> _contactCustomerPhone(
    String phone, {
    required bool whatsapp,
  }) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    final full = (digits.startsWith('55') || digits.startsWith('351'))
        ? digits
        : (digits.length == 9 && digits.startsWith('9')
            ? '351$digits'
            : '55$digits');
    final uri = whatsapp
        ? Uri.parse('https://wa.me/$full')
        : Uri.parse('tel:$digits');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  double? _pickupDistanceKm(DeliveryOrder order) {
    final store = _restaurantsById[order.restaurantId];
    if (_courierLat == null ||
        _courierLng == null ||
        !_inRegion(_courierLat!, _courierLng!) ||
        store?.latitude == null ||
        store?.longitude == null) {
      return null;
    }
    return DeliveryPricingService.calculateDistanceKm(
      restaurantLat: store!.latitude,
      restaurantLng: store.longitude,
      customerLat: _courierLat,
      customerLng: _courierLng,
    );
  }

  List<DeliveryOrder> _regionalOffers(List<DeliveryOrder> orders) {
    final uid = AppServices.auth.currentUser?.uid;
    final now = DateTime.now();
    if (_activeOrders.length >= 2) return [];
    final filtered = orders.where((o) {
      if (_activeOrders.length == 1) {
        final first = _activeOrders.first;
        final pickup = _pickupDistanceKm(o);
        if (pickup == null ||
            pickup > 4.5 ||
            first.isExternalDispatch ||
            o.isExternalDispatch ||
            first.destinationLat == null ||
            first.destinationLng == null ||
            o.destinationLat == null ||
            o.destinationLng == null) {
          return false;
        }
        final distance = DeliveryPricingService.calculateDistanceKm(
          restaurantLat: first.destinationLat,
          restaurantLng: first.destinationLng,
          customerLat: o.destinationLat,
          customerLng: o.destinationLng,
        );
        if (distance > 4.5) return false;
      }
      if (o.countryCode != AppServices.region.code) return false;
      if (uid != null && o.declinedCourierIds.contains(uid)) return false;
      final pickupKm = _pickupDistanceKm(o);
      if (pickupKm != null) {
        final readyRef = o.readyAt ?? o.createdAt;
        final waitSec = now.difference(readyRef).inSeconds;
        // Fila inteligente por proximidade: 0-30s prioriza até 3,5 km; 30-60s até 8 km; 60s+ aberto geral.
        if (waitSec >= 0 && waitSec < 30 && pickupKm > 3.5) return false;
        if (waitSec >= 0 && waitSec < 60 && pickupKm > 8.0) return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      final da = _pickupDistanceKm(a);
      final db = _pickupDistanceKm(b);
      if (da != null && db != null) return da.compareTo(db);
      if (da != null) return -1;
      if (db != null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return filtered;
  }

  void _listenAvailableDeliveries() {
    _availableAlertSub = AppServices.firestore
        .streamAvailableDeliveries()
        .listen((allOrders) {
          _latestAvailableOrders = allOrders;
          final orders = _regionalOffers(allOrders);

          if (_incomingOfferOrder != null &&
              !orders.any((o) => o.id == _incomingOfferOrder!.id)) {
            if (mounted) {
              setState(() => _incomingOfferOrder = null);
            }
          }

          if (!_initializedAvailable) {
            _knownAvailableIds.addAll(orders.map((o) => o.id));
            _initializedAvailable = true;
            return;
          }

          DeliveryOrder? newest;
          for (final order in orders) {
            if (!_knownAvailableIds.contains(order.id)) {
              _knownAvailableIds.add(order.id);
              if (!_dismissedOfferIds.contains(order.id)) {
                newest ??= order;
              }
            }
          }

          if (newest != null && _isOnline && mounted) {
            AppServices.sound.playNewOrderAlert();
            HapticFeedback.heavyImpact();
            setState(() {
              _incomingOfferOrder = newest;
            });
          }
        }, onError: (_) {});
  }

  void _dismissIncomingOffer(DeliveryOrder order, {bool byTimeout = false}) {
    _dismissedOfferIds.add(order.id);
    final uid = AppServices.auth.currentUser?.uid;
    if (uid != null) {
      unawaited(
        AppServices.firestore
            .declineDeliveryOffer(order.id, uid)
            .catchError((_) {}),
      );
    }
    if (!mounted) return;
    setState(() {
      if (_incomingOfferOrder?.id == order.id) {
        _incomingOfferOrder = null;
      }
    });
    if (byTimeout) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Tempo da chamada encerrado. A corrida segue na aba Corridas.',
            ),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
    }
  }

  Future<void> _acceptDelivery(DeliveryOrder order) async {
    final user = AppServices.auth.currentUser;
    if (user == null || order.countryCode != AppServices.region.code) return;

    double? lat;
    double? lng;
    try {
      final loc = await _readCourierPosition();
      lat = loc?.latitude;
      lng = loc?.longitude;
    } catch (_) {
      // Aguarda o primeiro ponto real do acompanhamento ao vivo.
    }

    final vehicleWithPlate = _courierPlate.isNotEmpty
        ? '$_courierVehicle • Placa $_courierPlate'
        : _courierVehicle;
    final boundedVehicle = vehicleWithPlate.length > 80
        ? vehicleWithPlate.substring(0, 80)
        : vehicleWithPlate;

    try {
      await AppServices.firestore.acceptDeliveryByMotoboy(
        order.id,
        courierId: user.uid,
        courierName: _courierName,
        courierVehicle: boundedVehicle,
        courierLat: lat,
        courierLng: lng,
      );
      if (!mounted) return;
      _startLiveGps(order.id);
      setState(() {
        _incomingOfferOrder = null;
        _pickedUpOrderIds.remove(order.id);
        _selectedIndex = 1;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível aceitar esta entrega.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final next = _activeOrders.where((o) => !_pickedUpOrderIds.contains(o.id)).firstOrNull;
    await _navigate(next ?? order, pickup: true);
  }

  void _startLiveGps(String orderId) {
    _trackingOrderIds.add(orderId);
    setState(() => _trackingOrderId = orderId);
    if (_gpsSub != null) return;
    _lastGpsPush = null;

    void gpsUnavailable() {
      if (!mounted || _trackingOrderIds.isEmpty) return;
      _stopLiveGps();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('GPS indisponível. Verifique a permissão e ative o GPS novamente.'),
      ));
    }

    try {
      _gpsSub = AppServices.location.positionStream().listen((pos) async {
        if (!_inRegion(pos.latitude, pos.longitude)) return;
        final now = DateTime.now();
        if (_lastGpsPush != null &&
            now.difference(_lastGpsPush!) < const Duration(seconds: 3)) {
          return;
        }
        _lastGpsPush = now;
        for (final id in List<String>.from(_trackingOrderIds)) {
          try {
            await AppServices.firestore.updateMotoboyLocation(
              id,
              latitude: pos.latitude,
              longitude: pos.longitude,
            );
          } catch (_) {}
        }
      }, onError: (_) => gpsUnavailable(), cancelOnError: true);
    } catch (_) {
      gpsUnavailable();
    }
  }

  void _stopLiveGps([String? orderId]) {
    if (orderId != null) {
      _trackingOrderIds.remove(orderId);
      if (_trackingOrderIds.isNotEmpty) {
        if (mounted) {
          setState(() => _trackingOrderId = _trackingOrderIds.first);
        }
        return;
      }
    } else {
      _trackingOrderIds.clear();
    }
    _gpsSub?.cancel();
    _gpsSub = null;
    if (mounted) {
      setState(() => _trackingOrderId = null);
    }
  }

  Future<void> _refreshPosition(DeliveryOrder order) async {
    try {
      final point = await _readCourierPosition();
      if (!mounted) return;
      if (point == null) {
        _navigationNotice(AppServices.i18n.t('demand_outside'));
        return;
      }
      await AppServices.firestore.updateMotoboyLocation(
        order.id,
        latitude: point.latitude,
        longitude: point.longitude,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Localização atualizada para o cliente em tempo real!',
            ),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível atualizar a localização.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _completeDelivery(DeliveryOrder order) async {
    String? confirmedCode;
    String? proofImage;
    if (order.acceptedAt != null && !_pickedUpOrderIds.contains(order.id)) {
      _navigationNotice(AppServices.i18n.t('pickup_first'));
      return;
    }
    if (order.hasDeliveryCode) {
      final result = await showDialog<({String code, String? proofImage})>(
        context: context,
        builder: (_) => _DeliveryCodeConfirmDialog(
          expectedCode: order.deliveryCode!,
          customerName: order.customerName,
        ),
      );
      if (result == null || !mounted) return;
      confirmedCode = result.code;
      proofImage = result.proofImage;
    }

    try {
      await AppServices.firestore.completeDeliveryByMotoboy(
        order.id,
        currentPaymentStatus: order.paymentStatus,
        confirmationCode: confirmedCode,
        deliveryProofImage: proofImage,
      );
      _stopLiveGps(order.id);
      if (!mounted) return;
      final remaining = _activeOrders.where((o) => o.id != order.id).firstOrNull;
      if (remaining != null) await _navigate(remaining, pickup: !_pickedUpOrderIds.contains(remaining.id));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            proofImage != null
                ? 'Código e foto comprovante confirmados! Entrega concluída!'
                : 'Código confirmado! Entrega concluída com sucesso!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Código inválido ou erro ao confirmar entrega.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openChat(DeliveryOrder order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (_) => AppLiquidGlassSheet(
        borderRadius: 24,
        child: OrderChatSheet(
          order: order,
          senderRole: 'motoboy',
          channel: 'motoboy',
        ),
      ),
    );
  }

  Future<void> _changeCourierPhoto() async {
    if (_isUpdatingPhoto) return;
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return AppLiquidGlassSheet(
          borderRadius: 24,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Foto do perfil',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.inkOf(sheetContext),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.photo_library_outlined,
                      color: Color(0xFFEA1D2C),
                    ),
                    title: const Text('Escolher da galeria'),
                    onTap: () => Navigator.of(sheetContext).pop('gallery'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.camera_alt_outlined,
                      color: Color(0xFFEA1D2C),
                    ),
                    title: const Text('Tirar foto com a câmera'),
                    onTap: () => Navigator.of(sheetContext).pop('camera'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.link_rounded,
                      color: Color(0xFFEA1D2C),
                    ),
                    title: const Text('Usar link de imagem (URL)'),
                    onTap: () => Navigator.of(sheetContext).pop('url'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;

    String? nextPhoto;
    if (action == 'url') {
      final url = await showImageUrlInputDialog(
        context,
        title: 'Link da foto de perfil',
        initialUrl: _courierPhotoUrl,
      );
      if (!mounted || url == null) return;
      nextPhoto = url;
    } else {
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
          filePrefix: 'courier_avatar',
        );
        if (!mounted || dataUrl == null) return;
        nextPhoto = dataUrl;
      } on ImagePickFailure catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    setState(() => _isUpdatingPhoto = true);
    try {
      await AppServices.firestore.updateUserPhoto(user.uid, nextPhoto);
      if (!mounted) return;
      setState(() => _courierPhotoUrl = nextPhoto);
    } finally {
      if (mounted) setState(() => _isUpdatingPhoto = false);
    }
  }

  Future<void> _signOut() async {
    _stopLiveGps();
    try {
      await AppServices.auth.signOut();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  String _formatPrice(double value) {
    return AppServices.region.formatPrice(value);
  }

  double _courierEarningFor(DeliveryOrder order) {
    if (order.courierNetPayout > 0) return order.courierNetPayout;
    final breakdown = DeliveryPricingService.calculateBreakdown(
      subtotal: order.subtotal,
      distanceKm: order.distanceKm,
      courierTip: order.courierTip,
      config: _platformConfig,
      countryCode: order.countryCode,
    );
    if (order.deliveryFee > 0) {
      final tariff = _platformConfig.tariffFor(order.countryCode);
      final fee = DeliveryPricingService.computePartyFee(
        base: order.deliveryFee,
        mode: tariff.courierFeeMode,
        percent: tariff.courierFeePercent,
        fixed: tariff.courierFeeFixed,
        capAtBase: true,
      );
      return DeliveryPricingService.round2(
        (order.deliveryFee - fee).clamp(0.0, double.infinity) +
            order.courierTip,
      );
    }
    return breakdown.courierNetPayout;
  }

  bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
  }

  ({
    double totalEarned,
    double todayEarned,
    double inRoutePending,
    int completedCount,
    int todayCompletedCount,
    double averagePerRide,
  })
  _calculateEarnings(List<DeliveryOrder> orders) {
    var totalEarned = 0.0;
    var todayEarned = 0.0;
    var inRoutePending = 0.0;
    var completedCount = 0;
    var todayCompletedCount = 0;

    for (final order in orders) {
      if (order.countryCode != AppServices.region.code) continue;
      final earning = _courierEarningFor(order);
      if (order.status == OrderStatus.delivered) {
        totalEarned += earning;
        completedCount++;
        if (_isToday(order.createdAt)) {
          todayEarned += earning;
          todayCompletedCount++;
        }
      } else if (order.status == OrderStatus.onTheWay) {
        inRoutePending += earning;
      }
    }

    final average = completedCount > 0 ? totalEarned / completedCount : 0.0;
    return (
      totalEarned: totalEarned,
      todayEarned: todayEarned,
      inRoutePending: inRoutePending,
      completedCount: completedCount,
      todayCompletedCount: todayCompletedCount,
      averagePerRide: average,
    );
  }

  Widget _buildEarningsBanner(List<DeliveryOrder> courierOrders) {
    final stats = _calculateEarnings(courierOrders);
    return Interactive3DTiltCard(
      borderRadius: 22,
      child: Container(
        key: const Key('motoboy_earnings_card'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            colors: [Color(0xFF0F1117), Color(0xFF14532D), Color(0xFF16A34A)],
            stops: [0.0, 0.55, 1.0],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF16A34A).withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Meus ganhos',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${stats.completedCount} ${stats.completedCount == 1 ? 'entrega' : 'entregas'}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _formatPrice(stats.totalEarned),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _buildEarningsMetric(
                    label: 'Hoje',
                    value: _formatPrice(stats.todayEarned),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildEarningsMetric(
                    label: 'Em rota',
                    value: _formatPrice(stats.inRoutePending),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildEarningsMetric(
                    label: 'Média',
                    value: _formatPrice(stats.averagePerRide),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _buildDailyGoalProgress(stats.todayCompletedCount),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyGoalProgress(int todayCompleted) {
    final target = _platformConfig.dailyGoalDeliveries;
    final bonus = _platformConfig.dailyGoalBonusFor(AppServices.region.code);
    final progress = (todayCompleted / target).clamp(0.0, 1.0);
    final reached = todayCompleted >= target;
    final remaining = (target - todayCompleted).clamp(0, target);

    return Container(
      key: const Key('motoboy_daily_goal_card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: reached
              ? const Color(0xFF4ADE80)
              : Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                reached
                    ? Icons.emoji_events_rounded
                    : Icons.flag_rounded,
                color: reached ? const Color(0xFFFDE047) : Colors.white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  reached
                      ? 'Meta diária atingida! Bônus +${_formatPrice(bonus)} liberado'
                      : 'Meta diária: $todayCompleted/$target entregas (+${_formatPrice(bonus)})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              valueColor: AlwaysStoppedAnimation<Color>(
                reached ? const Color(0xFFFDE047) : const Color(0xFF4ADE80),
              ),
            ),
          ),
          if (!reached) ...[
            const SizedBox(height: 5),
            Text(
              'Faltam $remaining entrega${remaining == 1 ? '' : 's'} hoje para ganhar o bônus extra.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCnhExpiryBanner() {
    final info = CnhExpiryHelper.evaluate(_courierProfile?.cnhExpiryDate);
    if (!info.isExpired && !info.isExpiringSoon) return const SizedBox.shrink();
    final isDark = AppPalette.isDark(context);
    final docName = AppServices.region.current.driverLicenseShort;
    final isExpired = info.isExpired;
    return Container(
      key: const Key('motoboy_cnh_expiry_banner'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isExpired
            ? AppPalette.selectedChipOf(
                context,
                light: const Color(0xFFFEF2F2),
                dark: const Color(0xFF3A151B),
              )
            : AppPalette.selectedChipOf(
                context,
                light: const Color(0xFFFFFBEB),
                dark: const Color(0xFF2B2112),
              ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isExpired
              ? (isDark
                  ? const Color(0xFFEF4444).withValues(alpha: 0.4)
                  : const Color(0xFFFCA5A5))
              : (isDark
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.38)
                  : const Color(0xFFFCD34D)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isExpired
                ? Icons.gpp_bad_rounded
                : Icons.warning_amber_rounded,
            color: isExpired
                ? (isDark ? const Color(0xFFFF6873) : const Color(0xFFB91C1C))
                : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isExpired
                      ? '$docName vencida (${_courierProfile?.cnhExpiryDate})'
                      : '$docName vence em ${info.daysRemaining} dia${info.daysRemaining == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: isExpired
                        ? (isDark
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFF991B1B))
                        : (isDark
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFF92400E)),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isExpired
                      ? 'Seu modo online foi pausado. Envie sua $docName renovada.'
                      : 'Envie a renovação antes do vencimento para evitar bloqueio.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppPalette.inkOf(context),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              final changed = await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) =>
                      CourierDocumentsPage(profile: _courierProfile),
                ),
              );
              if (changed == true && mounted) _loadCourierProfile();
            },
            child: const Text(
              'Atualizar',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsMetric({required String label, required String value}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppServices.auth.currentUser;

    final activeOffer = _isOnline ? _incomingOfferOrder : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: AppPalette.canvasOf(context),
            extendBody: true,
            body: IndexedStack(
              index: _selectedIndex,
              children: [
                _buildAvailableTab(user?.uid),
                _buildMyDeliveriesTab(user?.uid),
                _buildProfileTab(user?.uid),
              ],
            ),
            bottomNavigationBar: StreamBuilder<List<DeliveryOrder>>(
              stream: AppServices.firestore.streamAvailableDeliveries(),
              builder: (context, snapshot) {
                final availableCount =
                    _regionalOffers(snapshot.data ?? const []).length;
                return AppLiquidGlassNavBar(
                  selectedIndex: _selectedIndex,
                  accentColor: const Color(0xFF4ADE80),
                  indicatorTint: AppPalette.emerald,
                  onDestinationSelected: (i) =>
                      setState(() => _selectedIndex = i),
                  destinations: [
                    NavigationDestination(
                      icon: Badge(
                        isLabelVisible: _isOnline && availableCount > 0,
                        label: Text('$availableCount'),
                        backgroundColor: const Color(0xFFEA1D2C),
                        child: const Icon(Icons.delivery_dining_outlined),
                      ),
                      selectedIcon: Badge(
                        isLabelVisible: _isOnline && availableCount > 0,
                        label: Text('$availableCount'),
                        backgroundColor: const Color(0xFFEA1D2C),
                        child: const Icon(Icons.delivery_dining_rounded),
                      ),
                      label: AppServices.i18n.t('nav_rides'),
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.navigation_outlined),
                      selectedIcon: const Icon(Icons.navigation_rounded),
                      label: AppServices.i18n.t('nav_on_route'),
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.person_outline_rounded),
                      selectedIcon: const Icon(Icons.person_rounded),
                      label: AppServices.i18n.t('nav_profile'),
                    ),
                  ],
                );
              },
            ),
          ),
          if (activeOffer != null)
            Positioned.fill(
              child: _IncomingDeliveryOfferOverlay(
                key: ValueKey('offer_${activeOffer.id}'),
                order: activeOffer,
                earning: _courierEarningFor(activeOffer),
                formatPrice: _formatPrice,
                onAccept: () => _acceptDelivery(activeOffer),
                onDismiss: () => _dismissIncomingOffer(activeOffer),
                onTimeout: () =>
                    _dismissIncomingOffer(activeOffer, byTimeout: true),
              ),
            ),
        ],
      ),
    );
  }

  void _openDemandMap() {
    final t = AppServices.i18n.t;
    var position = _readCourierPosition();
    final offers = AppServices.firestore.streamAvailableDeliveries();
    final demandMapCtrl = MapController();
    showModalBottomSheet<void>(context: context, isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (context) {
        RestaurantModel? selectedStore;
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) => SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(sheetCtx).height * .76,
              child: FutureBuilder<LatLng?>(
                future: position,
                builder: (context, gps) {
                  if (gps.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final local = gps.data;
                  if (local == null || !_inRegion(local.latitude, local.longitude)) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              t(gps.hasError ? 'demand_gps' : 'demand_outside'),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => setSheetState(() {
                                position = _readCourierPosition();
                              }),
                              icon: const Icon(Icons.my_location_rounded),
                              label: Text(t('demand_retry')),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return StreamBuilder<List<DeliveryOrder>>(
                    stream: offers,
                    builder: (context, snap) {
                      final ready = <String, int>{};
                      for (final order in _regionalOffers(snap.data ?? const [])) {
                        ready[order.restaurantId] =
                            (ready[order.restaurantId] ?? 0) + 1;
                      }
                      final stores = _restaurantsById.values
                          .where(
                            (r) =>
                                r.countryCode == AppServices.region.code &&
                                r.isApproved &&
                                (r.effectiveIsOpen() || ready.containsKey(r.id)) &&
                                r.latitude != null &&
                                r.longitude != null &&
                                r.latitude!.abs() <= 90 &&
                                r.longitude!.abs() <= 180 &&
                                const Distance().as(
                                      LengthUnit.Kilometer,
                                      local,
                                      LatLng(r.latitude!, r.longitude!),
                                    ) <=
                                    15,
                          )
                          .toList();
                      final hotCount = stores.fold<int>(
                        0, (count, store) => count + (ready[store.id] ?? 0),
                      );

                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.radar_rounded,
                                  color: AppPalette.crimson,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t('demand_title'),
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppPalette.inkOf(sheetCtx),
                                        ),
                                      ),
                                      Text(
                                        t('demand_legend'),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppPalette.mutedOf(sheetCtx),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: hotCount > 0
                                        ? AppPalette.selectedChipOf(sheetCtx)
                                        : AppPalette.subtleSurfaceOf(sheetCtx),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    '$hotCount pronta${hotCount == 1 ? '' : 's'}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: hotCount > 0
                                          ? AppPalette.crimsonTextOf(sheetCtx)
                                          : AppPalette.mutedOf(sheetCtx),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: Stack(
                                  children: [
                                    FlutterMap(
                                      mapController: demandMapCtrl,
                                      options: MapOptions(
                                        initialCenter: local,
                                        initialZoom: 13.2,
                                        onTap: (_, _) {
                                          if (selectedStore != null) {
                                            setSheetState(
                                              () => selectedStore = null,
                                            );
                                          }
                                        },
                                      ),
                                      children: [
                                        TrazAiMapLayer(
                                          overlays: [
                                            CircleLayer(
                                              circles: [
                                                CircleMarker(
                                                  point: local,
                                                  radius: 15000,
                                                  useRadiusInMeter: true,
                                                  color: const Color(0xFF2563EB)
                                                      .withValues(alpha: 0.05),
                                                  borderColor: const Color(
                                                    0xFF2563EB,
                                                  ).withValues(alpha: 0.24),
                                                  borderStrokeWidth: 1.5,
                                                ),
                                              ],
                                            ),
                                            MarkerLayer(
                                              markers: [
                                                Marker(
                                                  point: local,
                                                  width: 48,
                                                  height: 48,
                                                  child:
                                                      const TrazAiPulsingMapMarker(
                                                        color: Color(0xFF2563EB),
                                                        icon: Icons
                                                            .my_location_rounded,
                                                        size: 46,
                                                        iconSize: 20,
                                                      ),
                                                ),
                                                for (final store in stores)
                                                  Marker(
                                                    point: LatLng(
                                                      store.latitude!,
                                                      store.longitude!,
                                                    ),
                                                    width: 52,
                                                    height: 52,
                                                    child: GestureDetector(
                                                      onTap: () => setSheetState(
                                                        () => selectedStore = store,
                                                      ),
                                                      child: Tooltip(
                                                        message: store.name,
                                                        child: Center(
                                                          child: Container(
                                                            width:
                                                                ready.containsKey(
                                                                  store.id,
                                                                )
                                                                ? 44
                                                                : 38,
                                                            height:
                                                                ready.containsKey(
                                                                  store.id,
                                                                )
                                                                ? 44
                                                                : 38,
                                                            alignment:
                                                                Alignment.center,
                                                            decoration: BoxDecoration(
                                                              color:
                                                                  ready.containsKey(
                                                                    store.id,
                                                                  )
                                                                  ? AppPalette
                                                                        .crimsonDark
                                                                  : const Color(
                                                                      0xFF15803D,
                                                                    ),
                                                              shape:
                                                                  BoxShape.circle,
                                                              border: Border.all(
                                                                color: Colors.white,
                                                                width: 2.5,
                                                              ),
                                                              boxShadow: [
                                                                BoxShadow(
                                                                  color: Colors
                                                                      .black
                                                                      .withValues(
                                                                        alpha: 0.28,
                                                                      ),
                                                                  blurRadius: 8,
                                                                  offset:
                                                                      const Offset(
                                                                        0,
                                                                        3,
                                                                      ),
                                                                ),
                                                              ],
                                                            ),
                                                            child:
                                                                ready.containsKey(
                                                                  store.id,
                                                                )
                                                                ? Text(
                                                                    '${ready[store.id]}',
                                                                    style: const TextStyle(
                                                                      color: Colors
                                                                          .white,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w900,
                                                                      fontSize: 15,
                                                                    ),
                                                                  )
                                                                : const Icon(
                                                                    Icons
                                                                        .storefront_rounded,
                                                                    color: Colors
                                                                        .white,
                                                                    size: 19,
                                                                  ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    Positioned(
                                      right: 10,
                                      top: 10,
                                      child: TrazAiMapControlBar(
                                        recenterTooltip: 'Centralizar no meu GPS',
                                        onRecenter: () =>
                                            demandMapCtrl.move(local, 13.5),
                                        onZoomIn: () => demandMapCtrl.move(
                                          demandMapCtrl.camera.center,
                                          (demandMapCtrl.camera.zoom + 1).clamp(
                                            5,
                                            19,
                                          ),
                                        ),
                                        onZoomOut: () => demandMapCtrl.move(
                                          demandMapCtrl.camera.center,
                                          (demandMapCtrl.camera.zoom - 1).clamp(
                                            5,
                                            19,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (selectedStore != null)
                                      Positioned(
                                        left: 10,
                                        right: 10,
                                        bottom: 10,
                                        child: Builder(
                                          builder: (ctx) {
                                            final st = selectedStore!;
                                            final distKm = const Distance().as(
                                              LengthUnit.Kilometer,
                                              local,
                                              LatLng(st.latitude!, st.longitude!),
                                            );
                                            final count = ready[st.id] ?? 0;
                                            return Container(
                                              padding: const EdgeInsets.all(13),
                                              decoration: BoxDecoration(
                                                color: AppPalette.surfaceOf(ctx),
                                                borderRadius: BorderRadius.circular(
                                                  15,
                                                ),
                                                border: Border.all(
                                                  color: AppPalette.borderOf(ctx),
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black.withValues(
                                                      alpha: 0.22,
                                                    ),
                                                    blurRadius: 14,
                                                    offset: const Offset(0, 4),
                                                  ),
                                                ],
                                              ),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment.start,
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Text(
                                                          st.name,
                                                          maxLines: 1,
                                                          overflow:
                                                              TextOverflow.ellipsis,
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            fontSize: 14.5,
                                                            color: AppPalette.inkOf(
                                                              ctx,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(height: 2),
                                                        Text(
                                                          '${DeliveryPricingService.formatKm(distKm)} de você • ${count > 0 ? '$count pedido(s) pronto(s)' : 'Aberta'}',
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: count > 0
                                                                ? AppPalette
                                                                      .crimsonTextOf(
                                                                        ctx,
                                                                      )
                                                                : AppPalette
                                                                      .mutedOf(ctx),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  FilledButton.icon(
                                                    style: FilledButton.styleFrom(
                                                      backgroundColor:
                                                          AppPalette.crimsonDark,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 13,
                                                            vertical: 10,
                                                          ),
                                                    ),
                                                    onPressed: () {
                                                      final nav = AppServices
                                                          .navigation
                                                          .preferredApp;
                                                      AppServices.navigation
                                                          .openRoute(
                                                            app: nav,
                                                            address: st.address,
                                                            latitude: st.latitude,
                                                            longitude: st.longitude,
                                                          );
                                                    },
                                                    icon: const Icon(
                                                      Icons.navigation_rounded,
                                                      size: 16,
                                                    ),
                                                    label: const Text('Ir'),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );
      },
    ).whenComplete(demandMapCtrl.dispose);
  }

  Widget _statement(List<DeliveryOrder> orders) {
    final t = AppServices.i18n.t;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - _statementDays + 1);
    final counts = <DateTime, int>{};
    var rides = 0.0, tips = 0.0;
    for (final o in orders) {
      if (o.status != OrderStatus.delivered || o.countryCode != AppServices.region.code) continue;
      final date = (o.readyAt ?? o.createdAt).toLocal();
      if (date.isBefore(start) || date.isAfter(now)) continue;
      final day = DateTime(date.year, date.month, date.day);
      counts[day] = (counts[day] ?? 0) + 1;
      tips += o.courierTip;
      rides += (_courierEarningFor(o) - o.courierTip).clamp(0, double.infinity);
    }
    final target = _platformConfig.dailyGoalDeliveries;
    final bonus = target > 0 ? counts.values.where((n) => n >= target).length *
        _platformConfig.dailyGoalBonusFor(AppServices.region.code) : 0.0;
    return Card(color: AppPalette.surfaceOf(context), child: Padding(
      padding: const EdgeInsets.all(12), child: Column(children: [
        Text(t('statement_title'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (final days in [1, 7, 30]) ChoiceChip(
            label: Text(t('statement_$days')), selected: days == _statementDays,
            onSelected: (_) => setState(() => _statementDays = days)),
        ]),
        for (final row in [(t('statement_rides'), rides), (t('statement_tips'), tips),
          (t('statement_bonus'), bonus), (t('total_label'), rides + tips + bonus),
          (t('statement_pending'), _calculateEarnings(orders).inRoutePending)])
          ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(row.$1),
            trailing: Text(_formatPrice(row.$2), style: const TextStyle(fontWeight: FontWeight.w700))),
      ]),
    ));
  }

  Widget _buildAvailableTab(String? courierId) {
    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/brand/trazai-icone.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                AppServices.i18n.t('available_deliveries'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(tooltip: AppServices.i18n.t('demand_title'),
            onPressed: _openDemandMap, icon: const Icon(Icons.map_outlined, color: Colors.white)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: InkWell(
              key: const Key('motoboy_online_toggle_button'),
              borderRadius: BorderRadius.circular(20),
              onTap: _isTogglingOnline ? null : () => _toggleOnlineStatus(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _isOnline
                      ? const Color(0xFF16A34A).withValues(alpha: 0.22)
                      : Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _isOnline ? const Color(0xFF4ADE80) : Colors.white30,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isOnline
                            ? const Color(0xFF4ADE80)
                            : Colors.white54,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isOnline
                          ? AppServices.i18n.t('online')
                          : AppServices.i18n.t('offline'),
                      style: TextStyle(
                        color: _isOnline ? Colors.white : Colors.white70,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: AppServices.sound.enabled
                ? 'Som ativado'
                : 'Som silenciado',
            onPressed: () {
              setState(() {
                AppServices.sound.enabled = !AppServices.sound.enabled;
              });
            },
            icon: Icon(
              AppServices.sound.enabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              color: AppServices.sound.enabled
                  ? const Color(0xFF4ADE80)
                  : Colors.white54,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildCnhExpiryBanner(),
          const PlatformAnnouncementsStrip(
            role: 'motoboy',
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          ),
          if (courierId != null)
            StreamBuilder<List<DeliveryOrder>>(
              stream: AppServices.firestore.streamCourierOrders(courierId),
              builder: (context, snapshot) {
                final isDark = AppPalette.isDark(context);
                final emeraldText =
                    isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
                final stats = _calculateEarnings(snapshot.data ?? const []);
                return Container(
                  margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.selectedChipOf(
                      context,
                      light: const Color(0xFFE8F5E9),
                      dark: const Color(0xFF143A26),
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF22C55E).withValues(alpha: 0.35)
                          : const Color(0xFFBBF7D0),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_rounded,
                        color: emeraldText,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Ganhos hoje: ${_formatPrice(stats.todayEarned)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? const Color(0xFFBBF7D0)
                                : const Color(0xFF1B5E20),
                          ),
                        ),
                      ),
                      Text(
                        'Total: ${_formatPrice(stats.totalEarned)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: emeraldText,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          Expanded(
            child: !_isOnline
                ? Center(
                    key: const Key('motoboy_offline_state'),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 20, 28, 120),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: AppPalette.subtleSurfaceOf(context),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppPalette.borderOf(context),
                              ),
                            ),
                            child: Icon(
                              Icons.power_settings_new_rounded,
                              size: 48,
                              color: AppPalette.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.subtleSurfaceOf(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppPalette.borderOf(context),
                              ),
                            ),
                            child: Text(
                              'MODO OFFLINE ATIVO',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: AppPalette.mutedOf(context),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Você está offline',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppPalette.inkOf(context),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Ative sua disponibilidade para voltar a receber notificações de novas entregas com aviso sonoro.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppPalette.mutedOf(context),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 22),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: MotionPressScale(
                              child: FilledButton.icon(
                                key: const Key('motoboy_go_online_button'),
                                onPressed: () => _toggleOnlineStatus(true),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppPalette.emerald,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                icon: const Icon(Icons.wifi_tethering_rounded),
                                label: const Text(
                                  'Ficar online para entregas',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : StreamBuilder<List<DeliveryOrder>>(
                    stream: AppServices.firestore.streamAvailableDeliveries(),
                    builder: (context, snapshot) {
                      final isDark = AppPalette.isDark(context);
                      final subtle = AppPalette.subtleSurfaceOf(context);
                      final ink = AppPalette.inkOf(context);
                      final muted = AppPalette.mutedOf(context);
                      final crimsonText =
                          AppPalette.crimsonTextOf(context);
                      final emeraldText = isDark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF15803D);
                      final infoText = isDark
                          ? const Color(0xFF60A5FA)
                          : const Color(0xFF1D4ED8);
                      final warnText = isDark
                          ? const Color(0xFFFB923C)
                          : const Color(0xFFE65100);

                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: AppPalette.crimson,
                          ),
                        );
                      }

                      final orders = _regionalOffers(snapshot.data ?? const []);
                      if (orders.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: AppPalette.selectedChipOf(
                                      context,
                                      light: const Color(0xFFFFEBEE),
                                      dark: const Color(0xFF3A151B),
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.delivery_dining_rounded,
                                    size: 46,
                                    color: crimsonText,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Aguardando novas corridas',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: ink,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Assim que um estabelecimento marcar um pedido como pronto para entrega, ele aparecerá aqui com aviso sonoro.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: muted,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
                        itemCount: orders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final order = orders[index];
                          final earning = _courierEarningFor(order);
                          final pickupKm = _pickupDistanceKm(order);
                          return AppLiquidGlassSurface(
                            borderRadius: 18,
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        order.restaurantName,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: ink,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppPalette.selectedChipOf(
                                          context,
                                          light: const Color(0xFFE8F5E9),
                                          dark: const Color(0xFF143A26),
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        'Ganhe ${_formatPrice(earning)}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: emeraldText,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.person_outline_rounded,
                                      size: 16,
                                      color: muted,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Cliente: ${order.customerName}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 16,
                                      color: crimsonText,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        order.customerAddress,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.route_rounded,
                                      size: 15,
                                      color: infoText,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Distância: ${DeliveryPricingService.formatKm(order.distanceKm)} • Corrida ${_formatPrice(order.deliveryFee)}${order.courierPlatformFee > 0 ? ' (-${_formatPrice(order.courierPlatformFee)} plataforma)' : ' (taxa isenta)'}${order.courierTip > 0 ? ' + Gorjeta ${_formatPrice(order.courierTip)}' : ''}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (pickupKm != null || order.courierTip > 0) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (pickupKm != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: pickupKm <= 3.5
                                                ? AppPalette.selectedChipOf(
                                                    context,
                                                    light: const Color(
                                                      0xFFEFF6FF,
                                                    ),
                                                    dark: const Color(
                                                      0xFF16253E,
                                                    ),
                                                  )
                                                : subtle,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            pickupKm <= 3.5
                                                ? '${DeliveryPricingService.formatKm(pickupKm)} até coleta • Prioridade'
                                                : '${DeliveryPricingService.formatKm(pickupKm)} até coleta',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: pickupKm <= 3.5
                                                  ? infoText
                                                  : muted,
                                            ),
                                          ),
                                        ),
                                      if (order.courierTip > 0)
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
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '+ Gorjeta ${_formatPrice(order.courierTip)} (100% sua)',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: emeraldText,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  order.paymentStatus == 'pendente_entrega'
                                      ? 'Cobrar na entrega: ${_formatPrice(order.total)} (${PaymentMethod.label(order.paymentMethod)})'
                                      : 'Pedido já pago (${PaymentMethod.label(order.paymentMethod)})',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        order.paymentStatus ==
                                            'pendente_entrega'
                                        ? warnText
                                        : emeraldText,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _SwipeToAcceptSlider(
                                  key: const Key(
                                    'motoboy_accept_delivery_button',
                                  ),
                                  label:
                                      'Arraste para aceitar • ${_formatPrice(earning)}',
                                  onAccepted: () => _acceptDelivery(order),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyDeliveriesTab(String? courierId) {
    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/brand/trazai-icone.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              AppServices.i18n.t('my_deliveries'),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      body: courierId == null
          ? const Center(child: Text('Faça login para ver suas entregas.'))
          : StreamBuilder<List<DeliveryOrder>>(
              stream: AppServices.firestore.streamCourierOrders(courierId),
              builder: (context, snapshot) {
                final orders = snapshot.data ?? const [];
                final activeOrders = _activeOrders;
                final nearbySecondStops = activeOrders.length == 1 && _isOnline
                    ? _regionalOffers(_latestAvailableOrders).where((candidate) {
                        if (candidate.id == activeOrders.first.id) return false;
                        final d = _pickupDistanceKm(candidate);
                        return d != null && d <= 4.5;
                      }).toList()
                    : const <DeliveryOrder>[];

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 124),
                  itemCount: orders.isEmpty ? 2 : orders.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _statement(orders),
                          _buildDailyGoalProgress(_calculateEarnings(orders).todayCompletedCount),
                          if (activeOrders.length >= 2) ...[
                            const SizedBox(height: 12),
                            Container(
                              key: const Key('motoboy_batch_route_banner'),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.alt_route_rounded,
                                        color: Color(0xFF38BDF8),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${AppServices.i18n.t('batch_route')} • ${_formatPrice(activeOrders.fold<double>(0, (total, o) => total + _courierEarningFor(o)))}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  for (final pickup in [true, false])
                                    for (final order in activeOrders)
                                      if (!pickup || !_pickedUpOrderIds.contains(order.id))
                                        ListTile(
                                          contentPadding: EdgeInsets.zero,
                                          leading: Icon(pickup ? Icons.storefront_outlined : Icons.location_on_outlined,
                                            color: Colors.white),
                                          title: Text(pickup ? order.restaurantName : order.customerAddress,
                                            style: const TextStyle(color: Colors.white, fontSize: 13)),
                                          subtitle: Text(AppServices.i18n.t(pickup ? 'route_pickup' : 'route_dropoff'),
                                            style: const TextStyle(color: Colors.white70)),
                                          trailing: IconButton(
                                            tooltip: AppServices.i18n.t('route_navigate'),
                                            icon: const Icon(Icons.directions_rounded, color: Colors.white),
                                            onPressed: () => _navigate(order, pickup: pickup),
                                          ),
                                        ),
                                ],
                              ),
                            ),
                          ] else if (nearbySecondStops.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              key: const Key('motoboy_batch_offer_card'),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppPalette.selectedChipOf(
                                  context,
                                  light: const Color(0xFFEFF6FF),
                                  dark: const Color(0xFF16253E),
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppPalette.isDark(context)
                                      ? const Color(0xFF3B82F6)
                                          .withValues(alpha: 0.42)
                                      : const Color(0xFF93C5FD),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.alt_route_rounded,
                                    color: AppPalette.isDark(context)
                                        ? const Color(0xFF60A5FA)
                                        : const Color(0xFF1D4ED8),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          AppServices.i18n
                                              .t('add_second_stop'),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                            color: AppPalette.isDark(context)
                                                ? const Color(0xFF93C5FD)
                                                : const Color(0xFF1E3A8A),
                                          ),
                                        ),
                                        Text(
                                          '${nearbySecondStops.first.restaurantName} • +${_formatPrice(_courierEarningFor(nearbySecondStops.first))}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppPalette.inkOf(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    key: const Key(
                                      'motoboy_accept_second_stop_button',
                                    ),
                                    onPressed: () => _acceptDelivery(
                                      nearbySecondStops.first,
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF1D4ED8),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    child: const Text('Adicionar'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    }

                    if (orders.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 32,
                        ),
                        child: Text(
                          'Você ainda não aceitou nenhuma corrida.\nVeja a aba Corridas para aceitar uma entrega.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppPalette.mutedOf(context),
                            height: 1.4,
                          ),
                        ),
                      );
                    }

                    final isDark = AppPalette.isDark(context);
                    final ink = AppPalette.inkOf(context);
                    final muted = AppPalette.mutedOf(context);
                    final crimsonText =
                        AppPalette.crimsonTextOf(context);
                    final emeraldText = isDark
                        ? const Color(0xFF4ADE80)
                        : const Color(0xFF15803D);
                    final infoText = isDark
                        ? const Color(0xFF7DD3FC)
                        : const Color(0xFF0369A1);
                    final order = orders[index - 1];
                    final isActive = order.status == OrderStatus.onTheWay;
                    final isGpsRunning = _trackingOrderIds.contains(order.id) ||
                        _trackingOrderId == order.id;
                    final isPickedUp = order.pickedUpAt != null || _pickedUpOrderIds.contains(order.id);
                    final pickupStore = _restaurantsById[order.restaurantId];
                    final earning = _courierEarningFor(order);

                    return AppLiquidGlassSurface(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  order.restaurantName,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? AppPalette.selectedChipOf(
                                          context,
                                          light: const Color(0xFFFFEBEE),
                                          dark: const Color(0xFF3A151B),
                                        )
                                      : AppPalette.selectedChipOf(
                                          context,
                                          light: const Color(0xFFE8F5E9),
                                          dark: const Color(0xFF143A26),
                                        ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  OrderStatus.label(order.status),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: isActive ? crimsonText : emeraldText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Cliente: ${order.customerName}',
                                  style: TextStyle(color: ink),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFE8F5E9),
                                    dark: const Color(0xFF143A26),
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Ganho: ${_formatPrice(earning)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: emeraldText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Endereço: ${order.customerAddress}',
                            style: TextStyle(
                              fontSize: 13,
                              color: muted,
                            ),
                          ),
                          if (order.hasCourierLocation) ...[
                            const SizedBox(height: 6),
                            Text(
                              'GPS enviado: ${order.courierLat!.toStringAsFixed(4)}, ${order.courierLng!.toStringAsFixed(4)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: muted,
                              ),
                            ),
                          ],
                          if (isActive) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () {
                                      if (isGpsRunning) {
                                        _stopLiveGps(order.id);
                                      } else {
                                        _startLiveGps(order.id);
                                      }
                                    },
                                    icon: Icon(
                                      isGpsRunning
                                          ? Icons.gps_fixed_rounded
                                          : Icons.gps_not_fixed_rounded,
                                      size: 18,
                                      color: isGpsRunning ? emeraldText : null,
                                    ),
                                    label: Text(
                                      isGpsRunning
                                          ? 'GPS ao vivo ON'
                                          : 'Ativar GPS',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    key: const Key(
                                      'motoboy_refresh_gps_button',
                                    ),
                                    onPressed: () => _refreshPosition(order),
                                    icon: const Icon(
                                      Icons.my_location_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Atualizar GPS'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isPickedUp
                                    ? AppPalette.selectedChipOf(
                                        context,
                                        light: const Color(0xFFECFDF5),
                                        dark: const Color(0xFF143A26),
                                      )
                                    : AppPalette.selectedChipOf(
                                        context,
                                        light: const Color(0xFFF0F9FF),
                                        dark: const Color(0xFF16253E),
                                      ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isPickedUp
                                      ? (isDark
                                          ? const Color(0xFF22C55E)
                                              .withValues(alpha: 0.38)
                                          : const Color(0xFF86EFAC))
                                      : (isDark
                                          ? const Color(0xFF38BDF8)
                                              .withValues(alpha: 0.38)
                                          : const Color(0xFFBAE6FD)),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        isPickedUp
                                            ? Icons.delivery_dining_rounded
                                            : Icons.storefront_rounded,
                                        size: 18,
                                        color: isPickedUp
                                            ? emeraldText
                                            : infoText,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isPickedUp
                                              ? 'Etapa 2/2 • Entregar ao cliente'
                                              : 'Etapa 1/2 • Retirar no estabelecimento',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: isPickedUp
                                                ? (isDark
                                                    ? const Color(0xFFBBF7D0)
                                                    : const Color(0xFF166534))
                                                : (isDark
                                                    ? const Color(0xFFBAE6FD)
                                                    : const Color(0xFF0C4A6E)),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isPickedUp
                                        ? '${order.customerName} • ${order.customerAddress}'
                                        : (pickupStore != null &&
                                                pickupStore.address
                                                    .trim()
                                                    .isNotEmpty)
                                            ? '${order.restaurantName} • ${pickupStore.address}'
                                            : order.restaurantName,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: ink,
                                    ),
                                  ),
                                  if (!isPickedUp) ...[
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        key: const Key(
                                          'motoboy_mark_picked_up_button',
                                        ),
                                        onPressed: () =>
                                            _markPickedUpAndNavigate(order),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: isDark
                                              ? AppPalette.crimson
                                              : AppPalette.obsidian,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.inventory_2_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          AppServices.navigation.preferredApp ==
                                                  CourierNavApp.manual
                                              ? 'Já retirei o pedido — Ir para o cliente'
                                              : 'Já retirei • Abrir ${AppServices.navigation.preferredApp.shortName} (Cliente)',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (order.hasDeliveryCode) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFFFF8E1),
                                    dark: const Color(0xFF2B2112),
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFFF59E0B)
                                            .withValues(alpha: 0.35)
                                        : const Color(0xFFFDE68A),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      size: 15,
                                      color: isDark
                                          ? const Color(0xFFFBBF24)
                                          : const Color(0xFFD97706),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Peça o código de 4 dígitos ao cliente para finalizar.',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: isDark
                                              ? const Color(0xFFFDE68A)
                                              : const Color(0xFF92400E),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (order.isExternalDispatch)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppPalette.selectedChipOf(
                                        context,
                                        light: const Color(0xFFFFF7ED),
                                        dark: const Color(0xFF2E1A0E),
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0xFFF97316)
                                                .withValues(alpha: 0.4)
                                            : const Color(0xFFFDBA74),
                                      ),
                                    ),
                                    child: Text(
                                      'Entrega Avulsa',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? const Color(0xFFFB923C)
                                            : const Color(0xFFC2410C),
                                      ),
                                    ),
                                  ),
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.navigation_rounded,
                                    size: 16,
                                    color: Color(0xFF0284C7),
                                  ),
                                  label: Text(
                                    isPickedUp
                                        ? 'Waze (Cliente)'
                                        : 'Waze (Loja)',
                                  ),
                                  onPressed: () => _navigate(
                                    order,
                                    pickup: !isPickedUp,
                                    appOverride: CourierNavApp.waze,
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.map_rounded,
                                    size: 16,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                  label: Text(
                                    isPickedUp
                                        ? 'Maps (Cliente)'
                                        : 'Maps (Loja)',
                                  ),
                                  onPressed: () => _navigate(
                                    order,
                                    pickup: !isPickedUp,
                                    appOverride: CourierNavApp.googleMaps,
                                  ),
                                ),
                                if (order.customerPhone?.trim().isNotEmpty ==
                                    true) ...[
                                  ActionChip(
                                    avatar: Icon(
                                      Icons.chat_rounded,
                                      size: 16,
                                      color: emeraldText,
                                    ),
                                    label: const Text('WhatsApp'),
                                    onPressed: () => _contactCustomerPhone(
                                      order.customerPhone!,
                                      whatsapp: true,
                                    ),
                                  ),
                                  ActionChip(
                                    avatar: Icon(
                                      Icons.call_rounded,
                                      size: 16,
                                      color: ink,
                                    ),
                                    label: const Text('Ligar'),
                                    onPressed: () => _contactCustomerPhone(
                                      order.customerPhone!,
                                      whatsapp: false,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                IconButton.outlined(
                                  key: const Key('motoboy_chat_customer_button'),
                                  tooltip: 'Chat com cliente',
                                  onPressed: () => _openChat(order),
                                  icon: const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FilledButton.icon(
                                    key: const Key(
                                      'motoboy_complete_delivery_button',
                                    ),
                                    onPressed: () => _completeDelivery(order),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppPalette.emerald,
                                    ),
                                    icon: const Icon(
                                      Icons.check_circle_outline_rounded,
                                    ),
                                    label: Text(
                                      AppServices.i18n.t('confirm_delivery'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  Widget _buildProfileTab(String? courierId) {
    return Column(
      children: [
        Container(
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
                  Text(
                    AppServices.i18n.t('courier_profile'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  MotionEntrance(
                    offsetY: 12,
                    child: Interactive3DTiltCard(
                      maxTilt: 0.055,
                      borderRadius: 22,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF15221D),
                              Color(0xFF134E2C),
                              AppPalette.emerald,
                            ],
                            stops: [0.0, 0.55, 1.0],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: _changeCourierPhoto,
                              child: Stack(
                                children: [
                                  AppAvatar(
                                    photoUrl: _courierPhotoUrl,
                                    fallbackIcon: Icons.delivery_dining_rounded,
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
                                      child: const Icon(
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
                                    _courierName,
                                    style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (_courierEmail.isNotEmpty)
                                    Text(
                                      _courierEmail,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13,
                                      ),
                                    ),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      _courierPlate.isNotEmpty
                                          ? 'Motoboy Parceiro • $_courierVehicle • $_courierPlate'
                                          : 'Motoboy Parceiro • $_courierVehicle',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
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
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              if (courierId != null) ...[
                StreamBuilder<List<DeliveryOrder>>(
                  stream: AppServices.firestore.streamCourierOrders(courierId),
                  builder: (context, snapshot) {
                    final orders = snapshot.data ?? const <DeliveryOrder>[];
                    final deliveredTotal = orders
                        .where(
                          (o) =>
                              o.canWithdraw &&
                              o.countryCode == AppServices.region.code,
                        )
                        .fold<double>(
                          0.0,
                          (s, o) => s + o.courierNetPayout,
                        );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildEarningsBanner(orders),
                        const SizedBox(height: 14),
                        PartnerWalletCard(
                          uid: courierId,
                          role: 'motoboy',
                          totalDeliveredEarnings: deliveredTotal,
                          defaultDestination: _courierPixKey,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                AppLiquidGlassSurface(
                  key: const Key('motoboy_referral_card'),
                  borderRadius: 18,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.card_giftcard_rounded,
                        color: AppPalette.isDark(context)
                            ? const Color(0xFF4ADE80)
                            : const Color(0xFF15803D),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppServices.i18n.t('referral_title'),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: AppPalette.inkOf(context),
                              ),
                            ),
                            Text(
                              'Código: ${_courierProfile?.effectiveReferralCode ?? 'TRAZ-MOTO'} • Bônus ${_formatPrice(_platformConfig.referralBonusFor(AppServices.region.code))}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppPalette.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          final code = _courierProfile?.effectiveReferralCode ??
                              'TRAZ-MOTO';
                          Clipboard.setData(ClipboardData(text: code));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Código $code copiado!'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('Copiar'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              AppLiquidGlassSurface(
                borderRadius: 16,
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                  children: [
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        secondary: Icon(
                          _isOnline
                              ? Icons.wifi_tethering_rounded
                              : Icons.power_settings_new_rounded,
                          color: _isOnline
                              ? (AppPalette.isDark(context)
                                  ? const Color(0xFF4ADE80)
                                  : AppPalette.emerald)
                              : AppPalette.mutedOf(context),
                        ),
                        title: Text(
                          _isOnline
                              ? 'Online para entregas'
                              : 'Offline (corridas pausadas)',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          _isOnline
                              ? 'Você está recebendo chamadas de novas entregas'
                              : 'Ative para voltar a receber entregas',
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: _isOnline,
                        activeTrackColor: AppPalette.emerald,
                        onChanged: (value) => _toggleOnlineStatus(value),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('motoboy_documents_tile'),
                      leading: Icon(
                        _courierProfile?.isDocumentsApproved == true
                            ? Icons.verified_user_rounded
                            : Icons.badge_outlined,
                        color: _courierProfile?.isDocumentsApproved == true
                            ? AppPalette.emerald
                            : _courierProfile?.isDocumentsRejected == true
                            ? AppPalette.crimson
                            : const Color(0xFFD97706),
                      ),
                      title: Text(
                        'Meus documentos (${AppServices.region.current.driverLicenseShort} / ID)',
                      ),
                      subtitle: Text(
                        _courierProfile?.cnhExpiryDate?.isNotEmpty == true
                            ? '${CourierKycStatus.label(_courierProfile?.documentsStatus)} • Validade ${_courierProfile!.cnhExpiryDate}'
                            : CourierKycStatus.label(
                                _courierProfile?.documentsStatus,
                              ),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final changed = await Navigator.of(context).push<bool>(
                          MaterialPageRoute<bool>(
                            builder: (_) => CourierDocumentsPage(
                              profile: _courierProfile,
                            ),
                          ),
                        );
                        if (changed == true && mounted) {
                          _loadCourierProfile();
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('motoboy_nav_preference_tile'),
                      leading: const Icon(
                        Icons.navigation_rounded,
                        color: Color(0xFF0284C7),
                      ),
                      title: const Text('Navegação automática (Waze / Maps)'),
                      subtitle: Text(AppServices.navigation.preferredApp.label),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _selectPreferredNavApp,
                    ),
                    const Divider(height: 1),
                    RegionSettingsTile(
                      userRole: 'motoboy',
                      onRegionChanged: (_) {
                        if (mounted) setState(() => _incomingOfferOrder = null);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: AppPalette.emerald,
                      ),
                      title: Text(
                        '${AppServices.region.current.payoutMethodLabel} para repasses',
                      ),
                      subtitle: Text(
                        _courierPixKey.isNotEmpty
                            ? _courierPixKey
                            : 'Toque para cadastrar ${AppServices.region.current.payoutMethodLabel}',
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: _editCourierPixKey,
                    ),
                    const Divider(height: 1),
                    Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile(
                        secondary: const Icon(
                          Icons.notifications_active_outlined,
                        ),
                        title: const Text('Som de novas corridas'),
                        value: AppServices.sound.enabled,
                        activeTrackColor: const Color(0xFFEA1D2C),
                        onChanged: (value) {
                          setState(() => AppServices.sound.enabled = value);
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.volume_up_outlined),
                      title: const Text('Testar som de alerta'),
                      trailing: const Icon(Icons.play_arrow_rounded),
                      onTap: () =>
                          AppServices.sound.playNewOrderAlert(force: true),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFEA1D2C),
                      ),
                      title: const Text(
                        'Sair da conta',
                        style: TextStyle(
                          color: Color(0xFFEA1D2C),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: _signOut,
                    ),
                  ],
                ),
                ),
              ),
              if (courierId != null) ...[
                const SizedBox(height: 14),
                StreamBuilder<List<PayoutModel>>(
                  stream: AppServices.firestore.streamUserPayouts(courierId),
                  builder: (context, pSnap) {
                    final payouts = (pSnap.data ?? const <PayoutModel>[])
                        .where((p) => p.countryCode == AppServices.region.code)
                        .toList();
                    return AppLiquidGlassSurface(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(16),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.account_balance_wallet_rounded,
                                  color: AppPalette.emerald,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppServices.region.current.payoutSectionTitle,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (payouts.isEmpty)
                              Text(
                                'Seus repasses PIX lançados pelo TrazAi Gestor aparecerão aqui.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppPalette.mutedOf(context),
                                ),
                              )
                            else
                              ...payouts
                                  .take(6)
                                  .map(
                                    (p) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        p.periodLabel.isNotEmpty
                                            ? p.periodLabel
                                            : 'Repasse TrazAi',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        AppServices.i18n.t(p.status == 'duplicado'
                                              ? 'payout_duplicate'
                                              : p.isPaid ? 'payout_paid' : 'payout_pending'),
                                        style: TextStyle(
                                          color: p.isPaid
                                              ? AppPalette.emerald
                                              : const Color(0xFFD97706),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      trailing: Text(
                                        _formatPrice(p.amount),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DeliveryCodeConfirmDialog extends StatefulWidget {
  const _DeliveryCodeConfirmDialog({
    required this.expectedCode,
    required this.customerName,
  });

  final String expectedCode;
  final String customerName;

  @override
  State<_DeliveryCodeConfirmDialog> createState() =>
      _DeliveryCodeConfirmDialogState();
}

class _DeliveryCodeConfirmDialogState
    extends State<_DeliveryCodeConfirmDialog> {
  final TextEditingController _controller = TextEditingController();
  final MotionShakeController _shakeController = MotionShakeController();
  String? _errorText;
  String? _proofImage;
  bool _isPickingPhoto = false;

  @override
  void dispose() {
    _controller.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _attachProofPhoto() async {
    if (_isPickingPhoto) return;
    setState(() => _isPickingPhoto = true);
    try {
      final dataUrl = await AppServices.images.pickImageAsDataUrl(
        source: AppImageSource.camera,
        maxWidth: 960,
        maxHeight: 960,
        imageQuality: 78,
        maxChars: 215000,
        storageScope: StorageUploadScope.deliveryProof,
        filePrefix: 'delivery_proof',
      );
      if (mounted && dataUrl != null) {
        setState(() => _proofImage = dataUrl);
      }
    } catch (_) {
      // Optional proof photo; ignore cancellation/error silently.
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  void _cancel() {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop();
  }

  void _confirm() {
    final entered = _controller.text.trim();
    if (entered.length != 4) {
      _shakeController.trigger();
      setState(() => _errorText = 'Digite os 4 dígitos do código do cliente.');
      return;
    }
    if (entered != widget.expectedCode) {
      _shakeController.trigger();
      setState(
        () => _errorText =
            'Código incorreto. Peça o código de confirmação ao cliente.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop((code: entered, proofImage: _proofImage));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirmar código de entrega'),
      content: SingleChildScrollView(
        child: MotionShake(
          controller: _shakeController,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Peça o código de 4 dígitos exibido no app de ${widget.customerName} para encerrar a corrida.',
                style: TextStyle(
                  fontSize: 13,
                  color: AppPalette.mutedOf(context),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('motoboy_delivery_code_input'),
                controller: _controller,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 4,
                autofocus: true,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 10,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: InputDecoration(
                  hintText: '0000',
                  counterText: '',
                  errorText: _errorText,
                  filled: true,
                  fillColor: AppPalette.subtleSurfaceOf(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppPalette.borderOf(context)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppPalette.borderOf(context)),
                  ),
                ),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                onSubmitted: (_) => _confirm(),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('motoboy_attach_proof_button'),
                onPressed: _isPickingPhoto ? null : _attachProofPhoto,
                icon: _isPickingPhoto
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _proofImage != null
                            ? Icons.check_circle_rounded
                            : Icons.photo_camera_outlined,
                        size: 18,
                      ),
                label: Text(
                  _proofImage != null
                      ? 'Foto comprovante anexada'
                      : 'Anexar foto da entrega (opcional)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _cancel, child: const Text('Cancelar')),
        FilledButton(
          key: const Key('motoboy_confirm_code_submit_button'),
          onPressed: _confirm,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF2E7D32),
          ),
          child: const Text('Validar e concluir'),
        ),
      ],
    );
  }
}

class _SwipeToAcceptSlider extends StatefulWidget {
  const _SwipeToAcceptSlider({
    super.key,
    required this.label,
    required this.onAccepted,
    this.height = 58,
  });

  final String label;
  final Future<void> Function() onAccepted;
  final double height;

  @override
  State<_SwipeToAcceptSlider> createState() => _SwipeToAcceptSliderState();
}

class _SwipeToAcceptSliderState extends State<_SwipeToAcceptSlider>
    with SingleTickerProviderStateMixin {
  static const double _thumbMargin = 4;
  static const double _acceptThreshold = 0.75;

  late final AnimationController _resetController;
  Animation<double>? _resetAnimation;
  double _dragPx = 0;
  double _maxSlide = 1;
  bool _submitting = false;
  bool _crossedThreshold = false;

  @override
  void initState() {
    super.initState();
    _resetController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addListener(() {
          final anim = _resetAnimation;
          if (anim != null && mounted) {
            setState(() => _dragPx = anim.value);
          }
        });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  double get _progress =>
      _maxSlide <= 0 ? 0.0 : (_dragPx / _maxSlide).clamp(0.0, 1.0);

  void _animateBackToStart() {
    _resetAnimation = Tween<double>(begin: _dragPx, end: 0).animate(
      CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic),
    );
    _resetController.forward(from: 0);
  }

  Future<void> _handleDragEnd(DragEndDetails details) async {
    if (_submitting) return;
    final velocity = details.primaryVelocity ?? 0;
    final acceptedBySwipe =
        _progress >= _acceptThreshold || (velocity > 600 && _progress >= 0.45);
    if (acceptedBySwipe) {
      HapticFeedback.heavyImpact();
      setState(() {
        _dragPx = _maxSlide;
        _submitting = true;
      });
      try {
        await widget.onAccepted();
      } finally {
        if (mounted) {
          setState(() {
            _submitting = false;
            _crossedThreshold = false;
          });
          _animateBackToStart();
        }
      }
    } else {
      _crossedThreshold = false;
      _animateBackToStart();
    }
  }

  @override
  Widget build(BuildContext context) {
    final thumbSize = widget.height - (_thumbMargin * 2);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 300.0;
        _maxSlide = (totalWidth - thumbSize - (_thumbMargin * 2)).clamp(
          1.0,
          double.infinity,
        );
        final clampedDrag = _dragPx.clamp(0.0, _maxSlide);
        final progress = (clampedDrag / _maxSlide).clamp(0.0, 1.0);
        final ready = progress >= _acceptThreshold;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            if (_submitting) return;
            _resetController.stop();
          },
          onHorizontalDragUpdate: (details) {
            if (_submitting) return;
            final next = (_dragPx + details.delta.dx).clamp(0.0, _maxSlide);
            final nowReady = (next / _maxSlide) >= _acceptThreshold;
            if (nowReady && !_crossedThreshold) {
              _crossedThreshold = true;
              HapticFeedback.selectionClick();
            } else if (!nowReady && _crossedThreshold) {
              _crossedThreshold = false;
            }
            setState(() => _dragPx = next);
          },
          onHorizontalDragEnd: _handleDragEnd,
          onHorizontalDragCancel: () {
            if (!_submitting) _animateBackToStart();
          },
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.height / 2),
              gradient: const LinearGradient(
                colors: [Color(0xFF14532D), Color(0xFF16A34A)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.height / 2),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: clampedDrag + thumbSize + (_thumbMargin * 2),
                    child: Container(
                      decoration: BoxDecoration(
                        color: ready
                            ? const Color(0xFF22C55E)
                            : const Color(0xFF15803D).withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(widget.height / 2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(left: thumbSize + 14, right: 42),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: _submitting
                          ? 0.0
                          : ready
                          ? 1.0
                          : (1.0 - (progress * 1.15)).clamp(0.15, 1.0),
                      child: Text(
                        ready ? 'Solte para aceitar!' : widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ),
                  if (!ready && !_submitting)
                    Positioned(
                      right: 12,
                      child: Opacity(
                        opacity: (1.0 - (progress * 1.4)).clamp(0.0, 1.0),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    left: _thumbMargin + clampedDrag,
                    top: _thumbMargin,
                    child: Container(
                      width: thumbSize,
                      height: thumbSize,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: _submitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Color(0xFF16A34A),
                                ),
                              )
                            : Icon(
                                ready
                                    ? Icons.check_rounded
                                    : Icons.two_wheeler_rounded,
                                color: const Color(0xFF15803D),
                                size: 24,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _IncomingDeliveryOfferOverlay extends StatefulWidget {
  const _IncomingDeliveryOfferOverlay({
    super.key,
    required this.order,
    required this.earning,
    required this.formatPrice,
    required this.onAccept,
    required this.onDismiss,
    required this.onTimeout,
  });

  final DeliveryOrder order;
  final double earning;
  final String Function(double) formatPrice;
  final Future<void> Function() onAccept;
  final VoidCallback onDismiss;
  final VoidCallback onTimeout;

  @override
  State<_IncomingDeliveryOfferOverlay> createState() =>
      _IncomingDeliveryOfferOverlayState();
}

class _IncomingDeliveryOfferOverlayState
    extends State<_IncomingDeliveryOfferOverlay> {
  static const int _totalSeconds = 45;
  int _secondsLeft = _totalSeconds;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        widget.onTimeout();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final progress = (_secondsLeft / _totalSeconds).clamp(0.0, 1.0);
    final timerColor = _secondsLeft <= 10
        ? const Color(0xFFEF4444)
        : _secondsLeft <= 20
        ? const Color(0xFFF59E0B)
        : const Color(0xFF4ADE80);

    return Material(
      key: const Key('motoboy_incoming_offer_overlay'),
      color: Colors.black.withValues(alpha: 0.62),
      child: SafeArea(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: MotionEntrance(
                offsetY: 28,
                child: AppLiquidGlassSurface(
                  useBackdropBlur: true,
                  blurSigma: 22,
                  borderRadius: 26,
                  tintColor: AppPalette.obsidian.withValues(alpha: 0.88),
                  accentBorderColor:
                      const Color(0xFF4ADE80).withValues(alpha: 0.38),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(25),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          backgroundColor: Colors.white12,
                          valueColor: AlwaysStoppedAnimation<Color>(timerColor),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: order.isExternalDispatch
                                              ? const Color(0xFFF97316)
                                                    .withValues(alpha: 0.2)
                                              : const Color(0xFF16A34A)
                                                    .withValues(alpha: 0.22),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons
                                                  .notifications_active_rounded,
                                              size: 14,
                                              color: order.isExternalDispatch
                                                  ? const Color(0xFFFB923C)
                                                  : const Color(0xFF4ADE80),
                                            ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                order.isExternalDispatch
                                                    ? 'ENTREGA AVULSA'
                                                    : 'NOVA ENTREGA',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color:
                                                      order.isExternalDispatch
                                                      ? const Color(0xFFFDBA74)
                                                      : const Color(0xFF4ADE80),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: timerColor.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${_secondsLeft}s',
                                      style: TextStyle(
                                        color: timerColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key(
                                      'motoboy_offer_dismiss_button',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Recusar corrida',
                                    onPressed: widget.onDismiss,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white60,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Ganho líquido',
                                          style: TextStyle(
                                            color: Colors.white60,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          widget.formatPrice(widget.earning),
                                          style: const TextStyle(
                                            color: Color(0xFF4ADE80),
                                            fontSize: 30,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -0.6,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.route_rounded,
                                          size: 16,
                                          color: Color(0xFF60A5FA),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          DeliveryPricingService.formatKm(
                                            order.distanceKm,
                                          ),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Icon(
                                          Icons.storefront_rounded,
                                          size: 18,
                                          color: Color(0xFFFB7185),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'RETIRADA',
                                                style: TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                              Text(
                                                order.restaurantName,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Divider(
                                        height: 1,
                                        color: Colors.white12,
                                      ),
                                    ),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Icon(
                                          Icons.location_on_rounded,
                                          size: 18,
                                          color: Color(0xFF4ADE80),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'ENTREGA • ${order.customerName.toUpperCase()}',
                                                style: const TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.6,
                                                ),
                                              ),
                                              Text(
                                                order.customerAddress,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 13.5,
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
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(
                                    order.paymentStatus == 'pendente_entrega'
                                        ? Icons.payments_rounded
                                        : Icons.verified_rounded,
                                    size: 15,
                                    color:
                                        order.paymentStatus ==
                                            'pendente_entrega'
                                        ? const Color(0xFFFBBF24)
                                        : const Color(0xFF4ADE80),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      order.paymentStatus == 'pendente_entrega'
                                          ? 'Cobrar na entrega: ${widget.formatPrice(order.total)} (${PaymentMethod.label(order.paymentMethod)})'
                                          : 'Pedido já pago (${PaymentMethod.label(order.paymentMethod)})',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            order.paymentStatus ==
                                                'pendente_entrega'
                                            ? const Color(0xFFFDE68A)
                                            : Colors.white70,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _SwipeToAcceptSlider(
                                key: const Key(
                                  'motoboy_notification_swipe_slider',
                                ),
                                height: 62,
                                label:
                                    'Arraste para aceitar • ${widget.formatPrice(widget.earning)}',
                                onAccepted: () async {
                                  _countdownTimer?.cancel();
                                  await widget.onAccept();
                                },
                              ),
                              const SizedBox(height: 8),
                              Center(
                                child: TextButton(
                                  onPressed: widget.onDismiss,
                                  child: const Text(
                                    'Recusar esta corrida',
                                    style: TextStyle(
                                      color: Colors.white54,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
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
            ),
          ),
        ),
      ),
    );
  }
}

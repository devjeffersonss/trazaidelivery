import 'dart:async';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/catalog_models.dart';
import 'models/delivery_address.dart';
import 'services/region_service.dart';
import 'order_receipt_page.dart';
import 'order_tracking_page.dart';
import 'services/app_services.dart';
import 'services/location_service.dart';
import 'services/firestore_service.dart';
import 'services/pricing_service.dart';
import 'services/routing_service.dart';
import 'theme/app_motion.dart';

/// Tela "Chamar Motoboy Avulso (Entrega Sob Demanda)" para o Estabelecimento.
/// Permite despachar vendas feitas por telefone, WhatsApp ou balcão usando a
/// frota de motoboys do TrazAi com cálculo por km, código de 4 dígitos,
/// rastreio ao vivo e nota térmica.
class DispatchMotoboyPage extends StatefulWidget {
  const DispatchMotoboyPage({
    super.key,
    required this.stores,
  });

  final List<RestaurantModel> stores;

  @override
  State<DispatchMotoboyPage> createState() => _DispatchMotoboyPageState();
}

class _DispatchMotoboyPageState extends State<DispatchMotoboyPage> {
  final _formKey = GlobalKey<FormState>();
  final _customerNameCtrl = TextEditingController();
  final _customerPhoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _packageCtrl = TextEditingController();
  final _valueCtrl = TextEditingController(text: '0,00');
  final _changeCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _shakeController = MotionShakeController();

  late RestaurantModel _selectedStore;
  StreamSubscription<PlatformConfig>? _configSub;
  PlatformConfig _platformConfig = DeliveryPricingService.currentConfig;
  String _paymentMode = 'ja_pago'; // ja_pago | dinheiro | cartao | pix_entrega
  double _distanceKm = 2.5;
  double? _destLat;
  double? _destLng;
  RouteResult? _roadRoute;
  bool _isGeocoding = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _selectedStore = widget.stores.first;
    _configSub = AppServices.firestore.streamPlatformConfig().listen((cfg) {
      DeliveryPricingService.currentConfig = cfg;
      if (mounted) setState(() => _platformConfig = cfg);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _configSub?.cancel();
    _customerNameCtrl.dispose();
    _customerPhoneCtrl.dispose();
    _addressCtrl.dispose();
    _packageCtrl.dispose();
    _valueCtrl.dispose();
    _changeCtrl.dispose();
    _notesCtrl.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  double get _declaredValue {
    final clean = _valueCtrl.text.trim().replaceAll(',', '.');
    return (double.tryParse(clean) ?? 0.0).clamp(0.0, 100000.0);
  }

  PricingBreakdown get _pricing => DeliveryPricingService.calculateBreakdown(
        subtotal: _declaredValue,
        distanceKm: _distanceKm,
        config: _platformConfig,
      );

  String _formatPrice(double value) => AppServices.region.formatPrice(value);

  void _clearPoint() {
    _destLat = _destLng = null;
    _roadRoute = null;
    _distanceKm = DeliveryPricingService.defaultDistanceKm;
  }

  Future<void> _locate({required bool gps}) async {
    final addr = _addressCtrl.text.trim();
    if (_isGeocoding || _isSubmitting || (!gps && addr.length < 5)) return;
    setState(() => _isGeocoding = true);
    try {
      final loc = gps
          ? await AppServices.location.getCurrentAddress()
          : await AppServices.location.resolveAddress(DeliveryAddress(
              region: AppRegion.fromCode(_selectedStore.countryCode),
              street: addr,
            ));
      if (!mounted) return;
      if (loc.details.region?.code != _selectedStore.countryCode ||
          (gps && loc.details.street.isEmpty)) {
        throw const LocationFailure('Confira o país e o endereço de entrega.');
      }

      RouteResult? computedRoute;
      double computedKm;
      if (_selectedStore.latitude != null && _selectedStore.longitude != null) {
        computedRoute = await AppServices.routing.calculateRoute(
          origin: LatLng(_selectedStore.latitude!, _selectedStore.longitude!),
          destination: LatLng(loc.latitude, loc.longitude),
        );
        computedKm = computedRoute.distanceKm;
      } else {
        computedKm = DeliveryPricingService.calculateDistanceKm(
          restaurantLat: _selectedStore.latitude,
          restaurantLng: _selectedStore.longitude,
          customerLat: loc.latitude,
          customerLng: loc.longitude,
        );
      }
      if (!mounted) return;

      setState(() {
        if (gps) _addressCtrl.text = loc.address;
        _destLat = loc.latitude;
        _destLng = loc.longitude;
        _roadRoute = computedRoute;
        _distanceKm = computedKm;
      });
      final routePrefix = (computedRoute?.isRealRoadRoute ?? false)
          ? 'Rota real de ${computedRoute!.formattedDistance} (${computedRoute.formattedEta})'
          : 'Distância estimada de ${DeliveryPricingService.formatKm(_distanceKm)}';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$routePrefix • ${loc.address}'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e is LocationFailure ? e.message : 'Não foi possível localizar o destino.'),
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _isGeocoding = false);
    }
  }

  String _mapPaymentMethod() {
    switch (_paymentMode) {
      case 'dinheiro':
        return PaymentMethod.cash;
      case 'cartao':
        return PaymentMethod.debitCard;
      default:
        return PaymentMethod.pix;
    }
  }

  String _mapPaymentStatus() {
    return _paymentMode == 'ja_pago' ? 'pago' : 'pendente_entrega';
  }

  String _mapPaymentDetails() {
    switch (_paymentMode) {
      case 'ja_pago':
        return 'Venda externa • Já pago pelo cliente';
      case 'dinheiro':
        final troco = _changeCtrl.text.trim();
        return troco.isEmpty
            ? 'Cobrar na entrega (Dinheiro • sem troco)'
            : 'Cobrar na entrega (Dinheiro • troco p/ ${AppServices.region.currencySymbol} $troco)';
      case 'cartao':
        return 'Cobrar na entrega (Maquininha / Cartão)';
      case 'pix_entrega':
        return 'Cobrar na entrega (PIX)';
      default:
        return 'Venda externa';
    }
  }

  Future<void> _submitDispatch() async {
    if (_isSubmitting || _isGeocoding) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() => _isSubmitting = true);
    try {
      final pricing = _pricing;
      final pkgDesc = _packageCtrl.text.trim().isEmpty
          ? 'Entrega avulsa (${_selectedStore.name})'
          : _packageCtrl.text.trim();

      final orderDraft = DeliveryOrder(
        id: '',
        customerId: user.uid,
        customerName: _customerNameCtrl.text.trim(),
        customerAddress: _addressCtrl.text.trim(),
        customerPhone: _customerPhoneCtrl.text.trim(),
        isExternalDispatch: true,
        restaurantId: _selectedStore.id,
        restaurantName: _selectedStore.name,
        restaurantOwnerId: user.uid,
        items: [
          OrderLineItem(
            dishId: 'external-dispatch',
            name: pkgDesc,
            restaurantName: _selectedStore.name,
            unitPrice: pricing.subtotal,
            quantity: 1,
          ),
        ],
        subtotal: pricing.subtotal,
        deliveryFee: pricing.deliveryFee,
        discount: 0,
        total: pricing.customerTotal,
        distanceKm: pricing.distanceKm,
        customerPlatformFee: pricing.customerPlatformFee,
        restaurantPlatformFee: pricing.restaurantPlatformFee,
        courierPlatformFee: pricing.courierPlatformFee,
        platformTotalRevenue: pricing.platformTotalRevenue,
        restaurantNetPayout: pricing.restaurantNetPayout,
        courierNetPayout: pricing.courierNetPayout,
        paymentMethod: _mapPaymentMethod(),
        paymentStatus: _mapPaymentStatus(),
        paymentDetails: _mapPaymentDetails(),
        notes: _notesCtrl.text.trim(),
        countryCode: _selectedStore.countryCode,
        status: OrderStatus.readyForDelivery,
        destinationLat: _destLat,
        destinationLng: _destLng,
        createdAt: DateTime.now(),
      );

      final result =
          await AppServices.firestore.createExternalDispatchOrder(orderDraft);
      if (!mounted) return;

      final createdOrder = DeliveryOrder(
        id: result.orderId,
        customerId: orderDraft.customerId,
        customerName: orderDraft.customerName,
        customerAddress: orderDraft.customerAddress,
        customerPhone: orderDraft.customerPhone,
        isExternalDispatch: true,
        restaurantId: orderDraft.restaurantId,
        restaurantName: orderDraft.restaurantName,
        restaurantOwnerId: orderDraft.restaurantOwnerId,
        items: orderDraft.items,
        subtotal: orderDraft.subtotal,
        deliveryFee: orderDraft.deliveryFee,
        discount: 0,
        total: orderDraft.total,
        distanceKm: orderDraft.distanceKm,
        customerPlatformFee: orderDraft.customerPlatformFee,
        restaurantPlatformFee: orderDraft.restaurantPlatformFee,
        courierPlatformFee: orderDraft.courierPlatformFee,
        platformTotalRevenue: orderDraft.platformTotalRevenue,
        restaurantNetPayout: orderDraft.restaurantNetPayout,
        courierNetPayout: orderDraft.courierNetPayout,
        paymentMethod: orderDraft.paymentMethod,
        paymentStatus: orderDraft.paymentStatus,
        paymentDetails: orderDraft.paymentDetails,
        notes: orderDraft.notes,
        status: OrderStatus.readyForDelivery,
        deliveryCode: result.deliveryCode,
        countryCode: orderDraft.countryCode,
        destinationLat: orderDraft.destinationLat,
        destinationLng: orderDraft.destinationLng,
        createdAt: orderDraft.createdAt,
      );

      await _showDispatchConfirmedDialog(createdOrder, result.deliveryCode);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      _shakeController.trigger();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível chamar o motoboy. Verifique se seu estabelecimento está aprovado.',
          ),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _shareCodeOnWhatsApp(DeliveryOrder order, String code) async {
    final digits = (order.customerPhone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    final phone = digits.length >= 10
        ? (digits.startsWith('55') || digits.startsWith('351')
            ? digits
            : (digits.length == 9 && digits.startsWith('9')
                ? '351$digits'
                : '55$digits'))
        : '';
    final msg = Uri.encodeComponent(
      'Olá ${order.customerName}! Seu pedido de ${order.restaurantName} já está chamando um motoboy pelo TrazAi. '
      'Informe o código *$code* ao entregador na chegada!',
    );
    final url = phone.isNotEmpty
        ? Uri.parse('https://wa.me/$phone?text=$msg')
        : Uri.parse('https://wa.me/?text=$msg');
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: 'Código de entrega TrazAi: $code'));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Código copiado para a área de transferência!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showDispatchConfirmedDialog(
    DeliveryOrder order,
    String code,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          icon: const Icon(
            Icons.delivery_dining_rounded,
            color: AppPalette.emerald,
            size: 46,
          ),
          title: const Text(
            'Motoboy solicitado!',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'A entrega avulsa já está visível para os motoboys disponíveis. Envie este código de 4 dígitos ao cliente:',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, height: 1.4),
              ),
              const SizedBox(height: 14),
              Container(
                key: const Key('dispatch_confirmed_code_box'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.selectedChipOf(dialogContext),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppPalette.crimson.withValues(alpha: 0.38),
                  ),
                ),
                child: Text(
                  code,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6,
                    color: AppPalette.isDark(dialogContext)
                        ? const Color(0xFFFF6873)
                        : AppPalette.crimson,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _shareCodeOnWhatsApp(order, code),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                  ),
                  icon: const Icon(Icons.share_rounded),
                  label: const Text('Enviar código no WhatsApp'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OrderTrackingPage(
                              orderId: order.id,
                              viewerRole: 'restaurante',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Mapa'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OrderReceiptPage(
                              order: order,
                              isRestaurant: true,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.print_rounded, size: 18),
                      label: const Text('Nota'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Concluir'),
            ),
          ],
        );
      },
    );
  }

  InputDecoration _inputDeco(
    BuildContext context,
    String label,
    IconData icon, {
    String? hint,
  }) {
    final borderColor = AppPalette.borderOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: AppPalette.mutedOf(context)),
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppPalette.crimson, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final crimsonText = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;
    final emeraldText = isDark ? const Color(0xFF4ADE80) : AppPalette.emerald;
    final pricing = _pricing;

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(
        title: const Text('Chamar Motoboy Avulso'),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: MotionEntrance(
                    offsetY: 14,
                    child: MotionShake(
                      controller: _shakeController,
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                gradient: const LinearGradient(
                                  colors: [
                                    AppPalette.obsidian,
                                    Color(0xFF280D13),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.two_wheeler_rounded,
                                    color: Color(0xFFFF6B76),
                                    size: 34,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Entrega Sob Demanda TrazAi',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Chame um motoboy para vendas por telefone, WhatsApp ou balcão.',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: surface,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (widget.stores.length > 1) ...[
                                    DropdownButtonFormField<String>(
                                      initialValue: _selectedStore.id,
                                      decoration: _inputDeco(
                                        context,
                                        'Estabelecimento de coleta',
                                        Icons.storefront_rounded,
                                      ),
                                      items: widget.stores
                                          .map(
                                            (s) => DropdownMenuItem(
                                              value: s.id,
                                              child: Text(s.name),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: _isGeocoding || _isSubmitting
                                          ? null
                                          : (id) {
                                              if (id == null) return;
                                              setState(() {
                                                _clearPoint();
                                                _selectedStore = widget.stores
                                                    .firstWhere(
                                                      (s) => s.id == id,
                                                    );
                                              });
                                            },
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                  TextFormField(
                                    key: const Key(
                                      'dispatch_customer_name_field',
                                    ),
                                    controller: _customerNameCtrl,
                                    decoration: _inputDeco(
                                      context,
                                      'Nome do cliente',
                                      Icons.person_outline_rounded,
                                      hint: 'Ex.: Carlos Oliveira',
                                    ),
                                    validator: (v) =>
                                        (v?.trim().length ?? 0) < 2
                                            ? 'Informe o nome do cliente'
                                            : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const Key(
                                      'dispatch_customer_phone_field',
                                    ),
                                    controller: _customerPhoneCtrl,
                                    keyboardType: TextInputType.phone,
                                    decoration: _inputDeco(
                                      context,
                                      'WhatsApp / Telefone do cliente',
                                      Icons.phone_outlined,
                                      hint: 'Ex.: (61) 99999-0000',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const Key('dispatch_address_field'),
                                    controller: _addressCtrl,
                                    readOnly: _isGeocoding || _isSubmitting,
                                    onChanged: (_) {
                                      if (_destLat != null) {
                                        setState(_clearPoint);
                                      }
                                    },
                                    decoration: _inputDeco(
                                      context,
                                      'Endereço completo de entrega',
                                      Icons.location_on_outlined,
                                      hint: 'Rua, número, bairro, complemento',
                                    ).copyWith(
                                      suffixIcon: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip:
                                                'Calcular distância pelo endereço',
                                            onPressed: () =>
                                                _locate(gps: false),
                                            icon: _isGeocoding
                                                ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.search_rounded,
                                                    color: AppPalette.crimson,
                                                  ),
                                          ),
                                          IconButton(
                                            tooltip: 'Usar GPS atual',
                                            onPressed: () => _locate(gps: true),
                                            icon: const Icon(
                                              Icons.my_location_rounded,
                                              color: AppPalette.crimson,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    validator: (v) =>
                                        (v?.trim().length ?? 0) < 5
                                            ? 'Informe o endereço de entrega'
                                            : null,
                                  ),
                                  const SizedBox(height: 14),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          (_roadRoute?.isRealRoadRoute ?? false)
                                              ? 'Rota real pelas ruas (${_roadRoute!.formattedEta})'
                                              : 'Distância estimada da corrida',
                                          key: const Key(
                                            'dispatch_route_label',
                                          ),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: ink,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        DeliveryPricingService.formatKm(
                                          _distanceKm,
                                        ),
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: crimsonText,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Slider(
                                    value: _distanceKm.clamp(1.0, 25.0),
                                    min: 1.0,
                                    max: 25.0,
                                    divisions: 48,
                                    activeColor: AppPalette.crimson,
                                    onChanged: (v) => setState(() {
                                      _distanceKm = v;
                                      _roadRoute = null;
                                    }),
                                  ),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    key: const Key('dispatch_package_field'),
                                    controller: _packageCtrl,
                                    decoration: _inputDeco(
                                      context,
                                      'Descrição do pacote / itens',
                                      Icons.inventory_2_outlined,
                                      hint:
                                          'Ex.: 1 sacola de remédios / 2 caixas',
                                    ),
                                    validator: (v) =>
                                        (v?.trim().length ?? 0) < 2
                                            ? 'Descreva o que será entregue'
                                            : null,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _valueCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    onChanged: (_) => setState(() {}),
                                    decoration: _inputDeco(
                                      context,
                                      'Valor da venda (${AppServices.region.currencySymbol} • opcional)',
                                      Icons.attach_money_rounded,
                                      hint: '0,00',
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    'Pagamento da venda externa',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: ink,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final opt in const [
                                        ('ja_pago', 'Já pago'),
                                        ('dinheiro', 'Cobrar Dinheiro'),
                                        ('cartao', 'Cobrar Cartão'),
                                        ('pix_entrega', 'Cobrar PIX'),
                                      ])
                                        ChoiceChip(
                                          label: Text(
                                            opt.$2,
                                            style: TextStyle(
                                              fontWeight:
                                                  _paymentMode == opt.$1
                                                      ? FontWeight.w800
                                                      : FontWeight.w600,
                                              color: _paymentMode == opt.$1
                                                  ? crimsonText
                                                  : ink,
                                            ),
                                          ),
                                          selected: _paymentMode == opt.$1,
                                          backgroundColor: subtle,
                                          selectedColor:
                                              AppPalette.selectedChipOf(
                                            context,
                                          ),
                                          side: BorderSide(
                                            color: _paymentMode == opt.$1
                                                ? AppPalette.crimson
                                                    .withValues(alpha: 0.45)
                                                : border,
                                          ),
                                          onSelected: (_) => setState(
                                            () => _paymentMode = opt.$1,
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (_paymentMode == 'dinheiro') ...[
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _changeCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      decoration: _inputDeco(
                                        context,
                                        'Troco para quanto? (opcional)',
                                        Icons.payments_outlined,
                                        hint: 'Ex.: 100,00',
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _notesCtrl,
                                    maxLines: 2,
                                    decoration: _inputDeco(
                                      context,
                                      'Observações para o motoboy (opcional)',
                                      Icons.note_alt_outlined,
                                      hint:
                                          'Ex.: Interfone 204, entregar na portaria',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: surface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: border),
                              ),
                              child: Column(
                                children: [
                                  _summaryRow(
                                    context,
                                    'Corrida por km (${DeliveryPricingService.formatKm(pricing.distanceKm)})',
                                    _formatPrice(pricing.deliveryFee),
                                  ),
                                  const SizedBox(height: 8),
                                  _summaryRow(
                                    context,
                                    'Ganho líquido do motoboy',
                                    _formatPrice(pricing.courierNetPayout),
                                    color: emeraldText,
                                  ),
                                  const SizedBox(height: 8),
                                  _summaryRow(
                                    context,
                                    'Taxa da plataforma TrazAi',
                                    _formatPrice(pricing.platformTotalRevenue),
                                  ),
                                  const Divider(height: 20),
                                  _summaryRow(
                                    context,
                                    'Total estimado',
                                    _formatPrice(pricing.customerTotal),
                                    bold: true,
                                    color: crimsonText,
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
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: surface,
                border: Border(top: BorderSide(color: border)),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 12,
                          offset: const Offset(0, -4),
                        ),
                      ],
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 520;
                      final button = SizedBox(
                        width: isWide ? null : double.infinity,
                        height: 52,
                        child: MotionPressScale(
                          child: FilledButton.icon(
                            key: const Key('dispatch_submit_button'),
                            onPressed: _isSubmitting ? null : _submitDispatch,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppPalette.crimson,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.delivery_dining_rounded),
                            label: Text(
                              'Chamar Motoboy • ${_formatPrice(pricing.deliveryFee)}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      );
                      return isWide
                          ? Align(
                              alignment: Alignment.centerRight,
                              child: button,
                            )
                          : button;
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(
    BuildContext context,
    String label,
    String value, {
    bool bold = false,
    Color? color,
  }) {
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: bold ? 14.5 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: bold ? ink : muted,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 16 : 13.5,
            fontWeight: FontWeight.w800,
            color: color ?? ink,
          ),
        ),
      ],
    );
  }
}

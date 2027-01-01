import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'order_feedback_page.dart';
import 'order_receipt_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/routing_service.dart';
import 'support_page.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';
import 'widgets/trazai_map_layer.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';

class OrderTrackingPage extends StatefulWidget {
  const OrderTrackingPage({
    super.key,
    required this.orderId,
    this.viewerRole = 'cliente',
  });

  final String orderId;
  final String viewerRole;

  @override
  State<OrderTrackingPage> createState() => _OrderTrackingPageState();
}

class _OrderTrackingPageState extends State<OrderTrackingPage> {
  bool _isCancelling = false;
  bool _autoPromptedFeedback = false;
  String? _lastObservedStatus;
  final _liveMap = MapController();
  bool _mapMovedByUser = false;
  RouteResult? _liveRoute;
  String? _lastRouteKey;
  LatLng? _storePoint;
  String? _loadedStoreId;

  Future<void> _ensureStorePoint(String restaurantId) async {
    if (_loadedStoreId == restaurantId || restaurantId.isEmpty) return;
    _loadedStoreId = restaurantId;
    try {
      final list = await AppServices.firestore.streamAllRestaurants().first;
      final match = list.where((r) => r.id == restaurantId).firstOrNull;
      if (!mounted) return;
      if (match?.latitude != null &&
          match?.longitude != null &&
          match!.latitude!.abs() <= 90 &&
          match.longitude!.abs() <= 180) {
        setState(() {
          _storePoint = LatLng(match.latitude!, match.longitude!);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _liveMap.dispose();
    super.dispose();
  }

  String _routeGridKey(LatLng a, LatLng b) {
    String q(double v) => (v * 1600).round().toString(); // ~60m grid
    return '${q(a.latitude)},${q(a.longitude)}->${q(b.latitude)},${q(b.longitude)}';
  }

  Future<void> _refreshLiveRoute(
    LatLng courierPoint,
    LatLng destinationPoint,
    String routeKey,
  ) async {
    final route = await AppServices.routing.calculateRoute(
      origin: courierPoint,
      destination: destinationPoint,
    );
    if (!mounted || _lastRouteKey != routeKey) return;
    setState(() => _liveRoute = route);
  }

  Future<void> _openFeedbackPage(DeliveryOrder order) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => OrderFeedbackPage(order: order)),
    );
  }

  String _formatPrice(double value) {
    return AppServices.region.formatPrice(value);
  }

  Future<void> _cancelOrder(DeliveryOrder order) async {
    if (_isCancelling) return;
    setState(() => _isCancelling = true);
    try {
      await AppServices.firestore.cancelOrderByCustomer(
        order.id,
        currentPaymentStatus: order.paymentStatus,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pedido cancelado com sucesso.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível cancelar o pedido.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  void _openChat(DeliveryOrder order, {String channel = 'loja'}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => AppLiquidGlassSheet(
        borderRadius: 24,
        child: OrderChatSheet(
          order: order,
          senderRole: widget.viewerRole,
          channel: channel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = AppServices.i18n;
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);
    final accentColor = AppPalette.crimsonTextOf(context);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(title: Text(i18n.t('track_order'))),
      body: StreamBuilder<DeliveryOrder?>(
        stream: AppServices.firestore.streamOrder(widget.orderId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: AppPalette.crimson),
            );
          }

          final order = snapshot.data;
          if (order == null) {
            return Center(
              child: Text(
                'Pedido não encontrado.',
                style: TextStyle(color: mutedColor, fontSize: 14),
              ),
            );
          }

          if (_lastObservedStatus != null &&
              _lastObservedStatus != order.status &&
              widget.viewerRole == 'cliente') {
            AppServices.sound.playStatusUpdateAlert();
            if (order.status == OrderStatus.delivered &&
                !order.isRated &&
                !_autoPromptedFeedback) {
              _autoPromptedFeedback = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _openFeedbackPage(order);
              });
            }
          }
          _lastObservedStatus = order.status;

          final stepIndex = OrderStatus.stepIndex(order.status);
          final isCancelledOrRejected =
              order.status == OrderStatus.cancelled ||
              order.status == OrderStatus.rejected;
          final isDelivered = order.status == OrderStatus.delivered;
          final showCustomerCode =
              widget.viewerRole == 'cliente' &&
              order.hasDeliveryCode &&
              (order.status == OrderStatus.accepted ||
                  order.status == OrderStatus.preparing ||
                  order.status == OrderStatus.readyForDelivery ||
                  order.status == OrderStatus.onTheWay);

          final statusBadgeBg = isCancelledOrRejected
              ? AppPalette.subtleSurfaceOf(context)
              : isDelivered
              ? AppPalette.selectedChipOf(
                  context,
                  light: AppPalette.emeraldSoft,
                  dark: const Color(0xFF143A26),
                )
              : AppPalette.selectedChipOf(context);
          final statusBadgeFg = isCancelledOrRejected
              ? mutedColor
              : isDelivered
              ? (isDark ? const Color(0xFF4ADE80) : AppPalette.emerald)
              : accentColor;

          final statusCard = AppLiquidGlassSurface(
            borderRadius: 20,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        order.restaurantName,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: inkColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBadgeBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        i18n.orderStatusLabel(
                          order.status,
                          OrderStatus.label(order.status),
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: statusBadgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (isCancelledOrRejected)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppPalette.selectedChipOf(
                        context,
                        light: const Color(0xFFFFF3E0),
                        dark: const Color(0xFF2D1A12),
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF7C2D12)
                            : const Color(0xFFFED7AA),
                      ),
                    ),
                    child: Text(
                      order.status == OrderStatus.rejected
                          ? 'Pedido recusado pelo estabelecimento.${(order.rejectionReason?.isNotEmpty ?? false) ? '\nMotivo: ${order.rejectionReason}' : ''}'
                          : 'Este pedido foi cancelado.',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFFFDBA74)
                            : const Color(0xFFBF360C),
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                  )
                else
                  _buildTimeline(stepIndex),
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (OrderStatus.isActive(order.status)) ...[
                      Expanded(
                        child: FilledButton.tonalIcon(
                          key: const Key('tracking_chat_button'),
                          onPressed: () => _openChat(order),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.selectedChipOf(context),
                            foregroundColor: accentColor,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                          ),
                          label: Text(
                            widget.viewerRole == 'restaurante'
                                ? i18n.t('chat_customer')
                                : i18n.t('chat_store'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ] else if (widget.viewerRole == 'cliente') ...[
                      Expanded(
                        child: FilledButton.tonalIcon(
                          key: const Key('tracking_sac_help_button'),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SupportPage(
                                  userRole: 'cliente',
                                  initialOrderId: order.id,
                                  initialOrderLabel: order.restaurantName,
                                ),
                              ),
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.selectedChipOf(
                              context,
                              light: const Color(0xFFE3F2FD),
                              dark: const Color(0xFF172554),
                            ),
                            foregroundColor: isDark
                                ? const Color(0xFF93C5FD)
                                : const Color(0xFF1565C0),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.support_agent_rounded,
                            size: 18,
                          ),
                          label: Text(
                            i18n.t('help_order'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('tracking_open_receipt_button'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => OrderReceiptPage(
                                order: order,
                                isRestaurant:
                                    widget.viewerRole == 'restaurante',
                              ),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accentColor,
                          side: BorderSide(
                            color: isDark
                                ? accentColor.withValues(alpha: 0.65)
                                : AppPalette.crimson,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.receipt_long_rounded, size: 18),
                        label: Text(
                          i18n.t('view_receipt'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.viewerRole == 'cliente' &&
                    order.status == OrderStatus.onTheWay &&
                    order.hasCourier) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      key: const Key('tracking_chat_courier_button'),
                      onPressed: () => _openChat(order, channel: 'motoboy'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.selectedChipOf(
                          context,
                          light: const Color(0xFFECFDF5),
                          dark: const Color(0xFF143A26),
                        ),
                        foregroundColor: isDark
                            ? const Color(0xFF4ADE80)
                            : const Color(0xFF15803D),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.two_wheeler_rounded, size: 18),
                      label: Text(
                        '${AppServices.i18n.t('chat_courier')} (${order.courierName ?? 'Parceiro'})',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );

          final scheduledBadge = order.isScheduled
              ? Container(
                  key: const Key('tracking_scheduled_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppPalette.selectedChipOf(
                      context,
                      light: const Color(0xFFFFFBEB),
                      dark: const Color(0xFF2B2112),
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF78350F)
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        color: isDark
                            ? const Color(0xFFFBBF24)
                            : const Color(0xFFD97706),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Entrega agendada: ${(order.scheduledWindow?.isNotEmpty ?? false) ? order.scheduledWindow! : 'horário programado'}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            color: isDark
                                ? const Color(0xFFFDE68A)
                                : const Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : null;

          final deliveryProofCard = order.hasDeliveryProof
              ? AppLiquidGlassSurface(
                  key: const Key('tracking_delivery_proof_card'),
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  accentBorderColor: isDark
                      ? const Color(0xFF166534)
                      : const Color(0xFFBBF7D0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            color: isDark
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFF15803D),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppServices.i18n.t('delivery_proof'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: inkColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: AppImage(
                          imageUrl: order.deliveryProofImage,
                          width: double.infinity,
                          height: 190,
                          fit: BoxFit.cover,
                          fallback: Container(
                            height: 120,
                            color: AppPalette.subtleSurfaceOf(context),
                            child: Center(
                              child: Icon(
                                Icons.photo_camera_back_rounded,
                                size: 38,
                                color: mutedColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : null;

          final detailsCard = AppLiquidGlassSurface(
            borderRadius: 20,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i18n.t('order_details'),
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: inkColor,
                  ),
                ),
                const SizedBox(height: 12),
                ...order.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.quantity}x ',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            item.displayName,
                            style: TextStyle(
                              color: inkColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatPrice(item.unitPrice * item.quantity),
                          style: TextStyle(
                            color: inkColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (order.notes.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppPalette.subtleSurfaceOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Obs.: ${order.notes}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: mutedColor,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
                Divider(height: 24, color: borderColor),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 17,
                      color: mutedColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        order.customerAddress,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: mutedColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.payments_outlined, size: 17, color: mutedColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${order.paymentDetails} (${PaymentMethod.statusLabel(order.paymentStatus)})',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: mutedColor,
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(height: 24, color: borderColor),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: inkColor,
                      ),
                    ),
                    Text(
                      _formatPrice(order.total),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );

          final cancelButton =
              (widget.viewerRole == 'cliente' &&
                  order.status == OrderStatus.waitingRestaurant)
              ? OutlinedButton(
                  onPressed: _isCancelling ? null : () => _cancelOrder(order),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFFC62828),
                    side: BorderSide(
                      color: isDark
                          ? const Color(0xFFEF4444).withValues(alpha: 0.75)
                          : const Color(0xFFC62828),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _isCancelling
                        ? i18n.t('cancelling')
                        : i18n.t('cancel_order'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                )
              : null;

          final showLiveMap =
              order.hasCourier && order.status == OrderStatus.onTheWay;
          final showRating =
              widget.viewerRole == 'cliente' &&
              order.status == OrderStatus.delivered;

          return LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 860;
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 24 : 16,
                  vertical: 20,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: isDesktop
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 11,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (showLiveMap) ...[
                                      _buildLiveMotoboyMapCard(order),
                                      const SizedBox(height: 16),
                                    ],
                                    if (showCustomerCode) ...[
                                      _buildDeliveryCodeCard(
                                        order.deliveryCode!,
                                      ),
                                      const SizedBox(height: 16),
                                    ],
                                    if (scheduledBadge != null) ...[
                                      scheduledBadge,
                                      const SizedBox(height: 16),
                                    ],
                                    statusCard,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 8,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (deliveryProofCard != null) ...[
                                      deliveryProofCard,
                                      const SizedBox(height: 16),
                                    ],
                                    if (showRating) ...[
                                      _buildRatingCard(order),
                                      const SizedBox(height: 16),
                                    ],
                                    detailsCard,
                                    if (cancelButton != null) ...[
                                      const SizedBox(height: 16),
                                      cancelButton,
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (showLiveMap) ...[
                                _buildLiveMotoboyMapCard(order),
                                const SizedBox(height: 14),
                              ],
                              if (showCustomerCode) ...[
                                _buildDeliveryCodeCard(order.deliveryCode!),
                                const SizedBox(height: 14),
                              ],
                              if (scheduledBadge != null) ...[
                                scheduledBadge,
                                const SizedBox(height: 14),
                              ],
                              statusCard,
                              const SizedBox(height: 14),
                              if (deliveryProofCard != null) ...[
                                deliveryProofCard,
                                const SizedBox(height: 14),
                              ],
                              if (showRating) ...[
                                _buildRatingCard(order),
                                const SizedBox(height: 14),
                              ],
                              detailsCard,
                              if (cancelButton != null) ...[
                                const SizedBox(height: 16),
                                cancelButton,
                              ],
                            ],
                          ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDeliveryCodeCard(String code) {
    final digits = code.split('');
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final accentColor = AppPalette.crimsonTextOf(context);

    return MotionEntrance(
      offsetY: 12,
      child: Interactive3DTiltCard(
        maxTilt: 0.045,
        borderRadius: 22,
        child: AppLiquidGlassSurface(
          key: const Key('customer_delivery_code_card'),
          highlighted: true,
          borderRadius: 22,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppPalette.selectedChipOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.verified_user_rounded,
                      color: accentColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      AppServices.i18n.t('delivery_code_title'),
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: inkColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: digits
                    .map(
                      (d) => Container(
                        width: 52,
                        height: 60,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppPalette.selectedChipOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppPalette.crimson.withValues(
                              alpha: isDark ? 0.65 : 0.55,
                            ),
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          d,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: isDark
                                ? const Color(0xFFFF8A93)
                                : AppPalette.crimson,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Text(
                AppServices.i18n.t('delivery_code_hint'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  CameraFit _trackingBounds(
    LatLng courier,
    LatLng destination, [
    LatLng? store,
  ]) =>
      CameraFit.coordinates(
        coordinates: [
          ?store,
          courier,
          destination,
        ],
        padding: const EdgeInsets.fromLTRB(42, 56, 48, 42),
        maxZoom: 16,
      );

  List<Widget> _buildTrackingOverlays({
    required LatLng courierPoint,
    required LatLng? destinationPoint,
    required LatLng? storePoint,
    required List<LatLng> polylinePoints,
  }) {
    return [
      if (destinationPoint != null && polylinePoints.length >= 2)
        PolylineLayer(
          polylines: [
            Polyline(
              points: polylinePoints,
              pattern: _liveRoute?.isRealRoadRoute == true
                  ? const StrokePattern.solid()
                  : StrokePattern.dashed(segments: [8, 8]),
              strokeWidth: 7.5,
              color: Colors.white,
            ),
            Polyline(
              points: polylinePoints,
              pattern: _liveRoute?.isRealRoadRoute == true
                  ? const StrokePattern.solid()
                  : StrokePattern.dashed(segments: [8, 8]),
              strokeWidth: 4.5,
              color: AppPalette.crimson,
            ),
          ],
        ),
      MarkerLayer(
        markers: [
          if (storePoint != null)
            Marker(
              point: storePoint,
              width: 38,
              height: 38,
              child: Tooltip(
                message: 'Estabelecimento de origem',
                child: Container(
                  decoration: BoxDecoration(
                    color: AppPalette.obsidian,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.25),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    color: Color(0xFFFF6873),
                    size: 19,
                  ),
                ),
              ),
            ),
          if (destinationPoint != null)
            Marker(
              point: destinationPoint,
              width: 40,
              height: 40,
              child: Tooltip(
                message: 'Endereço de entrega',
                child: Container(
                  decoration: BoxDecoration(
                    color: AppPalette.emerald,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.home_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          Marker(
            point: courierPoint,
            width: 52,
            height: 52,
            child: const TrazAiPulsingMapMarker(
              color: AppPalette.crimson,
              icon: Icons.two_wheeler_rounded,
              size: 50,
              iconSize: 21,
            ),
          ),
        ],
      ),
    ];
  }

  Future<void> _openExpandedTrackingMap({
    required DeliveryOrder order,
    required LatLng courierPoint,
    required LatLng? destinationPoint,
    required List<LatLng> polylinePoints,
  }) async {
    final fullCtrl = MapController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (sheetCtx) => SizedBox(
        height: MediaQuery.sizeOf(sheetCtx).height * 0.82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.two_wheeler_rounded,
                    color: AppPalette.crimson,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.courierName?.isNotEmpty == true
                              ? '${order.courierName} • Em rota'
                              : 'Mapa ao vivo da entrega',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.inkOf(sheetCtx),
                          ),
                        ),
                        if (_liveRoute != null)
                          Text(
                            'Chega em ${_liveRoute!.formattedEta} • ${_liveRoute!.formattedDistance}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppPalette.mutedOf(sheetCtx),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    onPressed: () => Navigator.pop(sheetCtx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    children: [
                      FlutterMap(
                        mapController: fullCtrl,
                        options: MapOptions(
                          initialCenter: courierPoint,
                          initialZoom: 15,
                          initialCameraFit: destinationPoint == null
                              ? null
                              : _trackingBounds(
                                  courierPoint,
                                  destinationPoint,
                                  _storePoint,
                                ),
                        ),
                        children: [
                          TrazAiMapLayer(
                            overlays: _buildTrackingOverlays(
                              courierPoint: courierPoint,
                              destinationPoint: destinationPoint,
                              storePoint: _storePoint,
                              polylinePoints: polylinePoints,
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: TrazAiMapControlBar(
                          onRecenter: () {
                            if (destinationPoint != null) {
                              fullCtrl.fitCamera(
                                _trackingBounds(
                                  courierPoint,
                                  destinationPoint,
                                  _storePoint,
                                ),
                              );
                            } else {
                              fullCtrl.move(courierPoint, 15);
                            }
                          },
                          onZoomIn: () => fullCtrl.move(
                            fullCtrl.camera.center,
                            (fullCtrl.camera.zoom + 1).clamp(3, 19),
                          ),
                          onZoomOut: () => fullCtrl.move(
                            fullCtrl.camera.center,
                            (fullCtrl.camera.zoom - 1).clamp(3, 19),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    fullCtrl.dispose();
  }

  Widget _buildLiveMotoboyMapCard(DeliveryOrder order) {
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final accentColor = AppPalette.crimsonTextOf(context);
    final emeraldFg = isDark ? const Color(0xFF4ADE80) : AppPalette.emerald;

    if (!order.hasCourierLocation ||
        !(order.courierLat!.abs() <= 90 && order.courierLng!.abs() <= 180)) {
      return AppLiquidGlassSurface(
        borderRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.gps_not_fixed_rounded, color: mutedColor),
          title: Text(
            'Aguardando a localização do entregador',
            style: TextStyle(
              color: inkColor,
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      );
    }
    if (_loadedStoreId != order.restaurantId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureStorePoint(order.restaurantId);
      });
    }

    final courierPoint = LatLng(order.courierLat!, order.courierLng!);
    final destinationPoint =
        order.destinationLat != null &&
            order.destinationLng != null &&
            order.destinationLat!.abs() <= 90 &&
            order.destinationLng!.abs() <= 180
        ? LatLng(order.destinationLat!, order.destinationLng!)
        : null;

    if (destinationPoint != null) {
      final routeKey = _routeGridKey(courierPoint, destinationPoint);
      if (_lastRouteKey != routeKey) {
        _lastRouteKey = routeKey;
        _liveRoute = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _lastRouteKey == routeKey) {
            _refreshLiveRoute(courierPoint, destinationPoint, routeKey);
            if (!_mapMovedByUser &&
                !_liveMap.camera.visibleBounds.contains(courierPoint)) {
              _liveMap.fitCamera(
                _trackingBounds(courierPoint, destinationPoint, _storePoint),
              );
            }
          }
        });
      }
    }

    final polylinePoints = destinationPoint != null
        ? ((_liveRoute != null && _liveRoute!.polylinePoints.length >= 2)
              ? _liveRoute!.polylinePoints
              : [courierPoint, destinationPoint])
        : const <LatLng>[];

    final double? liveDistanceKm = destinationPoint == null
        ? null
        : (_liveRoute?.distanceKm ??
              const Distance().as(
                LengthUnit.Kilometer,
                courierPoint,
                destinationPoint,
              ));
    final isCourierArriving =
        order.status == OrderStatus.onTheWay &&
        liveDistanceKm != null &&
        liveDistanceKm <= 0.30;

    return AppLiquidGlassSurface(
      key: const Key('live_motoboy_tracking_card'),
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isCourierArriving) ...[
            Container(
              key: const Key('tracking_courier_arriving_banner'),
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(
                  context,
                  light: const Color(0xFFECFDF5),
                  dark: const Color(0xFF064E3B),
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFF10B981).withValues(alpha: 0.55),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.notifications_active_rounded,
                    color: Color(0xFF10B981),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Seu entregador está chegando! (< 300 m)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.selectedChipOf(
                              context,
                              light: const Color(0xFF065F46),
                              dark: const Color(0xFFA7F3D0),
                            ),
                          ),
                        ),
                        if (order.hasDeliveryCode)
                          Text(
                            'Tenha o código ${order.deliveryCode} em mãos para receber.',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppPalette.selectedChipOf(
                                context,
                                light: const Color(0xFF047857),
                                dark: const Color(0xFF6EE7B7),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppPalette.selectedChipOf(context),
                child: Icon(Icons.two_wheeler_rounded, color: accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Motoboy: ${order.courierName ?? 'Parceiro'}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: inkColor,
                      ),
                    ),
                    Text(
                      (order.courierVehicle?.isNotEmpty ?? false)
                          ? order.courierVehicle!
                          : 'A caminho do seu endereço',
                      style: TextStyle(fontSize: 12.5, color: mutedColor),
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
                  color: AppPalette.selectedChipOf(
                    context,
                    light: AppPalette.emeraldSoft,
                    dark: const Color(0xFF143A26),
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MotionPulseDot(color: emeraldFg, size: 7),
                    const SizedBox(width: 4),
                    Text(
                      'ÚLTIMO GPS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: emeraldFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 256,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  FlutterMap(
                    key: ValueKey(order.id),
                    mapController: _liveMap,
                    options: MapOptions(
                      onPositionChanged: (_, gesture) {
                        if (gesture && !_mapMovedByUser) {
                          setState(() => _mapMovedByUser = true);
                        }
                      },
                      initialCenter: courierPoint,
                      initialZoom: 15,
                      initialCameraFit: destinationPoint == null
                          ? null
                          : _trackingBounds(
                              courierPoint,
                              destinationPoint,
                              _storePoint,
                            ),
                    ),
                    children: [
                      TrazAiMapLayer(
                        overlays: _buildTrackingOverlays(
                          courierPoint: courierPoint,
                          destinationPoint: destinationPoint,
                          storePoint: _storePoint,
                          polylinePoints: polylinePoints,
                        ),
                      ),
                    ],
                  ),
                  if (_liveRoute != null)
                    Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                        key: const Key('tracking_live_eta_badge'),
                        margin: const EdgeInsets.all(8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.obsidian.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.route_rounded,
                              size: 14,
                              color: Color(0xFFFF6873),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Chega em ${_liveRoute!.formattedEta} • ${_liveRoute!.formattedDistance}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: TrazAiMapControlBar(
                      recenterHighlighted: _mapMovedByUser,
                      recenterTooltip: 'Recentralizar rota ao vivo',
                      onExpand: () => _openExpandedTrackingMap(
                        order: order,
                        courierPoint: courierPoint,
                        destinationPoint: destinationPoint,
                        polylinePoints: polylinePoints,
                      ),
                      onRecenter: () {
                        setState(() => _mapMovedByUser = false);
                        if (destinationPoint != null) {
                          _liveMap.fitCamera(
                            _trackingBounds(
                              courierPoint,
                              destinationPoint,
                              _storePoint,
                            ),
                          );
                        } else {
                          _liveMap.move(courierPoint, 15);
                        }
                      },
                      onZoomIn: () => _liveMap.move(
                        _liveMap.camera.center,
                        (_liveMap.camera.zoom + 1).clamp(3, 19),
                      ),
                      onZoomOut: () => _liveMap.move(
                        _liveMap.camera.center,
                        (_liveMap.camera.zoom - 1).clamp(3, 19),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Última posição do motoboy: ${courierPoint.latitude.toStringAsFixed(4)}, ${courierPoint.longitude.toStringAsFixed(4)}',
            style: TextStyle(fontSize: 11.5, color: mutedColor),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(int activeStep) {
    const steps = [
      (Icons.receipt_long_rounded, 'Pedido enviado'),
      (Icons.check_circle_outline_rounded, 'Aceito pelo estabelecimento'),
      (Icons.inventory_2_rounded, 'Separando / Preparando pedido'),
      (Icons.two_wheeler_rounded, 'Pronto • Aguardando motoboy'),
      (Icons.delivery_dining_rounded, 'Motoboy a caminho'),
      (Icons.home_rounded, 'Pedido entregue'),
    ];
    final subtleBg = AppPalette.subtleSurfaceOf(context);
    final borderColor = AppPalette.borderOf(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);

    return Column(
      children: List.generate(steps.length, (index) {
        final done = index <= activeStep;
        final isCurrent = index == activeStep;
        final isLast = index == steps.length - 1;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: done ? AppPalette.crimson : subtleBg,
                    shape: BoxShape.circle,
                    border: done
                        ? (isCurrent
                              ? Border.all(
                                  color: AppPalette.crimson.withValues(
                                    alpha: 0.35,
                                  ),
                                  width: 3,
                                )
                              : null)
                        : Border.all(color: borderColor),
                  ),
                  child: Icon(
                    steps[index].$1,
                    size: 16,
                    color: done ? Colors.white : mutedColor,
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 2,
                    height: 22,
                    color: index < activeStep
                        ? AppPalette.crimson
                        : borderColor,
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  steps[index].$2,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isCurrent
                        ? FontWeight.w800
                        : (done ? FontWeight.w600 : FontWeight.w500),
                    color: done ? inkColor : mutedColor,
                  ),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildRatingCard(DeliveryOrder order) {
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);

    if (order.rating != null) {
      return Container(
        key: const Key('order_feedback_summary_card'),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFF0FDF4),
            dark: const Color(0xFF10241A),
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? const Color(0xFF166534) : const Color(0xFFBBF7D0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFF59E0B),
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Estabelecimento: ${order.rating!.toStringAsFixed(0)} de 5 estrelas',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: inkColor,
                        ),
                      ),
                      if (order.courierRating != null)
                        Text(
                          'Motoboy: ${order.courierRating!.toStringAsFixed(0)} de 5 estrelas',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: mutedColor,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (order.positiveTags.isNotEmpty ||
                order.negativeTags.isNotEmpty ||
                order.courierTags.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...order.positiveTags.map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppPalette.selectedChipOf(
                          context,
                          light: const Color(0xFFDCFCE7),
                          dark: const Color(0xFF143A26),
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ),
                  ...order.negativeTags.map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppPalette.selectedChipOf(
                          context,
                          light: const Color(0xFFFEE2E2),
                          dark: const Color(0xFF431620),
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFFFCA5A5)
                              : const Color(0xFFB91C1C),
                        ),
                      ),
                    ),
                  ),
                  ...order.courierTags.map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppPalette.selectedChipOf(
                          context,
                          light: const Color(0xFFE0F2FE),
                          dark: const Color(0xFF172554),
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFF93C5FD)
                              : const Color(0xFF0369A1),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (order.reviewComment != null &&
                order.reviewComment!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '"${order.reviewComment!.trim()}"',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  fontStyle: FontStyle.italic,
                  color: inkColor.withValues(alpha: 0.9),
                ),
              ),
            ],
            if (order.restaurantReply?.trim().isNotEmpty == true) ...[
              const Divider(height: 24),
              Text(
                AppServices.i18n.t('store_reply'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(order.restaurantReply!, style: TextStyle(color: inkColor)),
            ],
          ],
        ),
      );
    }

    return AppLiquidGlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.all(18),
      accentBorderColor: isDark
          ? const Color(0xFFF59E0B).withValues(alpha: 0.45)
          : const Color(0xFFFDE68A),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppPalette.selectedChipOf(
                    context,
                    light: const Color(0xFFFEF3C7),
                    dark: const Color(0xFF3A2A0A),
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFF59E0B),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppServices.i18n.isEnglish
                          ? 'How was your order?'
                          : 'Como foi seu pedido?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: inkColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      order.hasCourier
                          ? 'Avalie ${order.restaurantName} e o motoboy ${order.courierName ?? ''}'
                                .trim()
                          : 'Avalie ${order.restaurantName} e conte o que estava bom',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: MotionPressScale(
              child: FilledButton.icon(
                key: const Key('open_order_feedback_button'),
                onPressed: () => _openFeedbackPage(order),
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.crimsonDark,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.rate_review_rounded),
                label: Text(
                  order.hasCourier
                      ? 'Avaliar estabelecimento e motoboy'
                      : 'Avaliar estabelecimento',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OrderChatSheet extends StatefulWidget {
  const OrderChatSheet({
    super.key,
    required this.order,
    required this.senderRole,
    this.channel = 'loja',
  });

  final DeliveryOrder order;
  final String senderRole;
  final String channel;

  @override
  State<OrderChatSheet> createState() => _OrderChatSheetState();
}

class _OrderChatSheetState extends State<OrderChatSheet> {
  final TextEditingController _messageController = TextEditingController();
  bool _isSending = false;

  bool get _isCourierChannel => widget.channel == 'motoboy';

  bool get _canSendMessage => _isCourierChannel
      ? widget.order.status == OrderStatus.onTheWay
      : OrderStatus.isActive(widget.order.status);

  static const List<String> _courierQuickReplies = [
    'Chegando em 2 min',
    'Estou na portaria',
    'Pode deixar na portaria',
    'Já estou descendo',
  ];

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send([String? quickText]) async {
    final text = (quickText ?? _messageController.text).trim();
    if (text.isEmpty || _isSending || !_canSendMessage) return;

    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() => _isSending = true);
    try {
      final senderName = widget.senderRole == 'restaurante'
          ? widget.order.restaurantName
          : widget.senderRole == 'motoboy'
          ? (widget.order.courierName ?? 'Motoboy')
          : (user.displayName?.trim().isNotEmpty == true
                ? user.displayName!.trim()
                : widget.order.customerName);

      await AppServices.firestore.sendOrderMessage(
        widget.order.id,
        senderId: user.uid,
        senderName: senderName,
        senderRole: widget.senderRole,
        text: text,
        channel: widget.channel,
      );
      if (quickText == null) {
        _messageController.clear();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erro ao enviar mensagem.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);
    final subtleBg = AppPalette.subtleSurfaceOf(context);
    final accentColor = AppPalette.crimsonTextOf(context);
    final emeraldFg = isDark
        ? const Color(0xFF4ADE80)
        : const Color(0xFF15803D);

    final headerTitle = _isCourierChannel
        ? (widget.senderRole == 'motoboy'
              ? 'Chat com ${widget.order.customerName}'
              : '${AppServices.i18n.t('chat_courier')} • ${widget.order.courierName ?? 'Parceiro'}')
        : (widget.senderRole == 'restaurante'
              ? 'Chat com ${widget.order.customerName}'
              : 'Chat do pedido • ${widget.order.restaurantName}');

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + bottomInset),
        child: SizedBox(
          height: _isCourierChannel ? 430 : 390,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _isCourierChannel
                          ? AppPalette.selectedChipOf(
                              context,
                              light: AppPalette.emeraldSoft,
                              dark: const Color(0xFF143A26),
                            )
                          : AppPalette.selectedChipOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _isCourierChannel
                          ? Icons.two_wheeler_rounded
                          : Icons.storefront_rounded,
                      size: 18,
                      color: _isCourierChannel ? emeraldFg : accentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      headerTitle,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                        color: inkColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: borderColor),
              const SizedBox(height: 10),
              Expanded(
                child: StreamBuilder<List<OrderMessage>>(
                  stream: AppServices.firestore.streamOrderMessages(
                    widget.order.id,
                    channel: widget.channel,
                  ),
                  builder: (context, snapshot) {
                    final messages = snapshot.data ?? const [];
                    if (messages.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text(
                            _isCourierChannel
                                ? 'Combine a entrega com o entregador enquanto estiver em rota.'
                                : 'Envie uma mensagem para combinar detalhes do pedido.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: mutedColor,
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: messages.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isMine = msg.senderRole == widget.senderRole;
                        return Align(
                          alignment: isMine
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 280),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? (_isCourierChannel
                                        ? const Color(0xFF15803D)
                                        : AppPalette.crimson)
                                  : subtleBg,
                              borderRadius: BorderRadius.circular(14),
                              border: isMine
                                  ? null
                                  : Border.all(color: borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  msg.senderName,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: isMine ? Colors.white70 : mutedColor,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  msg.text,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.35,
                                    color: isMine ? Colors.white : inkColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              if (_isCourierChannel && _canSendMessage) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _courierQuickReplies
                        .map(
                          (reply) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              backgroundColor: subtleBg,
                              side: BorderSide(color: borderColor),
                              label: Text(
                                reply,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: inkColor,
                                ),
                              ),
                              onPressed: _isSending ? null : () => _send(reply),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              if (!_canSendMessage)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: subtleBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    'Chat encerrado após a finalização do pedido. Em caso de dúvida, contate o SAC da plataforma.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: mutedColor,
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: TextStyle(color: inkColor, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Escreva uma mensagem...',
                          hintStyle: TextStyle(color: mutedColor),
                          filled: true,
                          fillColor: subtleBg,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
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
                            borderSide: const BorderSide(
                              color: AppPalette.crimson,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isSending ? null : _send,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppPalette.crimsonDark,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Icon(Icons.send_rounded, size: 20),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

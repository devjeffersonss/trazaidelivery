import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'dispatch_motoboy_page.dart';
import 'models/catalog_models.dart';
import 'order_receipt_page.dart';
import 'order_tracking_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/receipt_service.dart';
import 'theme/app_motion.dart';
import 'widgets/liquid_glass_ui.dart';

class RestaurantOrdersPage extends StatefulWidget {
  const RestaurantOrdersPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<RestaurantOrdersPage> createState() => _RestaurantOrdersPageState();
}

class _RestaurantOrdersPageState extends State<RestaurantOrdersPage> {
  bool _useMonitorBoard = true;
  bool _autoPrintOnAccept = false;
  Timer? _monitorAlarmTimer;
  int _latestWaitingCount = 0;

  @override
  void initState() {
    super.initState();
    _monitorAlarmTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!mounted) return;
      final isWide = MediaQuery.sizeOf(context).width >= 900;
      if (isWide && _latestWaitingCount > 0 && AppServices.sound.enabled) {
        AppServices.sound.playNewOrderAlert();
      }
    });
  }

  @override
  void dispose() {
    _monitorAlarmTimer?.cancel();
    super.dispose();
  }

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

  Future<void> _advanceOrder(
    BuildContext context,
    DeliveryOrder order, {
    required String nextStatus,
    String? rejectionReason,
    String? nextPaymentStatus,
  }) async {
    try {
      await AppServices.firestore.updateOrderStatusByRestaurant(
        order.id,
        nextStatus: nextStatus,
        rejectionReason: rejectionReason,
        nextPaymentStatus: nextPaymentStatus,
      );
      if (nextStatus == OrderStatus.accepted) {
        unawaited(_decrementControlledStockForOrder(order));
      }
      if (nextStatus == OrderStatus.accepted && _autoPrintOnAccept) {
        unawaited(() async {
          try {
            final fiscalInfo = await ReceiptFiscalInfo.resolveForOrder(order);
            await AppServices.receipts.printSystemThermalPdf(
              order,
              paperSize: ThermalPaperSize.mm58,
              fiscalInfo: fiscalInfo,
            );
          } catch (_) {}
        }());
      }
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Status atualizado: ${OrderStatus.label(nextStatus)}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível atualizar o status do pedido.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _decrementControlledStockForOrder(DeliveryOrder order) async {
    if (order.restaurantId.isEmpty || order.items.isEmpty) return;
    try {
      final dishes = await AppServices.firestore
          .streamRestaurantDishes(order.restaurantId)
          .first;
      for (final item in order.items) {
        final baseId = item.dishId.split('_').first;
        final match = dishes
            .where((d) => d.id == item.dishId || d.id == baseId)
            .firstOrNull;
        if (match == null || match.stockQuantity == null) continue;
        final nextQty = (match.stockQuantity! - item.quantity).clamp(0, 99999);
        await AppServices.firestore.updateDishStock(match.id, nextQty);
      }
    } catch (_) {}
  }

  Future<void> _rejectOrder(BuildContext context, DeliveryOrder order) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectOrderDialog(),
    );

    if (reason == null || !context.mounted) return;

    await _advanceOrder(
      context,
      order,
      nextStatus: OrderStatus.rejected,
      rejectionReason: reason.isEmpty ? 'Indisponibilidade momentânea' : reason,
      nextPaymentStatus:
          order.paymentStatus == 'pago' ? 'reembolso_pendente' : order.paymentStatus,
    );
  }

  void _openChat(BuildContext context, DeliveryOrder order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => OrderChatSheet(
        order: order,
        senderRole: 'restaurante',
      ),
    );
  }

  void _openReceipt(BuildContext context, DeliveryOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrderReceiptPage(
          order: order,
          isRestaurant: true,
        ),
      ),
    );
  }

  void _openFinishedHistorySheet(
    BuildContext context,
    List<DeliveryOrder> finishedOrders,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => AppLiquidGlassSheet(
        borderRadius: 26,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetCtx).height * 0.78,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        color: AppPalette.inkOf(sheetCtx),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Pedidos Finalizados (${finishedOrders.length})',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppPalette.inkOf(sheetCtx),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: AppPalette.borderOf(sheetCtx)),
                Expanded(
                  child: _buildOrderList(
                    sheetCtx,
                    finishedOrders,
                    emptyText: 'Nenhum pedido finalizado ainda.',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonitorBoard(
    BuildContext context, {
    required List<DeliveryOrder> newOrders,
    required List<DeliveryOrder> preparingOrders,
    required List<DeliveryOrder> readyAndOnWayOrders,
    required List<DeliveryOrder> finishedOrders,
  }) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final newAccent =
        isDark ? const Color(0xFFFF6873) : const Color(0xFFDC2626);
    final prepAccent =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final readyAccent =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);

    Widget statChip({
      required String label,
      required int count,
      required Color color,
      VoidCallback? onTap,
    }) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.16 : 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: color.withValues(alpha: isDark ? 0.35 : 0.28),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Text(
                '$label: $count',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildColumn({
      required String title,
      required String subtitle,
      required Color accent,
      required Color badgeBg,
      required IconData icon,
      required List<DeliveryOrder> orders,
      required String emptyText,
    }) {
      return Expanded(
        child: AppLiquidGlassSurface(
          borderRadius: 20,
          tintColor: subtle.withValues(alpha: isDark ? 0.78 : 0.88),
          accentBorderColor: accent.withValues(alpha: isDark ? 0.42 : 0.30),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: surface.withValues(alpha: isDark ? 0.88 : 0.94),
                    border: Border(bottom: BorderSide(color: border)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, size: 18, color: accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: ink,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${orders.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _buildOrderList(
                    context,
                    orders,
                    emptyText: emptyText,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      key: const Key('restaurant_monitor_kds_board'),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          color: surface,
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              statChip(
                label: 'Novos aguardando',
                count: newOrders.length,
                color: newAccent,
              ),
              statChip(
                label: 'Em preparo',
                count: preparingOrders.length,
                color: prepAccent,
              ),
              statChip(
                label: 'Pronto / Em rota',
                count: readyAndOnWayOrders.length,
                color: readyAccent,
              ),
              statChip(
                label: 'Ver finalizados',
                count: finishedOrders.length,
                color: muted,
                onTap: () =>
                    _openFinishedHistorySheet(context, finishedOrders),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: border),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buildColumn(
                  title: 'Novos Pedidos',
                  subtitle: 'Aguardando aceite da loja',
                  accent: newAccent,
                  badgeBg: AppPalette.crimsonDark,
                  icon: Icons.notifications_active_rounded,
                  orders: newOrders,
                  emptyText: 'Nenhum pedido aguardando aceite.',
                ),
                const SizedBox(width: 12),
                buildColumn(
                  title: 'Em Preparo',
                  subtitle: 'Aceitos e na cozinha / separação',
                  accent: prepAccent,
                  badgeBg: const Color(0xFFD97706),
                  icon: Icons.kitchen_rounded,
                  orders: preparingOrders,
                  emptyText: 'Nenhum pedido em preparo no momento.',
                ),
                const SizedBox(width: 12),
                buildColumn(
                  title: 'Pronto & Em Rota',
                  subtitle: 'Aguardando motoboy ou a caminho',
                  accent: readyAccent,
                  badgeBg: AppPalette.emerald,
                  icon: Icons.two_wheeler_rounded,
                  orders: readyAndOnWayOrders,
                  emptyText: 'Nenhuma entrega em rota agora.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openQuickStockSheet(String ownerId) async {
    final stores = await AppServices.firestore
        .streamOwnerRestaurants(ownerId)
        .first;
    final store = stores.isEmpty ? null : stores.first;
    if (!mounted) return;
    if (store == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cadastre sua loja para gerenciar o estoque rápido.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    String query = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.72,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_rounded,
                          color: AppPalette.crimson,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Estoque rápido • ${store.name}',
                                style: TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.inkOf(ctx),
                                ),
                              ),
                              Text(
                                'Pause ou reative itens esgotados em 1 toque sem sair do KDS.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.mutedOf(ctx),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Filtrar produto…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        isDense: true,
                        filled: true,
                        fillColor: AppPalette.subtleSurfaceOf(ctx),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: AppPalette.borderOf(ctx),
                          ),
                        ),
                      ),
                      onChanged: (v) =>
                          setSheetState(() => query = v.trim().toLowerCase()),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: StreamBuilder<List<DishModel>>(
                        stream: AppServices.firestore.streamRestaurantDishes(
                          store.id,
                        ),
                        builder: (context, snap) {
                          final all = snap.data ?? const <DishModel>[];
                          final filtered = query.isEmpty
                              ? all
                              : all
                                    .where(
                                      (d) => d.name.toLowerCase().contains(
                                        query,
                                      ),
                                    )
                                    .toList();
                          if (snap.connectionState == ConnectionState.waiting &&
                              all.isEmpty) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (filtered.isEmpty) {
                            return Center(
                              child: Text(
                                'Nenhum produto encontrado.',
                                style: TextStyle(
                                  color: AppPalette.mutedOf(ctx),
                                ),
                              ),
                            );
                          }
                          final pausedCount = all
                              .where((d) => !d.available)
                              .length;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${all.length} itens • $pausedCount pausado${pausedCount == 1 ? '' : 's'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.mutedOf(ctx),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: ListView.separated(
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) =>
                                      const Divider(height: 1),
                                  itemBuilder: (_, index) {
                                    final dish = filtered[index];
                                    return SwitchListTile(
                                      key: Key('quick_stock_switch_${dish.id}'),
                                      contentPadding: EdgeInsets.zero,
                                      value: dish.available,
                                      activeTrackColor: const Color(0xFF15803D),
                                      title: Text(
                                        dish.name,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: dish.available
                                              ? AppPalette.inkOf(ctx)
                                              : AppPalette.mutedOf(ctx),
                                          decoration: dish.available
                                              ? null
                                              : TextDecoration.lineThrough,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${AppServices.region.formatPrice(dish.price)} • ${dish.available ? 'Disponível' : 'Pausado (esgotado)'}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: dish.available
                                              ? AppPalette.mutedOf(ctx)
                                              : AppPalette.crimsonTextOf(ctx),
                                        ),
                                      ),
                                      onChanged: (next) async {
                                        await AppServices.firestore
                                            .setDishAvailability(dish.id, next);
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                          );
                        },
                      ),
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

  @override
  Widget build(BuildContext context) {
    final user = AppServices.auth.currentUser;
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final showMonitor = isWide && _useMonitorBoard;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: AppPalette.canvasOf(context),
        appBar: AppLiquidGlassAppBar(
          automaticallyImplyLeading: !widget.embedded,
          title: Text(
            showMonitor ? 'Monitor de Pedidos (Ao Vivo)' : 'Pedidos Recebidos',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          actions: [
            if (user != null)
              IconButton(
                key: const Key('kds_quick_stock_button'),
                tooltip: 'Pausa rápida de estoque',
                onPressed: () => _openQuickStockSheet(user.uid),
                icon: const Icon(
                  Icons.inventory_2_rounded,
                  color: Colors.white,
                ),
              ),
            if (isWide) ...[
              TextButton.icon(
                key: const Key('toggle_auto_print_button'),
                onPressed: () {
                  setState(() => _autoPrintOnAccept = !_autoPrintOnAccept);
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(
                          _autoPrintOnAccept
                              ? 'Auto-impressão ativada: ao aceitar, a comanda 58mm abrirá automaticamente.'
                              : 'Auto-impressão desativada.',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                },
                icon: Icon(
                  Icons.print_rounded,
                  size: 18,
                  color: _autoPrintOnAccept
                      ? const Color(0xFF4ADE80)
                      : Colors.white60,
                ),
                label: Text(
                  _autoPrintOnAccept ? 'Auto-imprimir ON' : 'Auto-imprimir',
                  style: TextStyle(
                    color: _autoPrintOnAccept
                        ? const Color(0xFF4ADE80)
                        : Colors.white70,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
              IconButton(
                key: const Key('toggle_monitor_kds_button'),
                tooltip: showMonitor
                    ? 'Alternar para modo abas'
                    : 'Alternar para Modo Monitor (3 colunas)',
                onPressed: () =>
                    setState(() => _useMonitorBoard = !_useMonitorBoard),
                icon: Icon(
                  showMonitor
                      ? Icons.view_agenda_rounded
                      : Icons.view_column_rounded,
                  color: Colors.white,
                ),
              ),
            ],
            IconButton(
              key: const Key('toggle_order_sound_button'),
              tooltip: AppServices.sound.enabled
                  ? 'Som ativado (toque para silenciar)'
                  : 'Som silenciado (toque para ativar)',
              onPressed: () {
                setState(() {
                  AppServices.sound.enabled = !AppServices.sound.enabled;
                });
                if (AppServices.sound.enabled) {
                  AppServices.sound.playNewOrderAlert();
                }
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        AppServices.sound.enabled
                            ? 'Som de novos pedidos ativado!'
                            : 'Som de novos pedidos silenciado.',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
              },
              icon: Icon(
                AppServices.sound.enabled
                    ? Icons.volume_up_rounded
                    : Icons.volume_off_rounded,
                color: AppServices.sound.enabled
                    ? const Color(0xFFFF5C67)
                    : Colors.white54,
              ),
            ),
          ],
          bottom: showMonitor
              ? null
              : const TabBar(
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white60,
                  indicatorColor: Color(0xFFEA1D2C),
                  tabs: [
                    Tab(text: 'Novos'),
                    Tab(text: 'Em andamento'),
                    Tab(text: 'Finalizados'),
                  ],
                ),
        ),
        floatingActionButton: user == null
            ? null
            : StreamBuilder<List<RestaurantModel>>(
                stream: AppServices.firestore.streamOwnerRestaurants(user.uid),
                builder: (context, storeSnap) {
                  final stores = (storeSnap.data ?? const <RestaurantModel>[])
                      .where((s) => s.isApproved)
                      .toList();
                  if (stores.isEmpty) return const SizedBox.shrink();
                  return FloatingActionButton.extended(
                    heroTag: 'restaurant_dispatch_motoboy_fab',
                    key: const Key('restaurant_dispatch_motoboy_fab'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DispatchMotoboyPage(stores: stores),
                        ),
                      );
                    },
                    backgroundColor: AppPalette.obsidian,
                    foregroundColor: Colors.white,
                    icon: const Icon(
                      Icons.two_wheeler_rounded,
                      color: Color(0xFFFF6B76),
                    ),
                    label: const Text(
                      'Chamar Motoboy',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  );
                },
              ),
        body: user == null
            ? const Center(child: Text('Faça login para ver pedidos recebidos.'))
            : StreamBuilder<List<DeliveryOrder>>(
                stream: AppServices.firestore
                    .streamRestaurantOwnerOrders(user.uid),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(
                      child:
                          CircularProgressIndicator(color: Color(0xFFEA1D2C)),
                    );
                  }

                  final allOrders = snapshot.data ?? const [];
                  final newOrders = allOrders
                      .where((o) => o.status == OrderStatus.waitingRestaurant)
                      .toList();
                  _latestWaitingCount = newOrders.length;

                  final preparingOrders = allOrders
                      .where(
                        (o) =>
                            o.status == OrderStatus.accepted ||
                            o.status == OrderStatus.preparing,
                      )
                      .toList();
                  final readyAndOnWayOrders = allOrders
                      .where(
                        (o) =>
                            o.status == OrderStatus.readyForDelivery ||
                            o.status == OrderStatus.onTheWay,
                      )
                      .toList();
                  final inProgressOrders = [
                    ...preparingOrders,
                    ...readyAndOnWayOrders,
                  ];
                  final finishedOrders = allOrders
                      .where(
                        (o) =>
                            o.status == OrderStatus.delivered ||
                            o.status == OrderStatus.rejected ||
                            o.status == OrderStatus.cancelled,
                      )
                      .toList();

                  if (showMonitor) {
                    return _buildMonitorBoard(
                      context,
                      newOrders: newOrders,
                      preparingOrders: preparingOrders,
                      readyAndOnWayOrders: readyAndOnWayOrders,
                      finishedOrders: finishedOrders,
                    );
                  }

                  return TabBarView(
                    children: [
                      _buildOrderList(
                        context,
                        newOrders,
                        emptyText: 'Nenhum pedido novo aguardando aceite.',
                      ),
                      _buildOrderList(
                        context,
                        inProgressOrders,
                        emptyText: 'Nenhum pedido em preparo ou entrega.',
                      ),
                      _buildOrderList(
                        context,
                        finishedOrders,
                        emptyText: 'Nenhum pedido finalizado ainda.',
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _buildOrderList(
    BuildContext context,
    List<DeliveryOrder> orders, {
    required String emptyText,
  }) {
    if (orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppPalette.mutedOf(context),
              fontSize: 14.5,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _buildOrderCard(context, orders[index]),
    );
  }

  Widget _buildOrderCard(BuildContext context, DeliveryOrder order) {
    final isDark = AppPalette.isDark(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final crimsonText = AppPalette.crimsonTextOf(context);
    final emeraldText =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final amberText =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

    return AppLiquidGlassSurface(
      padding: const EdgeInsets.all(16),
      borderRadius: 20,
      highlighted: order.status == OrderStatus.waitingRestaurant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.restaurantName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Cliente: ${order.customerName} • ${_formatDate(order.createdAt)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                fit: FlexFit.loose,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppPalette.selectedChipOf(
                      context,
                      light: const Color(0xFFFFF0F1),
                      dark: const Color(0xFF3A151B),
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (order.status == OrderStatus.waitingRestaurant) ...[
                        MotionPulseDot(
                          color: crimsonText,
                          size: 6,
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          OrderStatus.label(order.status),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: crimsonText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Divider(height: 20, color: border),
          if (order.isScheduled) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(
                  context,
                  light: const Color(0xFFFFFBEB),
                  dark: const Color(0xFF2B2112),
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.38)
                      : const Color(0xFFFDE68A),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 16,
                    color: amberText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Agendado: ${(order.scheduledWindow?.isNotEmpty ?? false) ? order.scheduledWindow! : 'horário programado'}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? const Color(0xFFFDE68A)
                            : const Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          ...order.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  Text(
                    '${item.quantity}x ',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: crimsonText,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      item.displayName,
                      style: TextStyle(color: ink, fontWeight: FontWeight.w500),
                    ),
                  ),
                  Text(
                    _formatPrice(item.unitPrice * item.quantity),
                    style: TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (order.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(
                  context,
                  light: const Color(0xFFFFF8E1),
                  dark: const Color(0xFF2B2112),
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFFF59E0B).withValues(alpha: 0.3)
                      : const Color(0xFFFDE68A),
                ),
              ),
              child: Text(
                'Obs. do cliente: ${order.notes}',
                style: TextStyle(fontSize: 12.5, color: ink),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 15,
                color: muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  order.customerAddress,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ),
            ],
          ),
          if (order.hasCourier) ...[
            const SizedBox(height: 5),
            Row(
              children: [
                Icon(
                  Icons.two_wheeler_rounded,
                  size: 15,
                  color: emeraldText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Motoboy: ${order.courierName ?? 'Parceiro'}${(order.courierVehicle?.isNotEmpty ?? false) ? ' (${order.courierVehicle})' : ''}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: emeraldText,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${order.paymentDetails} • ${PaymentMethod.statusLabel(order.paymentStatus)}',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _formatPrice(order.total),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: crimsonText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: AppPalette.selectedChipOf(
                context,
                light: const Color(0xFFE8F5E9),
                dark: const Color(0xFF143A26),
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF22C55E).withValues(alpha: 0.3)
                    : const Color(0xFFBBF7D0),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Repasse loja (itens -10% plataforma)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatPrice(order.restaurantNetPayout),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: emeraldText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (OrderStatus.isActive(order.status))
                OutlinedButton.icon(
                  onPressed: () => _openChat(context, order),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                  label: const Text('Chat', style: TextStyle(fontSize: 12)),
                ),
              OutlinedButton.icon(
                key: const Key('restaurant_open_receipt_button'),
                onPressed: () => _openReceipt(context, order),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
                icon: const Icon(Icons.print_rounded, size: 16),
                label: const Text('Nota', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          if (_buildActionButtons(context, order).isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: _buildActionButtons(context, order),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildActionButtons(BuildContext context, DeliveryOrder order) {
    final ink = AppPalette.inkOf(context);
    switch (order.status) {
      case OrderStatus.waitingRestaurant:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _rejectOrder(context, order),
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
              ),
              child: const Text('Recusar'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () => _advanceOrder(
                context,
                order,
                nextStatus: OrderStatus.accepted,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.emerald,
              ),
              child: const Text('Aceitar pedido'),
            ),
          ),
        ];
      case OrderStatus.accepted:
        return [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _advanceOrder(
                context,
                order,
                nextStatus: OrderStatus.preparing,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.crimsonDark,
              ),
              icon: const Icon(Icons.soup_kitchen_rounded, size: 18),
              label: const Text('Iniciar preparo'),
            ),
          ),
        ];
      case OrderStatus.preparing:
        return [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _advanceOrder(
                context,
                order,
                nextStatus: OrderStatus.readyForDelivery,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.crimsonDark,
              ),
              icon: const Icon(Icons.two_wheeler_rounded, size: 18),
              label: const Text('Chamar motoboy'),
            ),
          ),
        ];
      case OrderStatus.readyForDelivery:
        return [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _advanceOrder(
                context,
                order,
                nextStatus: OrderStatus.onTheWay,
              ),
              icon: const Icon(Icons.delivery_dining_rounded, size: 18),
              label: const Text('Entrega própria'),
            ),
          ),
        ];
      case OrderStatus.onTheWay:
        return [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => _advanceOrder(
                context,
                order,
                nextStatus: OrderStatus.delivered,
                nextPaymentStatus:
                    order.paymentStatus == 'pendente_entrega' ? 'pago' : null,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.emerald,
              ),
              icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: const Text('Marcar como entregue'),
            ),
          ),
        ];
      default:
        return [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => OrderTrackingPage(
                      orderId: order.id,
                      viewerRole: 'restaurante',
                    ),
                  ),
                );
              },
              child: const Text('Ver detalhes'),
            ),
          ),
        ];
    }
  }
}

class _RejectOrderDialog extends StatefulWidget {
  const _RejectOrderDialog();

  @override
  State<_RejectOrderDialog> createState() => _RejectOrderDialogState();
}

class _RejectOrderDialogState extends State<_RejectOrderDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Recusar pedido?'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          hintText: 'Motivo (ex.: item em falta)',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop(_controller.text.trim());
          },
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFEA1D2C),
          ),
          child: const Text('Recusar'),
        ),
      ],
    );
  }
}

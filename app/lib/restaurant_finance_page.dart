import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'theme/app_motion.dart';
import 'utils/csv_export.dart';
import 'widgets/partner_wallet_card.dart';

class RestaurantFinancePage extends StatefulWidget {
  const RestaurantFinancePage({super.key});

  @override
  State<RestaurantFinancePage> createState() => _RestaurantFinancePageState();
}

class _RestaurantFinancePageState extends State<RestaurantFinancePage> {
  String _period = '7d'; // today | 7d | 30d | all

  String _formatPrice(double value) => AppServices.region.formatPrice(value);

  List<DeliveryOrder> _filterByPeriod(List<DeliveryOrder> orders) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    return orders.where((o) {
      if (o.status == OrderStatus.cancelled ||
          o.status == OrderStatus.rejected) {
        return false;
      }
      if (_period == 'today') {
        return !o.createdAt.isBefore(todayStart);
      }
      if (_period == '7d') {
        return o.createdAt.isAfter(now.subtract(const Duration(days: 7)));
      }
      if (_period == '30d') {
        return o.createdAt.isAfter(now.subtract(const Duration(days: 30)));
      }
      return true;
    }).toList();
  }

  Future<void> _exportCsv(List<DeliveryOrder> orders) async {
    final buf = StringBuffer(
      'pedido_id,data,status,cliente,subtotal,desconto,repasse_liquido,taxa_plataforma,pagamento\n',
    );
    for (final o in orders) {
      final d = o.createdAt;
      final dateStr =
          '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
      final cleanClient = o.customerName.replaceAll(',', ' ');
      buf.writeln(
        '${o.id},$dateStr,${OrderStatus.label(o.status)},$cleanClient,${o.subtotal.toStringAsFixed(2)},${o.discount.toStringAsFixed(2)},${o.restaurantNetPayout.toStringAsFixed(2)},${o.restaurantPlatformFee.toStringAsFixed(2)},${PaymentMethod.label(o.paymentMethod)}',
      );
    }
    final now = DateTime.now();
    final filename =
        'trazai-financeiro-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.csv';
    final downloaded = await exportCsvFile(
      filename: filename,
      csvContent: buf.toString(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          downloaded
              ? 'Arquivo $filename baixado (${orders.length} pedido${orders.length == 1 ? '' : 's'})!'
              : 'Relatório CSV copiado (${orders.length} pedido${orders.length == 1 ? '' : 's'})! Cole no Excel ou Google Sheets.',
        ),
        backgroundColor: const Color(0xFF16A34A),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppServices.auth.currentUser;
    if (user == null) {
      return const Center(child: Text('Faça login para ver o financeiro.'));
    }

    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final crimsonText = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;
    final emeraldText = isDark ? const Color(0xFF4ADE80) : AppPalette.emerald;
    final blueText =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    final amberText =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Financeiro da Loja',
          style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
        ),
        backgroundColor: AppPalette.obsidian,
        surfaceTintColor: AppPalette.obsidian,
        foregroundColor: Colors.white,
        systemOverlayStyle: AppTheme.darkHeaderOverlayStyle,
      ),
      body: StreamBuilder<List<DeliveryOrder>>(
        stream: AppServices.firestore.streamRestaurantOwnerOrders(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: AppPalette.crimson),
            );
          }

          final allOrders = snapshot.data ?? const <DeliveryOrder>[];
          final filtered = _filterByPeriod(allOrders);
          final delivered =
              filtered.where((o) => o.status == OrderStatus.delivered).toList();
          final allDeliveredEarnings = allOrders
              .where(
                (o) =>
                    o.status == OrderStatus.delivered &&
                    o.countryCode == AppServices.region.code,
              )
              .fold<double>(0.0, (s, o) => s + o.restaurantNetPayout);

          final grossRevenue =
              filtered.fold<double>(0.0, (s, o) => s + o.subtotal);
          final netPayout =
              filtered.fold<double>(0.0, (s, o) => s + o.restaurantNetPayout);
          final platformFees =
              filtered.fold<double>(0.0, (s, o) => s + o.restaurantPlatformFee);
          final avgTicket =
              filtered.isEmpty ? 0.0 : grossRevenue / filtered.length;

          // Ranking de itens mais vendidos
          final Map<String, ({int qty, double total})> itemRank = {};
          for (final o in filtered) {
            for (final it in o.items) {
              final prev = itemRank[it.name] ?? (qty: 0, total: 0.0);
              itemRank[it.name] = (
                qty: prev.qty + it.quantity,
                total: prev.total + (it.unitPrice * it.quantity),
              );
            }
          }
          final topItems = itemRank.entries.toList()
            ..sort((a, b) => b.value.qty.compareTo(a.value.qty));

          // Série dos últimos 7 dias para gráfico de barras
          final now = DateTime.now();
          final dailyBuckets = <({String label, double value})>[];
          for (int i = 6; i >= 0; i--) {
            final day = DateTime(now.year, now.month, now.day)
                .subtract(Duration(days: i));
            final daySum = allOrders
                .where((o) =>
                    o.status != OrderStatus.cancelled &&
                    o.status != OrderStatus.rejected &&
                    o.createdAt.year == day.year &&
                    o.createdAt.month == day.month &&
                    o.createdAt.day == day.day)
                .fold<double>(0.0, (s, o) => s + o.restaurantNetPayout);
            final label =
                '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';
            dailyBuckets.add((label: label, value: daySum));
          }
          final maxBar = dailyBuckets.fold<double>(
            1.0,
            (m, b) => b.value > m ? b.value : m,
          );

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: Column(
                  key: const Key('restaurant_finance_dashboard'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final opt in const [
                              ('today', 'Hoje'),
                              ('7d', '7 dias'),
                              ('30d', '30 dias'),
                              ('all', 'Tudo'),
                            ])
                              ChoiceChip(
                                key: Key('finance_period_${opt.$1}'),
                                label: Text(
                                  opt.$2,
                                  style: TextStyle(
                                    fontWeight: _period == opt.$1
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    fontSize: 12.5,
                                    color: _period == opt.$1
                                        ? crimsonText
                                        : ink,
                                  ),
                                ),
                                selected: _period == opt.$1,
                                backgroundColor: surface,
                                selectedColor:
                                    AppPalette.selectedChipOf(context),
                                side: BorderSide(
                                  color: _period == opt.$1
                                      ? AppPalette.crimson
                                          .withValues(alpha: 0.45)
                                      : border,
                                ),
                                onSelected: (_) =>
                                    setState(() => _period = opt.$1),
                              ),
                          ],
                        ),
                        OutlinedButton.icon(
                          key: const Key('restaurant_finance_export_csv'),
                          onPressed: filtered.isEmpty
                              ? null
                              : () => _exportCsv(filtered),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text(
                            'Exportar CSV',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    PartnerWalletCard(
                      uid: user.uid,
                      role: 'restaurante',
                      totalDeliveredEarnings: allDeliveredEarnings,
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 780 ? 4 : 2;
                        return GridView.count(
                          crossAxisCount: cols,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: cols == 4 ? 1.75 : 1.6,
                          children: [
                            _buildKpiCard(
                              context,
                              label: 'Repasse líquido',
                              value: _formatPrice(netPayout),
                              icon: Icons.account_balance_wallet_rounded,
                              accent: emeraldText,
                            ),
                            _buildKpiCard(
                              context,
                              label: 'Faturamento bruto',
                              value: _formatPrice(grossRevenue),
                              icon: Icons.payments_rounded,
                              accent: ink,
                            ),
                            _buildKpiCard(
                              context,
                              label: 'Pedidos válidos',
                              value:
                                  '${filtered.length} (${delivered.length} entr.)',
                              icon: Icons.receipt_long_rounded,
                              accent: crimsonText,
                            ),
                            _buildKpiCard(
                              context,
                              label: 'Ticket médio',
                              value: _formatPrice(avgTicket),
                              icon: Icons.trending_up_rounded,
                              accent: blueText,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    // Gráfico diário de repasse (7 dias)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Evolução diária de repasse (7 dias)',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              Text(
                                'Taxa plataforma: ${_formatPrice(platformFees)}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 148,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: dailyBuckets.map((b) {
                                final factor =
                                    (b.value / maxBar).clamp(0.05, 1.0);
                                return Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (b.value > 0)
                                          Text(
                                            b.value.toStringAsFixed(0),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: muted,
                                            ),
                                          ),
                                        const SizedBox(height: 4),
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 280,
                                          ),
                                          height: 96 * factor,
                                          decoration: BoxDecoration(
                                            color: b.value > 0
                                                ? AppPalette.crimson
                                                : subtle,
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(8),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          b.label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: muted,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Itens mais vendidos
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.workspace_premium_rounded,
                                color: amberText,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Itens mais vendidos no período',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (topItems.isEmpty)
                            Text(
                              'Nenhum item vendido neste período ainda.',
                              style: TextStyle(
                                fontSize: 13,
                                color: muted,
                              ),
                            )
                          else
                            ...topItems.take(5).toList().asMap().entries.map(
                              (entry) {
                                final rank = entry.key + 1;
                                final item = entry.value;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 14,
                                        backgroundColor: rank == 1
                                            ? AppPalette.selectedChipOf(
                                                context,
                                                light: const Color(0xFFFEF3C7),
                                                dark: const Color(0xFF2B2112),
                                              )
                                            : subtle,
                                        child: Text(
                                          '$rank',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: rank == 1
                                                ? (isDark
                                                    ? const Color(0xFFFBBF24)
                                                    : const Color(0xFFB45309))
                                                : ink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          item.key,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color: ink,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${item.value.qty} un. • ${_formatPrice(item.value.total)}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: emeraldText,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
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

  Widget _buildKpiCard(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    final isDark = AppPalette.isDark(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.mutedOf(context),
                  ),
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.4,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

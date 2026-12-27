import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/catalog_models.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/region_service.dart';
import 'theme/app_motion.dart';
import 'widgets/liquid_glass_ui.dart';

class StoreInsightsPage extends StatefulWidget {
  const StoreInsightsPage({super.key, required this.store});
  final RestaurantModel store;
  @override
  State<StoreInsightsPage> createState() => _StoreInsightsPageState();
}

class _StoreInsightsPageState extends State<StoreInsightsPage> {
  late final orders = AppServices.firestore.streamRestaurantOwnerOrders(
    widget.store.ownerId,
  );
  late final dishes = AppServices.firestore.streamRestaurantDishes(
    widget.store.id,
  );
  late final coupons = AppServices.firestore.streamStoreCoupons(
    widget.store.id,
  );
  String t(String key) => AppServices.i18n.t(key);
  String price(double value) =>
      (widget.store.countryCode == 'PT' ? AppRegion.pt : AppRegion.br)
          .formatPrice(value);

  Uri get link {
    const origin = String.fromEnvironment('STORE_WEB_ORIGIN');
    final base = origin.isNotEmpty
        ? Uri.parse(origin)
        : kIsWeb
        ? Uri.base
        : Uri.parse('https://saborja-delivery-582.web.app/');
    return base.replace(
      path: '/',
      queryParameters: {'store': widget.store.id},
      fragment: '',
    );
  }

  Future<void> save(Future<void> operation) async {
    try {
      await operation;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('store_save_error'))));
      }
    }
  }

  Future<void> reply(DeliveryOrder order) async {
    final text = TextEditingController(text: order.restaurantReply);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('store_reply')),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLength: 500,
          maxLines: 4,
        ),
        actions: [
          FilledButton(
            onPressed: () {
              if (text.text.trim().isNotEmpty) {
                Navigator.pop(ctx, text.text.trim());
              }
            },
            child: Text(t('store_save')),
          ),
        ],
      ),
    );
    text.dispose();
    if (value != null) {
      await save(AppServices.firestore.replyToReview(order.id, value));
    }
  }

  Future<void> addCoupon() async {
    final fields = List.generate(4, (_) => TextEditingController());
    final form = GlobalKey<FormState>();
    var percent = true;
    double? number(int index) =>
        double.tryParse(fields[index].text.replaceAll(',', '.'));
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: Text(t('store_new_coupon')),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: fields[0],
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 32,
                    decoration: InputDecoration(
                      labelText: t('store_coupon_code'),
                    ),
                    validator: (v) =>
                        RegExp(r'^[A-Z0-9_-]{2,32}$')
                                .hasMatch(v!.trim().toUpperCase()) &&
                            v.trim().toUpperCase() != 'PRIMEIRA20'
                        ? null
                        : t('store_invalid'),
                  ),
                  DropdownButton<bool>(
                    value: percent,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(
                        value: true,
                        child: Text(t('store_percent')),
                      ),
                      DropdownMenuItem(
                        value: false,
                        child: Text(t('store_fixed')),
                      ),
                    ],
                    onChanged: (v) => update(() => percent = v!),
                  ),
                  for (var i = 1; i < 4; i++)
                    TextFormField(
                      controller: fields[i],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: t(
                          [
                            '',
                            'store_value',
                            'checkout_min',
                            'store_max_uses',
                          ][i],
                        ),
                      ),
                      validator: (v) {
                        final value = number(i);
                        if (i > 1 && v!.trim().isEmpty) return null;
                        if (value == null ||
                            !value.isFinite ||
                            value < 0 ||
                            (i == 1 &&
                                (value == 0 ||
                                    value > (percent ? 100 : 1000))) ||
                            (i == 2 && value > 10000) ||
                            (i == 3 &&
                                (value > 1000000 ||
                                    value != value.truncate()))) {
                          return t('store_invalid');
                        }
                        return null;
                      },
                    ),
                  const SizedBox(height: 12),
                  Text(t('store_funded')),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: Text(t('store_save')),
            ),
          ],
        ),
      ),
    );
    if (result == true) {
      await save(
        AppServices.firestore.createStoreCoupon(
          widget.store,
          fields[0].text.trim().toUpperCase(),
          percent ? 'percent' : 'fixed',
          number(1)!,
          number(2) ?? 0,
          number(3)?.toInt() ?? 0,
        ),
      );
    }
    for (final field in fields) {
      field.dispose();
    }
  }

  Widget section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: AppLiquidGlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppPalette.inkOf(context),
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.canvasOf(context),
    appBar: AppLiquidGlassAppBar(title: Text(widget.store.name)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            section(t('store_share'), [
              Center(
                child: QrImageView(
                  data: link.toString(),
                  size: 180,
                  backgroundColor: AppPalette.selectedChipOf(
                    context,
                    light: const Color(0xFFFFFFFF),
                    dark: const Color(0xFFFFFFFF),
                  ),
                ),
              ),
              SelectableText(link.toString(), textAlign: TextAlign.center),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.copy_rounded),
                    label: Text(t('store_copy')),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: link.toString()),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(t('store_copied'))),
                        );
                      }
                    },
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('WhatsApp'),
                    onPressed: () => launchUrl(
                      Uri.https('wa.me', '/', {'text': link.toString()}),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ],
              ),
            ]),
            StreamBuilder<List<CouponModel>>(
              stream: coupons,
              builder: (context, snap) => section(t('store_coupons'), [
                if (snap.hasError) Text(t('store_save_error')),
                for (final coupon in snap.data ?? <CouponModel>[])
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(coupon.code),
                    subtitle: Text(
                      '${coupon.type == 'percent' ? '${coupon.value}%' : price(coupon.value)} • '
                      '${coupon.usedCount}${coupon.maxUses > 0 ? '/${coupon.maxUses}' : ''} ${t('store_uses')}',
                    ),
                    value: coupon.active,
                    onChanged: (v) => save(
                      AppServices.firestore.setStoreCouponActive(coupon.id, v),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: addCoupon,
                  icon: const Icon(Icons.add),
                  label: Text(t('store_new_coupon')),
                ),
              ]),
            ),
            StreamBuilder<List<DishModel>>(
              stream: dishes,
              builder: (context, snap) {
                final low = (snap.data ?? <DishModel>[]).where(
                  (d) => d.stockQuantity != null && d.stockQuantity! <= 5,
                );
                return section(t('store_stock'), [
                  if (snap.hasError) Text(t('store_save_error')),
                  if (snap.hasData && low.isEmpty) Text(t('store_stock_ok')),
                  for (final dish in low)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(dish.name),
                      trailing: Text('${dish.stockQuantity}'),
                      leading: const Icon(Icons.inventory_2_outlined),
                    ),
                ]);
              },
            ),
            StreamBuilder<List<DeliveryOrder>>(
              stream: orders,
              builder: (context, snap) {
                if (snap.hasError) return Text(t('store_save_error'));
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final delivered = snap.data!
                    .where(
                      (o) =>
                          o.restaurantId == widget.store.id &&
                          o.status == OrderStatus.delivered &&
                          !o.isExternalDispatch,
                    )
                    .toList();
                final products = <String, int>{};
                for (final order in delivered) {
                  for (final item in order.items) {
                    products[item.name] =
                        (products[item.name] ?? 0) + item.quantity;
                  }
                }
                final ranking = products.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value));
                final avg = delivered.isEmpty
                    ? 0.0
                    : delivered.fold<double>(0, (v, o) => v + o.total) /
                          delivered.length;
                final reviews = delivered.where((o) => o.isRated);
                return Column(
                  children: [
                    section(t('store_sales'), [
                      Text('${t('store_ticket')} • ${price(avg)}'),
                      for (final item in ranking.take(5))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.key),
                          trailing: Text('${item.value}'),
                        ),
                    ]),
                    section(t('store_reviews'), [
                      if (reviews.isEmpty) Text(t('store_no_reviews')),
                      for (final order in reviews) ...[
                        const Divider(),
                        Text(
                          '${order.customerName} • ${order.rating!.toStringAsFixed(1)} / 5',
                        ),
                        if (order.reviewComment?.isNotEmpty == true)
                          Text(order.reviewComment!),
                        if (order.restaurantReply?.isNotEmpty == true)
                          Text(
                            order.restaurantReply!,
                            style: TextStyle(
                              color: AppPalette.mutedOf(context),
                            ),
                          ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => reply(order),
                            icon: const Icon(Icons.reply),
                            label: Text(t('store_reply')),
                          ),
                        ),
                      ],
                    ]),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

import 'package:material_ui/material_ui.dart';

import 'models/catalog_models.dart';
import 'restaurant_form_page.dart';
import 'restaurant_menu_page.dart';
import 'restaurant_orders_page.dart';
import 'store_insights_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/region_service.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';
import 'widgets/store_hours_builder.dart';

class RestaurantsPortalPage extends StatelessWidget {
  const RestaurantsPortalPage({super.key, this.embedded = false});

  final bool embedded;

  Future<void> _confirmDelete(
    BuildContext context,
    RestaurantModel restaurant,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Excluir estabelecimento?'),
          content: Text(
            'Isso removerá "${restaurant.name}" e todos os produtos cadastrados nele.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEA1D2C),
              ),
              child: const Text('Excluir'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await AppServices.firestore.deleteRestaurant(restaurant.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${restaurant.name}" excluído.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível excluir o estabelecimento.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppServices.auth.currentUser;

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(
        automaticallyImplyLeading: !embedded,
        title: const Text('Meus Estabelecimentos'),
        actions: [
          if (!embedded && user != null)
            StreamBuilder<List<DeliveryOrder>>(
              stream: AppServices.firestore
                  .streamRestaurantOwnerOrders(user.uid),
              builder: (context, snapshot) {
                final pendingCount = (snapshot.data ?? const [])
                    .where((o) => OrderStatus.isActive(o.status))
                    .length;
                return TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const RestaurantOrdersPage(),
                      ),
                    );
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFF6B76),
                  ),
                  icon: Badge(
                    isLabelVisible: pendingCount > 0,
                    label: Text('$pendingCount'),
                    backgroundColor: const Color(0xFFEA1D2C),
                    child: const Icon(Icons.notifications_active_outlined),
                  ),
                  label: const Text(
                    'Pedidos',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                );
              },
            ),
        ],
      ),
      floatingActionButton: user == null
          ? null
          : FloatingActionButton.extended(
              heroTag: 'restaurants_portal_new_store_fab',
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const RestaurantFormPage(),
                  ),
                );
              },
              backgroundColor: const Color(0xFFEA1D2C),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_business_rounded),
              label: const Text('Novo estabelecimento'),
            ),
      body: user == null
          ? const Center(
              child: Text('Faça login para gerenciar seus estabelecimentos.'),
            )
          : StreamBuilder<List<RestaurantModel>>(
              stream: AppServices.firestore.streamOwnerRestaurants(user.uid),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: Color(0xFFEA1D2C)),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Erro ao carregar seus estabelecimentos.',
                        style: TextStyle(color: AppPalette.mutedOf(context)),
                      ),
                    ),
                  );
                }

                final restaurants = snapshot.data ?? const [];

                if (restaurants.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: AppPalette.selectedChipOf(context),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.storefront_rounded,
                              size: 48,
                              color: Color(0xFFEA1D2C),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Nenhum estabelecimento cadastrado',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Cadastre seu estabelecimento e adicione produtos ao catálogo para aparecer imediatamente na tela inicial do TrazAi.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppPalette.mutedOf(context),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const RestaurantFormPage(),
                                ),
                              );
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFEA1D2C),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
                            ),
                            icon: const Icon(Icons.add_business_rounded),
                            label: const Text('Cadastrar estabelecimento'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final availableWidth =
                        (constraints.maxWidth - 40).clamp(280.0, 1120.0);
                    final isWide = availableWidth >= 640;
                    final columns = availableWidth >= 1020
                        ? 3
                        : isWide
                        ? 2
                        : 1;
                    const spacing = 16.0;
                    final cardWidth = columns == 1
                        ? availableWidth
                        : ((availableWidth - spacing * (columns - 1)) / columns)
                            .clamp(300.0, 400.0);

                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 96),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (int index = 0;
                                  index < restaurants.length;
                                  index++)
                                SizedBox(
                                  key: ValueKey(restaurants[index].id),
                                  width: cardWidth,
                                  child: _buildStoreCard(
                                    context,
                                    restaurants[index],
                                    index,
                                  ),
                                ),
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

  Widget _buildStoreCard(
    BuildContext context,
    RestaurantModel restaurant,
    int index,
  ) {
    final isBlocked = !restaurant.isApproved;
    final i18n = AppServices.i18n;
    final country = i18n.countryName(AppRegion.fromCode(restaurant.countryCode));
    return MotionStagger(
      index: index,
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppPalette.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isBlocked
                ? AppPalette.crimson.withValues(alpha: 0.55)
                : AppPalette.borderOf(context),
            width: isBlocked ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.045),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: restaurant.brandColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: AppPalette.borderOf(context),
                    ),
                  ),
                  child: AppImage(
                    imageUrl: restaurant.logoUrl,
                    width: 48,
                    height: 48,
                    maxCacheDimension: 160,
                    borderRadius: BorderRadius.circular(13),
                    fallback: Icon(
                      restaurant.icon,
                      color: restaurant.brandColor,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        restaurant.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${i18n.categoryLabel(restaurant.category)} • ${restaurant.deliveryTime}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppPalette.mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: i18n.t('store_edit'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            RestaurantFormPage(restaurant: restaurant),
                      ),
                    );
                  },
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Excluir',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _confirmDelete(context, restaurant),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: Colors.red.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _StoreAvailability(restaurant: restaurant),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: ValueKey('store_insights_${restaurant.id}'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => StoreInsightsPage(store: restaurant),
              )),
              icon: const Icon(Icons.insights_rounded),
              label: Text(AppServices.i18n.t('store_insights')),
            ),
            if (restaurant.description.isNotEmpty) ...[
              const SizedBox(height: 9),
              Text(
                restaurant.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppPalette.mutedOf(context),
                  height: 1.35,
                ),
              ),
            ],
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 14.5,
                  color: AppPalette.mutedOf(context),
                ),
                const SizedBox(width: 4),
                Text(
                  country,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.inkOf(context),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    restaurant.address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppPalette.mutedOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: MotionPressScale(
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            RestaurantMenuPage(restaurant: restaurant),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.selectedChipOf(context),
                    foregroundColor: AppPalette.isDark(context)
                        ? const Color(0xFFFF9DA3)
                        : AppPalette.crimson,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.inventory_2_rounded, size: 17),
                  label: const Text(
                    'Gerenciar catálogo e produtos',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoreAvailability extends StatefulWidget {
  const _StoreAvailability({required this.restaurant});

  final RestaurantModel restaurant;

  @override
  State<_StoreAvailability> createState() => _StoreAvailabilityState();
}

class _StoreAvailabilityState extends State<_StoreAvailability> {
  bool _saving = false;

  Future<bool?> _confirmManualHours() {
    final i18n = AppServices.i18n;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(i18n.t('store_manual_title')),
        content: Text(i18n.t('store_manual_description')),
        scrollable: true,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(i18n.t('store_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(i18n.t('store_follow_schedule')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(i18n.t('store_open_now')),
          ),
        ],
      ),
    );
  }

  Future<void> _setOpen(bool enabled) async {
    final restaurant = widget.restaurant;
    if (_saving || !restaurant.isApproved) return;
    var useManualHours = false;
    if (enabled && !restaurant.withinOpeningHours) {
      final manual = await _confirmManualHours();
      if (!mounted || manual == null || !widget.restaurant.isApproved) return;
      if (!manual && widget.restaurant.isOpen) return;
      useManualHours = manual;
    }

    // O snapshot local pode mudar antes de o servidor aceitar a gravação.
    setState(() => _saving = true);
    try {
      await AppServices.firestore.setRestaurantOpenStatus(
        restaurant.id,
        enabled,
        useManualHours: useManualHours,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppServices.i18n.t('store_save_failed')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = widget.restaurant;
    return StoreHoursBuilder(
      active: restaurant.usesSchedule && restaurant.isApproved,
      builder: (context) => _buildStatus(context, restaurant.usesSchedule),
    );
  }

  Widget _buildStatus(BuildContext context, bool scheduled) {
    final restaurant = widget.restaurant;
    final i18n = AppServices.i18n;
    final blocked = !restaurant.isApproved;
    final now = scheduled && !blocked ? restaurant.localTime() : null;
    final open = !_saving && restaurant.effectiveIsOpen(now);
    final String titleKey;
    final String detail;
    final IconData icon;
    if (blocked) {
      titleKey = switch (restaurant.approvalStatus) {
        'suspenso' => 'store_suspended',
        'recusado' => 'store_rejected',
        _ => 'store_pending',
      };
      icon = Icons.visibility_off_outlined;
      final reason = restaurant.approvalReason?.trim() ?? '';
      detail = [i18n.t('store_hidden'), if (reason.isNotEmpty) reason].join('\n');
    } else if (_saving) {
      titleKey = 'store_saving';
      icon = Icons.sync_rounded;
      detail = '';
    } else if (!restaurant.isOpen) {
      titleKey = 'store_paused';
      icon = Icons.pause_circle_outline_rounded;
      detail = i18n.t(scheduled ? 'store_resume_schedule' : 'store_manual_paused');
    } else if (!open) {
      titleKey = 'store_outside_schedule';
      icon = Icons.schedule_rounded;
      detail = i18n.t('store_schedule_override');
    } else {
      titleKey = 'store_open';
      icon = Icons.store_rounded;
      detail = i18n.t(scheduled ? 'store_schedule' : 'store_manual_open');
    }

    final accent = blocked
        ? Theme.of(context).colorScheme.error
        : open
            ? AppPalette.selectedChipOf(
                context,
                light: const Color(0xFF116B3A),
                dark: const Color(0xFF86EFAC),
              )
            : AppPalette.inkOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: open
            ? AppPalette.selectedChipOf(
                context,
                light: AppPalette.emeraldSoft,
                dark: const Color(0xFF103425),
              )
            : AppPalette.subtleSurfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Row(
        children: [
          if (_saving && !blocked)
            const SizedBox.square(
              dimension: 17,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(icon, size: 17, color: accent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i18n.t(titleKey),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppPalette.mutedOf(context),
                    ),
                  ),
                ],
                if (now != null && !_saving) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${i18n.t('store_local_time')} · '
                    '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppPalette.inkOf(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Semantics(
            label: i18n.t('store_enable_orders'),
            child: Switch(
              key: Key('store_open_switch_${restaurant.id}'),
              value: open,
              activeTrackColor: AppPalette.emerald,
              onChanged: blocked || _saving ? null : _setOpen,
            ),
          ),
        ],
      ),
    );
  }
}

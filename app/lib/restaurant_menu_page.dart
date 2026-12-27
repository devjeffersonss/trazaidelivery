import 'package:material_ui/material_ui.dart';

import 'dish_form_page.dart';
import 'models/catalog_models.dart';
import 'services/app_services.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';
import 'widgets/sale_window.dart';
import 'widgets/liquid_glass_ui.dart';

class RestaurantMenuPage extends StatelessWidget {
  const RestaurantMenuPage({super.key, required this.restaurant});

  final RestaurantModel restaurant;

  String _formatPrice(double value) {
    return AppServices.region.formatPrice(value);
  }

  Future<void> _changeSection(
    BuildContext context,
    List<DishModel> dishes,
    String section,
  ) async {
    final t = AppServices.i18n.t;
    final items = dishes.where((d) => d.menuSection == section).toList();
    final value = await chooseSaleWindow(context, items.first.saleWindow);
    if (!context.mounted || value == null) return;
    try {
      await AppServices.firestore.setSectionWindow(
        items.map((d) => d.id).toList(),
        value.isEmpty ? null : value,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('window_saved'))));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
  }

  Future<void> _confirmDeleteDish(BuildContext context, DishModel dish) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Remover produto?'),
          content: Text('Deseja remover "${dish.name}" do catálogo?'),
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
              child: const Text('Remover'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await AppServices.firestore.deleteDish(dish.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${dish.name}" removido do catálogo.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível remover o produto.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final crimsonText = AppPalette.crimsonTextOf(context);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(
        title: Text('Catálogo • ${restaurant.name}'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DishFormPage(restaurant: restaurant),
            ),
          );
        },
        backgroundColor: AppPalette.crimsonDark,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo produto'),
      ),
      body: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: AppLiquidGlassSurface(
                margin: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                padding: const EdgeInsets.all(14),
                borderRadius: 18,
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: restaurant.brandColor
                            .withValues(alpha: isDark ? 0.2 : 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AppImage(
                        imageUrl: restaurant.logoUrl,
                        width: 48,
                        height: 48,
                        maxCacheDimension: 144,
                        borderRadius: BorderRadius.circular(12),
                        fallback: Icon(
                          restaurant.icon,
                          color: restaurant.brandColor,
                          size: 26,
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
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${restaurant.category} • ${restaurant.address}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: muted,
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
          Expanded(
            child: StreamBuilder<List<DishModel>>(
              stream: AppServices.firestore
                  .streamRestaurantDishes(restaurant.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppPalette.crimson),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'Erro ao carregar o catálogo.',
                      style: TextStyle(color: muted),
                    ),
                  );
                }

                final dishes = snapshot.data ?? const [];
                if (dishes.isEmpty) {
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
                              Icons.fastfood_rounded,
                              size: 44,
                              color: crimsonText,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Catálogo vazio',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Adicione produtos para que os clientes possam pedir diretamente na tela inicial.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, height: 1.4),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      DishFormPage(restaurant: restaurant),
                                ),
                              );
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppPalette.crimsonDark,
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Cadastrar primeiro produto'),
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
                    final columns = availableWidth >= 1000
                        ? 3
                        : isWide
                        ? 2
                        : 1;
                    const spacing = 14.0;
                    final cardWidth = columns == 1
                        ? availableWidth
                        : ((availableWidth - spacing * (columns - 1)) / columns)
                            .clamp(290.0, 380.0);

                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Wrap(
                              spacing: spacing,
                              runSpacing: spacing,
                              children: [
                                SizedBox(
                                  width: availableWidth,
                                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                                    for (final section in dishes.map((d) => d.menuSection).toSet())
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.schedule_rounded, size: 18),
                                        label: Text(AppServices.i18n.t(section)),
                                        onPressed: () => _changeSection(context, dishes, section),
                                      ),
                                  ]),
                                ),
                                for (int index = 0;
                                    index < dishes.length;
                                    index++)
                                  SizedBox(
                                    width: cardWidth,
                                    child: _buildDishManageCard(
                                      context,
                                      dishes[index],
                                      index,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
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

  Widget _buildDishManageCard(
    BuildContext context,
    DishModel dish,
    int index,
  ) {
    final isDark = AppPalette.isDark(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final crimsonText = AppPalette.crimsonTextOf(context);
    final successText =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final infoText = isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    final dangerText =
        isDark ? const Color(0xFFFF6873) : const Color(0xFFC62828);
    final hasImage = dish.imageUrl != null && dish.imageUrl!.trim().isNotEmpty;

    return MotionStagger(
      index: index,
      child: AppLiquidGlassSurface(
        padding: const EdgeInsets.all(16),
        borderRadius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  padding: const EdgeInsets.all(4),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: hasImage
                        ? Colors.white
                        : dish.accentColor
                            .withValues(alpha: isDark ? 0.18 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: AppImage(
                    imageUrl: dish.imageUrl,
                    width: 48,
                    height: 48,
                    fit: BoxFit.contain,
                    maxCacheDimension: 180,
                    borderRadius: BorderRadius.circular(8),
                    fallback: Icon(
                      dish.icon,
                      color: dish.accentColor,
                      size: 26,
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
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_formatPrice(dish.price)} • ${dish.prepTime}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: crimsonText,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Editar produto',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DishFormPage(
                          restaurant: restaurant,
                          dish: dish,
                        ),
                      ),
                    );
                  },
                  icon: Icon(Icons.edit_outlined, size: 20, color: ink),
                ),
                IconButton(
                  tooltip: 'Remover produto',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _confirmDeleteDish(context, dish),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: dangerText,
                  ),
                ),
              ],
            ),
            if (dish.description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                dish.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: muted, height: 1.35),
              ),
            ],
            const SizedBox(height: 10),
            if (dish.stockQuantity != null || dish.optionGroups.isNotEmpty) ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (dish.stockQuantity != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: dish.stockQuantity! > 0
                            ? AppPalette.selectedChipOf(
                                context,
                                light: const Color(0xFFEFF6FF),
                                dark: const Color(0xFF16253E),
                              )
                            : AppPalette.selectedChipOf(
                                context,
                                light: const Color(0xFFFFEBEE),
                                dark: const Color(0xFF3A151B),
                              ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 13,
                            color: dish.stockQuantity! > 0
                                ? infoText
                                : dangerText,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            dish.stockQuantity! > 0
                                ? 'Estoque: ${dish.stockQuantity} un.'
                                : 'Esgotado (0 un.)',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: dish.stockQuantity! > 0
                                  ? infoText
                                  : dangerText,
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: dish.stockQuantity! > 0
                                ? () => AppServices.firestore.updateDishStock(
                                      dish.id,
                                      dish.stockQuantity! - 1,
                                    )
                                : null,
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.remove_circle_outline,
                                size: 17,
                                color: dish.stockQuantity! > 0 ? ink : muted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => AppServices.firestore.updateDishStock(
                              dish.id,
                              dish.stockQuantity! + 1,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.add_circle_outline,
                                size: 17,
                                color: crimsonText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (dish.optionGroups.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: subtle,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: border),
                      ),
                      child: Text(
                        '${dish.optionGroups.length} grupo(s) de adicionais',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  dish.isInStock
                      ? 'Disponível no app'
                      : dish.stockQuantity == 0
                      ? 'Esgotado no estoque'
                      : 'Pausado no catálogo',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: dish.isInStock ? successText : muted,
                  ),
                ),
                Transform.scale(
                  scale: 0.88,
                  child: Switch(
                    value: dish.available,
                    activeTrackColor: AppPalette.crimson,
                    onChanged: (val) async {
                      try {
                        await AppServices.firestore
                            .setDishAvailability(dish.id, val);
                      } catch (_) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Erro ao atualizar disponibilidade.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

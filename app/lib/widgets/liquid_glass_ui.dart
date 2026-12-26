import 'package:flutter/foundation.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

enum AppGlassTone { dark, light, crimson, emerald }

/// Superfície Liquid Glass reutilizável baseada em `liquid_glass_renderer`.
///
/// - No Android e iOS (com Impeller / Flutter GPU): renderiza refração real
///   por shader GPU com borda especular e superelipse contínua (iOS 27 style).
/// - Na Web e em ambientes sem Flutter GPU: degrada automaticamente para
///   `FakeGlass` fosco de alta qualidade sem erros de renderização.
class AppLiquidGlass extends StatelessWidget {
  const AppLiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = 26,
    this.tone = AppGlassTone.dark,
    this.frost,
    this.padding,
    this.enableGlow = true,
    this.useBackdropGroup = false,
    this.shadows,
  });

  final Widget child;
  final double borderRadius;
  final AppGlassTone tone;
  final double? frost;
  final EdgeInsetsGeometry? padding;
  final bool enableGlow;
  final bool useBackdropGroup;
  final List<BoxShadow>? shadows;

  LiquidGlassSettings _buildSettings() {
    switch (tone) {
      case AppGlassTone.dark:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 12.0,
          tintAmount: 0.35,
        );
      case AppGlassTone.light:
        return LiquidGlassSettings.ios27RegularLight(
          frost: frost ?? 14.0,
          tintAmount: 0.3,
        );
      case AppGlassTone.crimson:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 10.0,
          tintAmount: 0.45,
        );
      case AppGlassTone.emerald:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 10.0,
          tintAmount: 0.4,
        );
    }
  }

  LiquidGlassAppearance _buildAppearance() {
    switch (tone) {
      case AppGlassTone.dark:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: AppPalette.obsidian.withValues(alpha: 0.72),
        );
      case AppGlassTone.light:
        return LiquidGlassAppearance.ios27RegularLight(
          tint: Colors.white.withValues(alpha: 0.78),
        );
      case AppGlassTone.crimson:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: AppPalette.crimson.withValues(alpha: 0.78),
        );
      case AppGlassTone.emerald:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: AppPalette.emerald.withValues(alpha: 0.76),
        );
    }
  }

  List<BoxShadow> _defaultShadows() {
    switch (tone) {
      case AppGlassTone.dark:
        return [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ];
      case AppGlassTone.light:
        return [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ];
      case AppGlassTone.crimson:
        return [
          BoxShadow(
            color: AppPalette.crimson.withValues(alpha: 0.34),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ];
      case AppGlassTone.emerald:
        return [
          BoxShadow(
            color: AppPalette.emerald.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ];
    }
  }

  Color _borderTint() {
    switch (tone) {
      case AppGlassTone.light:
        return Colors.white.withValues(alpha: 0.75);
      case AppGlassTone.dark:
      case AppGlassTone.crimson:
      case AppGlassTone.emerald:
        return Colors.white.withValues(alpha: 0.22);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shape = LiquidRoundedSuperellipse(borderRadius: borderRadius);
    final inner = padding != null ? Padding(padding: padding!, child: child) : child;
    final body = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: _borderTint(), width: 0.9),
      ),
      child: enableGlow
          ? GlassGlow(
              glowColor: tone == AppGlassTone.light
                  ? AppPalette.crimson.withValues(alpha: 0.14)
                  : Colors.white.withValues(alpha: 0.22),
              child: inner,
            )
          : inner,
    );

    final glass = LiquidGlass.withOwnLayer(
      shape: shape,
      fake: kIsWeb,
      useBackdropGroup: useBackdropGroup,
      settings: _buildSettings(),
      appearance: _buildAppearance(),
      shadows: shadows ?? _defaultShadows(),
      child: body,
    );

    return enableGlow ? GlassGlowLayer(child: glass) : glass;
  }
}

/// Barra de navegação flutuante em Liquid Glass para Cliente, Loja e Motoboy.
class AppLiquidGlassNavBar extends StatelessWidget {
  const AppLiquidGlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    this.accentColor = const Color(0xFFFF5C67),
    this.indicatorTint = AppPalette.crimson,
    this.useBackdropGroup = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;
  final Color accentColor;
  final Color indicatorTint;
  final bool useBackdropGroup;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: AppLiquidGlass(
          borderRadius: 28,
          tone: AppGlassTone.dark,
          frost: 14,
          useBackdropGroup: useBackdropGroup,
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              indicatorColor: indicatorTint.withValues(alpha: 0.28),
              iconTheme: WidgetStateProperty.resolveWith((states) {
                final selected = states.contains(WidgetState.selected);
                return IconThemeData(
                  color: selected ? accentColor : Colors.white70,
                );
              }),
              labelTextStyle: WidgetStateProperty.resolveWith((states) {
                final selected = states.contains(WidgetState.selected);
                return TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : Colors.white70,
                );
              }),
            ),
            child: NavigationBar(
              height: 66,
              backgroundColor: Colors.transparent,
              elevation: 0,
              selectedIndex: selectedIndex,
              onDestinationSelected: onDestinationSelected,
              destinations: destinations,
            ),
          ),
        ),
      ),
    );
  }
}

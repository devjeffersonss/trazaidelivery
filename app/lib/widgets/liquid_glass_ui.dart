import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

enum AppGlassTone { adaptive, dark, light, crimson, emerald, gold }

/// Superfície Liquid Glass com refração real (`liquid_glass_renderer`) para
/// barras de navegação, barras flutuantes, modais, cabeçalhos e cartões hero.
///
/// - Android / iOS (Impeller + Flutter GPU): shader de refração física + superelipse.
/// - Web / Desktop: degrada automaticamente para vidro fosco especular sem falhas.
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

  AppGlassTone _effectiveTone(BuildContext context) {
    if (tone == AppGlassTone.adaptive) {
      return AppPalette.isDark(context)
          ? AppGlassTone.dark
          : AppGlassTone.light;
    }
    return tone;
  }

  LiquidGlassSettings _buildSettings(AppGlassTone resolved) {
    switch (resolved) {
      case AppGlassTone.light:
        return LiquidGlassSettings.ios27RegularLight(
          frost: frost ?? 14.0,
          tintAmount: 0.30,
        );
      case AppGlassTone.crimson:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 11.0,
          tintAmount: 0.44,
        );
      case AppGlassTone.emerald:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 11.0,
          tintAmount: 0.40,
        );
      case AppGlassTone.gold:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 12.0,
          tintAmount: 0.38,
        );
      case AppGlassTone.dark:
      case AppGlassTone.adaptive:
        return LiquidGlassSettings.ios27RegularDark(
          frost: frost ?? 13.0,
          tintAmount: 0.36,
        );
    }
  }

  LiquidGlassAppearance _buildAppearance(AppGlassTone resolved) {
    switch (resolved) {
      case AppGlassTone.light:
        return LiquidGlassAppearance.ios27RegularLight(
          tint: Colors.white.withValues(alpha: 0.80),
        );
      case AppGlassTone.crimson:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: AppPalette.crimson.withValues(alpha: 0.78),
        );
      case AppGlassTone.emerald:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: AppPalette.emerald.withValues(alpha: 0.76),
        );
      case AppGlassTone.gold:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: const Color(0xFF281B0D).withValues(alpha: 0.82),
        );
      case AppGlassTone.dark:
      case AppGlassTone.adaptive:
        return LiquidGlassAppearance.ios27RegularDark(
          tint: AppPalette.obsidian.withValues(alpha: 0.74),
        );
    }
  }

  List<BoxShadow> _defaultShadows(AppGlassTone resolved) {
    switch (resolved) {
      case AppGlassTone.light:
        return [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ];
      case AppGlassTone.crimson:
        return [
          BoxShadow(
            color: AppPalette.crimson.withValues(alpha: 0.34),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ];
      case AppGlassTone.emerald:
        return [
          BoxShadow(
            color: AppPalette.emerald.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ];
      case AppGlassTone.gold:
        return [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ];
      case AppGlassTone.dark:
      case AppGlassTone.adaptive:
        return [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.26),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ];
    }
  }

  Color _borderTint(AppGlassTone resolved) {
    switch (resolved) {
      case AppGlassTone.light:
        return Colors.white.withValues(alpha: 0.82);
      case AppGlassTone.gold:
        return const Color(0xFFFBBF24).withValues(alpha: 0.38);
      case AppGlassTone.dark:
      case AppGlassTone.crimson:
      case AppGlassTone.emerald:
      case AppGlassTone.adaptive:
        return Colors.white.withValues(alpha: 0.22);
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _effectiveTone(context);
    final shape = LiquidRoundedSuperellipse(borderRadius: borderRadius);
    final inner =
        padding != null ? Padding(padding: padding!, child: child) : child;
    final body = CustomPaint(
      foregroundPainter: _SpecularGlassRimPainter(
        borderRadius: borderRadius,
        isLight: resolved == AppGlassTone.light,
        accentTint: resolved == AppGlassTone.crimson
            ? const Color(0xFFFF8A93)
            : resolved == AppGlassTone.gold
            ? const Color(0xFFFDE68A)
            : null,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: _borderTint(resolved), width: 0.8),
        ),
        child: enableGlow
            ? GlassGlow(
                glowColor: resolved == AppGlassTone.light
                    ? AppPalette.crimson.withValues(alpha: 0.12)
                    : Colors.white.withValues(alpha: 0.20),
                child: inner,
              )
            : inner,
      ),
    );

    final glass = LiquidGlass.withOwnLayer(
      shape: shape,
      fake: kIsWeb,
      useBackdropGroup: useBackdropGroup,
      settings: _buildSettings(resolved),
      appearance: _buildAppearance(resolved),
      shadows: shadows ?? _defaultShadows(resolved),
      child: body,
    );

    return enableGlow ? GlassGlowLayer(child: glass) : glass;
  }
}

/// Superfície Liquid Glass otimizada para 60fps em listas, grades, formulários e
/// cartões de conteúdo — combina brilho especular duplo, reflexo interno diagonal,
/// adaptação automática Light/Dark e `BackdropFilter` opcional para overlays.
class AppLiquidGlassSurface extends StatelessWidget {
  const AppLiquidGlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 22,
    this.useBackdropBlur = false,
    this.blurSigma = 18.0,
    this.tintColor,
    this.accentBorderColor,
    this.highlighted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final bool useBackdropBlur;
  final double blurSigma;
  final Color? tintColor;
  final Color? accentBorderColor;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final baseFill =
        tintColor ??
        (isDark
            ? const Color(0xFF161B26).withValues(
                alpha: useBackdropBlur ? 0.72 : 0.88,
              )
            : Colors.white.withValues(alpha: useBackdropBlur ? 0.78 : 0.92));

    Widget content = CustomPaint(
      foregroundPainter: _SpecularGlassRimPainter(
        borderRadius: borderRadius,
        isLight: !isDark,
        accentTint:
            accentBorderColor ?? (highlighted ? AppPalette.crimson : null),
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    Color.alphaBlend(
                      Colors.white.withValues(alpha: 0.055),
                      baseFill,
                    ),
                    baseFill,
                  ]
                : [
                    Colors.white.withValues(
                      alpha: useBackdropBlur ? 0.88 : 0.97,
                    ),
                    Color.alphaBlend(
                      const Color(0xFFF3F5FA).withValues(alpha: 0.65),
                      baseFill,
                    ),
                  ],
          ),
          boxShadow: [
            BoxShadow(
              color: highlighted
                  ? AppPalette.crimson.withValues(alpha: isDark ? 0.20 : 0.12)
                  : Colors.black.withValues(alpha: isDark ? 0.28 : 0.055),
              blurRadius: highlighted ? 24 : 18,
              offset: Offset(0, highlighted ? 8 : 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: child,
        ),
      ),
    );

    if (useBackdropBlur) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: content,
        ),
      );
    }

    if (margin != null) {
      return Padding(padding: margin!, child: content);
    }
    return content;
  }
}

/// Pílula / Badge em Liquid Glass (avaliações, status ao vivo, tags sobre imagens).
class AppLiquidGlassPill extends StatelessWidget {
  const AppLiquidGlassPill({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    this.borderRadius = 999,
    this.darkOverlay = false,
    this.tintColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool darkOverlay;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final isDark = darkOverlay || AppPalette.isDark(context);
    final bg =
        tintColor ??
        (isDark
            ? const Color(0xFF0F1117).withValues(alpha: 0.76)
            : Colors.white.withValues(alpha: 0.86));
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: CustomPaint(
          foregroundPainter: _SpecularGlassRimPainter(
            borderRadius: borderRadius,
            isLight: !isDark,
          ),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(borderRadius),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// AppBar translúcida em Liquid Glass Obsidian com reflexo especular inferior.
class AppLiquidGlassAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const AppLiquidGlassAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.bottom,
    this.centerTitle = false,
  });

  final Widget title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final PreferredSizeWidget? bottom;
  final bool centerTitle;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF0F1117).withValues(alpha: 0.88),
                const Color(0xFF1A1F2E).withValues(alpha: 0.86),
              ],
            ),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
                width: 0.9,
              ),
            ),
          ),
          child: AppBar(
            title: title,
            actions: actions,
            leading: leading,
            centerTitle: centerTitle,
            automaticallyImplyLeading: automaticallyImplyLeading,
            bottom: bottom,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            systemOverlayStyle: SystemUiOverlayStyle.light,
          ),
        ),
      ),
    );
  }
}

/// Envelope de Modal Bottom Sheet em Liquid Glass.
class AppLiquidGlassSheet extends StatelessWidget {
  const AppLiquidGlassSheet({
    super.key,
    required this.child,
    this.borderRadius = 28,
  });

  final Widget child;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    return ClipRRect(
      borderRadius: BorderRadius.vertical(top: Radius.circular(borderRadius)),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF141822).withValues(alpha: 0.88)
                : Colors.white.withValues(alpha: 0.90),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(borderRadius),
            ),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.95),
                width: 1.2,
              ),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: child,
          ),
        ),
      ),
    );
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

/// Desenha o anel especular duplo (luz intensa no topo-esquerdo + reflexo suave
/// no canto inferior-direito), assinatura ótica do Apple Liquid Glass.
class _SpecularGlassRimPainter extends CustomPainter {
  const _SpecularGlassRimPainter({
    required this.borderRadius,
    required this.isLight,
    this.accentTint,
  });

  final double borderRadius;
  final bool isLight;
  final Color? accentTint;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular(borderRadius),
    );

    final topLeftHighlight = accentTint != null
        ? Color.lerp(Colors.white, accentTint!, 0.45)!.withValues(
            alpha: isLight ? 0.85 : 0.48,
          )
        : Colors.white.withValues(alpha: isLight ? 0.92 : 0.26);
    final midEdge = accentTint != null
        ? accentTint!.withValues(alpha: isLight ? 0.28 : 0.22)
        : (isLight
              ? const Color(0xFFD5DAE6).withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.06));
    final bottomRightHighlight = accentTint != null
        ? accentTint!.withValues(alpha: isLight ? 0.36 : 0.30)
        : Colors.white.withValues(alpha: isLight ? 0.70 : 0.14);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomRight,
        [topLeftHighlight, midEdge, bottomRightHighlight],
        const [0.0, 0.52, 1.0],
      );

    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _SpecularGlassRimPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.isLight != isLight ||
        oldDelegate.accentTint != accentTint;
  }
}

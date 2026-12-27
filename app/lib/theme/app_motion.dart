import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Identidade de Motion Design e Tema do TrazAi
/// Baseada nos princípios de Motion Design (LottieFiles) e GSAP performance:
/// - Personalidade: Editorial Obsidian + Crimson (preciso, fluido, responsivo)
/// - Tipografia unificada: Plus Jakarta Sans (App Mobile, App Web, Admin e Landing)
/// - 100% GPU-composited (Transform + Opacity) com respeito a disableAnimations
class AppMotion {
  AppMotion._();

  // Ambient loops flag (disabled in widget tests so pumpAndSettle stays deterministic)
  static bool enableAmbientLoops = true;

  // Signature Easing Family
  static const Curve snappy = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve emphasized = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve accelerate = Cubic(0.3, 0.0, 1.0, 1.0);
  static const Curve pop = Cubic(0.175, 0.885, 0.32, 1.275);

  // Duration Palette
  static const Duration micro = Duration(milliseconds: 110);
  static const Duration quick = Duration(milliseconds: 160);
  static const Duration standard = Duration(milliseconds: 280);
  static const Duration expressive = Duration(milliseconds: 440);
}

class AppPalette {
  AppPalette._();

  static const Color crimson = Color(0xFFEA1D2C);
  static const Color crimsonDark = Color(0xFFC81421);
  static const Color crimsonText = Color(0xFFB9121E);
  static const Color crimsonTextDark = Color(0xFFFF6873);
  static const Color crimsonSoft = Color(0xFFFFF0F1);
  static const Color obsidian = Color(0xFF0F1117);
  static const Color obsidianSoft = Color(0xFF1A1E2A);
  static const Color canvas = Color(0xFFF4F5F9);
  static const Color ink = Color(0xFF14171F);
  static const Color muted = Color(0xFF646978);
  static const Color hairline = Color(0xFFE5E7EF);
  static const Color emerald = Color(0xFF16A34A);
  static const Color emeraldSoft = Color(0xFFECFDF3);

  static const Color darkCanvas = Color(0xFF0B0D12);
  static const Color darkSurface = Color(0xFF151923);
  static const Color darkSubtleSurface = Color(0xFF1E2433);
  static const Color darkBorder = Color(0xFF262C3D);
  static const Color darkInk = Color(0xFFF3F4F6);
  static const Color darkMuted = Color(0xFF9CA3AF);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color crimsonTextOf(BuildContext context) =>
      isDark(context) ? crimsonTextDark : crimsonText;

  static Color canvasOf(BuildContext context) =>
      isDark(context) ? darkCanvas : canvas;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : Colors.white;

  static Color subtleSurfaceOf(BuildContext context) =>
      isDark(context) ? darkSubtleSurface : const Color(0xFFF7F7F9);

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : hairline;

  static Color inkOf(BuildContext context) =>
      isDark(context) ? darkInk : ink;

  static Color mutedOf(BuildContext context) =>
      isDark(context) ? darkMuted : muted;

  static Color selectedChipOf(
    BuildContext context, {
    Color light = crimsonSoft,
    Color dark = const Color(0xFF431620),
  }) =>
      isDark(context) ? dark : light;
}

class _SmoothSlideFadeTransitionsBuilder extends PageTransitionsBuilder {
  const _SmoothSlideFadeTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;

    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.emphasized,
      reverseCurve: AppMotion.accelerate,
    );

    return FadeTransition(
      opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.0, 0.04),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

class AppTheme {
  AppTheme._();

  static const double controlRadius = 12;
  static const double cardRadius = 18;

  static const String fontFamily = 'PlusJakartaSans';

  static const SystemUiOverlayStyle darkHeaderOverlayStyle =
      SystemUiOverlayStyle(
    statusBarColor: AppPalette.obsidian,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  static const SystemUiOverlayStyle lightHeaderOverlayStyle =
      SystemUiOverlayStyle(
    statusBarColor: Colors.white,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
  );

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.crimson,
      primary: AppPalette.crimson,
      surface: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppPalette.canvas,
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          color: AppPalette.ink,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: AppPalette.ink,
        ),
        headlineSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: AppPalette.ink,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
          color: AppPalette.ink,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: AppPalette.ink,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          color: AppPalette.ink,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: AppPalette.ink,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: AppPalette.ink,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: AppPalette.muted,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.iOS: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.windows: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.macOS: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.linux: _SmoothSlideFadeTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.obsidian,
        surfaceTintColor: AppPalette.obsidian,
        foregroundColor: Colors.white,
        systemOverlayStyle: darkHeaderOverlayStyle,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.white),
        actionsIconTheme: IconThemeData(color: Colors.white),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: AppPalette.hairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          backgroundColor: AppPalette.crimsonDark,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: AppPalette.crimsonText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          side: const BorderSide(color: AppPalette.hairline),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppPalette.crimsonSoft,
        elevation: 8,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppPalette.crimsonText : AppPalette.muted,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(controlRadius)),
        backgroundColor: AppPalette.obsidian,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        actionTextColor: const Color(0xFFFF6873),
        closeIconColor: Colors.white70,
      ),
    );
  }

  static ThemeData get darkTheme {
    const darkCanvas = AppPalette.darkCanvas;
    const darkSurface = AppPalette.darkSurface;
    const darkHairline = AppPalette.darkBorder;
    const darkInk = AppPalette.darkInk;
    const darkMuted = AppPalette.darkMuted;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppPalette.crimson,
      brightness: Brightness.dark,
      primary: AppPalette.crimson,
      surface: darkSurface,
      onSurface: darkInk,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: darkCanvas,
      dividerColor: darkHairline,
      dividerTheme: const DividerThemeData(
        color: darkHairline,
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        textColor: darkInk,
        iconColor: Color(0xFFD1D5DB),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: darkSurface,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: darkSurface,
        surfaceTintColor: darkSurface,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppPalette.darkSubtleSurface,
        selectedColor: const Color(0xFF431620),
        checkmarkColor: Colors.white,
        side: const BorderSide(color: darkHairline),
        labelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: darkInk,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      textTheme: const TextTheme(
        displaySmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.6,
          color: darkInk,
        ),
        headlineMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: darkInk,
        ),
        headlineSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
          color: darkInk,
        ),
        titleLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.35,
          color: darkInk,
        ),
        titleMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: darkInk,
        ),
        titleSmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          color: darkInk,
        ),
        bodyLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: darkInk,
        ),
        bodyMedium: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: darkInk,
        ),
        bodySmall: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w500,
          color: darkMuted,
        ),
        labelLarge: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: darkInk,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.iOS: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.windows: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.macOS: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.linux: _SmoothSlideFadeTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.obsidian,
        surfaceTintColor: AppPalette.obsidian,
        foregroundColor: Colors.white,
        systemOverlayStyle: darkHeaderOverlayStyle,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.white),
        actionsIconTheme: IconThemeData(color: Colors.white),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(controlRadius),
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: darkHairline),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(44, 44),
          backgroundColor: AppPalette.crimsonDark,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(44, 44),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(controlRadius),
          ),
          side: const BorderSide(color: darkHairline),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(controlRadius),
          side: const BorderSide(color: darkHairline),
        ),
        backgroundColor: const Color(0xFF1E2433),
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: darkInk,
        ),
        actionTextColor: const Color(0xFFFF6873),
        closeIconColor: darkMuted,
      ),
    );
  }
}

/// Entrada coreografada GPU-friendly (Transform + Opacity) com respeito
/// automático a acessibilidade (`disableAnimations`).
class MotionEntrance extends StatefulWidget {
  const MotionEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = AppMotion.standard,
    this.offsetY = 16,
    this.curve = AppMotion.emphasized,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;
  final Curve curve;

  @override
  State<MotionEntrance> createState() => _MotionEntranceState();
}

class _MotionEntranceState extends State<MotionEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _translateY;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );
    final curved = CurvedAnimation(parent: _controller, curve: widget.curve);
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _translateY = Tween<double>(begin: widget.offsetY, end: 0.0).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
      return;
    }

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        return Opacity(
          opacity: _opacity.value,
          child: Transform.translate(
            offset: Offset(0, _translateY.value),
            child: child,
          ),
        );
      },
    );
  }
}

/// Micro-interação tátil de toque (Button Press pattern: scale 0.97 em 110ms + retorno elástico).
class MotionPressScale extends StatefulWidget {
  const MotionPressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.965,
  });

  final Widget child;
  final double pressedScale;

  @override
  State<MotionPressScale> createState() => _MotionPressScaleState();
}

class _MotionPressScaleState extends State<MotionPressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (!_pressed) setState(() => _pressed = true);
      },
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: _pressed ? AppMotion.micro : AppMotion.quick,
        curve: _pressed ? AppMotion.snappy : AppMotion.pop,
        child: widget.child,
      ),
    );
  }
}

/// Controlador de Error Shake corporativo (±10px, 360ms, sem overshoot).
class MotionShakeController extends ChangeNotifier {
  void trigger() => notifyListeners();
}

class MotionShake extends StatefulWidget {
  const MotionShake({
    super.key,
    required this.controller,
    required this.child,
  });

  final MotionShakeController controller;
  final Widget child;

  @override
  State<MotionShake> createState() => _MotionShakeState();
}

class _MotionShakeState extends State<MotionShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    widget.controller.addListener(_onTrigger);
  }

  void _onTrigger() {
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _anim.forward(from: 0);
  }

  @override
  void didUpdateWidget(covariant MotionShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTrigger);
      widget.controller.addListener(_onTrigger);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTrigger);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      child: widget.child,
      builder: (context, child) {
        final t = _anim.value;
        final decay = 1.0 - t;
        final offsetX = math.sin(t * math.pi * 5) * 10.0 * decay;
        return Transform.translate(
          offset: Offset(offsetX, 0),
          child: child,
        );
      },
    );
  }
}

/// Ponto pulsante ambiente (Camada Ambient para indicadores AO VIVO).
class MotionPulseDot extends StatefulWidget {
  const MotionPulseDot({
    super.key,
    this.color = AppPalette.emerald,
    this.size = 8,
  });

  final Color color;
  final double size;

  @override
  State<MotionPulseDot> createState() => _MotionPulseDotState();
}

class _MotionPulseDotState extends State<MotionPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enableAmbientLoops ||
        MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOutSine.transform(_controller.value);
        return SizedBox(
          width: widget.size * 1.8,
          height: widget.size * 1.8,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: 1.0 + t * 0.75,
                child: Opacity(
                  opacity: (1.0 - t) * 0.45,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Selo animado de sucesso com pop elástico (Success State pattern).
class MotionSuccessPop extends StatelessWidget {
  const MotionSuccessPop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.72, end: 1.0),
      duration: const Duration(milliseconds: 340),
      curve: AppMotion.pop,
      child: child,
      builder: (context, scale, child) {
        return Transform.scale(scale: scale, child: child);
      },
    );
  }
}

/// Stagger controlado (estilo GSAP stagger + regra <360ms do motion-design).
/// Limita automaticamente o atraso máximo para nunca atrasar listas longas.
class MotionStagger extends StatelessWidget {
  const MotionStagger({
    super.key,
    required this.index,
    required this.child,
    this.stepMs = 45,
    this.maxSteps = 7,
    this.offsetY = 14,
  });

  final int index;
  final Widget child;
  final int stepMs;
  final int maxSteps;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final clampedIndex = index < 0 ? 0 : (index > maxSteps ? maxSteps : index);
    return MotionEntrance(
      delay: Duration(milliseconds: clampedIndex * stepMs),
      offsetY: offsetY,
      child: child,
    );
  }
}

/// Elevação sutil no hover para Web/Desktop (100% GPU-composited via Transform).
class MotionHoverLift extends StatefulWidget {
  const MotionHoverLift({
    super.key,
    required this.builder,
    this.liftY = -3.0,
  });

  final Widget Function(BuildContext context, bool hovered) builder;
  final double liftY;

  @override
  State<MotionHoverLift> createState() => _MotionHoverLiftState();
}

class _MotionHoverLiftState extends State<MotionHoverLift> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: AnimatedSlide(
        offset: Offset.zero,
        duration: AppMotion.quick,
        child: AnimatedContainer(
          duration: disableAnim ? Duration.zero : AppMotion.quick,
          curve: AppMotion.snappy,
          transform: Matrix4.translationValues(
            0,
            (_hovered && !disableAnim) ? widget.liftY : 0,
            0,
          ),
          child: widget.builder(context, _hovered),
        ),
      ),
    );
  }
}

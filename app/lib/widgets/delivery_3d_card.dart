import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Cartão com perspectiva 3D nativa (Matrix4) e brilho especular reativo ao toque.
/// 100% GPU-composited, ultraleve (sem WebView), respeitando acessibilidade.
class Interactive3DTiltCard extends StatefulWidget {
  const Interactive3DTiltCard({
    super.key,
    required this.child,
    this.maxTilt = 0.085,
    this.borderRadius = 22,
  });

  final Widget child;
  final double maxTilt;
  final double borderRadius;

  @override
  State<Interactive3DTiltCard> createState() => _Interactive3DTiltCardState();
}

class _Interactive3DTiltCardState extends State<Interactive3DTiltCard> {
  double _rotX = 0.0;
  double _rotY = 0.0;
  Offset _glareAlignment = Offset.zero;
  bool _interacting = false;

  void _updateFromLocalPosition(Offset pos, Size size) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (size.width <= 0 || size.height <= 0) return;
    final nx = ((pos.dx / size.width) * 2 - 1).clamp(-1.0, 1.0);
    final ny = ((pos.dy / size.height) * 2 - 1).clamp(-1.0, 1.0);
    setState(() {
      _interacting = true;
      _rotY = -nx * widget.maxTilt;
      _rotX = ny * widget.maxTilt;
      _glareAlignment = Offset(nx, ny);
    });
  }

  void _resetTilt() {
    if (!_interacting && _rotX == 0 && _rotY == 0) return;
    setState(() {
      _interacting = false;
      _rotX = 0.0;
      _rotY = 0.0;
      _glareAlignment = Offset.zero;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) =>
              _updateFromLocalPosition(e.localPosition, constraints.biggest),
          onPointerMove: (e) =>
              _updateFromLocalPosition(e.localPosition, constraints.biggest),
          onPointerUp: (_) => _resetTilt(),
          onPointerCancel: (_) => _resetTilt(),
          child: TweenAnimationBuilder<Offset>(
            tween: Tween<Offset>(end: Offset(_rotX, _rotY)),
            duration: _interacting
                ? const Duration(milliseconds: 90)
                : const Duration(milliseconds: 340),
            curve: _interacting ? Curves.linear : AppMotion.emphasized,
            builder: (context, angles, child) {
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, 0.0014)
                ..rotateX(angles.dx)
                ..rotateY(angles.dy);
              return Transform(
                alignment: Alignment.center,
                transform: matrix,
                child: child,
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              child: Stack(
                children: [
                  widget.child,
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _interacting ? 0.16 : 0.0,
                        duration: AppMotion.quick,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(
                                _glareAlignment.dx,
                                _glareAlignment.dy,
                              ),
                              radius: 1.1,
                              colors: const [
                                Colors.white,
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Emblema 3D isométrico nativo da Moto + Bag Térmica + Pino GPS SaborJá.
/// Inspirado na hierarquia procedural da skill img2threejs (macro -> meso -> micro,
/// luz principal + brilho especular + sombra de contato + flutuação suave).
class DeliveryHero3DBadge extends StatefulWidget {
  const DeliveryHero3DBadge({
    super.key,
    this.size = 92,
    this.animate = true,
  });

  final double size;
  final bool animate;

  @override
  State<DeliveryHero3DBadge> createState() => _DeliveryHero3DBadgeState();
}

class _DeliveryHero3DBadgeState extends State<DeliveryHero3DBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.animate ||
        !AppMotion.enableAmbientLoops ||
        MediaQuery.disableAnimationsOf(context)) {
      _floatController.stop();
      _floatController.value = 0.0;
    } else if (!_floatController.isAnimating) {
      _floatController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _floatController,
        builder: (context, _) {
          final wave =
              math.sin(_floatController.value * math.pi) * (widget.size * 0.045);
          return CustomPaint(
            painter: _SculptedDelivery3DPainter(floatOffset: wave),
          );
        },
      ),
    );
  }
}

class _SculptedDelivery3DPainter extends CustomPainter {
  const _SculptedDelivery3DPainter({required this.floatOffset});

  final double floatOffset;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Contact shadow & crimson ambient stage ring
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.85),
        width: w * (0.68 - floatOffset * 0.008),
        height: h * 0.16,
      ),
      shadowPaint,
    );

    final ringPaint = Paint()
      ..color = AppPalette.crimson.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.85),
        width: w * 0.78,
        height: h * 0.2,
      ),
      ringPaint,
    );

    canvas.save();
    canvas.translate(0, -floatOffset);

    // 2. Isometric Thermal Delivery Box (3D cube faces: top, left crimson, right shaded)
    final cx = w * 0.5;
    final cy = h * 0.52;
    final bw = w * 0.29;
    final bh = h * 0.22;
    final sideH = h * 0.28;

    // Top face (clearcoat highlight)
    final topPath = Path()
      ..moveTo(cx, cy - bh)
      ..lineTo(cx + bw, cy - bh * 0.32)
      ..lineTo(cx, cy + bh * 0.34)
      ..lineTo(cx - bw, cy - bh * 0.32)
      ..close();
    final topPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFF5C67), Color(0xFFEA1D2C)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(cx - bw, cy - bh, bw * 2, bh * 1.4));
    canvas.drawPath(topPath, topPaint);

    // Left illuminated face
    final leftPath = Path()
      ..moveTo(cx - bw, cy - bh * 0.32)
      ..lineTo(cx, cy + bh * 0.34)
      ..lineTo(cx, cy + bh * 0.34 + sideH)
      ..lineTo(cx - bw, cy - bh * 0.32 + sideH)
      ..close();
    final leftPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFEA1D2C), Color(0xFFB91C1C)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(cx - bw, cy - bh, bw, sideH + bh));
    canvas.drawPath(leftPath, leftPaint);

    // Right deep-shaded face
    final rightPath = Path()
      ..moveTo(cx + bw, cy - bh * 0.32)
      ..lineTo(cx, cy + bh * 0.34)
      ..lineTo(cx, cy + bh * 0.34 + sideH)
      ..lineTo(cx + bw, cy - bh * 0.32 + sideH)
      ..close();
    final rightPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFC81421), Color(0xFF7F1D1D)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(cx, cy - bh, bw, sideH + bh));
    canvas.drawPath(rightPath, rightPaint);

    // Reflective white delivery stripe across front-left face
    final stripePath = Path()
      ..moveTo(cx - bw, cy + sideH * 0.36)
      ..lineTo(cx, cy + bh * 0.34 + sideH * 0.56)
      ..lineTo(cx, cy + bh * 0.34 + sideH * 0.72)
      ..lineTo(cx - bw, cy + sideH * 0.52)
      ..close();
    canvas.drawPath(
      stripePath,
      Paint()..color = Colors.white.withValues(alpha: 0.88),
    );

    // Crisp rim specular edge
    final edgePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(cx - bw, cy - bh * 0.32),
      Offset(cx, cy + bh * 0.34),
      edgePaint,
    );
    canvas.drawLine(
      Offset(cx, cy + bh * 0.34),
      Offset(cx + bw, cy - bh * 0.32),
      edgePaint,
    );

    // 3. Floating 3D Location Pin above the thermal box
    final pinY = cy - bh - h * 0.14 - floatOffset * 0.45;
    final pinRadius = w * 0.12;

    final pinCone = Path()
      ..moveTo(cx - pinRadius * 0.78, pinY + pinRadius * 0.35)
      ..lineTo(cx, pinY + pinRadius * 1.65)
      ..lineTo(cx + pinRadius * 0.78, pinY + pinRadius * 0.35)
      ..close();
    canvas.drawPath(pinCone, Paint()..color = const Color(0xFFB91C1C));

    final pinSpherePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.35),
        radius: 0.9,
        colors: const [Color(0xFFFF7A85), Color(0xFFEA1D2C), Color(0xFF991B1B)],
      ).createShader(
        Rect.fromCircle(center: Offset(cx, pinY), radius: pinRadius),
      );
    canvas.drawCircle(Offset(cx, pinY), pinRadius, pinSpherePaint);

    // Pearl white pin core
    canvas.drawCircle(
      Offset(cx, pinY),
      pinRadius * 0.42,
      Paint()..color = Colors.white,
    );

    // Live emerald LED dot on right face
    canvas.drawCircle(
      Offset(cx + bw * 0.5, cy + sideH * 0.46),
      w * 0.042,
      Paint()..color = const Color(0xFF22C55E),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SculptedDelivery3DPainter oldDelegate) {
    return oldDelegate.floatOffset != floatOffset;
  }
}

import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'forgot_password_page.dart';
import 'register_page.dart';
import 'services/app_services.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'services/role_router.dart';
import 'theme/app_motion.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _shakeController = MotionShakeController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  bool _isAppleLoading = false;

  bool get _isBusy => _isLoading || _isGoogleLoading || _isAppleLoading;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isBusy) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }

    setState(() => _isLoading = true);
    try {
      final user = await AppServices.auth.signInWithEmailAndPassword(
        email: _emailController.text,
        password: _passwordController.text,
      );
      final destination = await resolveHomeForUser(user);
      if (!mounted) return;
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute<void>(builder: (_) => destination));
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _completeSocialLogin(AuthUser user) async {
    try {
      final existing = await AppServices.firestore.getUserProfile(user.uid);
      if (existing == null) {
        final displayName = (user.displayName?.trim().isNotEmpty ?? false)
            ? user.displayName!.trim()
            : 'Cliente';
        await AppServices.firestore.upsertUserProfile(
          UserProfile(
            uid: user.uid,
            name: displayName,
            email: user.email?.trim() ?? '',
            phone: '',
            photoUrl: user.photoUrl,
            countryCode: AppServices.region.code,
            selectedAddress: '',
            savedAddresses: const [],
            favoriteRestaurantIds: const ['r1', 'r3'],
            accountType: 'cliente',
            approvalStatus: 'aprovado',
            isAnonymous: false,
          ),
          isNew: true,
        );
      }
    } catch (_) {
      // Continua para o roteamento mesmo se o perfil inicial falhar offline.
    }
    final destination = await resolveHomeForUser(user);
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute<void>(builder: (_) => destination));
  }

  Future<void> _handleGoogleLogin() async {
    if (_isBusy) return;
    setState(() => _isGoogleLoading = true);
    try {
      final user = await AppServices.auth.signInWithGoogle();
      await _completeSocialLogin(user);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  Future<void> _handleAppleLogin() async {
    if (_isBusy) return;
    setState(() => _isAppleLoading = true);
    try {
      final user = await AppServices.auth.signInWithApple();
      await _completeSocialLogin(user);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } finally {
      if (mounted) {
        setState(() => _isAppleLoading = false);
      }
    }
  }

  void _showError(String message) {
    _shakeController.trigger();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final borderColor = AppPalette.borderOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: mutedColor, fontWeight: FontWeight.w500),
      hintStyle: TextStyle(color: mutedColor.withValues(alpha: 0.78)),
      prefixIcon: Icon(icon, color: mutedColor),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        borderSide: const BorderSide(color: AppPalette.crimson, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.6),
      ),
    );
  }

  Widget _buildDesktopShowcase() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/brand/trazai-horizontal.png',
          height: 46,
          fit: BoxFit.contain,
          semanticLabel: 'TrazAi',
        ),
        const SizedBox(height: 22),
        AppLiquidGlassPill(
          darkOverlay: true,
          borderRadius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          tintColor: AppPalette.crimson.withValues(alpha: 0.18),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MotionPulseDot(color: Color(0xFFFF5C67), size: 7),
              SizedBox(width: 8),
              Text(
                'BRASIL & PORTUGAL • ENTREGA EM TEMPO REAL',
                style: TextStyle(
                  color: Color(0xFFFFB4BA),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Delivery rápido de tudo o que você precisa.',
          style: TextStyle(
            fontSize: 38,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: -1.1,
            height: 1.08,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Mercado, farmácia, bebidas, restaurantes e conveniência com rastreio ao vivo no mapa e código seguro na entrega.',
          style: TextStyle(
            fontSize: 15,
            height: 1.5,
            color: Colors.white.withValues(alpha: 0.74),
          ),
        ),
        const SizedBox(height: 26),
        Container(
          height: 250,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.42),
                blurRadius: 34,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/brand/hero-delivery.jpg',
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      const Color(0xFF0B0D12).withValues(alpha: 0.88),
                    ],
                    stops: const [0.35, 1.0],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(
                          colors: [Color(0xEB0F1117), Color(0xE01B2030)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x59000000),
                            blurRadius: 20,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFEA1D2C), Color(0xFFC81422)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: [
                                BoxShadow(
                                  color: AppPalette.crimson.withValues(
                                    alpha: 0.42,
                                  ),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.two_wheeler_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Text(
                                  'Pedido em rota • 15–25 min',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Pagamento seguro no app • Código de 4 dígitos',
                                  style: TextStyle(
                                    color: Color(0xFFCBD5E1),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF064E3B).withValues(
                                alpha: 0.85,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFF34D399).withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF34D399),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                const Text(
                                  'AO VIVO',
                                  style: TextStyle(
                                    color: Color(0xFF6EE7B7),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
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
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _buildFeaturePill(Icons.location_on_rounded, 'GPS automático'),
            _buildFeaturePill(Icons.verified_user_rounded, 'Lojas verificadas'),
            _buildFeaturePill(Icons.bolt_rounded, 'PIX, MB WAY & Cartão'),
          ],
        ),
      ],
    );
  }

  Widget _buildFeaturePill(IconData icon, String text) {
    return AppLiquidGlassPill(
      darkOverlay: true,
      borderRadius: 12,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      tintColor: Colors.white.withValues(alpha: 0.07),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFFFF6873)),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isBusy;
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);
    final accentTextColor = AppPalette.crimsonTextOf(context);
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    final authFormColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isWide) ...[
          MotionEntrance(
            offsetY: 14,
            child: Column(
              children: [
                SizedBox(
                  width: 245,
                  height: 70,
                  child: Interactive3DTiltCard(
                    borderRadius: 0,
                    child: Image.asset(
                      'assets/brand/trazai-horizontal.png',
                      width: 245,
                      height: 70,
                      semanticLabel: 'TrazAi',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Delivery rápido de tudo o que você precisa',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
        ],
        MotionEntrance(
          delay: const Duration(milliseconds: 90),
          offsetY: 18,
          child: MotionShake(
            controller: _shakeController,
            child: AppLiquidGlassSurface(
              useBackdropBlur: true,
              blurSigma: 22,
              borderRadius: 24,
              padding: EdgeInsets.all(isWide ? 28 : 24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Login',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: inkColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Entre para acompanhar pedidos, favoritos e entrega ao vivo.',
                      style: TextStyle(
                        fontSize: 13,
                        color: mutedColor,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 22),
                    TextFormField(
                      controller: _emailController,
                      enabled: !busy,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      style: TextStyle(
                        color: inkColor,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: _inputDecoration(
                        context,
                        label: AppServices.i18n.t('email_label'),
                        hint: 'seuemail@exemplo.com',
                        icon: Icons.email_outlined,
                      ),
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (text.isEmpty) {
                          return 'Informe seu e-mail';
                        }
                        if (!text.contains('@') || !text.contains('.')) {
                          return 'Informe um e-mail válido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      enabled: !busy,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _handleLogin(),
                      style: TextStyle(
                        color: inkColor,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: _inputDecoration(
                        context,
                        label: AppServices.i18n.t('password_label'),
                        hint: AppServices.i18n.t('password_label'),
                        icon: Icons.lock_outline_rounded,
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Mostrar senha'
                              : 'Ocultar senha',
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: mutedColor,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Informe sua senha';
                        }
                        if (value.length < 6) {
                          return 'A senha deve ter ao menos 6 caracteres';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ForgotPasswordPage(),
                                  ),
                                );
                              },
                        style: TextButton.styleFrom(
                          foregroundColor: accentTextColor,
                        ),
                        child: const Text(
                          'Esqueceu a senha?',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    MotionPressScale(
                      child: SizedBox(
                        height: 52,
                        child: FilledButton(
                          onPressed: busy ? null : _handleLogin,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.crimsonDark,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTheme.controlRadius,
                              ),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  AppServices.i18n.t('sign_in'),
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: Divider(color: borderColor)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'ou continue com',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: mutedColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: borderColor)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    MotionPressScale(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          key: const Key('login_google_button'),
                          onPressed: busy ? null : _handleGoogleLogin,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppPalette.subtleSurfaceOf(
                              context,
                            ),
                            foregroundColor: inkColor,
                            side: BorderSide(color: borderColor, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTheme.controlRadius,
                              ),
                            ),
                          ),
                          child: _isGoogleLoading
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: accentTextColor,
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const _GoogleMarkIcon(size: 20),
                                    const SizedBox(width: 10),
                                    Text(
                                      AppServices.i18n.t('sign_in_google'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    MotionPressScale(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          key: const Key('login_apple_button'),
                          onPressed: busy ? null : _handleAppleLogin,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.obsidian,
                            foregroundColor: Colors.white,
                            side: isDark
                                ? const BorderSide(
                                    color: AppPalette.darkBorder,
                                    width: 1.2,
                                  )
                                : BorderSide.none,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTheme.controlRadius,
                              ),
                            ),
                          ),
                          child: _isAppleLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.apple,
                                      size: 22,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Continuar com Apple',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 22),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Não tem uma conta?',
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const RegisterPage(),
                        ),
                      );
                    },
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFF6873),
              ),
              child: Text(
                AppServices.i18n.t('sign_up'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Scaffold(
        backgroundColor: AppPalette.obsidian,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0A0C12), Color(0xFF141824), Color(0xFF280F17)],
              stops: [0.0, 0.56, 1.0],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 40 : 24,
                  vertical: 24,
                ),
                child: isWide
                    ? ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              flex: 11,
                              child: MotionEntrance(
                                offsetY: 16,
                                child: _buildDesktopShowcase(),
                              ),
                            ),
                            const SizedBox(width: 56),
                            SizedBox(width: 448, child: authFormColumn),
                          ],
                        ),
                      )
                    : ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 468),
                        child: authFormColumn,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleMarkIcon extends StatelessWidget {
  const _GoogleMarkIcon({this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _GoogleMarkPainter());
  }
}

class _GoogleMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.42;
    final strokeWidth = size.width * 0.18;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final blue = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    final green = Paint()
      ..color = const Color(0xFF34A853)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final yellow = Paint()
      ..color = const Color(0xFFFBBC05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final red = Paint()
      ..color = const Color(0xFFEA4335)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawArc(rect, -0.15, 1.15, false, blue);
    canvas.drawArc(rect, 0.95, 1.5, false, green);
    canvas.drawArc(rect, 2.4, 1.15, false, yellow);
    canvas.drawArc(rect, 3.5, 1.95, false, red);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(
        center.dx - strokeWidth * 0.05,
        center.dy - strokeWidth * 0.5,
        radius + strokeWidth * 0.52,
        strokeWidth,
      ),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

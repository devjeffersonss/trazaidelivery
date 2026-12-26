import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/auth_service.dart';
import 'theme/app_motion.dart';
import 'widgets/delivery_3d_card.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _shakeController = MotionShakeController();

  bool _emailSent = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }

    setState(() => _isLoading = true);
    try {
      await AppServices.auth.sendPasswordResetEmail(_emailController.text);
      if (!mounted) return;
      setState(() => _emailSent = true);
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _shakeController.trigger();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleResend() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      await AppServices.auth.sendPasswordResetEmail(_emailController.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Link reenviado! Verifique sua caixa de entrada.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on AuthFailure catch (e) {
      if (!mounted) return;
      _shakeController.trigger();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Scaffold(
        backgroundColor: AppPalette.obsidian,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          systemOverlayStyle: AppTheme.darkHeaderOverlayStyle,
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(0xFF0F1117),
                Color(0xFF151925),
                Color(0xFF241018),
              ],
              stops: [0.0, 0.58, 1.0],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 468),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Image.asset(
                          'assets/brand/trazai-horizontal.png',
                          height: 52,
                          fit: BoxFit.contain,
                          semanticLabel: 'TrazAi',
                        ),
                      ),
                      const SizedBox(height: 24),
                      MotionEntrance(
                        offsetY: 16,
                        child: MotionShake(
                          controller: _shakeController,
                          child: Interactive3DTiltCard(
                            maxTilt: 0.04,
                            borderRadius: 24,
                            child: Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: AppPalette.surfaceOf(context),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: isDark
                                      ? AppPalette.darkBorder
                                      : Colors.white.withValues(alpha: 0.14),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.36 : 0.18,
                                    ),
                                    blurRadius: 28,
                                    offset: const Offset(0, 14),
                                  ),
                                ],
                              ),
                              child: _emailSent
                                  ? _buildSuccessState(context)
                                  : _buildFormState(context),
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
        ),
      ),
    );
  }

  Widget _buildFormState(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);
    final accentColor = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppPalette.crimson.withValues(
                    alpha: isDark ? 0.4 : 0.18,
                  ),
                ),
              ),
              child: Icon(
                Icons.lock_reset_rounded,
                size: 34,
                color: accentColor,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Esqueceu sua senha?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: inkColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Digite o e-mail cadastrado na sua conta TrazAi e enviaremos instruções para redefinir sua senha.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: mutedColor,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _emailController,
            enabled: !_isLoading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleReset(),
            style: TextStyle(
              color: inkColor,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              labelText: 'E-mail cadastrado',
              hintText: 'seuemail@exemplo.com',
              labelStyle: TextStyle(
                color: mutedColor,
                fontWeight: FontWeight.w500,
              ),
              hintStyle: TextStyle(color: mutedColor.withValues(alpha: 0.78)),
              prefixIcon: Icon(Icons.email_outlined, color: mutedColor),
              filled: true,
              fillColor: AppPalette.subtleSurfaceOf(context),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: borderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: AppPalette.crimson,
                  width: 1.6,
                ),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFDC2626)),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: Color(0xFFDC2626),
                  width: 1.6,
                ),
              ),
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
          const SizedBox(height: 20),
          MotionPressScale(
            child: SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _isLoading ? null : _handleReset,
                style: FilledButton.styleFrom(
                  backgroundColor: AppPalette.crimson,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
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
                    : const Text(
                        'Enviar link de recuperação',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: mutedColor,
            ),
            child: const Text(
              'Voltar para o login',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessState(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final emeraldFg = isDark ? const Color(0xFF4ADE80) : AppPalette.emerald;
    final accentColor = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: MotionSuccessPop(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppPalette.selectedChipOf(
                  context,
                  light: AppPalette.emeraldSoft,
                  dark: const Color(0xFF143A26),
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: emeraldFg.withValues(alpha: isDark ? 0.4 : 0.25),
                ),
              ),
              child: Icon(
                Icons.mark_email_read_rounded,
                size: 36,
                color: emeraldFg,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'E-mail enviado!',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: inkColor,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Enviamos um link de recuperação para:\n${_emailController.text.trim()}',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: mutedColor,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 24),
        MotionPressScale(
          child: SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.crimson,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'Voltar para o login',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _isLoading ? null : _handleResend,
          style: TextButton.styleFrom(
            foregroundColor: accentColor,
          ),
          child: Text(
            _isLoading ? 'Reenviando...' : 'Não recebeu? Reenviar e-mail',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

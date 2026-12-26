import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'homePage.dart';
import 'motoboy_shell_page.dart';
import 'partner_approval_gate.dart';
import 'restaurant_shell_page.dart';
import 'services/app_services.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';

import 'terms_of_use_page.dart';
import 'theme/app_motion.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({
    super.key,
    this.initialAccountType = 'cliente',
  });

  final String initialAccountType;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _vehicleController = TextEditingController(text: 'Moto');
  final _plateController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _referralController = TextEditingController();
  final _shakeController = MotionShakeController();

  late String _accountType;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _acceptedTerms = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _accountType = widget.initialAccountType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _vehicleController.dispose();
    _plateController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _referralController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }

    if (!_acceptedTerms) {
      _shakeController.trigger();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aceite os termos de uso para continuar.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      // Se veio do card na Home já autenticado, encerra a sessão atual antes de criar a nova conta
      if (AppServices.auth.currentUser != null) {
        try {
          await AppServices.auth.signOut();
        } catch (_) {}
      }

      final name = _nameController.text.trim();
      final email = _emailController.text.trim();
      final phone = _phoneController.text.trim();
      final vehicle = _accountType == 'motoboy'
          ? (_vehicleController.text.trim().isEmpty
              ? 'Moto'
              : _vehicleController.text.trim())
          : null;
      final activeRegion = AppServices.region.current;
      final rawPlate = _plateController.text
          .trim()
          .toUpperCase()
          .replaceAll(RegExp(r'[^A-Z0-9]'), '');
      final vehiclePlate = _accountType == 'motoboy' && rawPlate.isNotEmpty
          ? activeRegion.formatVehiclePlate(rawPlate)
          : null;

      final user = await AppServices.auth.registerWithEmailAndPassword(
        name: name,
        email: email,
        password: _passwordController.text,
      );

      final initialApprovalStatus =
          (_accountType == 'restaurante' || _accountType == 'motoboy')
              ? 'pendente'
              : 'aprovado';
      final rawReferral = _referralController.text
          .trim()
          .toUpperCase()
          .replaceAll(RegExp(r'[^A-Z0-9-]'), '');
      await AppServices.firestore.upsertUserProfile(
        UserProfile(
          uid: user.uid,
          name: name,
          email: email,
          phone: phone,
          selectedAddress: '',
          savedAddresses: const [],
          favoriteRestaurantIds: const ['r1', 'r3'],
          vehicle: vehicle,
          vehiclePlate: vehiclePlate,
          countryCode: activeRegion.code,
          accountType: _accountType,
          approvalStatus: initialApprovalStatus,
          documentsStatus:
              _accountType == 'motoboy' ? 'pendente_envio' : null,
          isAnonymous: false,
          referredByCode: rawReferral.length >= 4 ? rawReferral : '',

          preferredLanguage: AppServices.i18n.code,
          themeMode: AppServices.theme.code,
        ),
        isNew: true,
      );

      if (!mounted) return;
      final Widget destination;
      final String greeting;
      if (_accountType == 'restaurante') {
        destination = const PartnerApprovalGate(
          roleLabel: 'Estabelecimento',
          child: RestaurantShellPage(),
        );
        greeting = 'Cadastro enviado! Aguarde a aprovação do administrador.';
      } else if (_accountType == 'motoboy') {
        destination = const PartnerApprovalGate(
          roleLabel: 'Motoboy',
          child: MotoboyShellPage(),
        );
        greeting =
            'Cadastro criado! Envie seus documentos (RG/CNH e selfie) para aprovação.';
      } else {
        destination = const HomePage();
        greeting = 'Bem-vindo(a), $name!';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(greeting),
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => destination),
        (route) => false,
      );
    } on AuthFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content:
                Text('Não foi possível salvar seu perfil. Tente novamente.'),
            backgroundColor: Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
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
      labelStyle: TextStyle(
        color: mutedColor,
        fontWeight: FontWeight.w500,
      ),
      hintStyle: TextStyle(color: mutedColor.withValues(alpha: 0.78)),
      prefixIcon: Icon(icon, color: mutedColor),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
        borderSide: const BorderSide(color: AppPalette.crimson, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.6),
      ),
    );
  }

  Widget _buildAccountTypeCard(
    BuildContext context, {
    required String type,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = _accountType == type;
    final isDark = AppPalette.isDark(context);
    final accentColor = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;
    return Expanded(
      child: MotionPressScale(
        child: InkWell(
          key: Key('account_type_$type'),
          onTap: _isLoading ? null : () => setState(() => _accountType = type),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: AppMotion.quick,
            curve: AppMotion.snappy,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            decoration: BoxDecoration(
              color: selected
                  ? AppPalette.selectedChipOf(context)
                  : AppPalette.subtleSurfaceOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? AppPalette.crimson
                    : AppPalette.borderOf(context),
                width: selected ? 1.8 : 1,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  icon,
                  size: 24,
                  color: selected ? accentColor : AppPalette.mutedOf(context),
                ),
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? accentColor : AppPalette.inkOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: selected
                        ? accentColor.withValues(alpha: 0.85)
                        : AppPalette.mutedOf(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String get _submitButtonLabel {
    if (_accountType == 'restaurante') return 'Cadastrar como Estabelecimento';
    if (_accountType == 'motoboy') return 'Cadastrar como Motoboy';
    return 'Cadastrar como Cliente';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final accentTextColor =
        isDark ? const Color(0xFFFF6873) : AppPalette.crimson;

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
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Image.asset(
                          'assets/brand/trazai-horizontal.png',
                          height: 44,
                          fit: BoxFit.contain,
                          semanticLabel: 'TrazAi',
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _accountType == 'motoboy'
                            ? 'Cadastro de Motoboy'
                            : 'Criar conta',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.5,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Escolha o tipo de conta para começar no TrazAi.',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                      const SizedBox(height: 24),
                      MotionEntrance(
                        delay: const Duration(milliseconds: 70),
                        offsetY: 16,
                        child: MotionShake(
                          controller: _shakeController,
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
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Como você vai usar o app?',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                      color: inkColor,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      _buildAccountTypeCard(
                                        context,
                                        type: 'cliente',
                                        icon: Icons.shopping_bag_rounded,
                                        title: 'Cliente',
                                        subtitle: 'Pedir',
                                      ),
                                      const SizedBox(width: 8),
                                      _buildAccountTypeCard(
                                        context,
                                        type: 'restaurante',
                                        icon: Icons.storefront_rounded,
                                        title: 'Lojista',
                                        subtitle: 'Vender',
                                      ),
                                      const SizedBox(width: 8),
                                      _buildAccountTypeCard(
                                        context,
                                        type: 'motoboy',
                                        icon: Icons.delivery_dining_rounded,
                                        title: 'Motoboy',
                                        subtitle: 'Entregar',
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 20),
                                  TextFormField(
                                    controller: _nameController,
                                    enabled: !_isLoading,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    style: TextStyle(
                                      color: inkColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: _inputDecoration(
                                      context,
                                      label: _accountType == 'restaurante'
                                          ? 'Nome do responsável'
                                          : 'Nome completo',
                                      hint: 'Ex.: Maria Silva',
                                      icon: Icons.person_outline_rounded,
                                    ),
                                    validator: (value) {
                                      if (value == null ||
                                          value.trim().length < 3) {
                                        return 'Informe seu nome completo';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _emailController,
                                    enabled: !_isLoading,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    style: TextStyle(
                                      color: inkColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: _inputDecoration(
                                      context,
                                      label: 'E-mail',
                                      hint: 'seuemail@exemplo.com',
                                      icon: Icons.email_outlined,
                                    ),
                                    validator: (value) {
                                      final text = value?.trim() ?? '';
                                      if (text.isEmpty) {
                                        return 'Informe seu e-mail';
                                      }
                                      if (!text.contains('@') ||
                                          !text.contains('.')) {
                                        return 'Informe um e-mail válido';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _phoneController,
                                    enabled: !_isLoading,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.next,
                                    style: TextStyle(
                                      color: inkColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: _inputDecoration(
                                      context,
                                      label: 'Telefone / WhatsApp',
                                      hint:
                                          AppServices.region.current.phoneHint,
                                      icon: Icons.phone_outlined,
                                    ),
                                    validator: (value) {
                                      final region = AppServices.region.current;
                                      if (!region.isValidPhone(value ?? '')) {
                                        return region.phoneValidationError;
                                      }
                                      return null;
                                    },
                                  ),
                                  if (_accountType == 'motoboy') ...[
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      controller: _vehicleController,
                                      enabled: !_isLoading,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      textInputAction: TextInputAction.next,
                                      style: TextStyle(
                                        color: inkColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      decoration: _inputDecoration(
                                        context,
                                        label: 'Modelo da moto / veículo',
                                        hint:
                                            'Ex.: Moto Honda CG 160 / PCX 125',
                                        icon: Icons.two_wheeler_rounded,
                                      ),
                                      validator: (value) {
                                        if ((value?.trim().length ?? 0) < 2) {
                                          return 'Informe o modelo da moto';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      key: const Key('motoboy_plate_field'),
                                      controller: _plateController,
                                      enabled: !_isLoading,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      textInputAction: TextInputAction.next,
                                      style: TextStyle(
                                        color: inkColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[a-zA-Z0-9-]'),
                                        ),
                                        LengthLimitingTextInputFormatter(9),
                                        _UpperCaseTextFormatter(),
                                      ],
                                      decoration: _inputDecoration(
                                        context,
                                        label: AppServices
                                            .region.current.plateLabel,
                                        hint: AppServices.region.isPortugal
                                            ? 'Ex.: AA-00-AA ou 00-AA-00'
                                            : 'Ex.: ABC-1D23 ou ABC-1234',
                                        icon: Icons.pin_outlined,
                                      ),
                                      validator: (value) {
                                        final region =
                                            AppServices.region.current;
                                        final cleaned = (value ?? '')
                                            .trim()
                                            .toUpperCase()
                                            .replaceAll('-', '');
                                        if (cleaned.isEmpty) {
                                          return AppServices.region.isPortugal
                                              ? 'Informe a matrícula da moto'
                                              : 'Informe a placa da moto';
                                        }
                                        if (!region
                                            .isValidVehiclePlate(cleaned)) {
                                          return region.plateValidationError;
                                        }
                                        return null;
                                      },
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _passwordController,
                                    enabled: !_isLoading,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.next,
                                    style: TextStyle(
                                      color: inkColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: _inputDecoration(
                                      context,
                                      label: 'Senha',
                                      hint: 'Mínimo de 6 caracteres',
                                      icon: Icons.lock_outline_rounded,
                                      suffixIcon: IconButton(
                                        tooltip: _obscurePassword
                                            ? 'Mostrar senha'
                                            : 'Ocultar senha',
                                        onPressed: () {
                                          setState(
                                            () => _obscurePassword =
                                                !_obscurePassword,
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
                                      if (value == null || value.length < 6) {
                                        return 'A senha deve ter ao menos 6 caracteres';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    controller: _confirmPasswordController,
                                    enabled: !_isLoading,
                                    obscureText: _obscureConfirmPassword,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _handleRegister(),
                                    style: TextStyle(
                                      color: inkColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    decoration: _inputDecoration(
                                      context,
                                      label: 'Confirmar senha',
                                      hint: 'Repita sua senha',
                                      icon: Icons.lock_reset_rounded,
                                      suffixIcon: IconButton(
                                        tooltip: _obscureConfirmPassword
                                            ? 'Mostrar senha'
                                            : 'Ocultar senha',
                                        onPressed: () {
                                          setState(
                                            () => _obscureConfirmPassword =
                                                !_obscureConfirmPassword,
                                          );
                                        },
                                        icon: Icon(
                                          _obscureConfirmPassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          color: mutedColor,
                                        ),
                                      ),
                                    ),
                                    validator: (value) {
                                      if (value != _passwordController.text) {
                                        return 'As senhas não coincidem';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    key: const Key(
                                      'register_referral_code_field',
                                    ),
                                    controller: _referralController,
                                    enabled: !_isLoading,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    textInputAction: TextInputAction.done,
                                    style: TextStyle(
                                      color: inkColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'[a-zA-Z0-9-]'),
                                      ),
                                      LengthLimitingTextInputFormatter(16),
                                      _UpperCaseTextFormatter(),
                                    ],
                                    decoration: _inputDecoration(
                                      context,
                                      label: 'Código de indicação (opcional)',
                                      hint: 'Ex.: TRAZ-AB12',
                                      icon: Icons.card_giftcard_rounded,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Material(
                                    type: MaterialType.transparency,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        CheckboxListTile(
                                          value: _acceptedTerms,
                                          onChanged: _isLoading
                                              ? null
                                              : (value) {
                                                  setState(
                                                    () => _acceptedTerms =
                                                        value ?? false,
                                                  );
                                                },
                                          contentPadding: EdgeInsets.zero,
                                          dense: true,
                                          controlAffinity:
                                              ListTileControlAffinity.leading,
                                          activeColor: AppPalette.crimson,
                                          checkColor: Colors.white,
                                          side: BorderSide(
                                            color: mutedColor,
                                            width: 1.5,
                                          ),
                                          title: Text(
                                            'Aceito os Termos de Uso e a Política de Privacidade',
                                            style: TextStyle(
                                              fontSize: 13,
                                              height: 1.35,
                                              color: inkColor,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 44,
                                            bottom: 4,
                                          ),
                                          child: InkWell(
                                            key: const Key(
                                              'register_open_terms_link',
                                            ),
                                            onTap: () async {
                                              final accepted =
                                                  await Navigator.of(context)
                                                      .push<bool>(
                                                MaterialPageRoute<bool>(
                                                  builder: (_) =>
                                                      const TermsOfUsePage(
                                                    showAcceptAction: true,
                                                  ),
                                                ),
                                              );
                                              if (accepted == true && mounted) {
                                                setState(
                                                  () => _acceptedTerms = true,
                                                );
                                              }
                                            },
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 4,
                                                horizontal: 2,
                                              ),
                                              child: Text(
                                                'Ler termos completos e privacidade',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: accentTextColor,
                                                  decoration:
                                                      TextDecoration.underline,
                                                  decorationColor:
                                                      accentTextColor,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  MotionPressScale(
                                    child: SizedBox(
                                      height: 52,
                                      child: FilledButton(
                                        onPressed:
                                            _isLoading ? null : _handleRegister,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppPalette.crimson,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                        child: _isLoading
                                            ? const SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : Text(
                                                _submitButtonLabel,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                ),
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
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Já tem uma conta?',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withValues(alpha: 0.78),
                            ),
                          ),
                          TextButton(
                            onPressed: _isLoading
                                ? null
                                : () => Navigator.of(context).pop(),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFFF6873),
                            ),
                            child: const Text(
                              'Entrar',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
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
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

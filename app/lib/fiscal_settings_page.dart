import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/region_service.dart';
import 'theme/app_motion.dart';

class FiscalSettingsPage extends StatefulWidget {
  const FiscalSettingsPage({
    super.key,
    this.initialTaxId = '',
    this.initialLegalName = '',
    this.initialTaxRegime = '',
    this.initialStateRegistration = '',
    this.restaurantIds = const [],
  });

  final String initialTaxId;
  final String initialLegalName;
  final String initialTaxRegime;
  final String initialStateRegistration;
  final List<String> restaurantIds;

  @override
  State<FiscalSettingsPage> createState() => _FiscalSettingsPageState();
}

class _FiscalSettingsPageState extends State<FiscalSettingsPage> {
  final _formKey = GlobalKey<FormState>();
  final _shakeController = MotionShakeController();
  late final TextEditingController _taxIdCtrl;
  late final TextEditingController _legalNameCtrl;
  late final TextEditingController _secondaryRegCtrl;
  late String _selectedRegime;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _taxIdCtrl = TextEditingController(text: widget.initialTaxId);
    _legalNameCtrl = TextEditingController(text: widget.initialLegalName);
    _secondaryRegCtrl =
        TextEditingController(text: widget.initialStateRegistration);
    final options = AppServices.region.current.taxRegimeOptions;
    _selectedRegime = options.contains(widget.initialTaxRegime)
        ? widget.initialTaxRegime
        : options.first;
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _taxIdCtrl.dispose();
    _legalNameCtrl.dispose();
    _secondaryRegCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }

    final user = AppServices.auth.currentUser;
    if (user == null) return;

    final region = AppServices.region.current;
    final formattedTaxId = region.formatBusinessTaxId(_taxIdCtrl.text);
    final legalName = _legalNameCtrl.text.trim();
    final secondary = _secondaryRegCtrl.text.trim();

    setState(() => _isSaving = true);
    try {
      await AppServices.firestore.updateFiscalSettings(
        user.uid,
        taxId: formattedTaxId,
        legalName: legalName,
        taxRegime: _selectedRegime,
        stateRegistration: secondary,
        restaurantIds: widget.restaurantIds,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Configurações fiscais (${region.taxIdLabel}) salvas com sucesso!',
          ),
          backgroundColor: const Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop((
        taxId: formattedTaxId,
        legalName: legalName,
        taxRegime: _selectedRegime,
        stateRegistration: secondary,
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível salvar os dados fiscais. Tente novamente.',
          ),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final borderColor = AppPalette.borderOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: AppPalette.mutedOf(context)),
      prefixIcon: Icon(icon, size: 20, color: AppPalette.crimson),
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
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
        borderSide: const BorderSide(color: AppPalette.crimson, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final crimsonText = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;

    return ValueListenableBuilder<AppRegion>(
      valueListenable: AppServices.region,
      builder: (context, region, _) {
        final regimes = region.taxRegimeOptions;
        if (!regimes.contains(_selectedRegime)) {
          _selectedRegime = regimes.first;
        }

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.darkHeaderOverlayStyle,
          child: Scaffold(
            backgroundColor: AppPalette.canvasOf(context),
            appBar: AppBar(
              title: const Text('Configurações Fiscais'),
              backgroundColor: AppPalette.obsidian,
              foregroundColor: Colors.white,
              systemOverlayStyle: AppTheme.darkHeaderOverlayStyle,
            ),
            body: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppPalette.obsidian, Color(0xFF1B2030)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(24),
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppPalette.crimson.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.account_balance_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  region == AppRegion.pt
                                      ? 'Dados Fiscais • Portugal (NIF / IVA)'
                                      : 'Dados Fiscais • Brasil (CNPJ)',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  region == AppRegion.pt
                                      ? 'Número de Contribuinte (NIF/NIPC) validado conforme Autoridade Tributária.'
                                      : 'CNPJ validado conforme regra da Receita Federal para faturamento e repasses.',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                    height: 1.35,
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
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: MotionShake(
                          controller: _shakeController,
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: surface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      TextFormField(
                                        key: const Key('fiscal_tax_id_field'),
                                        controller: _taxIdCtrl,
                                        enabled: !_isSaving,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'[0-9./ -]'),
                                          ),
                                          LengthLimitingTextInputFormatter(
                                            region == AppRegion.pt ? 12 : 18,
                                          ),
                                        ],
                                        decoration: _inputDecoration(
                                          context,
                                          label: region.taxIdLabel,
                                          hint: region.taxIdHint,
                                          icon: Icons.badge_outlined,
                                        ),
                                        validator: (value) {
                                          if ((value ?? '').trim().isEmpty) {
                                            return 'Informe o ${region.taxIdLabel}';
                                          }
                                          if (!region
                                              .isValidBusinessTaxId(value!)) {
                                            return region.businessTaxIdError;
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        key: const Key(
                                          'fiscal_legal_name_field',
                                        ),
                                        controller: _legalNameCtrl,
                                        enabled: !_isSaving,
                                        textCapitalization:
                                            TextCapitalization.words,
                                        decoration: _inputDecoration(
                                          context,
                                          label: region.legalNameLabel,
                                          hint: region.legalNameHint,
                                          icon: Icons.business_rounded,
                                        ),
                                        validator: (value) {
                                          if ((value?.trim().length ?? 0) < 3) {
                                            return 'Informe a ${region.legalNameLabel}';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        region.taxRegimeLabel,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: muted,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: regimes.map((opt) {
                                          final selected =
                                              _selectedRegime == opt;
                                          return ChoiceChip(
                                            label: Text(
                                              opt,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: selected
                                                    ? crimsonText
                                                    : ink,
                                              ),
                                            ),
                                            selected: selected,
                                            backgroundColor:
                                                AppPalette.subtleSurfaceOf(
                                              context,
                                            ),
                                            selectedColor:
                                                AppPalette.selectedChipOf(
                                              context,
                                            ),
                                            side: BorderSide(
                                              color: selected
                                                  ? AppPalette.crimson
                                                      .withValues(alpha: 0.45)
                                                  : border,
                                            ),
                                            onSelected: _isSaving
                                                ? null
                                                : (_) => setState(
                                                      () =>
                                                          _selectedRegime = opt,
                                                    ),
                                          );
                                        }).toList(),
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        key: const Key(
                                          'fiscal_state_reg_field',
                                        ),
                                        controller: _secondaryRegCtrl,
                                        enabled: !_isSaving,
                                        decoration: _inputDecoration(
                                          context,
                                          label: region.secondaryTaxRegLabel,
                                          hint: region.secondaryTaxRegHint,
                                          icon: Icons.description_outlined,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: AppPalette.selectedChipOf(
                                      context,
                                      light: const Color(0xFFF0FDF4),
                                      dark: const Color(0xFF143A26),
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF22C55E)
                                              .withValues(alpha: 0.35)
                                          : const Color(0xFFBBF7D0),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.verified_user_rounded,
                                        color: isDark
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFF15803D),
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          region == AppRegion.pt
                                              ? 'Os dados fiscais (Contribuinte / NIF e Regime de IVA) são sincronizados com o seu estabelecimento e exibidos na nota do pedido.'
                                              : 'Os dados fiscais (CNPJ e Regime Tributário) são sincronizados com o seu estabelecimento e exibidos na nota do pedido.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: isDark
                                                ? const Color(0xFFBBF7D0)
                                                : const Color(0xFF166534),
                                            height: 1.4,
                                          ),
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
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    decoration: BoxDecoration(
                      color: surface,
                      border: Border(top: BorderSide(color: border)),
                      boxShadow: isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 12,
                                offset: const Offset(0, -4),
                              ),
                            ],
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 520;
                            final button = SizedBox(
                              width: isWide ? null : double.infinity,
                              height: 48,
                              child: MotionPressScale(
                                child: FilledButton.icon(
                                  key: const Key('fiscal_save_button'),
                                  onPressed: _isSaving ? null : _save,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppPalette.crimson,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: _isSaving
                                      ? const SizedBox(
                                          width: 17,
                                          height: 17,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.save_rounded,
                                          size: 18,
                                        ),
                                  label: Text(
                                    _isSaving
                                        ? 'Salvando dados fiscais...'
                                        : 'Salvar configurações fiscais',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            );
                            return isWide
                                ? Align(
                                    alignment: Alignment.centerRight,
                                    child: button,
                                  )
                                : button;
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

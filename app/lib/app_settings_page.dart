import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'fiscal_settings_page.dart';
import 'services/app_services.dart';
import 'services/i18n_service.dart';
import 'services/navigation_service.dart';
import 'services/region_service.dart';
import 'services/pricing_service.dart';
import 'terms_of_use_page.dart';
import 'theme/app_motion.dart';
import 'widgets/liquid_glass_ui.dart';

class AppSettingsPage extends StatefulWidget {
  const AppSettingsPage({
    super.key,
    this.userRole = 'cliente',
  });

  final String userRole;

  @override
  State<AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends State<AppSettingsPage> {
  bool _isDetectingGps = false;

  Future<void> _selectCountryManually(AppRegion region) async {
    HapticFeedback.selectionClick();
    AppServices.region.setRegion(region, manual: true);
    AppServices.i18n.syncWithRegion(region);
    final user = AppServices.auth.currentUser;
    if (user != null) {
      try {
        await AppServices.firestore
            .updateUserCountryCode(user.uid, region.code);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'País alterado para ${region.countryName} (${region.currencySymbol}). Regras regionais aplicadas!',
          ),
          backgroundColor: AppPalette.obsidian,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _selectLanguage(AppLanguage language) async {
    HapticFeedback.selectionClick();
    AppServices.i18n.setLanguage(language, manual: true);
    final user = AppServices.auth.currentUser;
    if (user != null) {
      try {
        await AppServices.firestore.updateUserPreferences(
          user.uid,
          preferredLanguage: language.code,
        );
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _selectThemeMode(ThemeMode mode) async {
    HapticFeedback.selectionClick();
    AppServices.theme.setMode(mode);
    final user = AppServices.auth.currentUser;
    if (user != null) {
      try {
        await AppServices.firestore.updateUserPreferences(
          user.uid,
          themeMode: AppServices.theme.code,
        );
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _detectByGpsNow() async {
    if (_isDetectingGps) return;
    HapticFeedback.mediumImpact();
    setState(() => _isDetectingGps = true);

    final detected = await AppServices.region.detectAndApplyFromGps(
      AppServices.location,
      force: true,
    );

    if (detected != null) {
      final user = AppServices.auth.currentUser;
      if (user != null) {
        try {
          await AppServices.firestore
              .updateUserCountryCode(user.uid, detected.code);
        } catch (_) {}
      }
    }

    if (!mounted) return;
    setState(() => _isDetectingGps = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            detected != null
                ? 'Localização detectada: ${detected.countryName} (${detected.currencySymbol})!'
                : 'Não foi possível identificar Brasil ou Portugal pelo GPS. Você pode selecionar manualmente abaixo.',
          ),
          backgroundColor: detected != null
              ? const Color(0xFF16A34A)
              : const Color(0xFFD97706),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Widget _buildRuleRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    final isDark = AppPalette.isDark(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppPalette.crimson),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppPalette.darkMuted : Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppPalette.inkOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCountryOptionCard(AppRegion region, AppRegion active) {
    final selected = region == active;
    final isDark = AppPalette.isDark(context);
    return Expanded(
      child: InkWell(
        key: Key('settings_country_${region.code.toLowerCase()}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => _selectCountryManually(region),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? AppPalette.obsidian
                : (isDark
                    ? AppPalette.darkSubtleSurface
                    : const Color(0xFFF8FAFC)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? AppPalette.crimson
                  : (isDark
                      ? AppPalette.darkBorder
                      : const Color(0xFFE2E8F0)),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppPalette.crimson
                          : (isDark
                              ? const Color(0xFF2B3245)
                              : const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      region.code,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: selected
                            ? Colors.white
                            : AppPalette.inkOf(context),
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF4ADE80),
                      size: 18,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                AppServices.i18n.countryName(region),
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppPalette.inkOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${region.currencyCode} (${region.currencySymbol}) • ${region.phoneDialCode}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? Colors.white70
                      : AppPalette.mutedOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportMyData() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Preparando exportação segura dos seus dados...'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    try {
      final data = await AppServices.backend.exportMyData();
      if (!mounted) return;
      if (data == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível exportar seus dados agora.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final pretty = const JsonEncoder.withIndent('  ').convert(data);
      await Clipboard.setData(ClipboardData(text: pretty));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Seus dados (LGPD / RGPD)'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'O arquivo JSON completo foi copiado para sua área de transferência.',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  SelectableText(
                    pretty.length > 2000
                        ? '${pretty.substring(0, 2000)}\n... (copiado completo)'
                        : pretty,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Erro ao exportar dados. Tente novamente.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteMyAccount() async {
    final confirmCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir conta permanentemente?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Esta ação é irreversível. Seu perfil, documentos e acesso serão removidos e seus pedidos antigos serão anonimizados conforme a LGPD / RGPD.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmCtrl,
              decoration: const InputDecoration(
                labelText: 'Digite EXCLUIR para confirmar',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () {
              if (confirmCtrl.text.trim().toUpperCase() == 'EXCLUIR') {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Excluir conta'),
          ),
        ],
      ),
    );
    confirmCtrl.dispose();
    if (confirmed != true || !mounted) return;

    try {
      final res = await AppServices.backend.deleteMyAccount();
      if (!mounted) return;
      if (res?['ok'] == true) {
        await AppServices.auth.signOut();
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível excluir a conta (verifique se há pedido em andamento).',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Erro ao excluir a conta. Tente novamente.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppServices.region,
        AppServices.theme,
        AppServices.i18n,
      ]),
      builder: (context, _) {
        final region = AppServices.region.current;
        final i18n = AppServices.i18n;
        final themeMode = AppServices.theme.current;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final autoDetect = AppServices.region.autoDetectByGps;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppTheme.darkHeaderOverlayStyle,
          child: Scaffold(
            backgroundColor: AppPalette.canvasOf(context),
            appBar: AppLiquidGlassAppBar(
              title: Text(i18n.t('app_settings')),
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 780),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  // 0. Aparência (Modo Escuro) e Idioma (PT-BR / PT-PT / EN)
                  AppLiquidGlassSurface(
                    key: const Key('settings_appearance_language_card'),
                    borderRadius: 20,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2A1822)
                                    : const Color(0xFFFFEBEE),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                isDark
                                    ? Icons.dark_mode_rounded
                                    : Icons.palette_outlined,
                                color: AppPalette.crimson,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                i18n.t('appearance_title'),
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              key: const Key('settings_theme_light'),
                              avatar: const Icon(Icons.light_mode_rounded,
                                  size: 16),
                              label: Text(i18n.t('theme_light')),
                              selected: themeMode == ThemeMode.light,
                              onSelected: (_) =>
                                  _selectThemeMode(ThemeMode.light),
                            ),
                            ChoiceChip(
                              key: const Key('settings_theme_dark'),
                              avatar: const Icon(Icons.dark_mode_rounded,
                                  size: 16),
                              label: Text(i18n.t('theme_dark')),
                              selected: themeMode == ThemeMode.dark,
                              onSelected: (_) =>
                                  _selectThemeMode(ThemeMode.dark),
                            ),
                            ChoiceChip(
                              key: const Key('settings_theme_system'),
                              avatar: const Icon(
                                Icons.settings_brightness_rounded,
                                size: 16,
                              ),
                              label: Text(i18n.t('theme_system')),
                              selected: themeMode == ThemeMode.system,
                              onSelected: (_) =>
                                  _selectThemeMode(ThemeMode.system),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Icon(
                              Icons.translate_rounded,
                              color: AppPalette.crimson,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              i18n.t('language_title'),
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              key: const Key('settings_lang_pt_br'),
                              label: const Text('Português (BR)'),
                              selected: i18n.current == AppLanguage.ptBr,
                              onSelected: (_) =>
                                  _selectLanguage(AppLanguage.ptBr),
                            ),
                            ChoiceChip(
                              key: const Key('settings_lang_pt_pt'),
                              label: const Text('Português (PT)'),
                              selected: i18n.current == AppLanguage.ptPt,
                              onSelected: (_) =>
                                  _selectLanguage(AppLanguage.ptPt),
                            ),
                            ChoiceChip(
                              key: const Key('settings_lang_en'),
                              label: const Text('English (EN)'),
                              selected: i18n.current == AppLanguage.en,
                              onSelected: (_) =>
                                  _selectLanguage(AppLanguage.en),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 1. País e Localização Automática
                  AppLiquidGlassSurface(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: AppPalette.selectedChipOf(context),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.public_rounded,
                                color: AppPalette.crimson,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    i18n.t('country_region_title'),
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    i18n.detectionSourceLabel(
                                      AppServices.region,
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppPalette.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Material(
                          type: MaterialType.transparency,
                          child: SwitchListTile(
                            key: const Key('settings_auto_region_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              i18n.t('auto_detect_gps_title'),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              i18n.t('auto_detect_gps_sub'),
                              style: const TextStyle(fontSize: 12),
                            ),
                            value: autoDetect,
                            activeTrackColor: AppPalette.emerald,
                            onChanged: (enabled) async {
                              AppServices.region.setAutoDetectByGps(enabled);
                              setState(() {});
                              if (enabled) {
                                await _detectByGpsNow();
                              }
                            },
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            key: const Key('settings_detect_gps_button'),
                            onPressed: _isDetectingGps ? null : _detectByGpsNow,
                            icon: _isDetectingGps
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location_rounded),
                            label: Text(
                              _isDetectingGps
                                  ? i18n.t('detecting_gps')
                                  : i18n.t('detect_gps_now'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          i18n.t('choose_country_manual'),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.mutedOf(context),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _buildCountryOptionCard(AppRegion.br, region),
                            const SizedBox(width: 10),
                            _buildCountryOptionCard(AppRegion.pt, region),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Regras Ativas do País Selecionado
                  AppLiquidGlassSurface(
                    key: const Key('settings_country_rules_card'),
                    borderRadius: 20,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.gavel_rounded,
                              color: AppPalette.inkOf(context),
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${i18n.t('active_rules_prefix')} • ${i18n.countryName(region)} (${region.currencySymbol})',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Divider(height: 1),
                        const SizedBox(height: 6),
                        _buildRuleRow(
                          icon: Icons.payments_rounded,
                          label: i18n.t('rule_currency_payments'),
                          value:
                              '${region.currencyCode} (${region.currencySymbol}) • ${region.acceptedPaymentsLabel}',
                        ),
                        if (widget.userRole != 'cliente') ...[
                          _buildRuleRow(
                            icon: Icons.account_balance_wallet_rounded,
                            label: i18n.t('rule_partner_payouts'),
                            value:
                                '${region.payoutMethodLabel} (${region.payoutHint})',
                          ),
                          _buildRuleRow(
                            icon: Icons.local_shipping_rounded,
                            label: i18n.t('rule_delivery_tariff'),
                            value: region.deliveryRuleSummary(
                              DeliveryPricingService.currentConfig,
                            ),
                          ),
                        ],
                        if (widget.userRole == 'restaurante')
                          _buildRuleRow(
                            icon: Icons.receipt_long_rounded,
                            label: i18n.t('rule_fiscal_doc'),
                            value:
                                '${region.taxIdLabel} • ${region.taxRuleSummary}',
                          ),
                        if (widget.userRole == 'motoboy')
                          _buildRuleRow(
                            icon: Icons.two_wheeler_rounded,
                            label:
                                '${i18n.t('rule_vehicle_id')} (${i18n.t('courier_role')})',
                            value: '${region.plateLabel} (${region.plateHint})',
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. Ajustes Gerais do Aplicativo
                  AppLiquidGlassSurface(
                    borderRadius: 20,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                            child: Text(
                              i18n.t('app_adjustments'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          SwitchListTile(
                            secondary: Icon(
                              AppServices.sound.enabled
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_off_rounded,
                              color: AppPalette.crimson,
                            ),
                            title: Text(i18n.t('notif_sounds_title')),
                            subtitle: Text(
                              i18n.t('notif_sounds_sub'),
                              style: const TextStyle(fontSize: 12),
                            ),
                            value: AppServices.sound.enabled,
                            activeTrackColor: AppPalette.crimson,
                            onChanged: (v) {
                              setState(() => AppServices.sound.enabled = v);
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.volume_up_rounded),
                            title: Text(i18n.t('test_alert_sound')),
                            trailing: const Icon(Icons.play_arrow_rounded),
                            onTap: () => AppServices.sound
                                .playNewOrderAlert(force: true),
                          ),
                          if (widget.userRole == 'restaurante') ...[
                          const Divider(height: 1),
                          ListTile(
                            key: const Key('settings_open_fiscal_tile'),
                            leading: const Icon(
                              Icons.account_balance_rounded,
                              color: AppPalette.crimson,
                            ),
                            title: Text(
                              '${i18n.t('fiscal_settings_title')} (${region.taxIdLabel})',
                            ),
                            subtitle: Text(
                              region == AppRegion.pt
                                  ? i18n.t('fiscal_settings_sub_pt')
                                  : i18n.t('fiscal_settings_sub_br'),
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () async {
                              final user = AppServices.auth.currentUser;
                              final profile = user != null
                                  ? await AppServices.firestore
                                      .getUserProfile(user.uid)
                                  : null;
                              if (!context.mounted) return;
                              await Navigator.of(context).push<void>(
                                MaterialPageRoute<void>(
                                  builder: (_) => FiscalSettingsPage(
                                    initialTaxId: profile?.taxId ?? '',
                                    initialLegalName: profile?.legalName ?? '',
                                    initialTaxRegime: profile?.taxRegime ?? '',
                                    initialStateRegistration:
                                        profile?.stateRegistration ?? '',
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                        if (widget.userRole == 'motoboy') ...[
                            const Divider(height: 1),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    i18n.t('nav_app_on_accept'),
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: CourierNavApp.values.map((opt) {
                                      final selected =
                                          AppServices.navigation.preferredApp ==
                                              opt;
                                      return ChoiceChip(
                                        label: Text(opt.shortName),
                                        selected: selected,
                                        onSelected: (_) {
                                          setState(() {
                                            AppServices.navigation
                                                .preferredApp = opt;
                                          });
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(
                              Icons.gps_fixed_rounded,
                              color: Color(0xFF0284C7),
                            ),
                            title: Text(i18n.t('gps_permissions_title')),
                            subtitle: Text(
                              i18n.t('gps_permissions_sub'),
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.open_in_new_rounded),
                            onTap: () =>
                                AppServices.location.openLocationSettings(),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            key: const Key('settings_terms_tile'),
                            leading: Icon(
                              Icons.description_outlined,
                              color: AppPalette.inkOf(context),
                            ),
                            title: Text(i18n.t('terms_title')),
                            subtitle: Text(
                              region == AppRegion.pt
                                  ? i18n.t('terms_sub_pt')
                                  : i18n.t('terms_sub_br'),
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const TermsOfUsePage(),
                                ),
                              );
                            },
                          ),
                          const Divider(height: 1),
                          ListTile(
                            key: const Key('settings_export_data_tile'),
                            leading: const Icon(
                              Icons.download_rounded,
                              color: Color(0xFF0F766E),
                            ),
                            title: const Text('Exportar meus dados (LGPD / RGPD)'),
                            subtitle: const Text(
                              'Baixe uma cópia em JSON do seu perfil e histórico.',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: _exportMyData,
                          ),
                          const Divider(height: 1),
                          ListTile(
                            key: const Key('settings_delete_account_tile'),
                            leading: const Icon(
                              Icons.delete_forever_rounded,
                              color: Color(0xFFDC2626),
                            ),
                            title: const Text(
                              'Excluir minha conta permanentemente',
                              style: TextStyle(
                                color: Color(0xFFDC2626),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: const Text(
                              'Remove seu acesso e anonimiza seus dados pessoais.',
                              style: TextStyle(fontSize: 12),
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              color: Color(0xFFDC2626),
                            ),
                            onTap: _confirmDeleteMyAccount,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

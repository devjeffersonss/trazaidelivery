import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_settings_page.dart';
import '../services/app_services.dart';
import '../services/region_service.dart';
import '../theme/app_motion.dart';

Future<void> switchAppRegion(
  BuildContext context,
  AppRegion next, {
  bool persistToProfile = true,
  bool showToast = true,
}) async {
  HapticFeedback.selectionClick();
  AppServices.region.setRegion(next);
  if (persistToProfile) {
    final user = AppServices.auth.currentUser;
    if (user != null) {
      try {
        await AppServices.firestore.updateUserCountryCode(user.uid, next.code);
      } catch (_) {}
    }
  }
  if (showToast && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Região alterada para ${next.countryName} (${next.currencySymbol} • ${next.payoutMethodLabel})',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }
}

class RegionTogglePill extends StatelessWidget {
  const RegionTogglePill({
    super.key,
    this.darkSurface = false,
    this.persistToProfile = false,
    this.onChanged,
  });

  final bool darkSurface;
  final bool persistToProfile;
  final ValueChanged<AppRegion>? onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppRegion>(
      valueListenable: AppServices.region,
      builder: (context, current, _) {
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: darkSurface
                ? Colors.white.withValues(alpha: 0.1)
                : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: darkSurface
                  ? Colors.white.withValues(alpha: 0.16)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: _buildOption(
                  context,
                  region: AppRegion.br,
                  selected: current == AppRegion.br,
                  key: const Key('region_select_br'),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _buildOption(
                  context,
                  region: AppRegion.pt,
                  selected: current == AppRegion.pt,
                  key: const Key('region_select_pt'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOption(
    BuildContext context, {
    required AppRegion region,
    required bool selected,
    required Key key,
  }) {
    return GestureDetector(
      key: key,
      onTap: () async {
        await switchAppRegion(
          context,
          region,
          persistToProfile: persistToProfile,
          showToast: false,
        );
        onChanged?.call(region);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? (darkSurface ? Colors.white : AppPalette.obsidian)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.public_rounded,
              size: 15,
              color: selected
                  ? (darkSurface ? AppPalette.obsidian : Colors.white)
                  : (darkSurface ? Colors.white70 : AppPalette.mutedOf(context)),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${region.countryName} (${region.currencySymbol})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? (darkSurface ? AppPalette.obsidian : Colors.white)
                      : (darkSurface ? Colors.white70 : AppPalette.inkOf(context)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RegionSettingsTile extends StatelessWidget {
  const RegionSettingsTile({
    super.key,
    this.userRole = 'cliente',
    this.onRegionChanged,
  });

  final String userRole;
  final ValueChanged<AppRegion>? onRegionChanged;

  Future<void> _openAppSettings(BuildContext context) async {
    final before = AppServices.region.current;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AppSettingsPage(userRole: userRole),
      ),
    );
    if (!context.mounted) return;
    if (AppServices.region.current != before) {
      onRegionChanged?.call(AppServices.region.current);
    } else {
      onRegionChanged?.call(AppServices.region.current);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppServices.region, AppServices.i18n]),
      builder: (context, _) {
        final region = AppServices.region.current;
        final i18n = AppServices.i18n;
        final modeLabel = AppServices.region.autoDetectByGps
            ? i18n.t('gps_auto_short')
            : i18n.t('manual_short');
        return ListTile(
          key: const Key('open_app_settings_tile'),
          leading: const Icon(Icons.settings_rounded, color: AppPalette.crimson),
          title: Text(i18n.t('app_settings_tile')),
          subtitle: Text(
            '${i18n.countryName(region)} (${region.currencySymbol}) • $modeLabel • ${i18n.t('app_settings_tile_sub_suffix')}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => _openAppSettings(context),
        );
      },
    );
  }
}

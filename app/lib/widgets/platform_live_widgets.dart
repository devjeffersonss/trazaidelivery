import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/platform_models.dart';
import '../services/app_services.dart';
import '../services/pricing_service.dart';
import '../theme/app_motion.dart';

/// Escuta `platform_config/default` em tempo real:
/// - Atualiza `DeliveryPricingService.currentConfig` automaticamente
/// - Quando `maintenanceMode == true`, exibe tela de aviso de manutenção
class PlatformLiveGate extends StatefulWidget {
  const PlatformLiveGate({super.key, required this.child});

  final Widget child;

  @override
  State<PlatformLiveGate> createState() => _PlatformLiveGateState();
}

class _PlatformLiveGateState extends State<PlatformLiveGate> {
  StreamSubscription<PlatformConfig>? _sub;
  PlatformConfig _config = DeliveryPricingService.currentConfig;

  @override
  void initState() {
    super.initState();
    _sub = AppServices.firestore.streamPlatformConfig().listen((config) {
      DeliveryPricingService.currentConfig = config;
      if (mounted) {
        setState(() => _config = config);
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_config.maintenanceMode) {
      return widget.child;
    }

    return Scaffold(
      key: const Key('platform_maintenance_overlay'),
      backgroundColor: AppPalette.obsidian,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(
                    color: AppPalette.surfaceOf(context),
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppPalette.selectedChipOf(context),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.build_circle_rounded,
                          color: AppPalette.crimsonTextOf(context),
                          size: 40,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        AppServices.i18n.t('maintenance_title'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _config.maintenanceMessage,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: AppPalette.mutedOf(context),
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.subtleSurfaceOf(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const MotionPulseDot(
                              color: AppPalette.crimson,
                              size: 8,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                AppServices.i18n.t('maintenance_reconnecting'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppPalette.inkOf(context),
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
    );
  }
}

/// Faixa de comunicados enviados em tempo real pelo painel gestor.
class PlatformAnnouncementsStrip extends StatefulWidget {
  const PlatformAnnouncementsStrip({
    super.key,
    required this.role,
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  });

  final String role; // cliente | restaurante | motoboy
  final EdgeInsetsGeometry padding;

  @override
  State<PlatformAnnouncementsStrip> createState() =>
      _PlatformAnnouncementsStripState();
}

class _PlatformAnnouncementsStripState
    extends State<PlatformAnnouncementsStrip> {
  final Set<String> _dismissedIds = {};

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AnnouncementModel>>(
      stream: AppServices.firestore.streamActiveAnnouncements(widget.role),
      builder: (context, snapshot) {
        final items = (snapshot.data ?? const <AnnouncementModel>[])
            .where((a) => !_dismissedIds.contains(a.id))
            .toList();
        if (items.isEmpty) return const SizedBox.shrink();

        return Padding(
          padding: widget.padding,
          child: Column(
            children: items.take(2).map((item) {
              final Color bg;
              final Color border;
              final Color accent;
              final IconData icon;

              if (item.severity == 'bonus') {
                bg = const Color(0xFFECFDF3);
                border = const Color(0xFF86EFAC);
                accent = const Color(0xFF15803D);
                icon = Icons.celebration_rounded;
              } else if (item.severity == 'alerta') {
                bg = const Color(0xFFFFF7ED);
                border = const Color(0xFFFDBA74);
                accent = const Color(0xFFC2410C);
                icon = Icons.campaign_rounded;
              } else {
                bg = const Color(0xFFEFF6FF);
                border = const Color(0xFF93C5FD);
                accent = const Color(0xFF1D4ED8);
                icon = Icons.notifications_active_rounded;
              }

              final dark = AppPalette.isDark(context);
              return Container(
                key: Key('announcement_card_${item.id}'),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                decoration: BoxDecoration(
                  color: dark ? AppPalette.subtleSurfaceOf(context) : bg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: dark ? AppPalette.borderOf(context) : border,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      icon,
                      color: dark ? AppPalette.inkOf(context) : accent,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: dark ? AppPalette.inkOf(context) : accent,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item.message,
                            style: TextStyle(
                              fontSize: 12,
                              color: dark
                                  ? AppPalette.mutedOf(context)
                                  : accent,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Dispensar',
                      onPressed: () =>
                          setState(() => _dismissedIds.add(item.id)),
                      icon: Icon(Icons.close_rounded, size: 18, color: accent),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}

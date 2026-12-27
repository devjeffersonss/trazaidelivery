import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_mapigrade/flutter_mapigrade.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Shared road map for the address picker, delivery tracking and courier demand.
class TrazAiMapLayer extends StatefulWidget {
  const TrazAiMapLayer({super.key, required this.overlays});

  final List<Widget> overlays;

  @override
  State<TrazAiMapLayer> createState() => _TrazAiMapLayerState();
}

class _TrazAiMapLayerState extends State<TrazAiMapLayer> {
  bool _fallback = false;

  @override
  Widget build(BuildContext context) {
    final useVector = !_fallback && MapigradeLayer.isSupported;
    final dark = AppPalette.isDark(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (useVector)
          MapigradeLayer(
            key: ValueKey(dark),
            style: StyleSource.url(
              dark
                  ? 'https://tiles.openfreemap.org/styles/dark'
                  : 'https://tiles.openfreemap.org/styles/liberty',
            ),
            onError: (error) {
              if (mounted && !_fallback) setState(() => _fallback = true);
            },
            children: widget.overlays,
          )
        else ...[
          TileLayer(
            urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
            maxNativeZoom: 18,
            userAgentPackageName: 'br.com.trazai.delivery',
          ),
          ...widget.overlays,
        ],
        Align(
          alignment: Alignment.bottomRight,
          child: ColoredBox(
            color: AppPalette.surfaceOf(context).withValues(alpha: 0.9),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Text(
                useVector
                    ? 'OpenFreeMap • © OpenMapTiles • © OpenStreetMap'
                    : '© Esri • HERE • OpenStreetMap',
                style: TextStyle(fontSize: 9, color: AppPalette.inkOf(context)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

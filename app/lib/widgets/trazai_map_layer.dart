import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_mapigrade/flutter_mapigrade.dart';
import 'package:material_ui/material_ui.dart';

import '../services/map_config.dart';
import '../theme/app_motion.dart';

/// Camada base unificada para os mapas do TrazAi (Endereço, Checkout, Rastreio e Demanda).
/// Suporta tiles vetoriais OpenFreeMap (Light/Dark) e fallback raster CARTO Voyager / Dark Matter
/// com paridade total de Dark Mode na Web e no Mobile.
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
    final hasMapbox = MapConfig.hasMapbox && !_fallback;
    final useVector = !hasMapbox && !_fallback && MapigradeLayer.isSupported;
    final dark = AppPalette.isDark(context);
    final rasterUrl = MapConfig.rasterTileUrl(
      dark: dark,
      allowMapbox: hasMapbox,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: dark ? const Color(0xFF0E121B) : const Color(0xFFEAECEF),
        ),
        if (useVector)
          MapigradeLayer(
            key: ValueKey('vec_$dark'),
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
            key: ValueKey('ras_${dark}_$hasMapbox'),
            urlTemplate: rasterUrl,
            errorTileCallback: hasMapbox
                ? (tile, error, stackTrace) {
                    if (mounted && !_fallback) setState(() => _fallback = true);
                  }
                : null,
            maxNativeZoom: 19,
            userAgentPackageName: 'br.com.trazai.delivery',
          ),
          ...widget.overlays,
        ],
        if (hasMapbox)
          Align(
            alignment: Alignment.bottomLeft,
            child: Image.asset('assets/brand/mapbox.png', width: 88),
          ),
        Align(
          alignment: Alignment.bottomRight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppPalette.surfaceOf(context).withValues(alpha: 0.86),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(7),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                MapConfig.attribution(
                  usingVector: useVector,
                  usingMapbox: hasMapbox,
                ),
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: AppPalette.mutedOf(context),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Marcador com halo pulsante suave para posição ao vivo (Motoboy ou GPS atual).
/// Respeita automaticamente `MediaQuery.disableAnimationsOf(context)`.
class TrazAiPulsingMapMarker extends StatefulWidget {
  const TrazAiPulsingMapMarker({
    super.key,
    required this.color,
    required this.icon,
    this.size = 42,
    this.iconSize = 21,
  });

  final Color color;
  final IconData icon;
  final double size;
  final double iconSize;

  @override
  State<TrazAiPulsingMapMarker> createState() => _TrazAiPulsingMapMarkerState();
}

class _TrazAiPulsingMapMarkerState extends State<TrazAiPulsingMapMarker>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (!_isWidgetTest) {
      _ctrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1650),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        _ctrl == null;
    final core = Container(
      width: widget.size * 0.78,
      height: widget.size * 0.78,
      decoration: BoxDecoration(
        color: widget.color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: widget.color.withValues(alpha: 0.45),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Icon(widget.icon, color: Colors.white, size: widget.iconSize),
    );

    if (reduceMotion) {
      return Center(child: core);
    }

    return AnimatedBuilder(
      animation: _ctrl!,
      builder: (context, child) {
        final t = Curves.easeOut.transform(_ctrl!.value);
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: widget.size * (0.68 + 0.32 * t),
              height: widget.size * (0.68 + 0.32 * t),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.color.withValues(alpha: 0.34 * (1 - t)),
              ),
            ),
            child!,
          ],
        );
      },
      child: core,
    );
  }
}

/// Barra flutuante compacta de controles de mapa (+, -, Recentralizar, Expandir).
class TrazAiMapControlBar extends StatelessWidget {
  const TrazAiMapControlBar({
    super.key,
    this.onZoomIn,
    this.onZoomOut,
    this.onRecenter,
    this.recenterHighlighted = false,
    this.recenterTooltip = 'Recentralizar mapa',
    this.onExpand,
    this.expandTooltip = 'Expandir mapa',
  });

  final VoidCallback? onZoomIn;
  final VoidCallback? onZoomOut;
  final VoidCallback? onRecenter;
  final bool recenterHighlighted;
  final String recenterTooltip;
  final VoidCallback? onExpand;
  final String expandTooltip;

  Widget _btn(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
    Key? buttonKey,
  }) {
    final isDark = AppPalette.isDark(context);
    final bg = active
        ? AppPalette.crimson
        : (isDark
              ? const Color(0xE6151923)
              : Colors.white.withValues(alpha: 0.94));
    final fg = active ? Colors.white : AppPalette.inkOf(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(
            color: active
                ? AppPalette.crimson
                : AppPalette.borderOf(context).withValues(alpha: 0.85),
          ),
        ),
        elevation: 2,
        shadowColor: Colors.black26,
        child: InkWell(
          key: buttonKey,
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 18, color: fg),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onExpand != null) ...[
          _btn(
            context,
            icon: Icons.open_in_full_rounded,
            tooltip: expandTooltip,
            onTap: onExpand!,
            buttonKey: const Key('map_control_expand'),
          ),
          const SizedBox(height: 6),
        ],
        if (onRecenter != null) ...[
          _btn(
            context,
            icon: Icons.my_location_rounded,
            tooltip: recenterTooltip,
            onTap: onRecenter!,
            active: recenterHighlighted,
            buttonKey: const Key('map_control_recenter'),
          ),
          const SizedBox(height: 6),
        ],
        if (onZoomIn != null)
          _btn(
            context,
            icon: Icons.add_rounded,
            tooltip: 'Aproximar',
            onTap: onZoomIn!,
            buttonKey: const Key('map_control_zoom_in'),
          ),
        if (onZoomIn != null && onZoomOut != null) const SizedBox(height: 5),
        if (onZoomOut != null)
          _btn(
            context,
            icon: Icons.remove_rounded,
            tooltip: 'Afastar',
            onTap: onZoomOut!,
            buttonKey: const Key('map_control_zoom_out'),
          ),
      ],
    );
  }
}

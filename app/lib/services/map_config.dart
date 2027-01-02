/// Configuração centralizada de mapas e rotas do TrazAi.
///
/// Para ativar o Mapbox (rotas com trânsito ao vivo, geocoding comercial e tiles @2x):
/// ```bash
/// flutter run --dart-define-from-file=.env.local
/// flutter build web --dart-define-from-file=.env.local
/// ```
/// Sem token configurado, o aplicativo utiliza automaticamente o modo gratuito
/// (OpenFreeMap vetorial + CARTO @2x + OSRM + BrasilAPI/ViaCEP + GeoAPI.pt + Nominatim).
class MapConfig {
  MapConfig._();

  static const String _envMapboxToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
  );

  static const String _envOsrmBaseUrl = String.fromEnvironment(
    'OSRM_BASE_URL',
    defaultValue: 'https://router.project-osrm.org',
  );

  static String? _overrideMapboxToken;
  static String? _overrideOsrmBaseUrl;

  /// Permite sobrescrever o token em tempo de execução ou em testes automatizados.
  static void configure({String? mapboxAccessToken, String? osrmBaseUrl}) {
    _overrideMapboxToken = mapboxAccessToken;
    _overrideOsrmBaseUrl = osrmBaseUrl;
  }

  static void reset() {
    _overrideMapboxToken = null;
    _overrideOsrmBaseUrl = null;
  }

  static String get mapboxAccessToken =>
      (_overrideMapboxToken ?? _envMapboxToken).trim();

  static bool get hasMapbox {
    final token = mapboxAccessToken;
    return token.startsWith('pk.') && token.length > 20;
  }

  static String get osrmBaseUrl {
    final url = (_overrideOsrmBaseUrl ?? _envOsrmBaseUrl).trim();
    return url.isEmpty ? 'https://router.project-osrm.org' : url;
  }

  /// URL de tiles raster @2x (Mapbox comercial quando ativo; CARTO Dark/Voyager no modo gratuito).
  static String rasterTileUrl({required bool dark, bool allowMapbox = true}) {
    if (hasMapbox && allowMapbox) {
      final styleId = dark ? 'mapbox/dark-v11' : 'mapbox/streets-v12';
      final token = Uri.encodeQueryComponent(mapboxAccessToken);
      return 'https://api.mapbox.com/styles/v1/$styleId/tiles/256/{z}/{x}/{y}@2x?access_token=$token';
    }
    return dark
        ? 'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png'
        : 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png';
  }

  static String attribution({
    required bool usingVector,
    required bool usingMapbox,
  }) {
    if (usingMapbox) return '© Mapbox • © OpenStreetMap';
    return usingVector
        ? 'OpenFreeMap • © OpenStreetMap'
        : '© CARTO • © OpenStreetMap';
  }
}

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'map_config.dart';
import 'pricing_service.dart';

class RouteResult {
  const RouteResult({
    required this.distanceKm,
    required this.durationMinutes,
    required this.polylinePoints,
    required this.isRealRoadRoute,
    this.providerName = 'OSRM',
  });

  final double distanceKm;
  final int durationMinutes;
  final List<LatLng> polylinePoints;
  final bool isRealRoadRoute;
  final String providerName;

  String get formattedDistance => DeliveryPricingService.formatKm(distanceKm);
  String get formattedEta => '~$durationMinutes min';
}

abstract class RoutingService {
  Future<RouteResult> calculateRoute({
    required LatLng origin,
    required LatLng destination,
  });
}

class _CachedRoute {
  const _CachedRoute(this.result, this.storedAt);
  final RouteResult result;
  final DateTime storedAt;
}

/// Serviço de roteamento real pelas ruas (moto/carro) com suporte a:
/// - **OSRM** (público ou VPS própria via [osrmBaseUrl])
/// - **Mapbox Directions** (opcional via [mapboxAccessToken], com trânsito)
/// - **Cache em memória (2 min)** e **fallback automático Haversine** offline.
class OsrmRoutingService implements RoutingService {
  OsrmRoutingService({
    this.osrmBaseUrl = 'https://router.project-osrm.org',
    this.mapboxAccessToken,
    this.client,
    this.timeout = const Duration(seconds: 6),
  });

  final String osrmBaseUrl;
  final String? mapboxAccessToken;
  final http.Client? client;
  final Duration timeout;

  final LinkedHashMap<String, _CachedRoute> _cache = LinkedHashMap();
  static const int _maxCacheEntries = 80;
  static const Duration _cacheTtl = Duration(minutes: 2);

  String _cacheKey(LatLng a, LatLng b) {
    String fmt(double v) => (v * 2500).round().toString(); // ~40m grid
    return '${fmt(a.latitude)},${fmt(a.longitude)}->${fmt(b.latitude)},${fmt(b.longitude)}';
  }

  RouteResult _fallbackRoute(LatLng origin, LatLng destination) {
    final km = DeliveryPricingService.calculateDistanceKm(
      restaurantLat: origin.latitude,
      restaurantLng: origin.longitude,
      customerLat: destination.latitude,
      customerLng: destination.longitude,
    );
    // Velocidade média urbana de moto ~26 km/h + margem de semáforos
    final mins = (km / 26.0 * 60.0).round().clamp(3, 95);
    return RouteResult(
      distanceKm: km,
      durationMinutes: mins,
      polylinePoints: [origin, destination],
      isRealRoadRoute: false,
      providerName: 'Estimativa',
    );
  }

  @override
  Future<RouteResult> calculateRoute({
    required LatLng origin,
    required LatLng destination,
  }) async {
    final key = _cacheKey(origin, destination);
    final cached = _cache[key];
    if (cached != null &&
        DateTime.now().difference(cached.storedAt) < _cacheTtl) {
      return cached.result;
    }

    final coords =
        '${origin.longitude.toStringAsFixed(6)},${origin.latitude.toStringAsFixed(6)};'
        '${destination.longitude.toStringAsFixed(6)},${destination.latitude.toStringAsFixed(6)}';

    final effectiveToken = (mapboxAccessToken ?? '').trim();
    final useMapbox = effectiveToken.startsWith('pk.');
    final effectiveOsrm = osrmBaseUrl.trim().isEmpty
        ? MapConfig.osrmBaseUrl
        : osrmBaseUrl.trim();
    final osrmUri = Uri.parse(
      '${effectiveOsrm.replaceAll(RegExp(r'/+$'), '')}/route/v1/driving/$coords'
      '?overview=full&geometries=geojson',
    );
    final mapboxUri = Uri.parse(
      'https://api.mapbox.com/directions/v5/mapbox/driving-traffic/$coords'
      '?geometries=geojson&overview=full&access_token=${Uri.encodeComponent(effectiveToken)}',
    );

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      Future<Map<String, dynamic>?> fetchRoute(Uri uri) async {
        try {
          final response = await httpClient
              .get(uri, headers: const {'Accept': 'application/json'})
              .timeout(timeout);
          if (response.statusCode != 200) return null;
          final routes = jsonDecode(response.body)['routes'];
          if (routes is! List || routes.isEmpty || routes.first is! Map) {
            return null;
          }
          final route = Map<String, dynamic>.from(routes.first as Map);
          final distance = route['distance'];
          if (distance is! num || !distance.isFinite || distance <= 0) {
            return null;
          }
          return route;
        } catch (_) {
          return null;
        }
      }

      final mapboxRoute = useMapbox ? await fetchRoute(mapboxUri) : null;
      final primary = mapboxRoute ?? await fetchRoute(osrmUri);
      if (primary == null) return _fallbackRoute(origin, destination);
      final meters = (primary['distance'] as num?)?.toDouble();
      final seconds = (primary['duration'] as num?)?.toDouble();
      if (meters == null || meters <= 0) {
        return _fallbackRoute(origin, destination);
      }

      final rawKm = meters / 1000.0;
      final roundedKm =
          (math.max(DeliveryPricingService.minDistanceKm, rawKm) * 10)
              .roundToDouble() /
          10;
      final durationMin = seconds != null && seconds > 0
          ? (seconds / 60.0).ceil().clamp(1, 180)
          : (roundedKm / 26.0 * 60.0).round().clamp(3, 95);

      final points = <LatLng>[];
      final geometry = primary['geometry'];
      if (geometry is Map && geometry['coordinates'] is List) {
        for (final coord in geometry['coordinates'] as List) {
          if (coord is List && coord.length >= 2) {
            final lng = (coord[0] as num?)?.toDouble();
            final lat = (coord[1] as num?)?.toDouble();
            if (lat != null && lng != null) {
              points.add(LatLng(lat, lng));
            }
          }
        }
      }
      if (points.length < 2) {
        points
          ..clear()
          ..addAll([origin, destination]);
      }

      final result = RouteResult(
        distanceKm: roundedKm,
        durationMinutes: durationMin,
        polylinePoints: points,
        isRealRoadRoute: true,
        providerName: mapboxRoute != null ? 'Mapbox' : 'OSRM',
      );
      _putCache(key, result);
      return result;
    } catch (_) {
      return _fallbackRoute(origin, destination);
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  void _putCache(String key, RouteResult result) {
    _cache.remove(key);
    _cache[key] = _CachedRoute(result, DateTime.now());
    while (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }
}

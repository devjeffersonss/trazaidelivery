import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'package:app/services/routing_service.dart';

void main() {
  group('OsrmRoutingService', () {
    const origin = LatLng(-15.7939, -47.8828);
    const destination = LatLng(-15.8050, -47.9010);

    test('interpreta GeoJSON real do OSRM e reutiliza cache na 2a chamada',
        () async {
      int httpCalls = 0;
      Uri? capturedUri;

      final mockClient = MockClient((request) async {
        httpCalls++;
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 4230.0,
                'duration': 710.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [-47.8828, -15.7939],
                    [-47.8890, -15.7975],
                    [-47.8960, -15.8012],
                    [-47.9010, -15.8050],
                  ],
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OsrmRoutingService(client: mockClient);
      final first = await service.calculateRoute(
        origin: origin,
        destination: destination,
      );
      final second = await service.calculateRoute(
        origin: origin,
        destination: destination,
      );

      expect(httpCalls, 1);
      expect(capturedUri?.host, 'router.project-osrm.org');
      expect(first.isRealRoadRoute, isTrue);
      expect(first.providerName, 'OSRM');
      expect(first.distanceKm, 4.2);
      expect(first.durationMinutes, 12);
      expect(first.polylinePoints.length, 4);
      expect(first.polylinePoints.first.latitude, closeTo(-15.7939, 0.0001));
      expect(first.polylinePoints.first.longitude, closeTo(-47.8828, 0.0001));
      expect(first.polylinePoints.last.latitude, closeTo(-15.8050, 0.0001));
      expect(second.distanceKm, first.distanceKm);
      expect(second.polylinePoints.length, 4);
    });

    test('usa endpoint Mapbox Directions com trânsito quando token é informado',
        () async {
      Uri? capturedUri;
      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode({
            'routes': [
              {
                'distance': 3100.0,
                'duration': 540.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [-47.8828, -15.7939],
                    [-47.9010, -15.8050],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });

      final service = OsrmRoutingService(
        mapboxAccessToken: 'pk.test_token_trazai',
        client: mockClient,
      );
      final result = await service.calculateRoute(
        origin: origin,
        destination: destination,
      );

      expect(capturedUri?.host, 'api.mapbox.com');
      expect(capturedUri?.path, contains('/driving-traffic/'));
      expect(result.isRealRoadRoute, isTrue);
      expect(result.providerName, 'Mapbox');
      expect(result.distanceKm, 3.1);
      expect(result.durationMinutes, 9);
    });

    test('tenta OSRM quando o Mapbox falha ou não devolve rota', () async {
      for (final offline in [true, false]) {
        final service = OsrmRoutingService(
          mapboxAccessToken: 'pk.test_public_token_for_mapbox',
          client: MockClient((req) async {
            if (req.url.host == 'api.mapbox.com') {
              if (offline) throw http.ClientException('offline');
              return http.Response('{"routes":[]}', 200);
            }
            expect(
              req.url.queryParameters.containsKey('access_token'),
              isFalse,
            );
            return http.Response(
              '{"routes":[{"distance":2000,"duration":300}]}',
              200,
            );
          }),
        );
        final route = await service.calculateRoute(
          origin: origin,
          destination: destination,
        );
        expect(route.providerName, 'OSRM');
      }
    });

    test('faz fallback gracioso para Haversine quando servidor retorna erro',
        () async {
      final mockClient = MockClient(
        (_) async => http.Response('Service Unavailable', 503),
      );

      final service = OsrmRoutingService(client: mockClient);
      final result = await service.calculateRoute(
        origin: origin,
        destination: destination,
      );

      expect(result.isRealRoadRoute, isFalse);
      expect(result.providerName, 'Estimativa');
      expect(result.distanceKm, greaterThan(0));
      expect(result.durationMinutes, greaterThanOrEqualTo(3));
      expect(result.polylinePoints.length, 2);
      expect(result.polylinePoints.first, origin);
      expect(result.polylinePoints.last, destination);
    });
  });
}

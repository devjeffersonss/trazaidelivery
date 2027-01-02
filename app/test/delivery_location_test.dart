import 'dart:convert';

import 'package:app/models/delivery_address.dart';
import 'package:app/services/app_services.dart';
import 'package:app/services/firestore_service.dart';
import 'package:app/services/location_service.dart';
import 'package:app/services/map_config.dart';
import 'package:app/services/postal_lookup_service.dart';
import 'package:app/services/region_service.dart';
import 'package:app/services/routing_service.dart';
import 'package:app/widgets/address_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';

const _lisbon = LatLng(38.7223, -9.1393);
const _paulista = LatLng(-23.5614, -46.6559);
const _portugal = DeliveryAddress(
  region: AppRegion.pt,
  street: 'Rua Augusta',
  number: '12',
  city: 'Lisboa',
  extra: '2º D',
  postalCode: '1100-048',
  point: _lisbon,
);

class _Locations extends GeolocatorLocationService {
  int lookups = 0;
  bool offline = false;
  LatLng? adjusted;

  @override
  Future<LocationResult> reverse(LatLng point) async {
    adjusted = point;
    return LocationResult(_portugal.withPoint(point), point);
  }

  @override
  Future<LocationResult> getCurrentAddress() async {
    throw const LocationFailure(
      'GPS indisponível',
      canOpenLocationSettings: true,
    );
  }

  @override
  Future<LocationResult> resolveAddress(DeliveryAddress address) async {
    lookups++;
    if (offline) throw const LocationFailure('Sem serviço', unavailable: true);
    expect(address.region, AppRegion.pt);
    return LocationResult(address.withPoint(_lisbon), _lisbon);
  }
}

void main() {
  test('GPS fora da cobertura e países vizinhos não podem virar destinos', () {
    for (final (point, code) in [
      (const LatLng(37.422, -122.084), 'US'),
      (const LatLng(40.9, -6.4), 'ES'),
      (const LatLng(-25.5, -54.7), 'PY'),
      (_lisbon, 'BR'),
      (_paulista, ''),
      (const LatLng(0, 0), 'BR'),
    ]) {
      expect(
        () => GeolocatorLocationService.parsePlaces(point, [
          Placemark(isoCountryCode: code),
        ]),
        throwsA(isA<LocationFailure>()),
      );
    }
  });

  test(
    'Portugal continental, Madeira, Açores, Brasil e Fernando de Noronha',
    () {
      for (final point in [
        _lisbon,
        const LatLng(32.65, -16.91),
        const LatLng(37.74, -25.67),
      ]) {
        expect(
          AppRegion.detectFromCoordinates(point.latitude, point.longitude),
          AppRegion.pt,
        );
      }
      for (final point in [_paulista, const LatLng(-3.85, -32.43)]) {
        expect(
          AppRegion.detectFromCoordinates(point.latitude, point.longitude),
          AppRegion.br,
        );
      }
    },
  );

  test(
    'Normaliza CEP e código postal, preserva zeros e rejeita outro formato',
    () {
      expect(
        DeliveryAddress.formatPostalCode('01310100', AppRegion.br),
        '01310-100',
      );
      expect(
        DeliveryAddress.formatPostalCode('1100 048', AppRegion.pt),
        '1100-048',
      );
      expect(
        DeliveryAddress.formatPostalCode('1100-048', AppRegion.br),
        isNull,
      );
      expect(
        DeliveryAddress.formatPostalCode('01310-100', AppRegion.pt),
        isNull,
      );
      expect(
        DeliveryAddress.formatPostalCode('1100-04X', AppRegion.pt),
        isNull,
      );
    },
  );

  test('Usa município se a cidade vier vazia, não duplica o número', () {
    final result = GeolocatorLocationService.parsePlaces(_paulista, const [
      Placemark(isoCountryCode: 'BR'),
      Placemark(
        isoCountryCode: 'br',
        street: 'Av. Paulista, 1578',
        subThoroughfare: '1578',
        locality: '',
        subAdministrativeArea: 'São Paulo',
        administrativeArea: 'SP',
        postalCode: '01310100',
      ),
    ]);
    expect(
      result.address,
      'Av. Paulista, 1578 - São Paulo - SP - 01310-100 - Brasil',
    );
    expect(result.details.point, _paulista);
    expect(
      _portugal.searchQuery,
      'Rua Augusta, 12, Lisboa, 1100-048, Portugal',
    );
    expect(_portugal.label, contains('2º D'));
  });

  test(
    'Perfil vazio, endereços antigos e coordenadas mantêm compatibilidade',
    () {
      final empty = UserProfile.fromMap('1', {'savedAddresses': []});
      expect(empty.savedAddresses, isEmpty);
      expect(empty.selectedAddress, isEmpty);
      final profile = UserProfile.fromMap('2', {
        'countryCode': 'PT',
        'selectedAddress': _portugal.label,
        'savedAddresses': ['Rua antiga', _portugal.toFirestore(), null, 2],
      });
      expect(profile.savedAddresses.length, 2);
      expect(profile.savedAddresses.first.region, isNull);
      expect(profile.savedAddresses.first.toFirestore(), 'Rua antiga');
      expect(profile.savedAddresses.last.label, profile.selectedAddress);
      expect(profile.savedAddresses.last.point, _lisbon);
      expect(profile.savedAddresses.last.region, AppRegion.pt);
      expect(
        DeliveryAddress.fromFirestore(
          _portugal.withPoint(_paulista).toFirestore(),
        ),
        isNull,
      );
    },
  );

  late _Locations service;
  setUp(() {
    service = _Locations();
    AppServices.location = service;
  });
  tearDown(AppServices.resetDefaults);

  Future<void> start(
    WidgetTester tester,
    ValueChanged<AddressSelection?> result,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result(
                  await showModalBottomSheet<AddressSelection>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const AddressPicker(
                      saved: [],
                      selected: null,
                      region: AppRegion.br,
                    ),
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> manual(WidgetTester tester) async {
    await tap(tester, 'Adicionar endereço');
    await tap(tester, 'Portugal');
    for (final entry in {
      'Rua ou avenida': 'Rua Augusta',
      'Porta': '12',
      'Localidade': 'Lisboa',
      'Código postal': '1100048',
    }.entries) {
      await tester.enterText(find.byKey(ValueKey(entry.key)), entry.value);
    }
  }

  testWidgets(
    'GPS indisponível permite digitar, conferir no mapa e trocar de país',
    (tester) async {
      AddressSelection? result;
      await start(tester, (r) => result = r);
      await tap(tester, 'Usar minha localização atual');
      expect(find.text('GPS indisponível'), findsOneWidget);
      expect(find.text('Abrir configurações'), findsOneWidget);
      await manual(tester);
      await tester.enterText(
        find.byKey(const ValueKey('Código postal')),
        '01310-100',
      );
      await tap(tester, 'Localizar no mapa');
      expect(find.text('Use 0000-000'), findsOneWidget);
      expect(service.lookups, 0);
      await tester.enterText(
        find.byKey(const ValueKey('Código postal')),
        '1100048',
      );
      await tap(tester, 'Localizar no mapa');
      expect(result, isNull);
      expect(find.text('Confirmar entrega aqui'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('Porta')), '15');
      await tester.pumpAndSettle();
      expect(find.text('Confirmar entrega aqui'), findsNothing);
      await tap(tester, 'Localizar no mapa');
      await tap(tester, 'Confirmar entrega aqui');
      expect(service.lookups, 2);
      expect(result!.selected!.region, AppRegion.pt);
      expect(result!.selected!.number, '15');
      expect(result!.selected!.postalCode, '1100-048');
      expect(result!.selected!.point, _lisbon);
    },
  );

  testWidgets('Ponto ajustado é verificado antes de salvar as coordenadas', (
    tester,
  ) async {
    AddressSelection? result;
    await start(tester, (r) => result = r);
    await manual(tester);
    await tap(tester, 'Localizar no mapa');
    final map = find.byType(FlutterMap);
    await tester.ensureVisible(map);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(map) + const Offset(55, 30));
    await tester.pump(const Duration(milliseconds: 600));
    await tap(tester, 'Confirmar entrega aqui');
    expect(service.adjusted, isNotNull);
    expect(service.adjusted, isNot(_lisbon));
    expect(result!.selected!.point, service.adjusted);
  });

  testWidgets(
    'Falha do serviço exige confirmação explícita, sem inventar ponto',
    (tester) async {
      service.offline = true;
      AddressSelection? result;
      await start(tester, (r) => result = r);
      await manual(tester);
      await tap(tester, 'Localizar no mapa');
      expect(result, isNull);
      await tap(tester, 'Salvar sem localização');
      expect(result!.selected!.point, isNull);
      expect(result!.selected!.city, 'Lisboa');
    },
  );

  test(
    'BrasilAPI v2 + failover ViaCEP (BR) e GeoAPI.pt (PT) consultam CEP e Código Postal',
    () async {
      var failBrasilApi = false;
      final client = MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('brasilapi.com.br/api/cep/v2/01310100')) {
          if (failBrasilApi) {
            return http.Response('{"type":"service_error"}', 503);
          }
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'cep': '01310100',
                'state': 'SP',
                'city': 'São Paulo',
                'neighborhood': 'Bela Vista',
                'street': 'Avenida Paulista',
                'location': {
                  'type': 'Point',
                  'coordinates': {
                    'longitude': '-46.6559',
                    'latitude': '-23.5614',
                  },
                },
              }),
            ),
            200,
          );
        }
        if (url.contains('viacep.com.br/ws/01310100/json')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'cep': '01310-100',
                'logradouro': 'Avenida Paulista',
                'bairro': 'Bela Vista',
                'localidade': 'São Paulo',
                'uf': 'SP',
              }),
            ),
            200,
          );
        }
        if (url.contains('json.geoapi.pt/cp/1100-048')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'CP': '1100-048',
                'Concelho': 'Lisboa',
                'Freguesia': 'Santa Maria Maior',
                'ruas': ['Rua Augusta'],
                'centroide': [38.7115, -9.1367],
              }),
            ),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final brInfo = await HttpPostalLookupService(
        client: client,
      ).lookup('01310100', AppRegion.br);
      expect(brInfo, isNotNull);
      expect(brInfo!.provider, 'BrasilAPI');
      expect(brInfo.street, 'Avenida Paulista');
      expect(brInfo.district, 'Bela Vista');
      expect(brInfo.city, 'São Paulo');
      expect(brInfo.state, 'SP');
      expect(brInfo.point, isNotNull);

      failBrasilApi = true;
      final viaCepInfo = await HttpPostalLookupService(
        client: client,
      ).lookup('01310-100', AppRegion.br);
      expect(viaCepInfo, isNotNull);
      expect(viaCepInfo!.provider, 'ViaCEP');
      expect(viaCepInfo.street, 'Avenida Paulista');
      expect(viaCepInfo.city, 'São Paulo');

      final ptInfo = await HttpPostalLookupService(
        client: client,
      ).lookup('1100048', AppRegion.pt);
      expect(ptInfo, isNotNull);
      expect(ptInfo!.provider, 'GeoAPI.pt');
      expect(ptInfo.street, 'Rua Augusta');
      expect(ptInfo.district, 'Santa Maria Maior');
      expect(ptInfo.city, 'Lisboa');
      expect(ptInfo.point, const LatLng(38.7115, -9.1367));
    },
  );

  test(
    'MapConfig + Mapbox Geocoding/Directions com failover automático para OSRM',
    () async {
      addTearDown(MapConfig.reset);
      MapConfig.configure(mapboxAccessToken: 'pk.test_public_token_for_mapbox');
      expect(MapConfig.hasMapbox, isTrue);
      expect(
        MapConfig.rasterTileUrl(dark: true),
        contains('api.mapbox.com/styles/v1/mapbox/dark-v11'),
      );

      MapConfig.configure(mapboxAccessToken: '');
      expect(MapConfig.hasMapbox, isFalse);
      expect(
        MapConfig.rasterTileUrl(dark: true),
        contains('basemaps.cartocdn.com/dark_all'),
      );

      MapConfig.configure(mapboxAccessToken: 'pk.test_public_token_for_mapbox');
      expect(MapConfig.hasMapbox, isTrue);

      for (final (point, country) in [(_paulista, 'br'), (_lisbon, 'pt')]) {
        final service = GeolocatorLocationService(
          httpClient: MockClient((req) async {
            expect(req.url.queryParameters['country'], country);
            expect(req.url.queryParameters.containsKey('limit'), isFalse);
            return http.Response(
              jsonEncode({
                'features': [
                  {
                    'text': 'Rua Central',
                    'place_type': ['address'],
                    'address': '42',
                  },
                ],
              }),
              200,
            );
          }),
        );
        final result = await service.reverse(point);
        expect(result.details.number, '42');
      }

      // Valida parseMapboxFeature e bloqueio de país vizinho (Espanha em caixa PT)
      final mbParsed = GeolocatorLocationService.parseMapboxFeature({
        'place_type': ['address'],
        'text': 'Avenida Paulista',
        'address': '1578',
        'center': [-46.6559, -23.5614],
        'context': [
          {'id': 'postcode.1', 'text': '01310-100'},
          {'id': 'neighborhood.1', 'text': 'Bela Vista'},
          {'id': 'place.1', 'text': 'São Paulo'},
          {'id': 'region.1', 'text': 'São Paulo', 'short_code': 'BR-SP'},
          {'id': 'country.1', 'text': 'Brasil', 'short_code': 'br'},
        ],
      });
      expect(mbParsed, isNotNull);
      expect(mbParsed!.details.region, AppRegion.br);
      expect(mbParsed.details.street, 'Avenida Paulista');
      expect(mbParsed.details.number, '1578');
      expect(mbParsed.details.state, 'SP');

      expect(
        () => GeolocatorLocationService.parseMapboxFeature({
          'place_type': ['place'],
          'text': 'Badajoz',
          'center': [-6.9706, 38.8794],
          'context': [
            {'id': 'country.1', 'text': 'España', 'short_code': 'es'},
          ],
        }),
        throwsA(isA<LocationFailure>()),
      );

      // Valida failover automático Mapbox -> OSRM no OsrmRoutingService
      var osrmCalled = false;
      final routingClient = MockClient((req) async {
        if (req.url.host == 'api.mapbox.com') {
          return http.Response('Unauthorized', 401);
        }
        osrmCalled = true;
        return http.Response(
          jsonEncode({
            'routes': [
              {
                'distance': 3400,
                'duration': 480,
                'geometry': {
                  'coordinates': [
                    [-46.6559, -23.5614],
                    [-46.6400, -23.5500],
                  ],
                },
              },
            ],
          }),
          200,
        );
      });
      final route = await OsrmRoutingService(
        mapboxAccessToken: MapConfig.mapboxAccessToken,
        client: routingClient,
      ).calculateRoute(
        origin: _paulista,
        destination: const LatLng(-23.5500, -46.6400),
      );
      expect(osrmCalled, isTrue);
      expect(route.isRealRoadRoute, isTrue);
      expect(route.providerName, 'OSRM');
      expect(route.distanceKm, 3.4);
      MapConfig.reset();
    },
  );

  test('Seleciona a morada portuguesa com o código postal correto', () async {
    MapConfig.configure(mapboxAccessToken: 'pk.test_public_token_for_mapbox');
    final location = GeolocatorLocationService(
      httpClient: MockClient((req) async {
        expect(req.url.queryParameters['country'], 'pt');
        return http.Response.bytes(utf8.encode(jsonEncode({
          'features': [
            for (final code in ['1100-049', '1100-048'])
              {
                'place_type': ['address'],
                'text': 'Rua Augusta',
                'address': '12',
                'center': [-9.1393, code == '1100-048' ? 38.7223 : 38.72],
                'context': [
                  {'id': 'postcode.1', 'text': code},
                  {'id': 'place.1', 'text': 'Lisboa'},
                  {'id': 'country.1', 'short_code': 'pt'},
                ],
              },
          ],
        })), 200);
      }),
    );
    final result = await location.resolveAddress(_portugal);
    expect(result.point, _lisbon);
    expect(result.approximate, isFalse);
  });

  testWidgets('CEP de Ceilândia rejeita Sobradinho e exige um ponto de entrega', (tester) async {
    MapConfig.configure(mapboxAccessToken: 'pk.test_public_token_for_mapbox');
    AppServices.location = GeolocatorLocationService(
      httpClient: MockClient((req) async {
        final area = req.url.queryParameters['types'] == 'postcode';
        final feature = {
          'place_type': [area ? 'postcode' : 'address'],
          'text': area ? '72238' : 'Conjunto A',
          if (!area) 'address': '37',
          'center': area ? [-48.118074, -15.856644] : [-47.758165, -15.645976],
          'context': [
            if (!area) {'id': 'postcode.1', 'text': '73270'},
            {'id': 'place.1', 'text': 'Brasília'},
            {'id': 'region.1', 'short_code': 'BR-DF'},
            {'id': 'country.1', 'short_code': 'br'},
          ],
        };
        return http.Response.bytes(utf8.encode(jsonEncode({'features': [feature]})), 200);
      }),
    );
    AppServices.postal = HttpPostalLookupService(
      client: MockClient((_) async => http.Response('Not found', 404)),
    );
    await start(tester, (_) {});
    await tap(tester, 'Adicionar endereço');
    for (final entry in {
      'Rua ou avenida': 'Quadra SHPS Quadra 702 Conjunto A',
      'Número': '37',
      'Cidade': 'Brasília',
      'Estado ou UF': 'DF',
      'CEP': '72238-503',
    }.entries) {
      await tester.enterText(find.byKey(ValueKey(entry.key)), entry.value);
    }
    await tester.pumpAndSettle();
    await tap(tester, 'Localizar no mapa');
    expect(find.textContaining('Encontrado no mapa'), findsNothing);
    final button = find.byKey(const Key('save_new_address_button'));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    final map = find.byType(FlutterMap);
    expect(tester.widget<FlutterMap>(map).options.initialCenter,
        const LatLng(-15.856644, -48.118074));
    await tester.ensureVisible(map);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(map) + const Offset(45, 0));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets(
    'AddressEditor preenche Rua, Bairro, Cidade e UF automaticamente ao digitar CEP',
    (tester) async {
      AppServices.postal = HttpPostalLookupService(
        client: MockClient((req) async {
          if (req.url.toString().contains('01310100')) {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'cep': '01310100',
                  'state': 'SP',
                  'city': 'São Paulo',
                  'neighborhood': 'Bela Vista',
                  'street': 'Avenida Paulista',
                }),
              ),
              200,
            );
          }
          return http.Response('Not found', 404);
        }),
      );

      await start(tester, (_) {});
      await tap(tester, 'Adicionar endereço');
      await tester.enterText(find.byKey(const ValueKey('CEP')), '01310100');
      await tester.pumpAndSettle();

      final streetField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('Rua ou avenida')),
      );
      final cityField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('Cidade')),
      );
      final stateField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('Estado ou UF')),
      );
      expect(streetField.controller!.text, 'Avenida Paulista');
      expect(cityField.controller!.text, 'São Paulo');
      expect(stateField.controller!.text, 'SP');
      expect(find.text('Preenchido via BrasilAPI'), findsOneWidget);
    },
  );
}

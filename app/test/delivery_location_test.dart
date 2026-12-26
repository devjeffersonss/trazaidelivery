import 'package:app/models/delivery_address.dart';
import 'package:app/services/app_services.dart';
import 'package:app/services/firestore_service.dart';
import 'package:app/services/location_service.dart';
import 'package:app/services/region_service.dart';
import 'package:app/widgets/address_picker.dart';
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
}

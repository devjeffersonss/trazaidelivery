import 'package:app/models/catalog_models.dart';
import 'package:app/services/store_clock.dart';
import 'package:flutter_test/flutter_test.dart';

RestaurantModel _store({
  String country = 'BR',
  bool enabled = true,
  bool auto = true,
  String status = 'aprovado',
  Map<String, DaySchedule>? week,
}) => RestaurantModel.fromMap('store', {
  'countryCode': country,
  'approvalStatus': status,
  'isOpen': enabled,
  'autoScheduleEnabled': auto,
  'weeklySchedule': {
    for (final entry in (week ?? DaySchedule.defaultWeek()).entries)
      entry.key: entry.value.toMap(),
  },
});

void main() {
  test(
    '22h45 em Lisboa ainda são 19h45 no horário de Brasília em dezembro',
    () {
      final instant = DateTime.utc(2026, 12, 21, 22, 45);
      final br = _store();
      final pt = _store(country: 'PT');
      expect(br.localTime(instant).hour, 19);
      expect(pt.localTime(instant).hour, 22);
      expect(br.effectiveIsOpen(instant), isTrue);
      expect(pt.effectiveIsOpen(instant), isFalse);
      expect(br.effectiveIsOpen(DateTime.utc(2026, 12, 22, 0, 59)), isTrue);
      expect(br.effectiveIsOpen(DateTime.utc(2026, 12, 22, 1)), isFalse);
    },
  );

  test(
    'O horário de verão português e as coordenadas definem a hora local',
    () {
      final instant = DateTime.utc(2026, 7, 1, 7);
      DateTime local(String country, double lat, double lng) =>
          StoreClock.localTime(
            countryCode: country,
            latitude: lat,
            longitude: lng,
            instant: instant,
          );
      expect(_store(country: 'PT').effectiveIsOpen(instant), isTrue);
      expect(local('PT', 38.7223, -9.1393).hour, 8); // Lisboa
      expect(local('PT', 37.7412, -25.6756).hour, 7); // Ponta Delgada
      expect(local('BR', -3.119, -60.0217).hour, 3); // Manaus
      expect(local('BR', -9.975, -67.825).hour, 2); // Rio Branco
      expect(local('BR', 38.7223, -9.1393).hour, 4); // GPS inconsistente
    },
  );

  test(
    'O turno noturno pertence ao dia em que abriu, inclusive no domingo',
    () {
      final store = _store(
        week: const {
          'sat': DaySchedule(enabled: false),
          'sun': DaySchedule(open: '18:00', close: '02:00'),
          'mon': DaySchedule(enabled: false),
        },
      );
      expect(store.effectiveIsOpen(DateTime(2026, 12, 20, 1)), isFalse);
      expect(store.effectiveIsOpen(DateTime(2026, 12, 20, 18)), isTrue);
      expect(store.effectiveIsOpen(DateTime(2026, 12, 21, 1, 59)), isTrue);
      expect(store.effectiveIsOpen(DateTime(2026, 12, 21, 2)), isFalse);
    },
  );

  test('Pausa e moderação prevalecem também em modo manual', () {
    final noon = DateTime(2026, 12, 21, 12);
    expect(_store(enabled: false).effectiveIsOpen(noon), isFalse);
    for (final status in ['suspenso', 'pendente', 'recusado']) {
      expect(
        _store(status: status, auto: false).effectiveIsOpen(noon),
        isFalse,
      );
    }
    expect(
      _store(auto: false).effectiveIsOpen(DateTime(2026, 12, 21, 23)),
      isTrue,
    );
  });

  test('Um dia inválido não derruba a agenda nem libera pedidos nesse dia', () {
    final store = RestaurantModel.fromMap('legacy', {
      'autoScheduleEnabled': true,
      'weeklySchedule': {
        'mon': {'enabled': 'false'},
        'tue': const DaySchedule().toMap(),
      },
    });
    expect(store.effectiveIsOpen(DateTime(2026, 12, 21, 12)), isFalse);
    expect(store.effectiveIsOpen(DateTime(2026, 12, 22, 12)), isTrue);
  });
}

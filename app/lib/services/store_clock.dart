import 'package:clock/clock.dart';
import 'package:lat_lng_to_timezone/lat_lng_to_timezone.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// O fuso vem da loja, nunca da posição do cliente ou do relógio local do celular.
abstract final class StoreClock {
  static const _portugal = {
    'Europe/Lisbon',
    'Atlantic/Madeira',
    'Atlantic/Azores',
  };
  static const _brazil = {
    'America/Araguaina',
    'America/Bahia',
    'America/Belem',
    'America/Boa_Vista',
    'America/Campo_Grande',
    'America/Cuiaba',
    'America/Eirunepe',
    'America/Fortaleza',
    'America/Maceio',
    'America/Manaus',
    'America/Noronha',
    'America/Porto_Velho',
    'America/Recife',
    'America/Rio_Branco',
    'America/Santarem',
    'America/Sao_Paulo',
  };

  static DateTime localTime({
    required String countryCode,
    double? latitude,
    double? longitude,
    DateTime? instant,
  }) {
    if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
    final portugal = countryCode == 'PT';
    var zone = portugal ? 'Europe/Lisbon' : 'America/Sao_Paulo';
    if (latitude != null &&
        longitude != null &&
        latitude.abs() <= 90 &&
        longitude.abs() <= 180) {
      final candidate = latLngToTimezoneString(latitude, longitude);
      // Cadastros antigos podem trazer coordenadas de outro país.
      if ((portugal ? _portugal : _brazil).contains(candidate)) {
        zone = candidate;
      }
    }
    return tz.TZDateTime.from(instant ?? clock.now(), tz.getLocation(zone));
  }
}

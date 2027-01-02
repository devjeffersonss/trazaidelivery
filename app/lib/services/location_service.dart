import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/catalog_models.dart' show catalogSearchKey;
import '../models/delivery_address.dart';
import 'app_services.dart';
import 'map_config.dart';
import 'region_service.dart';

class LocationResult {
  const LocationResult(
    this.details,
    this.point, {
    this.accuracy,
    this.approximate = false,
  });
  final bool approximate;
  final DeliveryAddress details;
  final LatLng point;
  final double? accuracy;

  String get address => details.label;
  double get latitude => point.latitude;
  double get longitude => point.longitude;
}

class LocationFailure implements Exception {
  const LocationFailure(
    this.message, {
    this.unavailable = false,
    this.canOpenAppSettings = false,
    this.canOpenLocationSettings = false,
  });

  final String message;
  final bool unavailable;
  final bool canOpenAppSettings;
  final bool canOpenLocationSettings;

  @override
  String toString() => message;
}

abstract class LocationService {
  Future<LatLng> currentPoint();
  Future<LocationResult> getCurrentAddress();
  Future<LocationResult> resolveAddress(DeliveryAddress address);
  Future<LocationResult> reverse(LatLng point);

  Stream<({double latitude, double longitude})> positionStream();

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService({this.httpClient});

  final http.Client? httpClient;

  Future<Position> _position() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationFailure(
        'O GPS do aparelho está desativado. Ative a localização para continuar.',
        canOpenLocationSettings: true,
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw const LocationFailure(
          'Permissão de localização negada. Permita o acesso para detectar seu endereço.',
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationFailure(
        'A permissão de localização foi bloqueada permanentemente. Libere nas configurações do app.',
        canOpenAppSettings: true,
      );
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on TimeoutException {
      throw const LocationFailure(
        'O GPS demorou a responder. Tente novamente ou digite o endereço.',
      );
    }
  }

  @override
  Future<LatLng> currentPoint() async {
    final position = await _position();
    return LatLng(position.latitude, position.longitude);
  }

  @override
  Future<LocationResult> getCurrentAddress() async {
    final position = await _position();
    final result = await reverse(LatLng(position.latitude, position.longitude));
    return LocationResult(
      result.details,
      result.point,
      accuracy: position.accuracy,
    );
  }

  static const _outside = LocationFailure(
    'Só fazemos entregas em Portugal e no Brasil. Digite um endereço nesses países.',
  );
  static const _unavailable = LocationFailure(
    'Não foi possível consultar o mapa. Verifique a internet e tente novamente.',
    unavailable: true,
  );

  bool get _hasNativeGeocoder =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Geocoding _geocoder(AppRegion region) {
    if (!_hasNativeGeocoder) {
      throw _unavailable;
    }
    return Geocoding(locale: Locale('pt', region.code));
  }

  @override
  Future<LocationResult> resolveAddress(DeliveryAddress address) async {
    final region = address.region!;

    // 1. Mapbox Geocoding v5 (Web + Mobile comercial quando token configurado)
    if (MapConfig.hasMapbox) {
      try {
        final mb = await _resolveViaMapbox(address, region);
        if (mb != null) return mb;
      } on LocationFailure {
        rethrow;
      } catch (_) {
        // Fallback automático abaixo
      }
    }

    // 2. Geocoder nativo gratuito no Android e iOS
    if (_hasNativeGeocoder) {
      try {
        final locations = await _geocoder(region)
            .locationFromAddress(address.searchQuery)
            .timeout(const Duration(seconds: 10));
        if (locations.isNotEmpty) {
          for (final location in locations.take(5)) {
            if (AppRegion.detectFromCoordinates(
                  location.latitude,
                  location.longitude,
                ) !=
                region) {
              continue;
            }
            final result = await reverse(
              LatLng(location.latitude, location.longitude),
            );
            if (_matchesAddress(address, result.details)) return result;
          }
        }
      } on LocationFailure {
        rethrow;
      } catch (_) {
        // Continua para fallback HTTP (Nominatim / CEP / GeoAPI.pt)
      }
    }

    // Nominatim e, em Portugal, uma área aproximada via GeoAPI.pt.
    return _resolveViaOpenApis(address, region);
  }

  @override
  Future<LocationResult> reverse(LatLng point) async {
    final region = AppRegion.detectFromCoordinates(
      point.latitude,
      point.longitude,
    );
    if (region == null) throw _outside;

    // 1. Mapbox Reverse Geocoding v5
    if (MapConfig.hasMapbox) {
      try {
        final mb = await _reverseViaMapbox(point, region);
        if (mb != null) return mb;
      } on LocationFailure {
        rethrow;
      } catch (_) {}
    }

    // 2. Geocoder nativo no Android / iOS
    if (_hasNativeGeocoder) {
      try {
        final places = await _geocoder(region)
            .placemarkFromCoordinates(point.latitude, point.longitude)
            .timeout(const Duration(seconds: 10));
        return parsePlaces(point, places);
      } on LocationFailure {
        rethrow;
      } catch (_) {}
    }

    // 3. Nominatim Reverse Geocoding (funciona na Web e Desktop sem chave)
    return _reverseViaNominatim(point, region);
  }

  static bool matchesPostal(String expected, String actual, AppRegion region) {
    final digits = actual.replaceAll(RegExp(r'\D'), '');
    final target = expected.replaceAll(RegExp(r'\D'), '');
    final prefixLength = region == AppRegion.br ? 5 : 4;
    return (digits.length == prefixLength || digits.length == prefixLength + 3) &&
        target.startsWith(digits);
  }

  static bool _matchesAddress(DeliveryAddress input, DeliveryAddress candidate) {
    if (candidate.region != input.region) return false;
    if (input.postalCode.isNotEmpty &&
        !matchesPostal(input.postalCode, candidate.postalCode, input.region!)) {
      return false;
    }
    if (input.number.isNotEmpty && input.number != candidate.number) return false;
    if (input.state.isNotEmpty && candidate.state.isNotEmpty &&
        input.state.toUpperCase() != candidate.state.toUpperCase()) {
      return false;
    }
    if (input.city.isEmpty && input.number.isEmpty) return true;
    if (input.city.isNotEmpty && candidate.city.isNotEmpty &&
        catalogSearchKey(input.city) != catalogSearchKey(candidate.city)) {
      return false;
    }
    // Preserve os números de quadra e os nomes próprios do logradouro.
    Set<String> streetParts(String street) => catalogSearchKey(street)
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.isNotEmpty)
        .toSet()
      ..removeAll({'rua', 'r', 'avenida', 'av', 'quadra', 'qd', 'conjunto', 'cj',
        'de', 'da', 'do', 'das', 'dos', 'e'});
    final expected = streetParts(input.street);
    return expected.isNotEmpty && streetParts(candidate.street).containsAll(expected);
  }

  Future<LocationResult?> _resolveViaMapbox(
    DeliveryAddress address,
    AppRegion region,
  ) async {
    final token = Uri.encodeQueryComponent(MapConfig.mapboxAccessToken);
    final country = region.code.toLowerCase();
    final client = httpClient ?? http.Client();
    final owns = httpClient == null;

    Future<List> search(String text, String types) async {
      final query = Uri.encodeComponent(text);
      final uri = Uri.parse(
        'https://api.mapbox.com/geocoding/v5/mapbox.places/$query.json'
        '?country=$country&language=pt&limit=5&types=$types&access_token=$token',
      );
      final res = await client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return [];
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      return decoded is Map && decoded['features'] is List
          ? decoded['features'] as List
          : [];
    }

    try {
      final features = await search(address.searchQuery, 'address');
      for (final raw in features.whereType<Map>()) {
        final parsed = parseMapboxFeature(Map<String, dynamic>.from(raw));
        if (parsed == null || parsed.details.region != region) continue;
        if (raw['place_type'] is! List || !(raw['place_type'] as List).contains('address')) {
          continue;
        }
        if (_matchesAddress(address, parsed.details)) return parsed;
      }

      if (address.postalCode.isEmpty) return null;
      final areas = await search(address.postalCode, 'postcode');
      for (final raw in areas.whereType<Map>()) {
        final parsed = parseMapboxFeature(Map<String, dynamic>.from(raw));
        if (parsed == null || parsed.details.region != region) continue;
        if (!matchesPostal(address.postalCode, raw['text']?.toString() ?? '', region)) {
          continue;
        }
        if (address.city.isNotEmpty && parsed.details.city.isNotEmpty &&
            catalogSearchKey(address.city) != catalogSearchKey(parsed.details.city)) {
          continue;
        }
        if (address.state.isNotEmpty && parsed.details.state.isNotEmpty &&
            address.state.toUpperCase() != parsed.details.state.toUpperCase()) {
          continue;
        }
        return LocationResult(
          address.withPoint(parsed.point),
          parsed.point,
          approximate: true,
        );
      }
      return null;
    } finally {
      if (owns) client.close();
    }
  }

  Future<LocationResult?> _reverseViaMapbox(
    LatLng point,
    AppRegion region,
  ) async {
    final token = Uri.encodeQueryComponent(MapConfig.mapboxAccessToken);
    final coords =
        '${point.longitude.toStringAsFixed(6)},${point.latitude.toStringAsFixed(6)}';
    final uri = Uri.parse(
      'https://api.mapbox.com/geocoding/v5/mapbox.places/$coords.json'
      '?language=pt&country=${region.code.toLowerCase()}'
      '&types=address,postcode,locality,neighborhood,place'
      '&access_token=$token',
    );
    final client = httpClient ?? http.Client();
    final owns = httpClient == null;
    try {
      final res = await client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(
        utf8.decode(res.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map) return null;
      final features = decoded['features'];
      if (features is! List || features.isEmpty) return null;
      for (final raw in features) {
        if (raw is! Map) continue;
        final parsed = parseMapboxFeature(
          Map<String, dynamic>.from(raw),
          overridePoint: point,
        );
        if (parsed != null) {
          if (parsed.details.region != region) throw _outside;
          return parsed;
        }
      }
      return null;
    } finally {
      if (owns) client.close();
    }
  }

  static LocationResult? parseMapboxFeature(
    Map<String, dynamic> feature, {
    DeliveryAddress? fallback,
    LatLng? overridePoint,
  }) {
    LatLng? point = overridePoint;
    if (point == null) {
      final center = feature['center'];
      if (center is List && center.length >= 2) {
        final lng = (center[0] as num?)?.toDouble();
        final lat = (center[1] as num?)?.toDouble();
        if (lat != null && lng != null) {
          point = LatLng(lat, lng);
        }
      }
    }
    if (point == null) return null;
    final region = AppRegion.detectFromCoordinates(
      point.latitude,
      point.longitude,
    );
    if (region == null) throw _outside;

    var countryCode = '';
    var city = '';
    var district = '';
    var state = '';
    var postcode = '';

    final contextList = feature['context'];
    if (contextList is List) {
      for (final item in contextList) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? '';
        final text = (item['text']?.toString() ?? '').trim();
        final shortCode =
            (item['short_code']?.toString() ?? '').trim().toUpperCase();
        if (id.startsWith('country.')) {
          countryCode = shortCode;
        } else if (id.startsWith('place.') && city.isEmpty) {
          city = text;
        } else if ((id.startsWith('neighborhood.') ||
                id.startsWith('locality.')) &&
            district.isEmpty) {
          district = text;
        } else if (id.startsWith('region.') && state.isEmpty) {
          state = shortCode.contains('-')
              ? shortCode.split('-').last
              : text;
        } else if (id.startsWith('postcode.') && postcode.isEmpty) {
          postcode = text;
        }
      }
    }
    final placeType = feature['place_type'];
    final mainText = (feature['text']?.toString() ?? '').trim();
    if (placeType is List && placeType.contains('country')) {
      final props = feature['properties'];
      if (props is Map && countryCode.isEmpty) {
        countryCode =
            (props['short_code']?.toString() ?? '').trim().toUpperCase();
      }
    }
    if (countryCode.isNotEmpty && countryCode != region.code) {
      throw _outside;
    }

    final isAddress = placeType is List && placeType.contains('address');
    final street = isAddress && mainText.isNotEmpty
        ? mainText
        : (fallback?.street ?? '');
    final number = isAddress
        ? ((feature['address']?.toString() ?? '').trim().isNotEmpty
            ? feature['address'].toString().trim()
            : (fallback?.number ?? ''))
        : (fallback?.number ?? '');
    if (city.isEmpty) {
      city = (placeType is List && placeType.contains('place') && mainText.isNotEmpty)
          ? mainText
          : (fallback?.city ?? '');
    }

    final resolved = DeliveryAddress(
      region: region,
      street: street.isNotEmpty ? street : (fallback?.street ?? mainText),
      number: number,
      district: district.isNotEmpty ? district : (fallback?.district ?? ''),
      city: city,
      state: region == AppRegion.br
          ? (state.isNotEmpty ? state : (fallback?.state ?? ''))
          : '',
      postalCode:
          DeliveryAddress.formatPostalCode(postcode, region) ??
          fallback?.postalCode ??
          (postcode.length == (region == AppRegion.br ? 5 : 4) ? postcode : ''),
      extra: fallback?.extra ?? '',
      nickname: fallback?.nickname ?? '',
      deliveryInstructions: fallback?.deliveryInstructions ?? '',
      point: point,
    );
    return LocationResult(resolved, point);
  }

  Future<LocationResult> _resolveViaOpenApis(
    DeliveryAddress address,
    AppRegion region,
  ) async {
    final client = httpClient ?? http.Client();
    final owns = httpClient == null;
    var nominatimResponded = false;
    try {
      final country = region.code.toLowerCase();
      final query = Uri.encodeComponent(address.searchQuery);
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?format=jsonv2&addressdetails=1&limit=5'
        '&countrycodes=$country&accept-language=pt&q=$query',
      );
      final res = await client
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'TrazAiDelivery/1.0',
            },
          )
          .timeout(const Duration(seconds: 7));
      if (res.statusCode == 200) {
        nominatimResponded = true;
        final decoded = jsonDecode(
        utf8.decode(res.bodyBytes, allowMalformed: true),
      );
        if (decoded is List && decoded.isNotEmpty) {
          for (final raw in decoded) {
            if (raw is! Map) continue;
            final item = Map<String, dynamic>.from(raw);
            final lat = double.tryParse(item['lat']?.toString() ?? '');
            final lng = double.tryParse(item['lon']?.toString() ?? '');
            if (lat == null || lng == null) continue;
            if (AppRegion.detectFromCoordinates(lat, lng) != region) continue;
            final parsed = parseNominatimPlace(LatLng(lat, lng), item);
            if (_matchesAddress(address, parsed.details)) return parsed;
          }
        }
      }
    } on LocationFailure {
      rethrow;
    } catch (_) {
      // A consulta postal de Portugal pode ainda fornecer uma área aproximada.
    } finally {
      if (owns) client.close();
    }

    // A BrasilAPI pode devolver o centro da cidade para um CEP de outro bairro.
    if (region == AppRegion.pt && address.postalCode.isNotEmpty) {
      final postalInfo = await AppServices.postal.lookup(
        address.postalCode,
        region,
      );
      if (postalInfo?.point != null &&
          AppRegion.detectFromCoordinates(
                postalInfo!.point!.latitude,
                postalInfo.point!.longitude,
              ) ==
              region) {
        return LocationResult(
          address.withPoint(postalInfo.point!),
          postalInfo.point!,
          approximate: true,
        );
      }
    }

    if (nominatimResponded) {
      throw const LocationFailure(
        'Endereço não encontrado. Confira a rua, a cidade e o código postal.',
      );
    }
    throw _unavailable;
  }

  Future<LocationResult> _reverseViaNominatim(
    LatLng point,
    AppRegion region,
  ) async {
    final client = httpClient ?? http.Client();
    final owns = httpClient == null;
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?format=jsonv2&addressdetails=1&accept-language=pt'
        '&lat=${point.latitude.toStringAsFixed(6)}'
        '&lon=${point.longitude.toStringAsFixed(6)}',
      );
      final res = await client
          .get(
            uri,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'TrazAiDelivery/1.0',
            },
          )
          .timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) throw _unavailable;
      final decoded = jsonDecode(
        utf8.decode(res.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map || decoded['error'] != null) {
        throw const LocationFailure(
          'Não conseguimos confirmar o país. Digite o endereço ou tente novamente.',
        );
      }
      return parseNominatimPlace(
        point,
        Map<String, dynamic>.from(decoded),
      );
    } on LocationFailure {
      rethrow;
    } catch (_) {
      throw _unavailable;
    } finally {
      if (owns) client.close();
    }
  }

  static LocationResult parseNominatimPlace(
    LatLng point,
    Map<String, dynamic> data, {
    DeliveryAddress? fallback,
  }) {
    final region = AppRegion.detectFromCoordinates(
      point.latitude,
      point.longitude,
    );
    if (region == null) throw _outside;
    final addr = data['address'];
    if (addr is! Map) {
      throw const LocationFailure(
        'Não conseguimos confirmar o país. Digite o endereço ou tente novamente.',
      );
    }
    final code =
        (addr['country_code']?.toString() ?? '').trim().toUpperCase();
    if (code.isEmpty) {
      throw const LocationFailure(
        'Não conseguimos confirmar o país. Digite o endereço ou tente novamente.',
      );
    }
    if (code != region.code) throw _outside;

    String pick(List<String> keys) {
      for (final k in keys) {
        final v = addr[k]?.toString().trim() ?? '';
        if (v.isNotEmpty) return v;
      }
      return '';
    }

    final street = pick(['road', 'pedestrian', 'residential', 'footway']);
    final number = pick(['house_number']);
    final district = pick([
      'suburb',
      'neighbourhood',
      'quarter',
      'city_district',
      'borough',
    ]);
    final city = pick(['city', 'town', 'municipality', 'village', 'county']);
    final isoLvl4 = pick(['ISO3166-2-lvl4']);
    final state = region == AppRegion.br
        ? (isoLvl4.contains('-')
            ? isoLvl4.split('-').last
            : pick(['state_code', 'state']))
        : '';
    final postcode = pick(['postcode']);

    final resolved = DeliveryAddress(
      region: region,
      street: street.isNotEmpty ? street : (fallback?.street ?? ''),
      number: number.isNotEmpty ? number : (fallback?.number ?? ''),
      district: district.isNotEmpty ? district : (fallback?.district ?? ''),
      city: city.isNotEmpty ? city : (fallback?.city ?? ''),
      state: state.isNotEmpty
          ? state
          : (region == AppRegion.br ? (fallback?.state ?? '') : ''),
      postalCode:
          DeliveryAddress.formatPostalCode(postcode, region) ??
          fallback?.postalCode ??
          (postcode.length == (region == AppRegion.br ? 5 : 4) ? postcode : ''),
      extra: fallback?.extra ?? '',
      nickname: fallback?.nickname ?? '',
      deliveryInstructions: fallback?.deliveryInstructions ?? '',
      point: point,
    );
    return LocationResult(resolved, point);
  }

  // The coordinate bounds are only a prefilter. They include neighbouring countries.
  static LocationResult parsePlaces(LatLng point, List<Placemark> places) {
    final region = AppRegion.detectFromCoordinates(
      point.latitude,
      point.longitude,
    );
    if (region == null) throw _outside;
    final code = places
        .map((p) => p.isoCountryCode?.trim().toUpperCase() ?? '')
        .where((code) => code.isNotEmpty)
        .firstOrNull;
    if (code == null) {
      throw const LocationFailure(
        'Não conseguimos confirmar o país. Digite o endereço ou tente novamente.',
      );
    }
    if (code != region.code) throw _outside;

    String first(List<String?> values) =>
        values
            .map((v) => v?.trim() ?? '')
            .where((s) => s.isNotEmpty)
            .firstOrNull ??
        '';
    final candidates = places.where(
      (p) => p.isoCountryCode?.trim().toUpperCase() == code,
    );
    final place =
        candidates
            .where((p) => first([p.thoroughfare, p.street]).isNotEmpty)
            .firstOrNull ??
        candidates.first;
    var street = first([place.thoroughfare, place.street]);
    final number = first([place.subThoroughfare]);
    if (number.isNotEmpty) {
      street = street.replaceFirst(
        RegExp(
          '[, ]+${RegExp.escape(number)}'
          r'$',
        ),
        '',
      );
    }
    final city = first([place.locality, place.subAdministrativeArea]);
    final address = DeliveryAddress(
      region: region,
      street: street,
      number: number,
      district: first([place.subLocality]),
      city: city,
      state: region == AppRegion.br ? first([place.administrativeArea]) : '',
      postalCode:
          DeliveryAddress.formatPostalCode(place.postalCode ?? '', region) ??
          '',
      point: point,
    );
    return LocationResult(address, point);
  }

  @override
  Stream<({double latitude, double longitude})> positionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).map((pos) => (latitude: pos.latitude, longitude: pos.longitude));
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

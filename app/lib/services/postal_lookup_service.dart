import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/delivery_address.dart';
import 'region_service.dart';

class PostalAddressInfo {
  const PostalAddressInfo({
    required this.region,
    required this.postalCode,
    this.street = '',
    this.district = '',
    this.city = '',
    this.state = '',
    this.point,
    required this.provider,
  });

  final AppRegion region;
  final String postalCode;
  final String street;
  final String district;
  final String city;
  final String state;
  final LatLng? point;
  final String provider;

  bool get hasAddressData =>
      street.isNotEmpty || city.isNotEmpty || district.isNotEmpty;
}

abstract class PostalLookupService {
  Future<PostalAddressInfo?> lookup(String rawPostalCode, AppRegion region);
}

/// Consulta gratuita de CEP no Brasil (BrasilAPI v2 com failover automático para ViaCEP)
/// e Código Postal de 7 dígitos em Portugal (GeoAPI.pt).
class HttpPostalLookupService implements PostalLookupService {
  HttpPostalLookupService({
    this.client,
    this.timeout = const Duration(seconds: 5),
  });

  final http.Client? client;
  final Duration timeout;

  final LinkedHashMap<String, PostalAddressInfo> _cache = LinkedHashMap();
  static const int _maxCacheEntries = 64;

  void _saveCache(String key, PostalAddressInfo value) {
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = value;
  }

  @override
  Future<PostalAddressInfo?> lookup(
    String rawPostalCode,
    AppRegion region,
  ) async {
    final formatted = DeliveryAddress.formatPostalCode(rawPostalCode, region);
    if (formatted == null) return null;

    final cacheKey = '${region.code}:$formatted';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final result = region == AppRegion.br
          ? await _lookupBrazil(httpClient, formatted)
          : await _lookupPortugal(httpClient, formatted);
      if (result != null && result.hasAddressData) {
        _saveCache(cacheKey, result);
        return result;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  Future<PostalAddressInfo?> _lookupBrazil(
    http.Client httpClient,
    String formattedCep,
  ) async {
    final digits = formattedCep.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 8) return null;

    // 1. BrasilAPI v2 (retorna endereço + coordenadas quando disponíveis)
    try {
      final res = await httpClient
          .get(
            Uri.parse('https://brasilapi.com.br/api/cep/v2/$digits'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(timeout);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(
          utf8.decode(res.bodyBytes, allowMalformed: true),
        );
        if (decoded is Map) {
          final info = parseBrasilApi(
            Map<String, dynamic>.from(decoded),
            formattedCep,
          );
          if (info != null && info.hasAddressData) return info;
        }
      }
    } catch (_) {
      // Failover silencioso para ViaCEP
    }

    // 2. ViaCEP (failover oficial gratuito)
    try {
      final res = await httpClient
          .get(
            Uri.parse('https://viacep.com.br/ws/$digits/json/'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(timeout);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(
          utf8.decode(res.bodyBytes, allowMalformed: true),
        );
        if (decoded is Map) {
          final info = parseViaCep(
            Map<String, dynamic>.from(decoded),
            formattedCep,
          );
          if (info != null && info.hasAddressData) return info;
        }
      }
    } catch (_) {}

    return null;
  }

  Future<PostalAddressInfo?> _lookupPortugal(
    http.Client httpClient,
    String formattedCp,
  ) async {
    try {
      final res = await httpClient
          .get(
            Uri.parse('https://json.geoapi.pt/cp/$formattedCp'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(timeout);
      if (res.statusCode == 200) {
        final decoded = jsonDecode(
          utf8.decode(res.bodyBytes, allowMalformed: true),
        );
        return parseGeoApiPt(decoded, formattedCp);
      }
    } catch (_) {}
    return null;
  }

  static PostalAddressInfo? parseBrasilApi(
    Map<String, dynamic> data,
    String formattedCep,
  ) {
    if (data['errors'] != null || data['type'] == 'service_error') return null;
    final street = (data['street']?.toString() ?? '').trim();
    final district = (data['neighborhood']?.toString() ?? '').trim();
    final city = (data['city']?.toString() ?? '').trim();
    final state = (data['state']?.toString() ?? '').trim().toUpperCase();
    if (city.isEmpty && street.isEmpty) return null;

    LatLng? point;
    final loc = data['location'];
    if (loc is Map) {
      final coords = loc['coordinates'];
      if (coords is Map) {
        final lat = double.tryParse(coords['latitude']?.toString() ?? '');
        final lng = double.tryParse(coords['longitude']?.toString() ?? '');
        if (lat != null &&
            lng != null &&
            AppRegion.detectFromCoordinates(lat, lng) == AppRegion.br) {
          point = LatLng(lat, lng);
        }
      }
    }

    return PostalAddressInfo(
      region: AppRegion.br,
      postalCode: formattedCep,
      street: street,
      district: district,
      city: city,
      state: state,
      point: point,
      provider: 'BrasilAPI',
    );
  }

  static PostalAddressInfo? parseViaCep(
    Map<String, dynamic> data,
    String formattedCep,
  ) {
    if (data['erro'] == true || data['erro'] == 'true') return null;
    final street = (data['logradouro']?.toString() ?? '').trim();
    final district = (data['bairro']?.toString() ?? '').trim();
    final city = (data['localidade']?.toString() ?? '').trim();
    final state = (data['uf']?.toString() ?? '').trim().toUpperCase();
    if (city.isEmpty && street.isEmpty) return null;

    return PostalAddressInfo(
      region: AppRegion.br,
      postalCode: formattedCep,
      street: street,
      district: district,
      city: city,
      state: state,
      provider: 'ViaCEP',
    );
  }

  static PostalAddressInfo? parseGeoApiPt(
    Object? decoded,
    String formattedCp,
  ) {
    Map<String, dynamic>? data;
    if (decoded is Map) {
      data = Map<String, dynamic>.from(decoded);
    } else if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      data = Map<String, dynamic>.from(decoded.first as Map);
    }
    if (data == null || data['erro'] != null) return null;

    String pickStr(List<String> keys) {
      for (final k in keys) {
        final v = data![k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    var street = '';
    final ruas = data['ruas'];
    if (ruas is List && ruas.isNotEmpty) {
      street = (ruas.first?.toString() ?? '').trim();
    }
    if (street.isEmpty) {
      final partes = data['partes'];
      if (partes is List && partes.isNotEmpty && partes.first is Map) {
        final firstPart = Map<String, dynamic>.from(partes.first as Map);
        street = (firstPart['Artéria']?.toString() ??
                firstPart['arteria']?.toString() ??
                '')
            .trim();
      }
    }
    if (street.isEmpty) {
      street = pickStr(['Artéria', 'arteria', 'Rua', 'rua']);
    }

    final city = pickStr([
      'Concelho',
      'concelho',
      'Município',
      'municipio',
      'Localidade',
      'localidade',
      'Distrito',
      'distrito',
    ]);
    final district = pickStr([
      'Freguesia',
      'freguesia',
      'Localidade',
      'localidade',
      'Designação Postal',
      'Designacao Postal',
    ]);

    LatLng? point;
    for (final key in ['centroide', 'centro']) {
      final raw = data[key];
      if (raw is List && raw.length >= 2) {
        final a = double.tryParse(raw[0].toString());
        final b = double.tryParse(raw[1].toString());
        if (a != null && b != null) {
          if (AppRegion.detectFromCoordinates(a, b) == AppRegion.pt) {
            point = LatLng(a, b);
            break;
          } else if (AppRegion.detectFromCoordinates(b, a) == AppRegion.pt) {
            point = LatLng(b, a);
            break;
          }
        }
      }
    }

    if (city.isEmpty && street.isEmpty && point == null) return null;

    return PostalAddressInfo(
      region: AppRegion.pt,
      postalCode: formattedCp,
      street: street,
      district: district == city ? '' : district,
      city: city,
      point: point,
      provider: 'GeoAPI.pt',
    );
  }
}

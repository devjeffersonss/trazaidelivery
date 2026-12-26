import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/delivery_address.dart';
import 'region_service.dart';

class LocationResult {
  const LocationResult(this.details, this.point, {this.accuracy});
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
  const GeolocatorLocationService();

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

  Geocoding _geocoder(AppRegion region) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      throw _unavailable;
    }
    return Geocoding(locale: Locale('pt', region.code));
  }

  @override
  Future<LocationResult> resolveAddress(DeliveryAddress address) async {
    final region = address.region!;
    try {
      final locations = await _geocoder(region)
          .locationFromAddress(address.searchQuery)
          .timeout(const Duration(seconds: 10));
      if (locations.isEmpty) {
        throw const LocationFailure(
          'Endereço não encontrado. Confira a rua, a cidade e o código postal.',
        );
      }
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
        if (result.details.region == region) return result;
      }
      throw LocationFailure(
        'Não encontramos este endereço em ${region.countryName}. Confira os dados.',
      );
    } on LocationFailure {
      rethrow;
    } catch (_) {
      throw _unavailable;
    }
  }

  @override
  Future<LocationResult> reverse(LatLng point) async {
    final region = AppRegion.detectFromCoordinates(
      point.latitude,
      point.longitude,
    );
    if (region == null) throw _outside;
    try {
      final places = await _geocoder(region)
          .placemarkFromCoordinates(point.latitude, point.longitude)
          .timeout(const Duration(seconds: 10));
      return parsePlaces(point, places);
    } on LocationFailure {
      rethrow;
    } catch (_) {
      throw _unavailable;
    }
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

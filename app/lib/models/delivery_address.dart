import 'package:latlong2/latlong.dart';

import '../services/region_service.dart';

class DeliveryAddress {
  const DeliveryAddress({
    required this.region,
    required this.street,
    this.number = '',
    this.district = '',
    this.city = '',
    this.state = '',
    this.postalCode = '',
    this.extra = '',
    this.nickname = '',
    this.deliveryInstructions = '',
    this.point,
  });

  // Old profiles only have a display string. Require review before routing.
  const DeliveryAddress.legacy(String text) : this(region: null, street: text);

  final AppRegion? region;
  final String street;
  final String number;
  final String district;
  final String city;
  final String state;
  final String postalCode;
  final String extra;
  final String nickname;
  final String deliveryInstructions;
  final LatLng? point;

  String get displayNickname => nickname.trim();
  bool get hasNickname => displayNickname.isNotEmpty;
  bool get hasDeliveryInstructions => deliveryInstructions.trim().isNotEmpty;

  String get title => [street, number].where((s) => s.isNotEmpty).join(', ');
  String get locality => [
    if (district.isNotEmpty && district != city) district,
    if (city.isNotEmpty) city,
    if (state.isNotEmpty && state != city) state,
    if (postalCode.isNotEmpty) postalCode,
    if (region != null) region!.countryName,
  ].join(' • ');
  String get label => [
    title,
    if (extra.isNotEmpty) extra,
    if (locality.isNotEmpty) locality.replaceAll(' • ', ' - '),
  ].join(' - ');

  String get searchQuery => '$title, ${locality.replaceAll(' • ', ', ')}';

  DeliveryAddress withPoint(LatLng? location) => DeliveryAddress(
    region: region,
    street: street,
    number: number,
    district: district,
    city: city,
    state: state,
    postalCode: postalCode,
    extra: extra,
    nickname: nickname,
    deliveryInstructions: deliveryInstructions,
    point: location,
  );

  static String? formatPostalCode(String raw, AppRegion region) {
    final digits = raw.trim().replaceAll(' ', '');
    final pattern = region == AppRegion.pt
        ? RegExp(r'^([0-9]{4})-?([0-9]{3})$')
        : RegExp(r'^([0-9]{5})-?([0-9]{3})$');
    final match = pattern.firstMatch(digits);
    return match == null ? null : '${match[1]}-${match[2]}';
  }

  Object toFirestore() => region == null
      ? street
      : {
          'countryCode': region!.code,
          'street': street,
          'number': number,
          'district': district,
          'city': city,
          'state': state,
          'postalCode': postalCode,
          'extra': extra,
          if (nickname.trim().isNotEmpty) 'nickname': nickname.trim(),
          if (deliveryInstructions.trim().isNotEmpty)
            'deliveryInstructions': deliveryInstructions.trim(),
          'latitude': ?point?.latitude,
          'longitude': ?point?.longitude,
        };

  static DeliveryAddress? fromFirestore(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      return DeliveryAddress.legacy(raw.trim());
    }
    if (raw is! Map) return null;
    String field(String key) =>
        raw[key] is String ? (raw[key] as String).trim() : '';
    final code = field('countryCode');
    if (!['BR', 'PT'].contains(code) ||
        field('street').isEmpty ||
        field('city').isEmpty ||
        field('number').isEmpty) {
      return null;
    }
    final region = AppRegion.fromCode(code);
    final lat = raw['latitude'];
    final lng = raw['longitude'];
    if (lat != null || lng != null) {
      if (lat is! num ||
          lng is! num ||
          AppRegion.detectFromCoordinates(lat.toDouble(), lng.toDouble()) !=
              region) {
        return null;
      }
    }
    return DeliveryAddress(
      region: region,
      street: field('street'),
      number: field('number'),
      district: field('district'),
      city: field('city'),
      state: field('state'),
      postalCode: field('postalCode'),
      extra: field('extra'),
      nickname: field('nickname'),
      deliveryInstructions: field('deliveryInstructions'),
      point: lat is num && lng is num
          ? LatLng(lat.toDouble(), lng.toDouble())
          : null,
    );
  }
}

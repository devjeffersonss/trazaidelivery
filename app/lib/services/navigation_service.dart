import 'package:url_launcher/url_launcher.dart';

enum CourierNavApp {
  waze,
  googleMaps,
  manual;

  String get label {
    switch (this) {
      case CourierNavApp.waze:
        return 'Waze (automático)';
      case CourierNavApp.googleMaps:
        return 'Google Maps (automático)';
      case CourierNavApp.manual:
        return 'Manual (não abrir sozinho)';
    }
  }

  String get shortName {
    switch (this) {
      case CourierNavApp.waze:
        return 'Waze';
      case CourierNavApp.googleMaps:
        return 'Google Maps';
      case CourierNavApp.manual:
        return 'Manual';
    }
  }
}

// The OS acknowledges the handoff, not whether the driver completed setup
// or Waze calculated a route.
enum RouteLaunch { app, webLink, failed }

abstract class ExternalNavigationService {
  CourierNavApp get preferredApp;
  set preferredApp(CourierNavApp value);

  Future<bool> openWaze();

  Future<RouteLaunch> openRoute({
    required CourierNavApp app,
    required String address,
    double? latitude,
    double? longitude,
    String stageLabel = 'entrega',
  });
}

class UrlLauncherNavigationService implements ExternalNavigationService {
  UrlLauncherNavigationService({Future<bool> Function(Uri)? launch})
    : _launch = launch ?? _launchExternal;

  final Future<bool> Function(Uri) _launch;
  CourierNavApp _preferredApp = CourierNavApp.waze;

  static Future<bool> _launchExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  Future<bool> _tryLaunch(Uri uri) async {
    try {
      return await _launch(uri);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openWaze() => _tryLaunch(Uri.parse('waze://'));

  @override
  CourierNavApp get preferredApp => _preferredApp;

  @override
  set preferredApp(CourierNavApp value) => _preferredApp = value;

  @override
  Future<RouteLaunch> openRoute({
    required CourierNavApp app,
    required String address,
    double? latitude,
    double? longitude,
    String stageLabel = 'entrega',
  }) async {
    if (app == CourierNavApp.manual) return RouteLaunch.failed;
    final hasCoords =
        latitude != null &&
        longitude != null &&
        latitude.abs() <= 90 &&
        longitude.abs() <= 180 &&
        (latitude != 0 || longitude != 0);
    if (!hasCoords && address.trim().isEmpty) return RouteLaunch.failed;
    final destination = hasCoords
        ? '$latitude,$longitude'
        : Uri.encodeComponent(address.trim());

    final Uri native;
    final Uri web;
    if (app == CourierNavApp.waze) {
      final query =
          '${hasCoords ? 'll' : 'q'}=$destination&navigate=yes&utm_source=trazai';
      native = Uri.parse('waze://?$query');
      web = Uri.parse('https://waze.com/ul?$query');
    } else {
      native = Uri.parse('google.navigation:q=$destination&mode=d');
      web = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$destination&travelmode=driving',
      );
    }
    if (await _tryLaunch(native)) return RouteLaunch.app;
    if (await _tryLaunch(web)) return RouteLaunch.webLink;
    return RouteLaunch.failed;
  }
}

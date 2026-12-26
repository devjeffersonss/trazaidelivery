import 'package:app/services/navigation_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Testar Waze não envia endereço nem inicia uma corrida', () async {
    final urls = <Uri>[];
    final service = UrlLauncherNavigationService(
      launch: (uri) async {
        urls.add(uri);
        return true;
      },
    );
    expect(await service.openWaze(), isTrue);
    expect(urls.single.toString(), 'waze://');
  });

  test(
    'Waze recebe as coordenadas confirmadas sem incluir dados pessoais',
    () async {
      final urls = <Uri>[];
      final service = UrlLauncherNavigationService(
        launch: (uri) async {
          urls.add(uri);
          return true;
        },
      );
      final result = await service.openRoute(
        app: CourierNavApp.waze,
        address: 'Rua Augusta, 12, 2º D',
        latitude: 38.7223,
        longitude: -9.1393,
      );
      expect(result, RouteLaunch.app);
      expect(urls.single.scheme, 'waze');
      expect(urls.single.queryParameters['ll'], '38.7223,-9.1393');
      expect(urls.single.queryParameters['navigate'], 'yes');
      expect(urls.single.queryParameters.containsKey('q'), isFalse);
    },
  );

  test(
    'Endereço com acentos, espaços e & chega íntegro ao link alternativo',
    () async {
      final urls = <Uri>[];
      final service = UrlLauncherNavigationService(
        launch: (uri) async {
          urls.add(uri);
          if (uri.scheme == 'waze') throw Exception('Aplicativo indisponível');
          return true;
        },
      );
      const address = 'Café & Pão, São Paulo, Brasil';
      final result = await service.openRoute(
        app: CourierNavApp.waze,
        address: address,
        latitude: 0,
        longitude: 0,
      );
      expect(result, RouteLaunch.webLink);
      expect(urls.map((u) => u.scheme), ['waze', 'https']);
      expect(urls.last.host, 'waze.com');
      for (final url in urls) {
        expect(url.queryParameters['q'], address);
        expect(url.toString(), contains('%20'));
        expect(url.queryParameters.containsKey('ll'), isFalse);
      }
    },
  );

  test('Falha total não abre Maps sem o entregador escolher', () async {
    final urls = <Uri>[];
    final service = UrlLauncherNavigationService(
      launch: (uri) async {
        urls.add(uri);
        return false;
      },
    );
    expect(
      await service.openRoute(app: CourierNavApp.waze, address: 'Lisboa'),
      RouteLaunch.failed,
    );
    expect(urls, hasLength(2));
    await service.openRoute(app: CourierNavApp.manual, address: 'Lisboa');
    await service.openRoute(app: CourierNavApp.waze, address: '  ');
    expect(urls, hasLength(2));
  });
}

import 'dart:js_interop';

@JS('trazaiInstall')
external JSPromise<JSBoolean> _install();
@JS('trazaiFullscreen')
external JSPromise<JSAny?> _fullscreen();

Future<bool> installKds() async => (await _install().toDart).toDart;
Future<void> toggleFullscreen() async {
  await _fullscreen().toDart;
}

import 'dart:typed_data';

Future<void> sendEscPosTcp({
  required String host,
  required int port,
  required Uint8List data,
}) async {
  throw UnsupportedError(
    'Impressão direta via IP (TCP 9100) não é suportada no navegador. Use a impressão do sistema (58mm/80mm).',
  );
}

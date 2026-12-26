import 'dart:io';
import 'dart:typed_data';

Future<void> sendEscPosTcp({
  required String host,
  required int port,
  required Uint8List data,
}) async {
  Socket? socket;
  try {
    socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 5),
    );
    socket.add(data);
    await socket.flush();
  } on SocketException {
    throw Exception(
      'Não foi possível conectar à impressora em $host:$port. Verifique se ela está ligada no mesmo Wi-Fi.',
    );
  } finally {
    await socket?.close();
  }
}

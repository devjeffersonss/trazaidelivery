import 'package:flutter/services.dart';

Future<bool> exportCsvFile({
  required String filename,
  required String csvContent,
}) async {
  await Clipboard.setData(ClipboardData(text: csvContent));
  return false; // copiado para a área de transferência no mobile/desktop
}

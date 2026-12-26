import 'csv_export_stub.dart'
    if (dart.library.js_interop) 'csv_export_web.dart' as impl;

Future<bool> exportCsvFile({
  required String filename,
  required String csvContent,
}) => impl.exportCsvFile(filename: filename, csvContent: csvContent);

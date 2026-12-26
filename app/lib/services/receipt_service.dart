import 'dart:convert';

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/catalog_models.dart';
import '../models/order_models.dart';
import 'app_services.dart';
import 'tcp_printer_stub.dart'
    if (dart.library.io) 'tcp_printer_io.dart' as tcp_printer;

/// Dados fiscais do estabelecimento emissor exibidos na nota/fatura do pedido
/// (Brasil: CNPJ, Razão Social, Regime Tributário, IE | Portugal: NIF, Firma, Regime IVA, CAE).
class ReceiptFiscalInfo {
  const ReceiptFiscalInfo({
    this.taxId = '',
    this.legalName = '',
    this.taxRegime = '',
    this.stateRegistration = '',
    this.storeAddress = '',
  });

  final String taxId;
  final String legalName;
  final String taxRegime;
  final String stateRegistration;
  final String storeAddress;

  bool get hasFiscalData =>
      taxId.trim().isNotEmpty ||
      legalName.trim().isNotEmpty ||
      taxRegime.trim().isNotEmpty ||
      stateRegistration.trim().isNotEmpty;

  bool get hasAnyInfo => hasFiscalData || storeAddress.trim().isNotEmpty;

  /// Busca os dados fiscais atualizados do estabelecimento (público em
  /// `restaurants/{id}`) com fallback para o perfil do proprietário autenticado.
  static Future<ReceiptFiscalInfo?> resolveForOrder(DeliveryOrder order) async {
    String taxId = '';
    String legalName = '';
    String taxRegime = '';
    String stateRegistration = '';
    String storeAddress = '';

    try {
      final restaurants = await AppServices.firestore
          .streamAllRestaurants()
          .first
          .timeout(const Duration(seconds: 3));
      RestaurantModel? store;
      for (final r in restaurants) {
        if (r.id == order.restaurantId) {
          store = r;
          break;
        }
      }
      if (store != null) {
        taxId = (store.taxId ?? '').trim();
        legalName = (store.legalName ?? '').trim();
        taxRegime = (store.taxRegime ?? '').trim();
        stateRegistration = (store.stateRegistration ?? '').trim();
        storeAddress = store.address.trim();
      }
    } catch (_) {}

    if (taxId.isEmpty) {
      final currentUid = AppServices.auth.currentUser?.uid;
      if (currentUid != null &&
          (currentUid == order.restaurantOwnerId ||
              order.restaurantOwnerId.isEmpty)) {
        try {
          final profile = await AppServices.firestore
              .getUserProfile(currentUid)
              .timeout(const Duration(seconds: 3));
          if (profile != null) {
            if (taxId.isEmpty) taxId = (profile.taxId ?? '').trim();
            if (legalName.isEmpty) legalName = (profile.legalName ?? '').trim();
            if (taxRegime.isEmpty) taxRegime = (profile.taxRegime ?? '').trim();
            if (stateRegistration.isEmpty) {
              stateRegistration = (profile.stateRegistration ?? '').trim();
            }
          }
        } catch (_) {}
      }
    }

    final resolved = ReceiptFiscalInfo(
      taxId: taxId,
      legalName: legalName,
      taxRegime: taxRegime,
      stateRegistration: stateRegistration,
      storeAddress: storeAddress,
    );
    return resolved.hasAnyInfo ? resolved : null;
  }
}

enum ThermalPaperSize {
  mm58(columns: 32, label: '58mm'),
  mm80(columns: 48, label: '80mm');

  const ThermalPaperSize({
    required this.columns,
    required this.label,
  });

  final int columns;
  final String label;
}

class ThermalPrintFailure implements Exception {
  const ThermalPrintFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class ReceiptService {
  String shortOrderCode(DeliveryOrder order);

  String formatPlainReceipt(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  });

  String formatChatReceipt(
    DeliveryOrder order, {
    ReceiptFiscalInfo? fiscalInfo,
  });

  Uint8List buildEscPosBytes(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  });

  Future<Uint8List> buildThermalPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  });

  Future<void> printSystemThermalPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  });

  Future<void> shareReceiptPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  });

  Future<void> printViaEscPosNetwork(
    DeliveryOrder order, {
    required String host,
    int port = 9100,
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  });
}

class DefaultReceiptService implements ReceiptService {
  const DefaultReceiptService();

  @override
  String shortOrderCode(DeliveryOrder order) {
    final clean = order.id.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    if (clean.isEmpty) return '0001';
    final end = clean.length >= 6 ? clean.substring(clean.length - 6) : clean;
    return end.toUpperCase();
  }

  String _formatMoney(double value, {String? countryCode}) {
    return AppServices.region.formatPrice(value, countryCode: countryCode);
  }

  String _formatDateTime(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year.toString();
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  String _normalizeThermalText(String input) {
    const replacements = {
      'á': 'a',
      'à': 'a',
      'â': 'a',
      'ã': 'a',
      'ä': 'a',
      'Á': 'A',
      'À': 'A',
      'Â': 'A',
      'Ã': 'A',
      'Ä': 'A',
      'é': 'e',
      'è': 'e',
      'ê': 'e',
      'ë': 'e',
      'É': 'E',
      'È': 'E',
      'Ê': 'E',
      'Ë': 'E',
      'í': 'i',
      'ì': 'i',
      'î': 'i',
      'ï': 'i',
      'Í': 'I',
      'Ì': 'I',
      'Î': 'I',
      'Ï': 'I',
      'ó': 'o',
      'ò': 'o',
      'ô': 'o',
      'õ': 'o',
      'ö': 'o',
      'Ó': 'O',
      'Ò': 'O',
      'Ô': 'O',
      'Õ': 'O',
      'Ö': 'O',
      'ú': 'u',
      'ù': 'u',
      'û': 'u',
      'ü': 'u',
      'Ú': 'U',
      'Ù': 'U',
      'Û': 'U',
      'Ü': 'U',
      'ç': 'c',
      'Ç': 'C',
      'ñ': 'n',
      'Ñ': 'N',
      '•': '-',
      '—': '-',
      '–': '-',
      'º': 'o',
      'ª': 'a',
    };
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final char = String.fromCharCode(rune);
      if (replacements.containsKey(char)) {
        buffer.write(replacements[char]);
      } else if (rune >= 32 && rune <= 126) {
        buffer.write(char);
      } else if (char == '\n') {
        buffer.write('\n');
      } else {
        buffer.write(' ');
      }
    }
    return buffer.toString();
  }

  String _center(String text, int width) {
    final trimmed = text.trim();
    if (trimmed.length >= width) return trimmed.substring(0, width);
    final padLeft = ((width - trimmed.length) / 2).floor();
    return '${' ' * padLeft}$trimmed';
  }

  String _row(String left, String right, int width) {
    final maxLeft = width - right.length - 1;
    if (maxLeft <= 0) {
      return '$left $right';
    }
    final safeLeft =
        left.length > maxLeft ? left.substring(0, maxLeft) : left;
    final spaces = (width - safeLeft.length - right.length).clamp(1, width);
    return '$safeLeft${' ' * spaces}$right';
  }

  List<String> _wrapText(String text, int width) {
    final words = text.trim().split(RegExp(r'\s+'));
    final lines = <String>[];
    var current = '';
    for (final word in words) {
      if (word.isEmpty) continue;
      if (current.isEmpty) {
        current = word;
      } else if (current.length + 1 + word.length <= width) {
        current = '$current $word';
      } else {
        lines.add(current);
        current = word;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  List<String> _fiscalHeaderLines(
    DeliveryOrder order,
    ReceiptFiscalInfo? fiscalInfo,
  ) {
    if (fiscalInfo == null || !fiscalInfo.hasAnyInfo) return const [];
    final isPt = order.countryCode.toUpperCase() == 'PT';
    final lines = <String>[];
    final legal = fiscalInfo.legalName.trim();
    if (legal.isNotEmpty &&
        legal.toLowerCase() != order.restaurantName.trim().toLowerCase()) {
      lines.add(legal.toUpperCase());
    }
    if (fiscalInfo.taxId.trim().isNotEmpty) {
      final label = isPt ? 'NIF' : 'CNPJ';
      lines.add('$label: ${fiscalInfo.taxId.trim()}');
    }
    if (fiscalInfo.stateRegistration.trim().isNotEmpty) {
      final secLabel = isPt ? 'CAE/REG' : 'IE';
      lines.add('$secLabel: ${fiscalInfo.stateRegistration.trim()}');
    }
    if (fiscalInfo.taxRegime.trim().isNotEmpty) {
      lines.add('Regime: ${fiscalInfo.taxRegime.trim()}');
    }
    if (fiscalInfo.storeAddress.trim().isNotEmpty) {
      lines.add(fiscalInfo.storeAddress.trim());
    }
    return lines;
  }

  @override
  String formatPlainReceipt(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) {
    final w = paperSize.columns;
    final line = '-' * w;
    final doubleLine = '=' * w;
    final code = shortOrderCode(order);
    final cc = order.countryCode;
    final fiscalLines = _fiscalHeaderLines(order, fiscalInfo);

    final out = StringBuffer()
      ..writeln(_center('TRAZAI DELIVERY', w))
      ..writeln(_center(order.restaurantName.toUpperCase(), w));

    for (final fLine in fiscalLines) {
      for (final wrapped in _wrapText(fLine, w)) {
        out.writeln(_center(wrapped, w));
      }
    }

    out
      ..writeln(doubleLine)
      ..writeln(_center('NOTA DO PEDIDO #$code', w))
      ..writeln(_center(_formatDateTime(order.createdAt), w))
      ..writeln(_center(OrderStatus.label(order.status).toUpperCase(), w))
      ..writeln(line)
      ..writeln('CLIENTE: ${order.customerName}');

    for (final addrLine in _wrapText('ENDERECO: ${order.customerAddress}', w)) {
      out.writeln(addrLine);
    }

    if (order.isScheduled) {
      out.writeln(
        'AGENDADO: ${(order.scheduledWindow?.isNotEmpty ?? false) ? order.scheduledWindow! : 'Horario programado'}',
      );
    }

    out
      ..writeln(line)
      ..writeln(_row('QTD ITEM', 'VALOR', w))
      ..writeln(line);

    for (final item in order.items) {
      final itemTotal = _formatMoney(
        item.unitPrice * item.quantity,
        countryCode: cc,
      );
      final left = '${item.quantity}x ${item.name}';
      out.writeln(_row(left, itemTotal, w));
    }

    if (order.notes.trim().isNotEmpty) {
      out.writeln(line);
      for (final noteLine in _wrapText('OBS: ${order.notes.trim()}', w)) {
        out.writeln(noteLine);
      }
    }

    out
      ..writeln(line)
      ..writeln(_row('Subtotal', _formatMoney(order.subtotal, countryCode: cc), w))
      ..writeln(
        _row(
          'Entrega (${order.distanceKm.toStringAsFixed(1)} km)',
          _formatMoney(order.deliveryFee, countryCode: cc),
          w,
        ),
      );

    if (order.customerPlatformFee > 0) {
      out.writeln(
        _row(
          'Taxa da plataforma',
          _formatMoney(order.customerPlatformFee, countryCode: cc),
          w,
        ),
      );
    }

    if (order.courierTip > 0) {
      out.writeln(
        _row(
          'Gorjeta entregador',
          _formatMoney(order.courierTip, countryCode: cc),
          w,
        ),
      );
    }

    final couponOnlyDiscount =
        (order.discount - order.cashbackUsed).clamp(0.0, double.infinity);

    if (order.cashbackUsed > 0) {
      out.writeln(
        _row(
          'Cashback aplicado',
          '-${_formatMoney(order.cashbackUsed, countryCode: cc)}',
          w,
        ),
      );
    }

    if (couponOnlyDiscount > 0.005) {
      out.writeln(
        _row(
          'Desconto${order.couponCode != null ? ' (${order.couponCode})' : ''}',
          '-${_formatMoney(couponOnlyDiscount, countryCode: cc)}',
          w,
        ),
      );
    }

    out
      ..writeln(doubleLine)
      ..writeln(_row('TOTAL', _formatMoney(order.total, countryCode: cc), w))
      ..writeln(doubleLine)
      ..writeln('PAGAMENTO: ${PaymentMethod.label(order.paymentMethod)}')
      ..writeln(order.paymentDetails)
      ..writeln(
        order.paymentStatus == 'pendente_entrega'
            ? '*** COBRAR NA ENTREGA ***'
            : '*** ${PaymentMethod.statusLabel(order.paymentStatus).toUpperCase()} ***',
      )
      ..writeln(line)
      ..writeln(
        _center(
          (fiscalInfo?.hasFiscalData ?? false)
              ? 'Dados fiscais do emissor'
              : 'Documento sem valor fiscal',
          w,
        ),
      )
      ..writeln(_center('Obrigado pela preferencia!', w));

    return out.toString();
  }

  @override
  String formatChatReceipt(
    DeliveryOrder order, {
    ReceiptFiscalInfo? fiscalInfo,
  }) {
    final code = shortOrderCode(order);
    final cc = order.countryCode;
    final isPt = cc.toUpperCase() == 'PT';
    final taxSuffix = (fiscalInfo?.taxId.trim().isNotEmpty ?? false)
        ? ' (${isPt ? 'NIF' : 'CNPJ'}: ${fiscalInfo!.taxId.trim()})'
        : '';
    final itemsSummary = order.items
        .map(
          (i) =>
              '${i.quantity}x ${i.name} (${_formatMoney(i.unitPrice * i.quantity, countryCode: cc)})',
        )
        .join(', ');

    final text = StringBuffer()
      ..writeln('NOTA DO PEDIDO #$code - ${order.restaurantName}$taxSuffix')
      ..writeln('Itens: $itemsSummary')
      ..writeln(
        'Total: ${_formatMoney(order.total, countryCode: cc)} | ${PaymentMethod.label(order.paymentMethod)} (${PaymentMethod.statusLabel(order.paymentStatus)})',
      )
      ..write('Entrega: ${order.customerAddress}');

    final result = text.toString().trim();
    if (result.length <= 490) return result;
    return '${result.substring(0, 487)}...';
  }

  @override
  Uint8List buildEscPosBytes(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) {
    final bytes = <int>[];
    final w = paperSize.columns;
    final line = '-' * w;
    final doubleLine = '=' * w;
    final code = shortOrderCode(order);
    final cc = order.countryCode;
    final fiscalLines = _fiscalHeaderLines(order, fiscalInfo);

    void addText(String text) {
      bytes.addAll(ascii.encode('${_normalizeThermalText(text)}\n'));
    }

    // ESC @ (Reset printer)
    bytes.addAll([0x1B, 0x40]);

    // Center + Bold + Double height/width for restaurant title
    bytes.addAll([0x1B, 0x61, 0x01]); // Center
    bytes.addAll([0x1B, 0x45, 0x01]); // Bold ON
    bytes.addAll([0x1D, 0x21, 0x11]); // 2x width & height
    addText(order.restaurantName.toUpperCase());

    // Normal size
    bytes.addAll([0x1D, 0x21, 0x00]);
    bytes.addAll([0x1B, 0x45, 0x00]); // Bold OFF
    for (final fLine in fiscalLines) {
      for (final wrapped in _wrapText(fLine, w)) {
        addText(wrapped);
      }
    }
    bytes.addAll([0x1B, 0x45, 0x01]); // Bold ON
    addText('TRAZAI DELIVERY');
    addText('NOTA DO PEDIDO #$code');
    bytes.addAll([0x1B, 0x45, 0x00]); // Bold OFF
    addText(_formatDateTime(order.createdAt));
    addText(doubleLine);

    // Left align for details
    bytes.addAll([0x1B, 0x61, 0x00]);
    addText('CLIENTE: ${order.customerName}');
    for (final addrLine in _wrapText('ENDERECO: ${order.customerAddress}', w)) {
      addText(addrLine);
    }
    addText(line);

    bytes.addAll([0x1B, 0x45, 0x01]);
    addText(_row('QTD ITEM', 'VALOR', w));
    bytes.addAll([0x1B, 0x45, 0x00]);
    addText(line);

    for (final item in order.items) {
      final itemTotal = _formatMoney(
        item.unitPrice * item.quantity,
        countryCode: cc,
      );
      addText(_row('${item.quantity}x ${item.name}', itemTotal, w));
    }

    if (order.notes.trim().isNotEmpty) {
      addText(line);
      bytes.addAll([0x1B, 0x45, 0x01]);
      for (final noteLine in _wrapText('OBS: ${order.notes.trim()}', w)) {
        addText(noteLine);
      }
      bytes.addAll([0x1B, 0x45, 0x00]);
    }

    addText(line);
    addText(_row('Subtotal', _formatMoney(order.subtotal, countryCode: cc), w));
    addText(
      _row(
        'Entrega (${order.distanceKm.toStringAsFixed(1)} km)',
        _formatMoney(order.deliveryFee, countryCode: cc),
        w,
      ),
    );
    if (order.customerPlatformFee > 0) {
      addText(
        _row(
          'Taxa da plataforma',
          _formatMoney(order.customerPlatformFee, countryCode: cc),
          w,
        ),
      );
    }
    if (order.courierTip > 0) {
      addText(
        _row(
          'Gorjeta entregador',
          _formatMoney(order.courierTip, countryCode: cc),
          w,
        ),
      );
    }
    final escCouponDiscount =
        (order.discount - order.cashbackUsed).clamp(0.0, double.infinity);
    if (order.cashbackUsed > 0) {
      addText(
        _row(
          'Cashback aplicado',
          '-${_formatMoney(order.cashbackUsed, countryCode: cc)}',
          w,
        ),
      );
    }
    if (escCouponDiscount > 0.005) {
      addText(
        _row(
          'Desconto',
          '-${_formatMoney(escCouponDiscount, countryCode: cc)}',
          w,
        ),
      );
    }
    addText(doubleLine);

    // Bold + Double height for TOTAL
    bytes.addAll([0x1B, 0x45, 0x01]);
    bytes.addAll([0x1D, 0x21, 0x01]);
    addText(_row('TOTAL', _formatMoney(order.total, countryCode: cc), w));
    bytes.addAll([0x1D, 0x21, 0x00]);
    bytes.addAll([0x1B, 0x45, 0x00]);
    addText(doubleLine);

    addText('PAGAMENTO: ${PaymentMethod.label(order.paymentMethod)}');
    addText(order.paymentDetails);
    bytes.addAll([0x1B, 0x45, 0x01]);
    addText(
      order.paymentStatus == 'pendente_entrega'
          ? '*** COBRAR NA ENTREGA ***'
          : '*** ${PaymentMethod.statusLabel(order.paymentStatus).toUpperCase()} ***',
    );
    bytes.addAll([0x1B, 0x45, 0x00]);
    addText(line);

    // Footer centered
    bytes.addAll([0x1B, 0x61, 0x01]);
    addText(
      (fiscalInfo?.hasFiscalData ?? false)
          ? 'Dados fiscais do emissor'
          : 'Documento sem valor fiscal',
    );
    addText('Obrigado pela preferencia!');

    // Feed 4 lines + Partial Cut (GS V 66 0)
    bytes.addAll([0x1B, 0x64, 0x04]);
    bytes.addAll([0x1D, 0x56, 0x42, 0x00]);

    return Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List> buildThermalPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) async {
    final doc = pw.Document();
    final pageFormat = paperSize == ThermalPaperSize.mm58
        ? PdfPageFormat.roll57
        : PdfPageFormat.roll80;
    final code = shortOrderCode(order);
    final cc = order.countryCode;
    final fiscalLines = _fiscalHeaderLines(order, fiscalInfo);
    final baseFontSize = paperSize == ThermalPaperSize.mm58 ? 8.0 : 9.5;
    final regularStyle = pw.TextStyle(
      font: pw.Font.courier(),
      fontSize: baseFontSize,
    );
    final boldStyle = pw.TextStyle(
      font: pw.Font.courierBold(),
      fontSize: baseFontSize,
    );

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              pw.Center(
                child: pw.Text(
                  'TRAZAI DELIVERY',
                  style: boldStyle.copyWith(fontSize: baseFontSize + 1),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  order.restaurantName.toUpperCase(),
                  style: boldStyle.copyWith(fontSize: baseFontSize + 2),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              for (final fLine in fiscalLines)
                pw.Center(
                  child: pw.Text(
                    fLine,
                    style: regularStyle.copyWith(fontSize: baseFontSize - 0.5),
                    textAlign: pw.TextAlign.center,
                  ),
                ),
              pw.SizedBox(height: 4),
              pw.Divider(thickness: 0.8),
              pw.Center(
                child: pw.Text('NOTA DO PEDIDO #$code', style: boldStyle),
              ),
              pw.Center(
                child: pw.Text(
                  _formatDateTime(order.createdAt),
                  style: regularStyle,
                ),
              ),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Text('Cliente: ${order.customerName}', style: boldStyle),
              pw.Text(
                'Endereco: ${order.customerAddress}',
                style: regularStyle,
              ),
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('QTD ITEM', style: boldStyle),
                  pw.Text('VALOR', style: boldStyle),
                ],
              ),
              pw.SizedBox(height: 3),
              ...order.items.map(
                (item) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Text(
                          '${item.quantity}x ${item.name}',
                          style: regularStyle,
                        ),
                      ),
                      pw.SizedBox(width: 4),
                      pw.Text(
                        _formatMoney(
                          item.unitPrice * item.quantity,
                          countryCode: cc,
                        ),
                        style: regularStyle,
                      ),
                    ],
                  ),
                ),
              ),
              if (order.notes.trim().isNotEmpty) ...[
                pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
                pw.Text('OBS: ${order.notes.trim()}', style: boldStyle),
              ],
              pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Subtotal', style: regularStyle),
                  pw.Text(
                    _formatMoney(order.subtotal, countryCode: cc),
                    style: regularStyle,
                  ),
                ],
              ),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Entrega (${order.distanceKm.toStringAsFixed(1)} km)',
                    style: regularStyle,
                  ),
                  pw.Text(
                    _formatMoney(order.deliveryFee, countryCode: cc),
                    style: regularStyle,
                  ),
                ],
              ),
              if (order.customerPlatformFee > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Taxa da plataforma', style: regularStyle),
                    pw.Text(
                      _formatMoney(order.customerPlatformFee, countryCode: cc),
                      style: regularStyle,
                    ),
                  ],
                ),
              if (order.courierTip > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Gorjeta entregador', style: regularStyle),
                    pw.Text(
                      _formatMoney(order.courierTip, countryCode: cc),
                      style: regularStyle,
                    ),
                  ],
                ),
              if (order.cashbackUsed > 0)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Cashback aplicado', style: regularStyle),
                    pw.Text(
                      '-${_formatMoney(order.cashbackUsed, countryCode: cc)}',
                      style: regularStyle,
                    ),
                  ],
                ),
              if (order.discount - order.cashbackUsed > 0.005)
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Desconto', style: regularStyle),
                    pw.Text(
                      '-${_formatMoney((order.discount - order.cashbackUsed).clamp(0.0, double.infinity), countryCode: cc)}',
                      style: regularStyle,
                    ),
                  ],
                ),
              pw.Divider(thickness: 0.8),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'TOTAL',
                    style: boldStyle.copyWith(fontSize: baseFontSize + 2),
                  ),
                  pw.Text(
                    _formatMoney(order.total, countryCode: cc),
                    style: boldStyle.copyWith(fontSize: baseFontSize + 2),
                  ),
                ],
              ),
              pw.Divider(thickness: 0.8),
              pw.Text(
                'Pagamento: ${PaymentMethod.label(order.paymentMethod)}',
                style: boldStyle,
              ),
              pw.Text(order.paymentDetails, style: regularStyle),
              pw.SizedBox(height: 2),
              pw.Center(
                child: pw.Text(
                  order.paymentStatus == 'pendente_entrega'
                      ? '*** COBRAR NA ENTREGA ***'
                      : '*** ${PaymentMethod.statusLabel(order.paymentStatus).toUpperCase()} ***',
                  style: boldStyle,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.Text(
                  (fiscalInfo?.hasFiscalData ?? false)
                      ? 'Dados fiscais do emissor'
                      : 'Documento sem valor fiscal',
                  style: regularStyle.copyWith(fontSize: baseFontSize - 1),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  'Obrigado pela preferencia!',
                  style: regularStyle.copyWith(fontSize: baseFontSize - 1),
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  @override
  Future<void> printSystemThermalPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) async {
    final code = shortOrderCode(order);
    final format = paperSize == ThermalPaperSize.mm58
        ? PdfPageFormat.roll57
        : PdfPageFormat.roll80;
    await Printing.layoutPdf(
      name: 'Nota_Pedido_$code',
      format: format,
      onLayout: (_) => buildThermalPdf(
        order,
        paperSize: paperSize,
        fiscalInfo: fiscalInfo,
      ),
    );
  }

  @override
  Future<void> shareReceiptPdf(
    DeliveryOrder order, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) async {
    final code = shortOrderCode(order);
    final bytes = await buildThermalPdf(
      order,
      paperSize: paperSize,
      fiscalInfo: fiscalInfo,
    );
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'nota_pedido_$code.pdf',
    );
  }

  @override
  Future<void> printViaEscPosNetwork(
    DeliveryOrder order, {
    required String host,
    int port = 9100,
    ThermalPaperSize paperSize = ThermalPaperSize.mm58,
    ReceiptFiscalInfo? fiscalInfo,
  }) async {
    if (kIsWeb) {
      throw const ThermalPrintFailure(
        'Impressão direta via IP (TCP 9100) não é suportada no navegador. Use a impressão do sistema.',
      );
    }

    final trimmedHost = host.trim();
    if (trimmedHost.isEmpty) {
      throw const ThermalPrintFailure(
        'Informe o endereço IP da impressora térmica.',
      );
    }

    try {
      final escPosData = buildEscPosBytes(
        order,
        paperSize: paperSize,
        fiscalInfo: fiscalInfo,
      );
      await tcp_printer.sendEscPosTcp(
        host: trimmedHost,
        port: port,
        data: escPosData,
      );
    } on UnsupportedError catch (e) {
      throw ThermalPrintFailure(
        e.message ??
            'Impressão direta via IP (TCP 9100) não é suportada no navegador. Use a impressão do sistema.',
      );
    } on Exception catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      throw ThermalPrintFailure(
        msg.isNotEmpty ? msg : 'Erro ao enviar o cupom para a impressora térmica.',
      );
    } catch (_) {
      throw const ThermalPrintFailure(
        'Erro ao enviar o cupom para a impressora térmica.',
      );
    }
  }
}

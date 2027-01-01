import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/receipt_service.dart';
import 'theme/app_motion.dart';
import 'widgets/delivery_3d_card.dart';

class OrderReceiptPage extends StatefulWidget {
  const OrderReceiptPage({
    super.key,
    required this.order,
    this.isRestaurant = false,
    this.fiscalInfo,
  });

  final DeliveryOrder order;
  final bool isRestaurant;
  final ReceiptFiscalInfo? fiscalInfo;

  @override
  State<OrderReceiptPage> createState() => _OrderReceiptPageState();
}

class _OrderReceiptPageState extends State<OrderReceiptPage> {
  static String _savedPrinterIp = '192.168.1.100';
  static int _savedPrinterPort = 9100;

  ThermalPaperSize _paperSize = ThermalPaperSize.mm58;
  bool _isBusy = false;
  ReceiptFiscalInfo? _fiscalInfo;

  @override
  void initState() {
    super.initState();
    _fiscalInfo = widget.fiscalInfo;
    if (_fiscalInfo == null) {
      _loadFiscalInfo();
    }
  }

  Future<void> _loadFiscalInfo() async {
    final resolved = await ReceiptFiscalInfo.resolveForOrder(widget.order);
    if (!mounted || resolved == null) return;
    setState(() => _fiscalInfo = resolved);
  }

  Future<void> _printSystemThermal() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await AppServices.receipts.printSystemThermalPdf(
        widget.order,
        paperSize: _paperSize,
        fiscalInfo: _fiscalInfo,
      );
    } catch (_) {
      if (!mounted) return;
      _showFeedback(
        'Não foi possível abrir o diálogo de impressão térmica.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _printEscPosNetwork() async {
    if (_isBusy) return;

    final config = await showDialog<({String host, int port})>(
      context: context,
      builder: (_) => _EscPosPrinterDialog(
        initialHost: _savedPrinterIp,
        initialPort: _savedPrinterPort,
        paperSize: _paperSize,
      ),
    );

    if (!mounted || config == null) return;

    _savedPrinterIp = config.host;
    _savedPrinterPort = config.port;

    setState(() => _isBusy = true);
    try {
      await AppServices.receipts.printViaEscPosNetwork(
        widget.order,
        host: config.host,
        port: config.port,
        paperSize: _paperSize,
        fiscalInfo: _fiscalInfo,
      );
      if (!mounted) return;
      _showFeedback(
        'Cupom enviado para a impressora térmica (${config.host}:${config.port})!',
      );
    } on ThermalPrintFailure catch (e) {
      if (!mounted) return;
      _showFeedback(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await AppServices.receipts.shareReceiptPdf(
        widget.order,
        paperSize: _paperSize,
        fiscalInfo: _fiscalInfo,
      );
    } catch (_) {
      if (!mounted) return;
      _showFeedback('Não foi possível compartilhar o PDF da nota.', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _sendReceiptToCustomerChat() async {
    if (_isBusy) return;
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() => _isBusy = true);
    try {
      final receiptText = AppServices.receipts.formatChatReceipt(
        widget.order,
        fiscalInfo: _fiscalInfo,
      );
      await AppServices.firestore.sendOrderMessage(
        widget.order.id,
        senderId: user.uid,
        senderName: widget.isRestaurant
            ? widget.order.restaurantName
            : widget.order.customerName,
        senderRole: widget.isRestaurant ? 'restaurante' : 'cliente',
        text: receiptText,
      );
      if (!mounted) return;
      _showFeedback('Nota do pedido enviada no chat!');
    } catch (_) {
      if (!mounted) return;
      _showFeedback('Não foi possível enviar a nota no chat.', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _copyPlainReceipt() async {
    final text = AppServices.receipts.formatPlainReceipt(
      widget.order,
      paperSize: _paperSize,
      fiscalInfo: _fiscalInfo,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _showFeedback('Cupom copiado para a área de transferência!');
  }

  void _showFeedback(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? const Color(0xFFC62828) : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final code = AppServices.receipts.shortOrderCode(widget.order);
    final receiptText = AppServices.receipts.formatPlainReceipt(
      widget.order,
      paperSize: _paperSize,
      fiscalInfo: _fiscalInfo,
    );

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(
        title: Text('Nota do Pedido #$code'),
        actions: [
          IconButton(
            tooltip: 'Copiar texto do cupom',
            onPressed: _copyPlainReceipt,
            icon: const Icon(Icons.copy_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Text(
                        'Bobina térmica',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                      SegmentedButton<ThermalPaperSize>(
                        segments: const [
                          ButtonSegment(
                            value: ThermalPaperSize.mm58,
                            label: Text('58mm'),
                          ),
                          ButtonSegment(
                            value: ThermalPaperSize.mm80,
                            label: Text('80mm'),
                          ),
                        ],
                        selected: {_paperSize},
                        onSelectionChanged: (selection) {
                          setState(() => _paperSize = selection.first);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Prévia 3D interativa em estilo bobina de papel térmico
                  MotionEntrance(
                    offsetY: 16,
                    child: Interactive3DTiltCard(
                      maxTilt: 0.06,
                      borderRadius: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 18,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFDF5),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE6DEC8)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.07),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SelectableText(
                            receiptText,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: _paperSize == ThermalPaperSize.mm58
                                  ? 12.5
                                  : 10.5,
                              height: 1.35,
                              color: const Color(0xFF222222),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  MotionStagger(
                    index: 1,
                    child: SizedBox(
                      height: 50,
                      child: MotionPressScale(
                        child: FilledButton.icon(
                          key: const Key('print_thermal_system_button'),
                          onPressed: _isBusy ? null : _printSystemThermal,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFEA1D2C),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.print_rounded),
                          label: Text(
                            'Imprimir na Térmica (${_paperSize.label} • Bluetooth/USB/PDF)',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (widget.isRestaurant) ...[
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('print_escpos_network_button'),
                        onPressed: _isBusy ? null : _printEscPosNetwork,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEA1D2C),
                          side: const BorderSide(color: Color(0xFFEA1D2C)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.wifi_rounded),
                        label: const Text(
                          'Imprimir direto via Rede / IP (ESC/POS 9100)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 48,
                      child: FilledButton.tonalIcon(
                        key: const Key('send_receipt_chat_button'),
                        onPressed: _isBusy ? null : _sendReceiptToCustomerChat,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.selectedChipOf(
                            context,
                            light: const Color(0xFFE8F5E9),
                            dark: const Color(0xFF143A26),
                          ),
                          foregroundColor: AppPalette.isDark(context)
                              ? const Color(0xFF4ADE80)
                              : const Color(0xFF2E7D32),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded),
                        label: const Text(
                          'Enviar nota do pedido ao cliente (Chat)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('share_receipt_pdf_button'),
                      onPressed: _isBusy ? null : _sharePdf,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppPalette.inkOf(context),
                        side: BorderSide(color: AppPalette.borderOf(context)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text(
                        'Compartilhar nota (PDF / WhatsApp)',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EscPosPrinterDialog extends StatefulWidget {
  const _EscPosPrinterDialog({
    required this.initialHost,
    required this.initialPort,
    required this.paperSize,
  });

  final String initialHost;
  final int initialPort;
  final ThermalPaperSize paperSize;

  @override
  State<_EscPosPrinterDialog> createState() => _EscPosPrinterDialogState();
}

class _EscPosPrinterDialogState extends State<_EscPosPrinterDialog> {
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _hostController = TextEditingController(text: widget.initialHost);
    _portController = TextEditingController(text: '${widget.initialPort}');
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    super.dispose();
  }

  void _submit() {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (host.isEmpty) {
      setState(() => _errorText = 'Informe o IP da impressora');
      return;
    }
    if (port == null || port <= 0 || port > 65535) {
      setState(() => _errorText = 'Porta inválida (padrão: 9100)');
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop((host: host, port: port));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Impressora Térmica (${widget.paperSize.label})'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Conecte a uma impressora térmica ESC/POS (Elgin, Epson, Bematech, etc.) na mesma rede Wi-Fi.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _hostController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'IP da impressora',
              hintText: '192.168.1.100',
              errorText: _errorText,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _portController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Porta TCP (padrão 9100)',
              hintText: '9100',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFEA1D2C),
          ),
          icon: const Icon(Icons.print_rounded, size: 18),
          label: const Text('Imprimir'),
        ),
      ],
    );
  }
}

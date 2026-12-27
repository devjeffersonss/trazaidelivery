import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/stripe_config.dart';
import 'stripe_in_app_element.dart';
import 'stripe_in_app_element_stub.dart' as stub;

Widget buildStripeInAppElement({
  required StripeInAppElementController controller,
  required String clientSecret,
  required String publishableKey,
  required String locale,
  required bool isDark,
  required String customerName,
  required String customerEmail,
  required VoidCallback onReady,
  required void Function(String status) onConfirmed,
  required void Function(String message) onError,
}) {
  final supportedPlatform =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (!supportedPlatform || WebViewPlatform.instance == null) {
    return stub.buildStripeInAppElement(
      controller: controller,
      clientSecret: clientSecret,
      publishableKey: publishableKey,
      locale: locale,
      isDark: isDark,
      customerName: customerName,
      customerEmail: customerEmail,
      onReady: onReady,
      onConfirmed: onConfirmed,
      onError: onError,
    );
  }
  return _MobileStripeInAppElement(
    controller: controller,
    clientSecret: clientSecret,
    publishableKey: publishableKey,
    locale: locale,
    isDark: isDark,
    customerName: customerName,
    customerEmail: customerEmail,
    onReady: onReady,
    onConfirmed: onConfirmed,
    onError: onError,
  );
}

class _MobileStripeInAppElement extends StatefulWidget {
  const _MobileStripeInAppElement({
    required this.controller,
    required this.clientSecret,
    required this.publishableKey,
    required this.locale,
    required this.isDark,
    required this.customerName,
    required this.customerEmail,
    required this.onReady,
    required this.onConfirmed,
    required this.onError,
  });

  final StripeInAppElementController controller;
  final String clientSecret;
  final String publishableKey;
  final String locale;
  final bool isDark;
  final String customerName;
  final String customerEmail;
  final VoidCallback onReady;
  final void Function(String status) onConfirmed;
  final void Function(String message) onError;

  @override
  State<_MobileStripeInAppElement> createState() =>
      _MobileStripeInAppElementState();
}

class _MobileStripeInAppElementState extends State<_MobileStripeInAppElement> {
  late final WebViewController _webViewController;
  double _height = 260;
  bool _pageLoaded = false;

  @override
  void initState() {
    super.initState();
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'TrazAiPayment',
        onMessageReceived: _handleMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageLoaded = true;
            _mountElement();
          },
          onWebResourceError: (err) {
            if (err.isForMainFrame == true) {
              widget.onError('Falha ao carregar o formulário de pagamento.');
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(StripeClientConfig.elementHostUrl));

    widget.controller.attach(() async {
      await _webViewController.runJavaScript('window.trazaiConfirmPayment();');
    });
  }

  void _mountElement() {
    if (!mounted || !_pageLoaded) return;
    final payload = jsonEncode({
      'publishableKey': widget.publishableKey,
      'clientSecret': widget.clientSecret,
      'savedCardId': widget.controller.savedCardId,
      'locale': widget.locale,
      'isDark': widget.isDark,
      'customerName': widget.customerName,
      'customerEmail': widget.customerEmail,
    });
    _webViewController.runJavaScript('window.trazaiMountPayment($payload);');
  }

  void _handleMessage(JavaScriptMessage msg) {
    if (!mounted) return;
    try {
      final decoded = jsonDecode(msg.message);
      if (decoded is! Map<String, dynamic>) return;
      final type = decoded['type'] as String?;
      switch (type) {
        case 'loaded':
          _pageLoaded = true;
          _mountElement();
          break;
        case 'ready':
          widget.onReady();
          break;
        case 'height':
          final next = (decoded['height'] as num?)?.toDouble();
          if (next != null && (next - _height).abs() > 4 && mounted) {
            setState(() => _height = next.clamp(200, 960));
          }
          break;
        case 'confirmed':
          widget.onConfirmed((decoded['status'] as String?) ?? 'processing');
          break;
        case 'confirm_error':
        case 'error':
          widget.onError(
            (decoded['message'] as String?) ??
                'Não foi possível processar o pagamento.',
          );
          break;
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant _MobileStripeInAppElement oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clientSecret != widget.clientSecret ||
        oldWidget.isDark != widget.isDark ||
        oldWidget.locale != widget.locale) {
      _mountElement();
    }
  }

  @override
  void dispose() {
    widget.controller.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: _height,
      width: double.infinity,
      child: WebViewWidget(controller: _webViewController),
    );
  }
}

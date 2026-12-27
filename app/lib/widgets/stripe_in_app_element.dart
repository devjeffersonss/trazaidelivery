import 'package:material_ui/material_ui.dart';

import 'stripe_in_app_element_stub.dart'
    if (dart.library.js_interop) 'stripe_in_app_element_web.dart'
    if (dart.library.io) 'stripe_in_app_element_mobile.dart' as impl;

class StripeInAppElementController {
  String? savedCardId;
  Future<void> Function()? _confirmHandler;

  void attach(Future<void> Function() handler) {
    _confirmHandler = handler;
  }

  void detach() {
    _confirmHandler = null;
  }

  bool get isAttached => _confirmHandler != null;

  Future<void> confirmPayment() async {
    final handler = _confirmHandler;
    if (handler != null) {
      await handler();
    }
  }
}

/// Renderiza o Stripe Payment Element diretamente dentro da tela do TrazAi
/// (HtmlElementView no Web e WebView nativo no Android/iOS).
class StripeInAppElement extends StatelessWidget {
  const StripeInAppElement({
    super.key,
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
  Widget build(BuildContext context) {
    return impl.buildStripeInAppElement(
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
}

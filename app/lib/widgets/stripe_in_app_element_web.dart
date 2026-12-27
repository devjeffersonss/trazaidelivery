import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../services/stripe_config.dart';
import 'stripe_in_app_element.dart';

@JS('TrazAiStripe.mount')
external void _jsMount(String viewId, String configJson);

@JS('TrazAiStripe.confirm')
external void _jsConfirm(String viewId);

@JS('TrazAiStripe.unmount')
external void _jsUnmount(String viewId);

int _webViewSeq = 0;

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
  return _WebStripeInAppElement(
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

class _WebStripeInAppElement extends StatefulWidget {
  const _WebStripeInAppElement({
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
  State<_WebStripeInAppElement> createState() => _WebStripeInAppElementState();
}

class _WebStripeInAppElementState extends State<_WebStripeInAppElement> {
  late final String _viewId;
  late final JSFunction _messageListener;
  double _height = 240;

  @override
  void initState() {
    super.initState();
    _viewId = 'trazai-stripe-el-${++_webViewSeq}';
    ui_web.platformViewRegistry.registerViewFactory(_viewId, (int viewId) {
      final div = web.document.createElement('div') as web.HTMLDivElement;
      div.id = _viewId;
      div.style.width = '100%';
      div.style.height = '100%';
      div.style.overflow = 'hidden';
      return div;
    });

    _messageListener = ((web.Event event) {
      if (!mounted) return;
      final messageEvent = event as web.MessageEvent;
      final raw = messageEvent.data;
      if (!raw.isA<JSString>()) return;
      try {
        final decoded = jsonDecode((raw as JSString).toDart);
        if (decoded is! Map<String, dynamic>) return;
        if (decoded['source'] != 'trazai_stripe' ||
            decoded['viewId'] != _viewId) {
          return;
        }
        final payload = decoded['payload'];
        if (payload is! Map<String, dynamic>) return;
        final type = payload['type'] as String?;
        switch (type) {
          case 'ready':
            widget.onReady();
            break;
          case 'height':
            final next = (payload['height'] as num?)?.toDouble();
            if (next != null && (next - _height).abs() > 4 && mounted) {
              setState(() => _height = next.clamp(190, 960));
            }
            break;
          case 'confirmed':
            widget.onConfirmed((payload['status'] as String?) ?? 'processing');
            break;
          case 'confirm_error':
          case 'error':
            widget.onError(
              (payload['message'] as String?) ??
                  'Não foi possível processar o pagamento.',
            );
            break;
        }
      } catch (_) {}
    }).toJS;

    web.window.addEventListener('message', _messageListener);
    widget.controller.attach(() async => _jsConfirm(_viewId));

    WidgetsBinding.instance.addPostFrameCallback((_) => _mountElement());
  }

  void _mountElement() {
    if (!mounted) return;
    final config = jsonEncode({
      'publishableKey': widget.publishableKey,
      'clientSecret': widget.clientSecret,
      'savedCardId': widget.controller.savedCardId,
      'locale': widget.locale,
      'isDark': widget.isDark,
      'customerName': widget.customerName,
      'customerEmail': widget.customerEmail,
      'returnUrl': StripeClientConfig.returnUrl,
    });
    _jsMount(_viewId, config);
  }

  @override
  void didUpdateWidget(covariant _WebStripeInAppElement oldWidget) {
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
    web.window.removeEventListener('message', _messageListener);
    try {
      _jsUnmount(_viewId);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: _height,
      width: double.infinity,
      child: HtmlElementView(viewType: _viewId),
    );
  }
}

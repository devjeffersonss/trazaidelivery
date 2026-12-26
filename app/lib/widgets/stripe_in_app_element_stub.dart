import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import 'stripe_in_app_element.dart';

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
  return _StubStripeElement(
    controller: controller,
    onReady: onReady,
    onConfirmed: onConfirmed,
  );
}

class _StubStripeElement extends StatefulWidget {
  const _StubStripeElement({
    required this.controller,
    required this.onReady,
    required this.onConfirmed,
  });

  final StripeInAppElementController controller;
  final VoidCallback onReady;
  final void Function(String status) onConfirmed;

  @override
  State<_StubStripeElement> createState() => _StubStripeElementState();
}

class _StubStripeElementState extends State<_StubStripeElement> {
  @override
  void initState() {
    super.initState();
    widget.controller.attach(() async => widget.onConfirmed('succeeded'));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady();
    });
  }

  @override
  void dispose() {
    widget.controller.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppPalette.subtleSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.credit_score_rounded,
            color: AppPalette.mutedOf(context),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Ambiente seguro de pagamento pronto.',
              style: TextStyle(
                color: AppPalette.inkOf(context),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

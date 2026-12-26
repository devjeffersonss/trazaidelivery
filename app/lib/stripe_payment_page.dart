import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models/order_models.dart';
import 'services/app_services.dart';
import 'services/i18n_service.dart';
import 'services/stripe_config.dart';
import 'theme/app_motion.dart';
import 'widgets/stripe_in_app_element.dart';

/// Guarda apenas o identificador da tentativa por cliente, sem dados de cartão.
class StripePaymentPage extends StatefulWidget {
  const StripePaymentPage({super.key, required this.uid, this.purchase});
  final String uid;
  final Map<String, dynamic>? purchase;

  static String keyFor(String uid) => 'stripe_attempt_$uid';
  static String sigKeyFor(String uid) => 'stripe_attempt_sig_$uid';
  static Future<bool> hasPending(String uid) async =>
      await SharedPreferencesAsync().getString(keyFor(uid)) != null;

  @override
  State<StripePaymentPage> createState() => _StripePaymentPageState();
}

class _StripePaymentPageState extends State<StripePaymentPage>
    with WidgetsBindingObserver {
  final _prefs = SharedPreferencesAsync();
  final _elementController = StripeInAppElementController();
  final _pixNameController = TextEditingController();
  final _pixEmailController = TextEditingController();
  final _pixTaxIdController = TextEditingController();
  final _mbwayPhoneController = TextEditingController();

  Timer? _pollTimer;
  Timer? _countdownTimer;

  String? _attempt;
  String? _url;
  String? _clientSecret;
  String? _paymentMethod;
  String? _restaurantName;
  String? _customerName;
  String? _countryCode;
  int? _amountCents;
  String? _inlineError;

  // Dados nativos PIX (renderizados 100% no tema TrazAi, sem modal externo branco)
  String? _pixCode;
  int? _pixExpiresAt;
  bool _pixCopied = false;

  // Dados nativos Multibanco (quando disponíveis no next_action)
  String? _mbEntity;
  String? _mbReference;
  int? _mbExpiresAt;

  // Dados nativos MB WAY (Portugal)
  bool _mbwaySent = false;
  int? _mbwayExpiresAt;

  String _status = 'stripe_loading';
  bool _busy = false;
  bool _confirming = false;
  bool _elementReady = false;
  bool _awaitingBank = false;
  bool _opened = false;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _paymentMethod = widget.purchase?['paymentMethod'] as String?;
    _customerName = widget.purchase?['customerName'] as String?;
    _countryCode = widget.purchase?['countryCode'] as String?;
    _amountCents = (widget.purchase?['amountCents'] as num?)?.toInt();

    final authUser = AppServices.auth.currentUser;
    _pixNameController.text =
        (_customerName?.trim().isNotEmpty == true
            ? _customerName!.trim()
            : (authUser?.displayName?.trim() ?? ''));
    _pixEmailController.text = authUser?.email?.trim() ?? '';

    _check();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _pixNameController.dispose();
    _pixEmailController.dispose();
    _pixTaxIdController.dispose();
    _mbwayPhoneController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && (_opened || _awaitingBank)) {
      _check(silent: true);
    }
  }

  void _startBankPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || !_awaitingBank || _busy) return;
      _check(silent: true);
    });
  }

  void _startCountdownIfNeeded() {
    if (_pixExpiresAt == null &&
        _mbExpiresAt == null &&
        _mbwayExpiresAt == null) {
      return;
    }
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _countdownTimer?.cancel();
        return;
      }
      setState(() {});
    });
  }

  String _formatCountdown(int? unixSeconds) {
    if (unixSeconds == null) return '';
    final diff = unixSeconds - (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    if (diff <= 0) return '00:00';
    final hours = diff ~/ 3600;
    final minutes = (diff % 3600) ~/ 60;
    final seconds = diff % 60;
    String pad(int n) => n.toString().padLeft(2, '0');
    if (hours > 0) return '${hours}h ${pad(minutes)}m ${pad(seconds)}s';
    return '${pad(minutes)}:${pad(seconds)}';
  }

  String _invalidMessageKey(Object? reason) {
    switch (reason) {
      case 'payment_method_unavailable':
        return 'stripe_method_unavailable';
      case 'store_closed':
        return 'store_unavailable';
      case 'price_changed':
        return 'stripe_price_changed';
      case 'missing_location':
        return 'stripe_missing_location';
      case 'out_of_stock':
        return 'stripe_out_of_stock';
      case 'coupon_first_order_only':
        return 'stripe_coupon_first_order';
      case 'coupon_already_used':
        return 'stripe_coupon_used';
      default:
        return 'stripe_error';
    }
  }

  String _stripeLocale() {
    switch (AppServices.i18n.current) {
      case AppLanguage.ptPt:
        return 'pt';
      case AppLanguage.en:
        return 'en';
      case AppLanguage.ptBr:
        return 'pt-BR';
    }
  }

  IconData _methodIcon(String? method) {
    switch (method) {
      case PaymentMethod.pix:
        return Icons.pix_rounded;
      case PaymentMethod.mbway:
        return Icons.phone_android_rounded;
      case PaymentMethod.multibanco:
        return Icons.account_balance_rounded;
      default:
        return Icons.credit_card_rounded;
    }
  }

  String _methodLabel(String? method) {
    switch (method) {
      case PaymentMethod.pix:
        return 'PIX';
      case PaymentMethod.mbway:
        return 'MB WAY';
      case PaymentMethod.multibanco:
        return 'Multibanco';
      case PaymentMethod.debitCard:
      case PaymentMethod.creditCard:
        return AppServices.i18n.t('stripe_card');
      default:
        return AppServices.i18n.t('payment_method');
    }
  }

  String _purchaseSignature(Map<String, dynamic> purchase) {
    final items = (purchase['items'] as List? ?? const [])
        .map((e) => e is Map ? '${e['dishId']}:${e['quantity']}' : '$e')
        .join(',');
    return [
      purchase['restaurantId'] ?? '',
      purchase['countryCode'] ?? '',
      purchase['paymentMethod'] ?? '',
      purchase['amountCents'] ?? '',
      purchase['couponCode'] ?? '',
      purchase['cashbackUsed'] ?? '',
      purchase['courierTip'] ?? '',
      items,
    ].join('|');
  }

  Future<void> _clearStoredAttempt(String key, String sigKey) async {
    await _prefs.remove(key);
    await _prefs.remove(sigKey);
  }

  void _applyPaymentResponseMetadata(Map<String, dynamic> response) {
    if (response['amountCents'] is num) {
      _amountCents = (response['amountCents'] as num).toInt();
    }
    if (response['paymentMethod'] is String) {
      _paymentMethod = response['paymentMethod'] as String;
    }
    if (response['restaurantName'] is String) {
      _restaurantName = response['restaurantName'] as String;
    }
    if (response['customerName'] is String) {
      _customerName = response['customerName'] as String;
      if (_pixNameController.text.trim().isEmpty &&
          _customerName!.trim().isNotEmpty) {
        _pixNameController.text = _customerName!.trim();
      }
    }
    if (response['countryCode'] is String) {
      _countryCode = response['countryCode'] as String;
    }

    final pix = response['pixQrCode'];
    if (pix is Map) {
      final data = pix['data'] as String?;
      if (data != null && data.isNotEmpty) {
        _pixCode = data;
        _pixExpiresAt = (pix['expiresAt'] as num?)?.toInt();
        _awaitingBank = true;
        _startBankPolling();
        _startCountdownIfNeeded();
      }
    }

    final mb = response['multibanco'];
    if (mb is Map) {
      final ref = mb['reference'] as String?;
      if (ref != null && ref.isNotEmpty) {
        _mbEntity = mb['entity'] as String?;
        _mbReference = ref;
        _mbExpiresAt = (mb['expiresAt'] as num?)?.toInt();
        _awaitingBank = true;
        _startBankPolling();
        _startCountdownIfNeeded();
      }
    }

    final mbway = response['mbway'];
    if (mbway is Map) {
      _mbwaySent = true;
      _mbwayExpiresAt = (mbway['expiresAt'] as num?)?.toInt();
      _awaitingBank = true;
      _startBankPolling();
      _startCountdownIfNeeded();
    }
  }

  Future<void> _check({bool cancel = false, bool silent = false}) async {
    if (_busy) return;
    if (cancel) {
      _pollTimer?.cancel();
      _countdownTimer?.cancel();
      _confirming = false;
      _awaitingBank = false;
    }
    if (!silent) {
      setState(() {
        _busy = true;
        _inlineError = null;
      });
    } else {
      _busy = true;
    }
    try {
      final key = StripePaymentPage.keyFor(widget.uid);
      final sigKey = StripePaymentPage.sigKeyFor(widget.uid);
      if (AppServices.auth.currentUser?.uid != widget.uid) {
        throw StateError('Session');
      }
      final desiredSig = widget.purchase != null
          ? _purchaseSignature(widget.purchase!)
          : null;

      if (_attempt == null) {
        final storedAttempt = await _prefs.getString(key);
        final storedSig = await _prefs.getString(sigKey);
        if (storedAttempt != null &&
            desiredSig != null &&
            storedSig != desiredSig &&
            !cancel) {
          final cancelRes = await AppServices.backend.stripeCheckout({
            'action': 'cancel',
            'attempt': storedAttempt,
          });
          if (cancelRes == null) throw StateError('Checkout');
          final prevState = cancelRes['state'];
          if (prevState == 'paid' || prevState == 'placed') {
            _pollTimer?.cancel();
            await _clearStoredAttempt(key, sigKey);
            if (!mounted) return;
            Navigator.pop(context, cancelRes['id'] as String);
            return;
          }
          if (prevState == 'expired' ||
              prevState == 'missing' ||
              prevState == 'invalid' ||
              prevState == 'refunded') {
            await _clearStoredAttempt(key, sigKey);
          } else {
            _attempt = storedAttempt;
          }
        } else {
          _attempt = storedAttempt;
        }
      }

      if (_attempt == null && widget.purchase != null && !cancel) {
        final random = Random.secure();
        _attempt = List.generate(
          16,
          (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
        ).join();
        await _prefs.setString(key, _attempt!);
        if (desiredSig != null) {
          await _prefs.setString(sigKey, desiredSig);
        }
        _creating = true;
      }
      if (_attempt == null) {
        throw StateError('Session');
      }
      final response = await AppServices.backend.stripeCheckout({
        if (_creating && !cancel) ...widget.purchase!,
        'action': cancel
            ? 'cancel'
            : _creating
            ? 'create'
            : 'status',
        'attempt': _attempt,
      });
      if (response == null) throw StateError('Checkout');
      final state = response['state'];
      _creating = false;
      if (state == 'invalid') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        await _clearStoredAttempt(key, sigKey);
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                AppServices.i18n.t(_invalidMessageKey(response['reason'])),
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        return;
      }
      if (state == 'paid' ||
          state == 'placed' ||
          state == 'expired' ||
          state == 'refunded' ||
          state == 'missing') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        await _clearStoredAttempt(key, sigKey);
        if (!mounted) return;
        if (state == 'paid' || state == 'placed') {
          Navigator.pop(context, response['id'] as String);
        } else {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.pop(context);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  AppServices.i18n.t(
                    state == 'refunded' ? 'stripe_refunded' : 'stripe_closed',
                  ),
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
        }
        return;
      }

      _applyPaymentResponseMetadata(response);

      if (state == 'requires_payment' &&
          response['clientSecret'] is String &&
          (response['clientSecret'] as String).isNotEmpty) {
        final nextSecret = response['clientSecret'] as String;
        if (_clientSecret != nextSecret) {
          _clientSecret = nextSecret;
          _elementReady = false;
        }
        _url = null;
        _status = 'stripe_open';
        if (response['paymentIntentStatus'] == 'requires_action') {
          _awaitingBank = true;
          _startBankPolling();
        }
      } else {
        _url = state == 'open' ? response['url'] as String? : null;
        _status = state == 'open'
            ? 'stripe_open'
            : state == 'refund_pending'
            ? 'stripe_refund_pending'
            : 'stripe_pending';
      }
    } catch (_) {
      if (!silent) {
        _status = 'stripe_error';
      }
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _confirmNativePix() async {
    if (_confirming || _busy || _attempt == null) return;
    final name = _pixNameController.text.trim();
    final email = _pixEmailController.text.trim();
    final taxDigits = _pixTaxIdController.text.replaceAll(RegExp(r'\D'), '');

    if (name.length < 2) {
      setState(() => _inlineError = 'Informe o nome completo do pagador.');
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _inlineError = 'Informe um e-mail válido.');
      return;
    }
    if (taxDigits.length != 11 && taxDigits.length != 14) {
      setState(
        () => _inlineError =
            'Informe um CPF (11 dígitos) ou CNPJ (14 dígitos) válido.',
      );
      return;
    }

    setState(() {
      _confirming = true;
      _inlineError = null;
    });
    try {
      final response = await AppServices.backend.stripeCheckout({
        'action': 'confirm_pix',
        'attempt': _attempt,
        'name': name,
        'email': email,
        'taxId': taxDigits,
      });
      if (!mounted) return;
      if (response == null) {
        setState(() {
          _inlineError = 'Não foi possível gerar o QR Code PIX. Tente novamente.';
        });
        return;
      }
      final state = response['state'];
      if (state == 'paid' || state == 'placed') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        await _clearStoredAttempt(
          StripePaymentPage.keyFor(widget.uid),
          StripePaymentPage.sigKeyFor(widget.uid),
        );
        if (!mounted) return;
        Navigator.pop(context, response['id'] as String);
        return;
      }
      _applyPaymentResponseMetadata(response);
      final err = response['confirmError'] as String?;
      if (err != null && err.isNotEmpty) {
        setState(() => _inlineError = err);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _inlineError = 'Erro ao gerar o QR Code PIX. Tente novamente.';
        });
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _copyPixCode() async {
    final code = _pixCode;
    if (code == null || code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    setState(() => _pixCopied = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppServices.i18n.t('pix_copied')),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _pixCopied = false);
    });
  }

  Future<void> _confirmNativeMbway() async {
    if (_confirming || _busy || _attempt == null) return;
    final digits = _mbwayPhoneController.text.replaceAll(RegExp(r'\D'), '');
    final validPt =
        (digits.length == 9 && digits.startsWith('9')) ||
        (digits.length == 12 && digits.startsWith('3519'));
    if (!validPt) {
      setState(
        () => _inlineError =
            'Informe um número MB WAY português válido (9 dígitos começando por 9).',
      );
      return;
    }

    setState(() {
      _confirming = true;
      _inlineError = null;
    });
    try {
      final response = await AppServices.backend.stripeCheckout({
        'action': 'confirm_mbway',
        'attempt': _attempt,
        'name': _pixNameController.text.trim(),
        'email': _pixEmailController.text.trim(),
        'phone': digits,
      });
      if (!mounted) return;
      if (response == null) {
        setState(
          () => _inlineError = 'Não foi possível iniciar o pagamento MB WAY.',
        );
        return;
      }
      final state = response['state'];
      if (state == 'paid' || state == 'placed') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        await _clearStoredAttempt(
          StripePaymentPage.keyFor(widget.uid),
          StripePaymentPage.sigKeyFor(widget.uid),
        );
        if (!mounted) return;
        Navigator.pop(context, response['id'] as String);
        return;
      }
      _applyPaymentResponseMetadata(response);
      final err = response['confirmError'] as String?;
      if (err != null && err.isNotEmpty) {
        setState(() => _inlineError = err);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _inlineError = 'Erro ao iniciar o MB WAY.');
      }
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _confirmInApp() async {
    if (_confirming || _busy || !_elementReady) return;
    setState(() {
      _confirming = true;
      _inlineError = null;
    });
    await _elementController.confirmPayment();
  }

  void _onElementConfirmed(String piStatus) {
    if (!mounted) return;
    setState(() => _confirming = false);
    if (piStatus == 'succeeded') {
      _check();
      return;
    }
    setState(() => _awaitingBank = true);
    _startBankPolling();
    _check(silent: true);
  }

  void _onElementError(String message) {
    if (!mounted) return;
    setState(() {
      _confirming = false;
      _inlineError = message;
    });
  }

  Future<void> _launchLegacyUrl() async {
    final uri = Uri.tryParse(_url ?? '');
    _opened = true;
    try {
      if (uri != null &&
          uri.scheme == 'https' &&
          uri.host == 'checkout.stripe.com' &&
          await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
            webOnlyWindowName: '_blank',
          )) {
        if (mounted) setState(() => _status = 'stripe_return');
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => _status = 'stripe_error');
  }

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final borderColor = AppPalette.borderOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: mutedColor, fontWeight: FontWeight.w500),
      hintStyle: TextStyle(color: mutedColor.withValues(alpha: 0.7)),
      prefixIcon: Icon(icon, color: mutedColor, size: 20),
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF00BFA5), width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppServices.i18n.t;
    final isDark = AppPalette.isDark(context);
    final hasInAppElement = _clientSecret != null;
    final isNativePix =
        hasInAppElement && _paymentMethod == PaymentMethod.pix;
    final isNativeMbway =
        hasInAppElement && _paymentMethod == PaymentMethod.mbway;
    final isNativeMultibancoReady =
        hasInAppElement && _mbReference != null && _mbReference!.isNotEmpty;
    final canCancel =
        hasInAppElement || _url != null || _status == 'stripe_error';
    final formattedTotal = _amountCents != null
        ? AppServices.region.formatPrice(
            _amountCents! / 100.0,
            countryCode: _countryCode,
          )
        : null;
    final userEmail = AppServices.auth.currentUser?.email ?? '';

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(title: Text(t('payment_in_app_title'))),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (isNativePix || isNativeMbway)
                  ? 490
                  : (hasInAppElement ? 520 : 420),
            ),
            child: isNativePix
                ? _buildNativePixView(
                    context: context,
                    t: t,
                    isDark: isDark,
                    formattedTotal: formattedTotal,
                  )
                : isNativeMbway
                ? _buildNativeMbwayView(
                    context: context,
                    t: t,
                    isDark: isDark,
                    formattedTotal: formattedTotal,
                  )
                : isNativeMultibancoReady
                ? _buildNativeMultibancoView(
                    context: context,
                    t: t,
                    isDark: isDark,
                    formattedTotal: formattedTotal,
                  )
                : hasInAppElement
                ? _buildInAppPaymentView(
                    context: context,
                    t: t,
                    isDark: isDark,
                    formattedTotal: formattedTotal,
                    userEmail: userEmail,
                  )
                : _buildStatusFallbackView(
                    context: context,
                    t: t,
                    canCancel: canCancel,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBanner({
    required String? formattedTotal,
    required Color accentColor,
    String? badgeText,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF0C0F16),
            Color.lerp(const Color(0xFF151925), accentColor, 0.14)!,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: accentColor.withValues(alpha: 0.35)),
            ),
            child: Icon(
              _methodIcon(_paymentMethod),
              color: accentColor,
              size: 25,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _restaurantName?.isNotEmpty == true
                      ? _restaurantName!
                      : 'TrazAi',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (badgeText != null) ...[
                      MotionPulseDot(color: accentColor, size: 6.5),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        badgeText ?? _methodLabel(_paymentMethod),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: badgeText != null
                              ? accentColor
                              : const Color(0xFF9CA3AF),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (formattedTotal != null)
            Text(
              formattedTotal,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.3,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNativePixView({
    required BuildContext context,
    required String Function(String) t,
    required bool isDark,
    required String? formattedTotal,
  }) {
    const pixTeal = Color(0xFF00C2A8);
    final hasQr = _pixCode != null && _pixCode!.isNotEmpty;
    final countdown = _formatCountdown(_pixExpiresAt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderBanner(
          formattedTotal: formattedTotal,
          accentColor: pixTeal,
          badgeText: hasQr ? t('pix_waiting_badge') : null,
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: hasQr
                  ? pixTeal.withValues(alpha: isDark ? 0.32 : 0.25)
                  : AppPalette.borderOf(context),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: hasQr
              ? _buildNativePixQrBody(
                  context: context,
                  t: t,
                  isDark: isDark,
                  pixTeal: pixTeal,
                  countdown: countdown,
                )
              : _buildNativePixFormBody(
                  context: context,
                  t: t,
                  isDark: isDark,
                  pixTeal: pixTeal,
                  formattedTotal: formattedTotal,
                ),
        ),
      ],
    );
  }

  Widget _buildNativePixFormBody({
    required BuildContext context,
    required String Function(String) t,
    required bool isDark,
    required Color pixTeal,
    required String? formattedTotal,
  }) {
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: pixTeal.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.qr_code_2_rounded, color: pixTeal, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('pix_generate_qr'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: inkColor,
                    ),
                  ),
                  Text(
                    t('pix_form_subtitle'),
                    style: TextStyle(fontSize: 12, color: mutedColor),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _pixNameController,
          enabled: !_confirming && !_busy,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          style: TextStyle(color: inkColor, fontWeight: FontWeight.w500),
          decoration: _fieldDecoration(
            context,
            label: t('pix_payer_name'),
            hint: 'Ex.: Maria Silva',
            icon: Icons.person_outline_rounded,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pixEmailController,
          enabled: !_confirming && !_busy,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          style: TextStyle(color: inkColor, fontWeight: FontWeight.w500),
          decoration: _fieldDecoration(
            context,
            label: t('email_label'),
            hint: 'seuemail@exemplo.com',
            icon: Icons.email_outlined,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('pix_tax_id_field'),
          controller: _pixTaxIdController,
          enabled: !_confirming && !_busy,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _confirmNativePix(),
          inputFormatters: [_BrazilTaxIdFormatter()],
          style: TextStyle(color: inkColor, fontWeight: FontWeight.w600),
          decoration: _fieldDecoration(
            context,
            label: t('pix_cpf_label'),
            hint: t('pix_cpf_hint'),
            icon: Icons.badge_outlined,
          ),
        ),
        if (_inlineError != null) ...[
          const SizedBox(height: 12),
          _buildInlineErrorBox(_inlineError!),
        ],
        const SizedBox(height: 18),
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            key: const Key('in_app_pay_now_button'),
            onPressed: (_busy || _confirming) ? null : _confirmNativePix,
            style: FilledButton.styleFrom(
              backgroundColor: AppPalette.crimson,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: _confirming
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.qr_code_rounded, size: 19),
            label: Text(
              _confirming
                  ? t('payment_confirming')
                  : formattedTotal != null
                  ? '${t('pix_generate_qr')} • $formattedTotal'
                  : t('pix_generate_qr'),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('in_app_cancel_payment_button'),
          onPressed: _busy ? null : () => _check(cancel: true),
          style: TextButton.styleFrom(
            foregroundColor: isDark
                ? const Color(0xFFFF6873)
                : AppPalette.crimson,
          ),
          child: Text(
            t('stripe_cancel'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildNativePixQrBody({
    required BuildContext context,
    required String Function(String) t,
    required bool isDark,
    required Color pixTeal,
    required String countdown,
  }) {
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Título + cronômetro
        Row(
          children: [
            Expanded(
              child: Text(
                t('pix_scan_title'),
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: inkColor,
                ),
              ),
            ),
            if (countdown.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: pixTeal.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: pixTeal.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timer_outlined, size: 14, color: pixTeal),
                    const SizedBox(width: 5),
                    Text(
                      countdown,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isDark ? pixTeal : const Color(0xFF0F766E),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          t('pix_scan_sub'),
          style: TextStyle(fontSize: 12.5, color: mutedColor, height: 1.35),
        ),
        const SizedBox(height: 20),

        // Palco editorial do QR Code vetorial (zero CORS, leitura perfeita em Dark/Light)
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: pixTeal.withValues(alpha: 0.45),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: pixTeal.withValues(alpha: isDark ? 0.22 : 0.14),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                QrImageView(
                  data: _pixCode!,
                  version: QrVersions.auto,
                  size: 210,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF0F1117),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF0F1117),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00C2A8).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.pix_rounded,
                        size: 15,
                        color: Color(0xFF0D9488),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'PIX • Banco Central',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F766E),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),

        // Caixa Copia e Cola estilizada no tema TrazAi
        Text(
          t('pix_copy_paste_label'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: mutedColor,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            color: AppPalette.subtleSurfaceOf(context),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppPalette.borderOf(context)),
          ),
          child: Text(
            _pixCode!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: inkColor,
              letterSpacing: 0.1,
            ),
          ),
        ),
        const SizedBox(height: 12),
        MotionPressScale(
          child: SizedBox(
            height: 50,
            child: FilledButton.icon(
              key: const Key('pix_copy_code_button'),
              onPressed: _copyPixCode,
              style: FilledButton.styleFrom(
                backgroundColor: _pixCopied
                    ? const Color(0xFF16A34A)
                    : AppPalette.crimson,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Icon(
                _pixCopied ? Icons.check_circle_rounded : Icons.copy_rounded,
                size: 18,
              ),
              label: Text(
                _pixCopied ? t('pix_copied') : t('pix_copy_code'),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Guia rápido 3 passos
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppPalette.subtleSurfaceOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppPalette.borderOf(context)),
          ),
          child: Column(
            children: [
              _buildPixStep(context, '1', t('pix_step_1'), pixTeal),
              const SizedBox(height: 8),
              _buildPixStep(context, '2', t('pix_step_2'), pixTeal),
              const SizedBox(height: 8),
              _buildPixStep(context, '3', t('pix_step_3'), pixTeal),
            ],
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _busy ? null : _check,
          style: OutlinedButton.styleFrom(
            foregroundColor: inkColor,
            side: BorderSide(color: AppPalette.borderOf(context)),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          icon: _busy
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded, size: 17),
          label: Text(
            t('pix_already_paid'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          key: const Key('in_app_cancel_payment_button'),
          onPressed: _busy ? null : () => _check(cancel: true),
          style: TextButton.styleFrom(
            foregroundColor: isDark
                ? const Color(0xFFFF6873)
                : AppPalette.crimson,
          ),
          child: Text(
            t('stripe_cancel'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildPixStep(
    BuildContext context,
    String step,
    String text,
    Color accent,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 21,
          height: 21,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Text(
            step,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: AppPalette.inkOf(context),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNativeMbwayView({
    required BuildContext context,
    required String Function(String) t,
    required bool isDark,
    required String? formattedTotal,
  }) {
    const mbwayAccent = Color(0xFFEA1D2C);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final countdown = _formatCountdown(_mbwayExpiresAt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderBanner(
          formattedTotal: formattedTotal,
          accentColor: mbwayAccent,
          badgeText: _mbwaySent ? t('mbway_waiting_badge') : null,
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppPalette.borderOf(context)),
          ),
          child: _mbwaySent
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: mbwayAccent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            Icons.phonelink_ring_rounded,
                            color: mbwayAccent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('mbway_waiting_title'),
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              Text(
                                t('mbway_waiting_sub'),
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (countdown.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: mbwayAccent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${t('pix_expires_in')} $countdown',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: mbwayAccent,
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _check,
                      style: OutlinedButton.styleFrom(foregroundColor: ink),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: Text(t('pix_already_paid')),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      key: const Key('in_app_cancel_payment_button'),
                      onPressed: _busy ? null : () => _check(cancel: true),
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? const Color(0xFFFF6873)
                            : AppPalette.crimson,
                      ),
                      child: Text(t('stripe_cancel')),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t('mbway_pay_title'),
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t('mbway_form_sub'),
                      style: TextStyle(fontSize: 12.5, color: muted),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('mbway_phone_field'),
                      controller: _mbwayPhoneController,
                      enabled: !_confirming && !_busy,
                      keyboardType: TextInputType.phone,
                      onSubmitted: (_) => _confirmNativeMbway(),
                      style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                      decoration: _fieldDecoration(
                        context,
                        label: '${t('mbway_phone_label')} (+351)',
                        hint: t('mbway_phone_hint'),
                        icon: Icons.phone_android_rounded,
                      ),
                    ),
                    if (_inlineError != null) ...[
                      const SizedBox(height: 12),
                      _buildInlineErrorBox(_inlineError!),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        key: const Key('in_app_pay_now_button'),
                        onPressed: (_busy || _confirming)
                            ? null
                            : _confirmNativeMbway,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.crimson,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _confirming
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_to_mobile_rounded),
                        label: Text(
                          _confirming
                              ? t('payment_confirming')
                              : formattedTotal != null
                              ? '${t('mbway_pay_title')} • $formattedTotal'
                              : t('mbway_pay_title'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      key: const Key('in_app_cancel_payment_button'),
                      onPressed: _busy ? null : () => _check(cancel: true),
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? const Color(0xFFFF6873)
                            : AppPalette.crimson,
                      ),
                      child: Text(t('stripe_cancel')),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildNativeMultibancoView({
    required BuildContext context,
    required String Function(String) t,
    required bool isDark,
    required String? formattedTotal,
  }) {
    const mbBlue = Color(0xFF3B82F6);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final rawRef = _mbReference ?? '';
    final formattedRef = rawRef.length == 9
        ? '${rawRef.substring(0, 3)} ${rawRef.substring(3, 6)} ${rawRef.substring(6)}'
        : rawRef;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderBanner(
          formattedTotal: formattedTotal,
          accentColor: mbBlue,
          badgeText: 'Multibanco • Referência pronta',
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppPalette.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildMultibancoRow(
                context,
                label: 'Entidade',
                value: _mbEntity ?? '—',
                onCopy: _mbEntity == null
                    ? null
                    : () => Clipboard.setData(ClipboardData(text: _mbEntity!)),
              ),
              const SizedBox(height: 10),
              _buildMultibancoRow(
                context,
                label: 'Referência',
                value: formattedRef,
                onCopy: () => Clipboard.setData(ClipboardData(text: rawRef)),
              ),
              if (formattedTotal != null) ...[
                const SizedBox(height: 10),
                _buildMultibancoRow(
                  context,
                  label: 'Valor',
                  value: formattedTotal,
                ),
              ],
              const SizedBox(height: 16),
              Text(
                t('payment_awaiting_bank'),
                style: TextStyle(fontSize: 12.5, color: mutedColor),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: _busy ? null : _check,
                style: OutlinedButton.styleFrom(foregroundColor: inkColor),
                child: Text(t('stripe_check')),
              ),
              const SizedBox(height: 6),
              TextButton(
                key: const Key('in_app_cancel_payment_button'),
                onPressed: _busy ? null : () => _check(cancel: true),
                style: TextButton.styleFrom(
                  foregroundColor: isDark
                      ? const Color(0xFFFF6873)
                      : AppPalette.crimson,
                ),
                child: Text(t('stripe_cancel')),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMultibancoRow(
    BuildContext context, {
    required String label,
    required String value,
    VoidCallback? onCopy,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppPalette.subtleSurfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppPalette.mutedOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.inkOf(context),
                  ),
                ),
              ],
            ),
          ),
          if (onCopy != null)
            IconButton(
              onPressed: () {
                onCopy();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('$label copiada!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
            ),
        ],
      ),
    );
  }

  Widget _buildInlineErrorBox(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEA1D2C).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFEA1D2C).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFEA1D2C),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFEA1D2C),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInAppPaymentView({
    required BuildContext context,
    required String Function(String) t,
    required bool isDark,
    required String? formattedTotal,
    required String userEmail,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeaderBanner(
          formattedTotal: formattedTotal,
          accentColor: const Color(0xFFFF5261),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppPalette.surfaceOf(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppPalette.borderOf(context)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: Color(0xFF16A34A),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t('payment_in_app_encrypted'),
                      style: TextStyle(
                        color: AppPalette.mutedOf(context),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Stack(
                children: [
                  StripeInAppElement(
                    key: ValueKey('$_clientSecret-$isDark'),
                    controller: _elementController,
                    clientSecret: _clientSecret!,
                    publishableKey: StripeClientConfig.publishableKey,
                    locale: _stripeLocale(),
                    isDark: isDark,
                    customerName: _customerName ?? '',
                    customerEmail: userEmail,
                    onReady: () {
                      if (mounted) setState(() => _elementReady = true);
                    },
                    onConfirmed: _onElementConfirmed,
                    onError: _onElementError,
                  ),
                  if (!_elementReady)
                    Positioned.fill(
                      child: Container(
                        color: AppPalette.surfaceOf(context),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 12),
                            Text(
                              t('stripe_loading'),
                              style: TextStyle(
                                color: AppPalette.mutedOf(context),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              if (_inlineError != null) ...[
                const SizedBox(height: 12),
                _buildInlineErrorBox(_inlineError!),
              ],
              if (_awaitingBank) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.selectedChipOf(
                      context,
                      light: const Color(0xFFF0FDF4),
                      dark: const Color(0xFF143A26),
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF16A34A),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          t('payment_awaiting_bank'),
                          style: TextStyle(
                            color: AppPalette.inkOf(context),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  key: const Key('in_app_pay_now_button'),
                  onPressed: (_busy || _confirming || !_elementReady)
                      ? null
                      : _confirmInApp,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEA1D2C),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _confirming
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.lock_rounded, size: 18),
                  label: Text(
                    _confirming
                        ? t('payment_confirming')
                        : formattedTotal != null
                        ? '${t('stripe_pay')} • $formattedTotal'
                        : t('stripe_pay'),
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (_awaitingBank) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _busy ? null : _check,
                  child: Text(t('stripe_check')),
                ),
              ],
              const SizedBox(height: 6),
              TextButton(
                key: const Key('in_app_cancel_payment_button'),
                onPressed: _busy ? null : () => _check(cancel: true),
                style: TextButton.styleFrom(
                  foregroundColor: AppPalette.isDark(context)
                      ? const Color(0xFFFF6873)
                      : AppPalette.crimson,
                ),
                child: Text(
                  t('stripe_cancel'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatusFallbackView({
    required BuildContext context,
    required String Function(String) t,
    required bool canCancel,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 44,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 18),
          Text(
            t(_status),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppPalette.inkOf(context),
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 22),
          if (_busy)
            const Center(child: CircularProgressIndicator())
          else ...[
            if (_url != null) ...[
              FilledButton.icon(
                onPressed: _launchLegacyUrl,
                icon: const Icon(Icons.open_in_new),
                label: Text(t('stripe_pay')),
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton(
              onPressed: _check,
              child: Text(t('stripe_check')),
            ),
            if (canCancel) ...[
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => _check(cancel: true),
                child: Text(t('stripe_cancel')),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _BrazilTaxIdFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 14 ? digits.substring(0, 14) : digits;
    final formatted = _format(clipped);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }

  String _format(String d) {
    if (d.length <= 11) {
      final b = StringBuffer();
      for (int i = 0; i < d.length; i++) {
        if (i == 3 || i == 6) b.write('.');
        if (i == 9) b.write('-');
        b.write(d[i]);
      }
      return b.toString();
    }
    final b = StringBuffer();
    for (int i = 0; i < d.length; i++) {
      if (i == 2 || i == 5) b.write('.');
      if (i == 8) b.write('/');
      if (i == 12) b.write('-');
      b.write(d[i]);
    }
    return b.toString();
  }
}

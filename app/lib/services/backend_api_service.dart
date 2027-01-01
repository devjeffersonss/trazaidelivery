import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:http/http.dart' as http;

class PaymentChargeResult {
  const PaymentChargeResult({
    required this.chargeId,
    required this.provider,
    required this.mode,
    required this.orderId,
    required this.amount,
    required this.currency,
    this.pixCopyPaste = '',
    this.pixQrCodeBase64 = '',
    this.multibancoEntity = '',
    this.multibancoReference = '',
    this.clientSecret = '',
    this.invoiceUrl = '',
    this.expiresAt = '',
    this.alreadyPaid = false,
  });

  final String chargeId;
  final String provider;
  final String mode;
  final String orderId;
  final double amount;
  final String currency;
  final String pixCopyPaste;
  final String pixQrCodeBase64;
  final String multibancoEntity;
  final String multibancoReference;
  final String clientSecret;
  final String invoiceUrl;
  final String expiresAt;
  final bool alreadyPaid;

  factory PaymentChargeResult.fromMap(Map<String, dynamic> map) {
    return PaymentChargeResult(
      chargeId: (map['chargeId'] as String?) ?? '',
      provider: (map['provider'] as String?) ?? 'sandbox',
      mode: (map['mode'] as String?) ?? 'sandbox',
      orderId: (map['orderId'] as String?) ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      currency: (map['currency'] as String?) ?? 'BRL',
      pixCopyPaste: (map['pixCopyPaste'] as String?) ?? '',
      pixQrCodeBase64: (map['pixQrCodeBase64'] as String?) ?? '',
      multibancoEntity: (map['multibancoEntity'] as String?) ?? '',
      multibancoReference: (map['multibancoReference'] as String?) ?? '',
      clientSecret: (map['clientSecret'] as String?) ?? '',
      invoiceUrl: (map['invoiceUrl'] as String?) ?? '',
      expiresAt: (map['expiresAt'] as String?) ?? '',
      alreadyPaid: map['alreadyPaid'] == true,
    );
  }
}

abstract class BackendApiService {
  Future<Map<String, dynamic>?> storeMenu(Map<String, dynamic> data);
  Future<Map<String, dynamic>?> acceptDelivery(Map<String, dynamic> data);
  Future<Map<String, dynamic>?> stripeCheckout(Map<String, dynamic> data);
  Future<Map<String, dynamic>?> managePlusSubscription(
    Map<String, dynamic> data,
  );
  Future<Map<String, dynamic>?> requestPayout(Map<String, dynamic> data);
  Future<PaymentChargeResult?> createPaymentCharge({
    required String orderId,
    required String paymentMethod,
  });

  Future<bool> confirmDeliveryCodeServer({
    required String orderId,
    required String deliveryCode,
  });

  Future<Map<String, dynamic>?> exportMyData();

  Future<Map<String, dynamic>?> deleteMyAccount();
}

/// Cliente HTTP autenticado (via Firebase Auth ID Token) para as Cloud Functions v2
/// do TrazAi (`southamerica-east1`). Funciona identicamente em Android, iOS e Web.
class FirebaseBackendApiService implements BackendApiService {
  FirebaseBackendApiService({
    this.baseUrl = const String.fromEnvironment(
      'FUNCTIONS_URL',
      defaultValue:
          'https://southamerica-east1-saborja-delivery-582.cloudfunctions.net',
    ),
    this.client,
    this.timeout = const Duration(seconds: 8),
  });

  final String baseUrl;

  @override
  Future<Map<String, dynamic>?> stripeCheckout(Map<String, dynamic> data) =>
      _callFunction('stripeCheckout', data);

  @override
  Future<Map<String, dynamic>?> managePlusSubscription(
    Map<String, dynamic> data,
  ) => _callFunction('managePlusSubscription', data);

  @override
  Future<Map<String, dynamic>?> requestPayout(Map<String, dynamic> data) =>
      _callFunction('requestPayout', data);
  @override
  Future<Map<String, dynamic>?> storeMenu(Map<String, dynamic> data) =>
      _callFunction('storeMenu', data);

  @override
  Future<Map<String, dynamic>?> acceptDelivery(Map<String, dynamic> data) =>
      _callFunction('acceptDelivery', data);

  final http.Client? client;
  final Duration timeout;

  Future<String?> _getIdToken() async {
    try {
      return await fb_auth.FirebaseAuth.instance.currentUser?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _callFunction(
    String name,
    Map<String, dynamic> data,
  ) async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) return null;

    final uri = Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/$name');
    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final response = await httpClient
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'data': data}),
          )
          .timeout(
            (name == 'stripeCheckout' || name == 'managePlusSubscription' || name == 'requestPayout')
                ? const Duration(seconds: 45)
                : timeout,
          );
      if (response.statusCode != 200) {
        if (name == 'requestPayout' && data['action'] != 'readReceipt') {
          final error = jsonDecode(response.body)['error'];
          return {'ok': false, 'reason': error?['details']?['reason']};
        }
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final result = decoded['result'] ?? decoded['data'];
        if (result is Map<String, dynamic>) return result;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  @override
  Future<PaymentChargeResult?> createPaymentCharge({
    required String orderId,
    required String paymentMethod,
  }) async {
    final result = await _callFunction('createPaymentCharge', {
      'orderId': orderId,
      'paymentMethod': paymentMethod,
    });
    if (result == null) return null;
    return PaymentChargeResult.fromMap(result);
  }

  @override
  Future<bool> confirmDeliveryCodeServer({
    required String orderId,
    required String deliveryCode,
  }) async {
    final result = await _callFunction('confirmDeliveryCodeServer', {
      'orderId': orderId,
      'deliveryCode': deliveryCode,
    });
    return result?['ok'] == true;
  }

  @override
  Future<Map<String, dynamic>?> exportMyData() =>
      _callFunction('exportMyData', const {});

  @override
  Future<Map<String, dynamic>?> deleteMyAccount() =>
      _callFunction('deleteMyAccount', const {});
}

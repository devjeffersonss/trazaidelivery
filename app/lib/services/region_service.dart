import '../models/platform_models.dart';
import 'package:flutter/foundation.dart';

import '../models/order_models.dart';
import 'location_service.dart';

enum AppRegion {
  br,
  pt;

  String get code => this == AppRegion.pt ? 'PT' : 'BR';

  String get countryName => this == AppRegion.pt ? 'Portugal' : 'Brasil';

  String get currencyCode => this == AppRegion.pt ? 'EUR' : 'BRL';

  String get currencySymbol => this == AppRegion.pt ? '€' : 'R\$';

  String get shortTag => this == AppRegion.pt ? 'PT • €' : 'BR • R\$';

  String get phoneDialCode => this == AppRegion.pt ? '+351' : '+55';

  String get phoneHint =>
      this == AppRegion.pt ? '+351 912 345 678' : '(11) 99999-9999';

  String get postalCodeLabel =>
      this == AppRegion.pt ? 'Código Postal' : 'CEP';

  String get postalCodeHint =>
      this == AppRegion.pt ? '1100-148' : '01310-100';

  String get taxIdLabel =>
      this == AppRegion.pt ? 'Nº de Contribuinte (NIF)' : 'CNPJ';

  String get taxIdHint =>
      this == AppRegion.pt ? '500 000 000' : '00.000.000/0001-00';

  String get legalNameLabel =>
      this == AppRegion.pt ? 'Denominação Social / Firma' : 'Razão Social';

  String get legalNameHint => this == AppRegion.pt
      ? 'Ex.: TrazAi Comércio, Lda.'
      : 'Ex.: TrazAi Comércio Ltda.';

  String get taxRegimeLabel =>
      this == AppRegion.pt ? 'Regime de IVA' : 'Regime Tributário';

  List<String> get taxRegimeOptions => this == AppRegion.pt
      ? const [
          'Regime Normal de IVA (23% / 13% / 6%)',
          'Isento de IVA (Art.º 53.º CIVA)',
          'ENI — Empresário em Nome Individual',
        ]
      : const [
          'MEI — Microempreendedor Individual',
          'Simples Nacional',
          'Lucro Presumido',
          'Lucro Real',
        ];

  String get secondaryTaxRegLabel => this == AppRegion.pt
      ? 'CAE / Conservatória (opcional)'
      : 'Inscrição Estadual (IE — opcional)';

  String get secondaryTaxRegHint =>
      this == AppRegion.pt ? 'Ex.: CAE 56101' : 'Ex.: 123.456.789.000 ou Isento';

  bool isValidBusinessTaxId(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (this == AppRegion.pt) {
      return isValidPortugueseNif(digits);
    }
    return isValidBrazilianCnpj(digits);
  }

  String get businessTaxIdError => this == AppRegion.pt
      ? 'NIF / Contribuinte inválido (informe os 9 dígitos válidos de Portugal)'
      : 'CNPJ inválido (informe os 14 dígitos válidos do Brasil)';

  String formatBusinessTaxId(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (this == AppRegion.pt) {
      if (digits.length == 9) {
        return '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
      }
      return digits;
    }
    if (digits.length == 14) {
      return '${digits.substring(0, 2)}.${digits.substring(2, 5)}.${digits.substring(5, 8)}/${digits.substring(8, 12)}-${digits.substring(12)}';
    }
    return digits;
  }

  /// Valida CNPJ brasileiro (14 dígitos + 2 dígitos verificadores Módulo 11).
  static bool isValidBrazilianCnpj(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 14) return false;
    if (RegExp(r'^(\d)\1{13}$').hasMatch(digits)) return false;

    const w1 = [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];
    const w2 = [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2];

    var sum1 = 0;
    for (var i = 0; i < 12; i++) {
      sum1 += int.parse(digits[i]) * w1[i];
    }
    final rem1 = sum1 % 11;
    final d1 = rem1 < 2 ? 0 : 11 - rem1;
    if (int.parse(digits[12]) != d1) return false;

    var sum2 = 0;
    for (var i = 0; i < 13; i++) {
      sum2 += int.parse(digits[i]) * w2[i];
    }
    final rem2 = sum2 % 11;
    final d2 = rem2 < 2 ? 0 : 11 - rem2;
    return int.parse(digits[13]) == d2;
  }

  /// Valida Número de Contribuinte (NIF / NIPC) português (9 dígitos + dígito verificador Módulo 11).
  static bool isValidPortugueseNif(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 9) return false;
    if (RegExp(r'^(\d)\1{8}$').hasMatch(digits)) return false;

    final first1 = digits[0];
    final first2 = digits.substring(0, 2);
    const validFirst1 = {'1', '2', '3', '5', '6', '8'};
    const validFirst2 = {
      '45',
      '70',
      '71',
      '72',
      '74',
      '75',
      '77',
      '79',
      '90',
      '91',
      '98',
      '99',
    };
    if (!validFirst1.contains(first1) && !validFirst2.contains(first2)) {
      return false;
    }

    var sum = 0;
    for (var i = 0; i < 8; i++) {
      sum += int.parse(digits[i]) * (9 - i);
    }
    final rem = sum % 11;
    final checkDigit = rem < 2 ? 0 : 11 - rem;
    return int.parse(digits[8]) == checkDigit;
  }

  String get taxRuleSummary => this == AppRegion.pt
      ? 'IVA incluído (23%) • Contribuinte (NIF) na fatura'
      : 'CNPJ / Simples Nacional • Recibo e nota fiscal';

  // Documentos de verificação KYC de motoboys / estafetas (BR e PT)
  String get personalTaxIdLabel =>
      this == AppRegion.pt ? 'NIF (Contribuinte)' : 'CPF';

  String get personalTaxIdHint =>
      this == AppRegion.pt ? '123 456 789' : '000.000.000-00';

  String get identityDocLabel => this == AppRegion.pt
      ? 'Cartão de Cidadão ou Título de Residência'
      : 'RG (Registro Geral)';

  String get identityDocHint =>
      this == AppRegion.pt ? 'Ex.: 12345678 9 ZZ0' : 'Ex.: 12.345.678-9';

  String get driverLicenseLabel =>
      this == AppRegion.pt ? 'Carta de Condução' : 'CNH (Carteira Nacional de Habilitação)';

  String get driverLicenseShort =>
      this == AppRegion.pt ? 'Carta de Condução' : 'CNH';

  String get driverLicenseHint =>
      this == AppRegion.pt ? 'Ex.: L-1234567 8' : '11 dígitos (ex.: 01234567890)';

  List<String> get driverLicenseCategories => this == AppRegion.pt
      ? const ['AM', 'A1', 'A2', 'A', 'B']
      : const ['A', 'AB', 'AC', 'AD', 'AE'];

  String get vehicleDocLabel => this == AppRegion.pt
      ? 'DUA / Documento Único Automóvel'
      : 'CRLV (Documento da moto)';

  bool isValidPersonalTaxId(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (this == AppRegion.pt) {
      return isValidPortugueseNif(digits);
    }
    return isValidBrazilianCpf(digits);
  }

  String get personalTaxIdError => this == AppRegion.pt
      ? 'NIF inválido (informe os 9 dígitos válidos de Portugal)'
      : 'CPF inválido (informe os 11 dígitos válidos do Brasil)';

  String formatPersonalTaxId(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (this == AppRegion.pt) {
      return formatBusinessTaxId(digits);
    }
    if (digits.length == 11) {
      return '${digits.substring(0, 3)}.${digits.substring(3, 6)}.${digits.substring(6, 9)}-${digits.substring(9)}';
    }
    return digits;
  }

  bool isValidDriverLicense(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (this == AppRegion.pt) {
      return cleaned.length >= 6 && cleaned.length <= 16;
    }
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 11) return false;
    return !RegExp(r'^(\d)\1{10}$').hasMatch(digits);
  }

  String get driverLicenseError => this == AppRegion.pt
      ? 'Informe um número válido da Carta de Condução (6 a 16 caracteres)'
      : 'CNH inválida (informe os 11 dígitos da CNH)';

  /// Valida CPF brasileiro (11 dígitos + 2 dígitos verificadores Módulo 11).
  static bool isValidBrazilianCpf(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length != 11) return false;
    if (RegExp(r'^(\d)\1{10}$').hasMatch(digits)) return false;

    var sum1 = 0;
    for (var i = 0; i < 9; i++) {
      sum1 += int.parse(digits[i]) * (10 - i);
    }
    var d1 = (sum1 * 10) % 11;
    if (d1 == 10) d1 = 0;
    if (int.parse(digits[9]) != d1) return false;

    var sum2 = 0;
    for (var i = 0; i < 10; i++) {
      sum2 += int.parse(digits[i]) * (11 - i);
    }
    var d2 = (sum2 * 10) % 11;
    if (d2 == 10) d2 = 0;
    return int.parse(digits[10]) == d2;
  }

  String get plateLabel =>
      this == AppRegion.pt ? 'Matrícula da moto' : 'Placa da moto';

  String get plateHint => this == AppRegion.pt ? 'AA-00-AA' : 'ABC-1D23';

  String get courierRoleLabel =>
      this == AppRegion.pt ? 'Estafeta / Motoboy' : 'Motoboy';

  String get addressHint => this == AppRegion.pt
      ? 'Ex.: Av. da Liberdade, 100 - Lisboa'
      : 'Ex.: Av. Paulista, 1000 - São Paulo';

  String get payoutMethodLabel =>
      this == AppRegion.pt ? 'IBAN / MB WAY' : 'Chave PIX';

  String get payoutHint => this == AppRegion.pt
      ? 'PT50... (IBAN) ou +351 9XX XXX XXX (MB WAY)'
      : 'CPF, e-mail, celular ou chave aleatória';

  String get payoutSectionTitle => this == AppRegion.pt
      ? 'Meus Repasses (IBAN / MB WAY)'
      : 'Meus Repasses PIX';

  static const _multibancoAvailable = bool.fromEnvironment(
    'STRIPE_MULTIBANCO_ENABLED',
    defaultValue: true,
  );

  String get acceptedPaymentsLabel => this == AppRegion.pt
      ? _multibancoAvailable
          ? 'MB WAY, Multibanco, Cartão e Dinheiro'
          : 'MB WAY, Cartão e Dinheiro'
      : 'PIX, Cartão de Crédito/Débito e Dinheiro';

  List<String> get acceptedPaymentMethods => this == AppRegion.pt
      ? const [
          PaymentMethod.mbway,
          if (_multibancoAvailable) PaymentMethod.multibanco,
          PaymentMethod.creditCard,
          PaymentMethod.debitCard,
          PaymentMethod.cash,
        ]
      : const [
          PaymentMethod.pix,
          PaymentMethod.creditCard,
          PaymentMethod.debitCard,
          PaymentMethod.cash,
        ];

  String get defaultPaymentMethod =>
      this == AppRegion.pt ? PaymentMethod.mbway : PaymentMethod.pix;

  // Regras tarifárias padrão específicas de cada país
  double get defaultBaseDeliveryFee => this == AppRegion.pt ? 2.50 : 4.00;
  double get defaultPerKmFee => this == AppRegion.pt ? 0.90 : 2.00;
  double get defaultMinDeliveryFee => this == AppRegion.pt ? 3.00 : 5.00;
  double get defaultMaxDeliveryKm => this == AppRegion.pt ? 20.0 : 25.0;

  String deliveryRuleSummary(PlatformConfig config) {
    final tariff = config.tariffFor(code);
    final radius = tariff.maxDeliveryKm.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return 'Base ${formatPrice(tariff.base)} + ${formatPrice(tariff.perKm)}/km '
        '(mín. ${formatPrice(tariff.minimum)} • raio $radius km)';
  }

  double get defaultLatitude => this == AppRegion.pt ? 38.7223 : -23.5614;

  double get defaultLongitude => this == AppRegion.pt ? -9.1393 : -46.6559;

  List<String> get defaultSampleAddresses => this == AppRegion.pt
      ? const [
          'Av. da Liberdade, 100 - Lisboa',
          'Rua de Santa Catarina, 250 - Porto',
          'Praça do Comércio, 15 - Lisboa',
        ]
      : const [
          'Rua das Flores, 123',
          'Av. Paulista, 1000 - Trabalho',
          'Rua dos Pinheiros, 450 - Casa dos Pais',
        ];

  bool isValidPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (this == AppRegion.pt) {
      final local = digits.startsWith('351') ? digits.substring(3) : digits;
      return local.length == 9 && RegExp(r'^[239][0-9]{8}$').hasMatch(local);
    }
    final local = digits.startsWith('55') && digits.length >= 12
        ? digits.substring(2)
        : digits;
    return local.length == 10 || local.length == 11;
  }

  String get phoneValidationError => this == AppRegion.pt
      ? 'Informe um telefone português válido (9 dígitos, ex.: 912 345 678)'
      : 'Informe um telefone brasileiro válido com DDD (ex.: 11 99999-9999)';

  bool isValidVehiclePlate(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (this == AppRegion.pt) {
      return RegExp(
        r'^([A-Z]{2}[0-9]{2}[A-Z]{2}|[0-9]{2}[A-Z]{2}[0-9]{2}|[A-Z]{2}[0-9]{4}|[0-9]{4}[A-Z]{2})$',
      ).hasMatch(cleaned);
    }
    return RegExp(r'^[A-Z]{3}[0-9][A-Z0-9][0-9]{2}$').hasMatch(cleaned);
  }

  String get plateValidationError => this == AppRegion.pt
      ? 'Matrícula portuguesa inválida (ex.: AA-00-AA ou 00-AA-00)'
      : 'Placa brasileira inválida (ex.: ABC-1D23 ou ABC-1234)';

  String formatVehiclePlate(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (this == AppRegion.pt && cleaned.length == 6) {
      return '${cleaned.substring(0, 2)}-${cleaned.substring(2, 4)}-${cleaned.substring(4)}';
    }
    if (cleaned.length == 7) {
      return '${cleaned.substring(0, 3)}-${cleaned.substring(3)}';
    }
    return cleaned;
  }

  String formatPrice(double value) {
    final formatted = value.toStringAsFixed(2).replaceAll('.', ',');
    return '$currencySymbol $formatted';
  }

  String formatWhatsappDigits(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('55') || digits.startsWith('351')) {
      return digits;
    }
    if (this == AppRegion.pt || (digits.length == 9 && digits.startsWith('9'))) {
      return '351$digits';
    }
    return '55$digits';
  }

  static AppRegion fromCode(String? code) {
    if (code?.trim().toUpperCase() == 'PT') return AppRegion.pt;
    return AppRegion.br;
  }

  static AppRegion? detectFromCoordinates(double latitude, double longitude) {
    // Portugal Continental, Madeira e Açores
    final inMainlandPt =
        latitude >= 36.8 && latitude <= 42.3 && longitude >= -9.8 && longitude <= -6.1;
    final inMadeira =
        latitude >= 32.3 && latitude <= 33.2 && longitude >= -17.4 && longitude <= -16.2;
    final inAzores =
        latitude >= 36.8 && latitude <= 39.9 && longitude >= -31.5 && longitude <= -24.7;
    if (inMainlandPt || inMadeira || inAzores) return AppRegion.pt;

    // Brasil
    final inBrazil =
        latitude >= -34.0 && latitude <= 5.5 && longitude >= -74.5 && longitude <= -34.0;
    final inNoronha = latitude >= -3.95 && latitude <= -3.75 &&
        longitude >= -32.55 && longitude <= -32.3;
    if (inBrazil || inNoronha) return AppRegion.br;

    return null;
  }
}

class RegionService extends ValueNotifier<AppRegion> {
  RegionService([super.initial = AppRegion.br]);

  bool _autoDetectByGps = true;
  int _detectionId = 0;
  String _detectionSource = 'Localização automática (GPS)';

  AppRegion get current => value;

  bool get isPortugal => value == AppRegion.pt;
  bool get isBrazil => value == AppRegion.br;
  bool get autoDetectByGps => _autoDetectByGps;
  String get detectionSource => _detectionSource;

  String get code => value.code;
  String get currencySymbol => value.currencySymbol;

  void setRegion(AppRegion region, {bool manual = false}) {
    _detectionId++;
    if (manual) {
      _autoDetectByGps = false;
      _detectionSource = 'Selecionado manualmente nas configurações';
    }
    if (value != region) {
      value = region;
    } else if (manual) {
      notifyListeners();
    }
  }

  void setAutoDetectByGps(bool enabled) {
    _detectionId++;
    _autoDetectByGps = enabled;
    _detectionSource = enabled
        ? 'Localização automática (GPS)'
        : 'Selecionado manualmente nas configurações';
    notifyListeners();
  }

  void setFromCode(String? code) {
    if (code == null || code.trim().isEmpty) return;
    _detectionId++;
    final next = AppRegion.fromCode(code);
    if (value != next) {
      value = next;
    }
  }

  Future<AppRegion?> detectAndApplyFromGps(
    LocationService location, {
    bool force = false,
  }) async {
    if (!_autoDetectByGps && !force) return null;
    final detectionId = ++_detectionId;
    try {
      final point = await location.currentPoint();
      // Não substitua o país escolhido ou carregado do perfil durante a espera.
      if (detectionId != _detectionId) return null;
      final detected =
          AppRegion.detectFromCoordinates(point.latitude, point.longitude);
      if (detected != null) {
        _autoDetectByGps = true;
        _detectionSource = 'Detectado automaticamente pelo GPS';
        if (value != detected) {
          value = detected;
        } else {
          notifyListeners();
        }
        return detected;
      }
    } catch (_) {
      // Mantém a região atual caso o GPS esteja indisponível ou sem permissão.
    }
    return null;
  }

  String formatPrice(double amount, {String? countryCode}) {
    final region = countryCode != null && countryCode.trim().isNotEmpty
        ? AppRegion.fromCode(countryCode)
        : value;
    return region.formatPrice(amount);
  }
}

enum CnhExpiryStatus { unknown, valid, expiringSoon, expired }

class CnhExpiryInfo {
  const CnhExpiryInfo({
    required this.status,
    this.daysRemaining,
    this.expiryDate,
  });

  final CnhExpiryStatus status;
  final int? daysRemaining;
  final DateTime? expiryDate;

  bool get isExpired => status == CnhExpiryStatus.expired;
  bool get isExpiringSoon => status == CnhExpiryStatus.expiringSoon;
}

class CnhExpiryHelper {
  CnhExpiryHelper._();

  static DateTime? parseExpiryDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    final mmYyyy = RegExp(r'^(0?[1-9]|1[0-2])\/(20\d{2})$').firstMatch(trimmed);
    if (mmYyyy != null) {
      final month = int.parse(mmYyyy.group(1)!);
      final year = int.parse(mmYyyy.group(2)!);
      // Último dia do mês informado
      return DateTime(year, month + 1, 0, 23, 59, 59);
    }
    final ddMmYyyy =
        RegExp(r'^(0?[1-9]|[12]\d|3[01])\/(0?[1-9]|1[0-2])\/(20\d{2})$')
            .firstMatch(trimmed);
    if (ddMmYyyy != null) {
      final day = int.parse(ddMmYyyy.group(1)!);
      final month = int.parse(ddMmYyyy.group(2)!);
      final year = int.parse(ddMmYyyy.group(3)!);
      return DateTime(year, month, day, 23, 59, 59);
    }
    return null;
  }

  static CnhExpiryInfo evaluate(String? raw, {DateTime? now}) {
    final expiry = parseExpiryDate(raw);
    if (expiry == null) {
      return const CnhExpiryInfo(status: CnhExpiryStatus.unknown);
    }
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
    final diff = expiryDay.difference(today).inDays;
    if (diff < 0) {
      return CnhExpiryInfo(
        status: CnhExpiryStatus.expired,
        daysRemaining: diff,
        expiryDate: expiry,
      );
    }
    if (diff <= 30) {
      return CnhExpiryInfo(
        status: CnhExpiryStatus.expiringSoon,
        daysRemaining: diff,
        expiryDate: expiry,
      );
    }
    return CnhExpiryInfo(
      status: CnhExpiryStatus.valid,
      daysRemaining: diff,
      expiryDate: expiry,
    );
  }
}

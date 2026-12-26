import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/i18n_service.dart';
import 'services/stripe_config.dart';
import 'theme/app_motion.dart';
import 'widgets/stripe_in_app_element.dart';

/// Tela dedicada para assinar e gerenciar a cobrança mensal recorrente
/// do TrazAi Plus via Stripe Subscriptions diretamente dentro do app.
class PlusSubscriptionPage extends StatefulWidget {
  const PlusSubscriptionPage({super.key, required this.platformConfig});

  final PlatformConfig platformConfig;

  @override
  State<PlusSubscriptionPage> createState() => _PlusSubscriptionPageState();
}

class _PlusSubscriptionPageState extends State<PlusSubscriptionPage> {
  final _elementController = StripeInAppElementController();
  bool _loading = true;
  bool _busy = false;
  bool _elementReady = false;
  bool _isActive = false;
  bool _cancelAtPeriodEnd = false;
  DateTime? _periodEnd;
  String? _clientSecret;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refreshStatus();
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

  Future<void> _refreshStatus() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AppServices.backend.managePlusSubscription({
        'action': 'status',
        'countryCode': AppServices.region.code,
      });
      if (!mounted) return;
      _applyResponse(res);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Não foi possível consultar sua assinatura.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyResponse(Map<String, dynamic>? res) {
    if (res == null) return;
    setState(() {
      _isActive = res['isPlusMember'] == true || res['state'] == 'active';
      _cancelAtPeriodEnd = res['cancelAtPeriodEnd'] == true;
      final endMs = (res['currentPeriodEndMs'] as num?)?.toInt();
      _periodEnd = endMs != null
          ? DateTime.fromMillisecondsSinceEpoch(endMs)
          : null;
      final secret = res['clientSecret'] as String?;
      if (!_isActive && secret != null && secret.isNotEmpty) {
        if (_clientSecret != secret) {
          _clientSecret = secret;
          _elementReady = false;
        }
      } else if (_isActive) {
        _clientSecret = null;
      }
    });
  }

  Future<void> _startSubscription() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await AppServices.backend.managePlusSubscription({
        'action': 'subscribe',
        'countryCode': AppServices.region.code,
      });
      if (!mounted) return;
      if (res == null) {
        setState(() {
          _error = 'Serviço de assinatura temporariamente indisponível.';
        });
        return;
      }
      if (res['state'] == 'disabled') {
        setState(() {
          _error = 'O TrazAi Plus está pausado no momento.';
        });
        return;
      }
      _applyResponse(res);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Erro ao iniciar a assinatura. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmCardPayment() async {
    if (_busy || !_elementReady) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await _elementController.confirmPayment();
  }

  Future<void> _cancelRenewal() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await AppServices.backend.managePlusSubscription({
        'action': 'cancel',
        'countryCode': AppServices.region.code,
      });
      if (!mounted) return;
      _applyResponse(res);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Renovação automática cancelada. Seus benefícios seguem ativos até o fim do período.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final price = widget.platformConfig.plusMonthlyPriceFor(
      AppServices.region.code,
    );
    final priceLabel = AppServices.region.formatPrice(price);
    final user = AppServices.auth.currentUser;

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(title: const Text('TrazAi Plus')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF10131C), Color(0xFF2B1C0E)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.workspace_premium_rounded,
                              color: Color(0xFFFBBF24),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TrazAi Plus',
                                  style: TextStyle(
                                    color: Color(0xFFFDE68A),
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '$priceLabel / mês • cancele quando quiser',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'ATIVO',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _BenefitRow(
                        text:
                            'Entrega grátis em pedidos de até ${widget.platformConfig.plusFreeDeliveryMaxKm.toStringAsFixed(0)} km',
                      ),
                      const SizedBox(height: 8),
                      const _BenefitRow(
                        text:
                            'Taxa de serviço da plataforma zerada no checkout',
                      ),
                      const SizedBox(height: 8),
                      const _BenefitRow(
                        text:
                            '100% do valor do motoboy preservado em toda entrega',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: border),
                  ),
                  child: _loading
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_error != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: AppPalette.crimson.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppPalette.crimson.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: AppPalette.crimson,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (_isActive) ...[
                              Text(
                                _cancelAtPeriodEnd
                                    ? 'Renovação automática desativada'
                                    : 'Assinatura ativa com renovação mensal',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              if (_periodEnd != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Válido até ${_periodEnd!.day.toString().padLeft(2, '0')}/${_periodEnd!.month.toString().padLeft(2, '0')}/${_periodEnd!.year}',
                                  style: TextStyle(fontSize: 13, color: muted),
                                ),
                              ],
                              const SizedBox(height: 16),
                              if (!_cancelAtPeriodEnd)
                                OutlinedButton.icon(
                                  onPressed: _busy ? null : _cancelRenewal,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppPalette.crimson,
                                    side: BorderSide(
                                      color: AppPalette.crimson.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                  ),
                                  icon: const Icon(Icons.cancel_outlined),
                                  label: const Text('Cancelar renovação'),
                                )
                              else
                                FilledButton.icon(
                                  onPressed: _busy ? null : _startSubscription,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppPalette.crimson,
                                  ),
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Reativar renovação'),
                                ),
                            ] else if (_clientSecret != null) ...[
                              Text(
                                'Concluir assinatura recorrente',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 12),
                              StripeInAppElement(
                                key: ValueKey('plus-$_clientSecret-$isDark'),
                                controller: _elementController,
                                clientSecret: _clientSecret!,
                                publishableKey:
                                    StripeClientConfig.publishableKey,
                                locale: _stripeLocale(),
                                isDark: isDark,
                                customerName: user?.displayName ?? '',
                                customerEmail: user?.email ?? '',
                                onReady: () {
                                  if (mounted) {
                                    setState(() => _elementReady = true);
                                  }
                                },
                                onConfirmed: (_) async {
                                  setState(() => _busy = false);
                                  await _refreshStatus();
                                },
                                onError: (msg) {
                                  if (mounted) {
                                    setState(() {
                                      _busy = false;
                                      _error = msg;
                                    });
                                  }
                                },
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                height: 50,
                                child: FilledButton.icon(
                                  key: const Key('confirm_plus_payment_button'),
                                  onPressed: (_busy || !_elementReady)
                                      ? null
                                      : _confirmCardPayment,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppPalette.crimson,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: const Icon(Icons.lock_rounded, size: 18),
                                  label: Text(
                                    'Assinar por $priceLabel/mês',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ] else ...[
                              Text(
                                'Economize em todos os seus pedidos',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Cobrança mensal segura no cartão, com ativação imediata após confirmação.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: muted,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 18),
                              SizedBox(
                                height: 52,
                                child: FilledButton.icon(
                                  key: const Key('start_plus_subscription_btn'),
                                  onPressed: _busy ? null : _startSubscription,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppPalette.crimson,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  icon: _busy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.workspace_premium_rounded,
                                        ),
                                  label: Text(
                                    'Assinar TrazAi Plus • $priceLabel/mês',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.check_circle_rounded,
          color: Color(0xFFFBBF24),
          size: 18,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

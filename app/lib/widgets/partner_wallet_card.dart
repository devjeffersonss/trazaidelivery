import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/firestore_service.dart';
import '../theme/app_motion.dart';

/// Carteira de repasses e solicitações de saque (PIX no BR / IBAN em PT)
/// compartilhada por Estabelecimentos e Motoboys.
class PartnerWalletCard extends StatefulWidget {
  const PartnerWalletCard({
    super.key,
    required this.uid,
    required this.role,
    required this.totalDeliveredEarnings,
    this.defaultDestination,
  });

  final String uid;
  final String role; // 'restaurante' | 'motoboy'
  final double totalDeliveredEarnings;
  final String? defaultDestination;

  @override
  State<PartnerWalletCard> createState() => _PartnerWalletCardState();
}

class _PartnerWalletCardState extends State<PartnerWalletCard> {
  bool _submitting = false;

  String _formatPrice(double value) => AppServices.region.formatPrice(value);

  Future<void> _openWithdrawSheet(double availableBalance) async {
    final region = AppServices.region.current;
    final isPt = AppServices.region.isPortugal;
    final minPayout = isPt ? 5.0 : 10.0;
    final amountController = TextEditingController(
      text: availableBalance >= minPayout
          ? availableBalance.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    final destController = TextEditingController(
      text: (widget.defaultDestination ?? '').trim(),
    );
    final noteController = TextEditingController();
    String? modalError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppPalette.surfaceOf(context),
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final ink = AppPalette.inkOf(ctx);
            final muted = AppPalette.mutedOf(ctx);
            final border = AppPalette.borderOf(ctx);
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  4,
                  20,
                  20 + MediaQuery.viewInsetsOf(ctx).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppPalette.selectedChipOf(ctx),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: AppPalette.crimson,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Solicitar saque',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                              Text(
                                'Disponível: ${_formatPrice(availableBalance)} • Mínimo ${_formatPrice(minPayout)}',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('payout_amount_field'),
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                      decoration: InputDecoration(
                        labelText: 'Valor do saque (${region.currencySymbol})',
                        prefixIcon: const Icon(Icons.payments_outlined),
                        filled: true,
                        fillColor: AppPalette.subtleSurfaceOf(ctx),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('payout_destination_field'),
                      controller: destController,
                      style: TextStyle(color: ink, fontWeight: FontWeight.w600),
                      decoration: InputDecoration(
                        labelText: isPt
                            ? 'IBAN português (PT50...)'
                            : 'Chave PIX de destino',
                        hintText: isPt
                            ? 'PT50 0000 0000 0000 0000 0000 0'
                            : 'CPF/CNPJ, e-mail, celular ou chave aleatória',
                        prefixIcon: Icon(
                          isPt
                              ? Icons.account_balance_rounded
                              : Icons.pix_rounded,
                        ),
                        filled: true,
                        fillColor: AppPalette.subtleSurfaceOf(ctx),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      style: TextStyle(color: ink),
                      decoration: InputDecoration(
                        labelText: 'Observação (opcional)',
                        prefixIcon: const Icon(Icons.notes_rounded),
                        filled: true,
                        fillColor: AppPalette.subtleSurfaceOf(ctx),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: border),
                        ),
                      ),
                    ),
                    if (modalError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        modalError!,
                        style: const TextStyle(
                          color: AppPalette.crimson,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: FilledButton.icon(
                        key: const Key('confirm_payout_request_button'),
                        onPressed: _submitting
                            ? null
                            : () async {
                                final parsed = double.tryParse(
                                  amountController.text
                                      .trim()
                                      .replaceAll(',', '.'),
                                );
                                final dest = destController.text.trim();
                                if (parsed == null || parsed < minPayout) {
                                  setModalState(
                                    () => modalError =
                                        'Informe pelo menos ${_formatPrice(minPayout)}.',
                                  );
                                  return;
                                }
                                if (parsed > availableBalance + 0.001) {
                                  setModalState(
                                    () => modalError =
                                        'Valor maior que o saldo disponível.',
                                  );
                                  return;
                                }
                                if (dest.length < 5) {
                                  setModalState(
                                    () => modalError = isPt
                                        ? 'Informe um IBAN válido.'
                                        : 'Informe uma chave PIX válida.',
                                  );
                                  return;
                                }

                                setModalState(() {
                                  _submitting = true;
                                  modalError = null;
                                });
                                try {
                                  final res = await AppServices.backend
                                      .requestPayout({
                                        'amount': parsed,
                                        'countryCode': region.code,
                                        'payoutDestination': dest,
                                        'note': noteController.text.trim(),
                                      });
                                  if (res?['ok'] == true) {
                                    if (!sheetCtx.mounted) return;
                                    Navigator.pop(sheetCtx);
                                    if (!mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Saque de ${_formatPrice(parsed)} solicitado! Acompanhe o status abaixo.',
                                        ),
                                        backgroundColor: const Color(
                                          0xFF16A34A,
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  } else {
                                    setModalState(
                                      () => modalError =
                                          'Não foi possível concluir a solicitação. Verifique os dados.',
                                    );
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() => _submitting = false);
                                  }
                                  if (sheetCtx.mounted) {
                                    setModalState(() => _submitting = false);
                                  }
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppPalette.crimson,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                        label: const Text(
                          'Confirmar solicitação de saque',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    amountController.dispose();
    destController.dispose();
    noteController.dispose();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pago':
        return const Color(0xFF16A34A);
      case 'aprovado':
        return const Color(0xFF2563EB);
      case 'rejeitado':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pago':
        return 'Pago';
      case 'aprovado':
        return 'Aprovado';
      case 'rejeitado':
        return 'Recusado';
      default:
        return 'Em análise';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final region = AppServices.region.current;
    final minPayout = AppServices.region.isPortugal ? 5.0 : 10.0;

    return StreamBuilder<List<PayoutRequest>>(
      stream: AppServices.firestore.streamUserPayoutRequests(widget.uid),
      builder: (context, snapshot) {
        final requests = (snapshot.data ?? const <PayoutRequest>[])
            .where((r) => r.countryCode == region.code)
            .toList();
        final pendingOrApproved = requests
            .where((r) => r.status == 'pendente' || r.status == 'aprovado')
            .fold<double>(0.0, (s, r) => s + r.amount);
        final alreadyPaid = requests
            .where((r) => r.status == 'pago')
            .fold<double>(0.0, (s, r) => s + r.amount);
        final available =
            (widget.totalDeliveredEarnings - pendingOrApproved - alreadyPaid)
                .clamp(0.0, double.infinity);

        return Container(
          key: const Key('partner_wallet_card'),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.045),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: Color(0xFF16A34A),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Carteira & Saques (${AppServices.region.isPortugal ? 'IBAN' : 'PIX'})',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        Text(
                          'Saldo liberado de pedidos entregues',
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('open_payout_modal_button'),
                    onPressed: available >= minPayout
                        ? () => _openWithdrawSheet(available)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppPalette.crimson,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.outbound_rounded, size: 17),
                    label: const Text(
                      'Solicitar saque',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _WalletMetricTile(
                      label: 'Disponível',
                      value: _formatPrice(available),
                      accent: isDark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF15803D),
                      background: subtle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WalletMetricTile(
                      label: 'Em análise',
                      value: _formatPrice(pendingOrApproved),
                      accent: isDark
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFFD97706),
                      background: subtle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _WalletMetricTile(
                      label: 'Já pago',
                      value: _formatPrice(alreadyPaid),
                      accent: ink,
                      background: subtle,
                    ),
                  ),
                ],
              ),
              if (requests.isNotEmpty) ...[
                const SizedBox(height: 14),
                Divider(color: border, height: 1),
                const SizedBox(height: 10),
                Text(
                  'Últimas solicitações',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: muted,
                  ),
                ),
                const SizedBox(height: 8),
                for (final req in requests.take(4))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: subtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatPrice(req.amount),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: ink,
                                  ),
                                ),
                                Text(
                                  '${req.payoutMethod.toUpperCase()} • ${req.payoutDestination}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11.5, color: muted),
                                ),
                                if (req.adminNote.isNotEmpty)
                                  Text(
                                    req.adminNote,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: _statusColor(req.status),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _statusColor(
                                req.status,
                              ).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _statusLabel(req.status),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _statusColor(req.status),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _WalletMetricTile extends StatelessWidget {
  const _WalletMetricTile({
    required this.label,
    required this.value,
    required this.accent,
    required this.background,
  });

  final String label;
  final String value;
  final Color accent;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppPalette.mutedOf(context),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:convert';
import 'dart:math';

import 'package:printing/printing.dart';

import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/firestore_service.dart';
import '../theme/app_motion.dart';
import 'liquid_glass_ui.dart';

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
  late final _requests = AppServices.firestore.streamUserPayoutRequests(
    widget.uid,
  );
  late final _transfers = AppServices.firestore.streamUserPayouts(widget.uid);
  String _t(String key) => AppServices.i18n.t('payout_$key');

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
    final random = Random.secure();
    final requestId = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final ink = AppPalette.inkOf(ctx);
            final muted = AppPalette.mutedOf(ctx);
            final border = AppPalette.borderOf(ctx);
            return AppLiquidGlassSheet(
              borderRadius: 26,
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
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
                                  _t('request'),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: ink,
                                  ),
                                ),
                                Text(
                                  '${_t('available')} • ${_formatPrice(availableBalance)} • ${_t('minimum')} ${_formatPrice(minPayout)}',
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
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              '${_t('amount')} (${region.currencySymbol})',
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
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          labelText: isPt ? 'IBAN (PT50…)' : 'PIX',
                          hintText: isPt
                              ? 'PT50 0000 0000 0000 0000 0000 0'
                              : _t('pix_hint'),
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
                          labelText: _t('note'),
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
                          style: TextStyle(
                            color: AppPalette.crimsonTextOf(context),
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
                                    amountController.text.trim().replaceAll(
                                      ',',
                                      '.',
                                    ),
                                  );
                                  final dest = destController.text.trim();
                                  if (parsed == null ||
                                      !parsed.isFinite ||
                                      parsed < minPayout ||
                                      parsed !=
                                          double.parse(
                                            parsed.toStringAsFixed(2),
                                          )) {
                                    setModalState(
                                      () => modalError =
                                          '${_t('minimum')} ${_formatPrice(minPayout)}',
                                    );
                                    return;
                                  }
                                  if (parsed > availableBalance + 0.001) {
                                    setModalState(
                                      () => modalError = _t('balance'),
                                    );
                                    return;
                                  }
                                  if (dest.length < 5) {
                                    setModalState(
                                      () => modalError = _t('destination'),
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
                                          'requestId': requestId,
                                          'countryCode': region.code,
                                          'payoutDestination': dest,
                                          'note': noteController.text.trim(),
                                        });
                                    if (!sheetCtx.mounted) return;
                                    if (res?['ok'] == true) {
                                      if (!sheetCtx.mounted) return;
                                      Navigator.pop(sheetCtx);
                                      if (!mounted) return;
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            '${_t('sent')} • ${_formatPrice(parsed)}',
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
                                            switch (res?['reason']) {
                                              'balance' => _t('balance'),
                                              'destination' => _t(
                                                'destination',
                                              ),
                                              'approval' => _t('approval'),
                                              _ => _t('retry'),
                                            },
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
                            backgroundColor: AppPalette.crimsonDark,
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
                          label: Text(
                            _t('confirm'),
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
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

  bool _loadingReceipt = false;

  Widget _receiptButton(String id, {bool manual = false}) {
    return TextButton.icon(
      onPressed: _loadingReceipt ? null : () => _openReceipt(id, manual),
      icon: const Icon(Icons.receipt_long_rounded, size: 17),
      label: Text(_t('receipt')),
    );
  }

  Future<void> _openReceipt(String id, bool manual) async {
    setState(() => _loadingReceipt = true);
    try {
      final result = await AppServices.backend.requestPayout({
        'action': 'readReceipt',
        'payoutId': id,
        'manual': manual,
      });
      if (!mounted) return;
      if (result?['ok'] != true) throw const FormatException();
      final bytes = base64Decode(result!['base64'] as String);
      if (result['mimeType'] == 'application/pdf') {
        await Printing.sharePdf(bytes: bytes, filename: 'trazai-repasse.pdf');
      } else {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(_t('receipt')),
            content: InteractiveViewer(
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(MaterialLocalizations.of(context).closeButtonLabel),
              ),
            ],
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_t('receipt_error'))));
      }
    } finally {
      if (mounted) setState(() => _loadingReceipt = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pago':
        return const Color(0xFF16A34A);
      case 'aprovado':
        return const Color(0xFF2563EB);
      case 'duplicado':
      case 'rejeitado':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pago':
        return _t('paid');
      case 'aprovado':
        return _t('approved');
      case 'duplicado':
        return _t('duplicate');
      case 'rejeitado':
        return _t('rejected');
      default:
        return _t('pending');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final region = AppServices.region.current;
    final minPayout = AppServices.region.isPortugal ? 5.0 : 10.0;

    return StreamBuilder<List<PayoutModel>>(
      stream: _transfers,
      builder: (context, transfers) => StreamBuilder<List<PayoutRequest>>(
        stream: _requests,
        builder: (context, snapshot) {
          if (snapshot.hasError || transfers.hasError) {
            return Text(_t('error'), style: TextStyle(color: ink));
          }
          if (!snapshot.hasData || !transfers.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final manual = transfers.data!.where(
            (p) =>
                p.countryCode == region.code && p.recipientRole == widget.role,
          );
          final requests = snapshot.data!
              .where(
                (r) =>
                    r.countryCode == region.code &&
                    r.requesterRole == widget.role,
              )
              .toList();
          final pending =
              manual
                  .where((p) => p.status == 'pendente')
                  .fold<double>(0, (s, p) => s + p.amount) +
              requests
                  .where((r) => r.status == 'pendente')
                  .fold<double>(0.0, (s, r) => s + r.amount);
          final approved = requests
              .where((r) => r.status == 'aprovado')
              .fold<double>(0, (s, r) => s + r.amount);
          final pendingOrApproved = pending + approved;
          final alreadyPaid =
              manual
                  .where((p) => p.isPaid)
                  .fold<double>(0, (s, p) => s + p.amount) +
              requests
                  .where((r) => r.status == 'pago')
                  .fold<double>(0.0, (s, r) => s + r.amount);
          final available =
              max(
                0,
                ((widget.totalDeliveredEarnings -
                            pendingOrApproved -
                            alreadyPaid) *
                        100)
                    .round(),
              ) /
              100;

          return AppLiquidGlassSurface(
            key: const Key('partner_wallet_card'),
            padding: const EdgeInsets.all(18),
            borderRadius: 22,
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
                            '${_t('title')} (${AppServices.region.isPortugal ? 'IBAN' : 'PIX'})',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                          Text(
                            _t('eligible'),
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
                        backgroundColor: AppPalette.crimsonDark,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.outbound_rounded, size: 17),
                      label: Text(
                        _t('request'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth < 560 ? 2 : 4;
                    final width =
                        (constraints.maxWidth - 10 * (columns - 1)) / columns;
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final (label, amount, accent) in [
                          (
                            'available',
                            available,
                            isDark
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFF15803D),
                          ),
                          (
                            'pending',
                            pending,
                            isDark
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFFD97706),
                          ),
                          (
                            'approved',
                            approved,
                            isDark
                                ? const Color(0xFF93C5FD)
                                : const Color(0xFF2563EB),
                          ),
                          ('paid', alreadyPaid, ink),
                        ])
                          SizedBox(
                            width: width,
                            child: _WalletMetricTile(
                              label: _t(label),
                              value: _formatPrice(amount),
                              accent: accent,
                              background: subtle,
                            ),
                          ),
                      ],
                    );
                  },
                ),
                if (available < minPayout)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${_t('minimum_balance')} • ${_formatPrice(minPayout)}',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                if (approved > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _t('awaiting_transfer'),
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                if (alreadyPaid + pendingOrApproved >
                    widget.totalDeliveredEarnings + 0.001)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_t('review'), style: TextStyle(color: ink)),
                  ),
                if (manual.any((p) => p.hasReceipt))
                  for (final p in manual.where((p) => p.hasReceipt))
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${p.periodLabel} • ${_formatPrice(p.amount)}',
                          ),
                        ),
                        _receiptButton(p.id, manual: true),
                      ],
                    ),
                if (requests.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Divider(color: border, height: 1),
                  const SizedBox(height: 10),
                  Text(
                    _t('recent'),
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
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: muted,
                                    ),
                                  ),
                                  if (req.hasReceipt) _receiptButton(req.id),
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
                                color: _statusColor(req.status)
                                    .withValues(alpha: 0.14),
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
      ),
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

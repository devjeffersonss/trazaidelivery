import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'theme/app_motion.dart';
import 'widgets/liquid_glass_ui.dart';

class OrderFeedbackPage extends StatefulWidget {
  const OrderFeedbackPage({
    super.key,
    required this.order,
  });

  final DeliveryOrder order;

  static const List<String> positiveStoreOptions = [
    'Produto de qualidade',
    'Bem embalado',
    'Entrega no prazo',
    'Ótimo custo-benefício',
    'Pedido completo e correto',
    'Atendimento excelente',
  ];

  static const List<String> negativeStoreOptions = [
    'Demorou para entregar',
    'Item diferente do esperado',
    'Embalagem danificada',
    'Faltou item / Pedido errado',
    'Preço acima do esperado',
  ];

  static const List<String> courierPositiveOptions = [
    'Entregador educado',
    'Entrega rápida',
    'Cuidado com o pacote',
    'Seguiu as instruções',
  ];

  static const List<String> courierNegativeOptions = [
    'Atrasou na entrega',
    'Dificuldade na comunicação',
    'Embalagem amassada',
  ];

  @override
  State<OrderFeedbackPage> createState() => _OrderFeedbackPageState();
}

class _OrderFeedbackPageState extends State<OrderFeedbackPage> {
  final TextEditingController _commentController = TextEditingController();
  double _storeStars = 5;
  double _courierStars = 5;
  final Set<String> _selectedPositives = {};
  final Set<String> _selectedNegatives = {};
  final Set<String> _selectedCourierTags = {};
  double _postTip = 0.0;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String _starLabel(double stars) {
    if (stars >= 5) return 'Excelente!';
    if (stars >= 4) return 'Muito bom';
    if (stars >= 3) return 'Regular';
    if (stars >= 2) return 'Ruim';
    return 'Péssimo';
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);

    try {
      await AppServices.firestore.rateOrder(
        widget.order.id,
        rating: _storeStars,
        courierRating: widget.order.hasCourier ? _courierStars : null,
        courierTip:
            widget.order.hasCourier && widget.order.courierTip == 0 && _postTip > 0
                ? _postTip
                : null,
        positiveTags: _selectedPositives.toList(),
        negativeTags: _selectedNegatives.toList(),
        courierTags: widget.order.hasCourier
            ? _selectedCourierTags.toList()
            : const [],
        reviewComment: _commentController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Avaliação enviada! Obrigado pelo seu feedback.'),
          backgroundColor: Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível enviar sua avaliação. Tente novamente.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildStarSelector({
    required double current,
    required ValueChanged<double> onChanged,
    required String keyPrefix,
  }) {
    final isDark = AppPalette.isDark(context);
    final badgeBg = current >= 4
        ? AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFDCFCE7),
            dark: const Color(0xFF143A26),
          )
        : current >= 3
        ? AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFFEF3C7),
            dark: const Color(0xFF3A2810),
          )
        : AppPalette.selectedChipOf(
            context,
            light: const Color(0xFFFEE2E2),
            dark: const Color(0xFF3E161B),
          );
    final badgeFg = current >= 4
        ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D))
        : current >= 3
        ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
        : (isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppPalette.subtleSurfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              final starValue = index + 1.0;
              final active = starValue <= current;
              return IconButton(
                key: Key('${keyPrefix}_${index + 1}'),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onChanged(starValue);
                },
                iconSize: 34,
                splashRadius: 22,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(
                  active ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: active
                      ? const Color(0xFFF59E0B)
                      : AppPalette.mutedOf(context).withValues(alpha: 0.45),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${current.toStringAsFixed(0)} de 5 • ${_starLabel(current)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: badgeFg,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckboxGroup({
    required String title,
    required IconData icon,
    required Color accentColor,
    required List<String> options,
    required Set<String> selected,
    required String keyPrefix,
  }) {
    final isDark = AppPalette.isDark(context);
    final effectiveAccent = isDark
        ? Color.lerp(accentColor, Colors.white, 0.25)!
        : accentColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: effectiveAccent),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: effectiveAccent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.asMap().entries.map((entry) {
            final idx = entry.key;
            final label = entry.value;
            final isChecked = selected.contains(label);
            return InkWell(
              key: Key('${keyPrefix}_$idx'),
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  if (isChecked) {
                    selected.remove(label);
                  } else {
                    selected.add(label);
                  }
                });
              },
              child: AnimatedContainer(
                duration: AppMotion.quick,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: isChecked
                      ? accentColor.withValues(alpha: isDark ? 0.24 : 0.12)
                      : AppPalette.subtleSurfaceOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isChecked
                        ? effectiveAccent.withValues(alpha: 0.75)
                        : AppPalette.borderOf(context),
                    width: isChecked ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isChecked
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 18,
                      color: isChecked
                          ? effectiveAccent
                          : AppPalette.mutedOf(context),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isChecked
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: AppPalette.inkOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildStoreSection(DeliveryOrder order) {
    return AppLiquidGlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppPalette.selectedChipOf(context),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: AppPalette.crimson,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Avalie o estabelecimento',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                    Text(
                      order.restaurantName,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildStarSelector(
            current: _storeStars,
            keyPrefix: 'feedback_store_star',
            onChanged: (v) => setState(() => _storeStars = v),
          ),
          const SizedBox(height: 18),
          _buildCheckboxGroup(
            title: 'O que estava bom?',
            icon: Icons.thumb_up_alt_rounded,
            accentColor: const Color(0xFF16A34A),
            options: OrderFeedbackPage.positiveStoreOptions,
            selected: _selectedPositives,
            keyPrefix: 'feedback_pos_cb',
          ),
          const SizedBox(height: 16),
          _buildCheckboxGroup(
            title: 'O que não estava bom?',
            icon: Icons.thumb_down_alt_rounded,
            accentColor: const Color(0xFFEA1D2C),
            options: OrderFeedbackPage.negativeStoreOptions,
            selected: _selectedNegatives,
            keyPrefix: 'feedback_neg_cb',
          ),
        ],
      ),
    );
  }

  Widget _buildCourierSection(DeliveryOrder order) {
    return AppLiquidGlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppPalette.selectedChipOf(
                    context,
                    light: const Color(0xFFE0F2FE),
                    dark: const Color(0xFF0E2A3F),
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.two_wheeler_rounded,
                  color: Color(0xFF0284C7),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Avalie o motoboy',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.inkOf(context),
                      ),
                    ),
                    Text(
                      order.courierName?.trim().isNotEmpty == true
                          ? order.courierName!
                          : 'Entregador parceiro',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppPalette.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildStarSelector(
            current: _courierStars,
            keyPrefix: 'feedback_courier_star',
            onChanged: (v) => setState(() => _courierStars = v),
          ),
          const SizedBox(height: 18),
          _buildCheckboxGroup(
            title: 'Pontos positivos da entrega',
            icon: Icons.verified_rounded,
            accentColor: const Color(0xFF0284C7),
            options: OrderFeedbackPage.courierPositiveOptions,
            selected: _selectedCourierTags,
            keyPrefix: 'feedback_courier_pos_cb',
          ),
          const SizedBox(height: 16),
          _buildCheckboxGroup(
            title: 'O que o motoboy pode melhorar?',
            icon: Icons.report_problem_rounded,
            accentColor: const Color(0xFFD97706),
            options: OrderFeedbackPage.courierNegativeOptions,
            selected: _selectedCourierTags,
            keyPrefix: 'feedback_courier_neg_cb',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final shortId = order.id.length > 6
        ? order.id.substring(0, 6).toUpperCase()
        : order.id.toUpperCase();
    final isWide = MediaQuery.sizeOf(context).width >= 880;
    final maxContentWidth = order.hasCourier && isWide ? 1040.0 : 720.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Scaffold(
        backgroundColor: AppPalette.canvasOf(context),
        appBar: const AppLiquidGlassAppBar(
          title: Text('Avaliar Pedido'),
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppPalette.obsidian,
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxContentWidth),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B).withValues(
                              alpha: 0.18,
                            ),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(
                            Icons.rate_review_rounded,
                            color: Color(0xFFFBBF24),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.restaurantName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Pedido #$shortId • Seu feedback ajuda a melhorar o TrazAi',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxContentWidth),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (order.hasCourier && isWide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _buildStoreSection(order)),
                              const SizedBox(width: 18),
                              Expanded(child: _buildCourierSection(order)),
                            ],
                          )
                        else ...[
                          _buildStoreSection(order),
                          if (order.hasCourier) ...[
                            const SizedBox(height: 16),
                            _buildCourierSection(order),
                          ],
                        ],
                        const SizedBox(height: 16),
                        AppLiquidGlassSurface(
                          borderRadius: 20,
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (order.hasCourier &&
                                  order.courierTip == 0) ...[
                                Text(
                                  'Deixar gorjeta para o motoboy (100% dele)',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppPalette.inkOf(context),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: (AppServices.region.isPortugal
                                          ? const [0.0, 1.0, 2.0, 5.0]
                                          : const [0.0, 2.0, 5.0, 10.0])
                                      .map((amt) {
                                    final selected =
                                        (_postTip - amt).abs() < 0.01;
                                    return ChoiceChip(
                                      label: Text(
                                        amt == 0
                                            ? 'Agora não'
                                            : '+ ${AppServices.region.formatPrice(amt)}',
                                        style: TextStyle(
                                          fontWeight: selected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          fontSize: 12.5,
                                          color: selected
                                              ? (AppPalette.isDark(context)
                                                  ? const Color(0xFF4ADE80)
                                                  : const Color(0xFF15803D))
                                              : AppPalette.inkOf(context),
                                        ),
                                      ),
                                      selected: selected,
                                      backgroundColor:
                                          AppPalette.subtleSurfaceOf(context),
                                      side: BorderSide(
                                        color: selected
                                            ? (AppPalette.isDark(context)
                                                ? const Color(0xFF22C55E)
                                                    .withValues(alpha: 0.55)
                                                : const Color(0xFF86EFAC))
                                            : AppPalette.borderOf(context),
                                      ),
                                      selectedColor: AppPalette.selectedChipOf(
                                        context,
                                        light: const Color(0xFFDCFCE7),
                                        dark: const Color(0xFF143A26),
                                      ),
                                      onSelected: (_) =>
                                          setState(() => _postTip = amt),
                                    );
                                  }).toList(),
                                ),
                                Divider(
                                  height: 24,
                                  color: AppPalette.borderOf(context),
                                ),
                              ],
                              Text(
                                'Comentário adicional (opcional)',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.inkOf(context),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('feedback_comment_field'),
                                controller: _commentController,
                                maxLines: 3,
                                maxLength: 300,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: AppPalette.inkOf(context),
                                ),
                                decoration: InputDecoration(
                                  hintText:
                                      'Conte mais detalhes sobre o pedido ou a entrega...',
                                  hintStyle: TextStyle(
                                    fontSize: 13,
                                    color: AppPalette.mutedOf(context),
                                  ),
                                  counterStyle: TextStyle(
                                    fontSize: 11.5,
                                    color: AppPalette.mutedOf(context),
                                  ),
                                  filled: true,
                                  fillColor: AppPalette.subtleSurfaceOf(
                                    context,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(
                                      color: AppPalette.borderOf(context),
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(
                                      color: AppPalette.borderOf(context),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: AppLiquidGlassSurface(
                useBackdropBlur: true,
                blurSigma: 20,
                borderRadius: 0,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isWide ? 360 : double.infinity,
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: MotionPressScale(
                        child: FilledButton.icon(
                          key: const Key('feedback_submit_button'),
                          onPressed: _isSubmitting ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.crimsonDark,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded, size: 18),
                          label: Text(
                            _isSubmitting
                                ? 'Enviando avaliação...'
                                : 'Enviar avaliação',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

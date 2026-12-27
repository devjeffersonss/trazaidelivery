import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/image_picker_service.dart';
import 'widgets/app_image.dart';
import 'services/firestore_service.dart';
import 'theme/app_motion.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';

class SupportPage extends StatefulWidget {
  const SupportPage({
    super.key,
    this.userRole = 'cliente',
    this.initialOrderId,
    this.initialOrderLabel,
  });

  final String userRole;
  final String? initialOrderId;
  final String? initialOrderLabel;

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  @override
  void initState() {
    super.initState();
    if (widget.initialOrderId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openNewTicketSheet();
      });
    }
  }

  static const List<String> _categories = [
    'Problema com pedido',
    'Pagamento / Reembolso',
    'Entrega / Motoboy',
    'Conta e cadastro',
    'Outro',
  ];

  String _formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$d/$m às $h:$min';
  }

  Color _statusBg(BuildContext context, String status) {
    switch (status) {
      case SupportStatus.resolved:
        return AppPalette.selectedChipOf(
          context,
          light: AppPalette.emeraldSoft,
          dark: const Color(0xFF143A26),
        );
      case SupportStatus.inProgress:
        return AppPalette.selectedChipOf(
          context,
          light: const Color(0xFFE3F2FD),
          dark: const Color(0xFF172554),
        );
      case SupportStatus.closed:
        return AppPalette.subtleSurfaceOf(context);
      default:
        return AppPalette.selectedChipOf(
          context,
          light: const Color(0xFFFFFBEB),
          dark: const Color(0xFF2B2112),
        );
    }
  }

  Color _statusFg(BuildContext context, String status) {
    final isDark = AppPalette.isDark(context);
    switch (status) {
      case SupportStatus.resolved:
        return isDark ? const Color(0xFF4ADE80) : AppPalette.emerald;
      case SupportStatus.inProgress:
        return isDark ? const Color(0xFF93C5FD) : const Color(0xFF1565C0);
      case SupportStatus.closed:
        return AppPalette.mutedOf(context);
      default:
        return isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    }
  }

  Future<void> _openNewTicketSheet() async {
    final user = AppServices.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Faça login para abrir um chamado no SAC.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final result = await showModalBottomSheet<
        ({String category, String subject, String description, String? photo})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => AppLiquidGlassSheet(
        borderRadius: 24,
        child: _NewSupportTicketSheet(
          categories: widget.initialOrderId == null ? _categories : [
            for (final key in ['help_missing', 'help_wrong', 'help_delay', 'help_payment'])
              AppServices.i18n.t(key),
          ],
          initialOrderId: widget.initialOrderId,
          initialOrderLabel: widget.initialOrderLabel,
        ),
      ),
    );

    if (result == null || !mounted) return;

    try {
      String userName = user.displayName?.trim() ?? '';
      String userEmail = user.email ?? '';
      try {
        final profile = await AppServices.firestore.getUserProfile(user.uid);
        if (profile != null) {
          if (profile.name.trim().isNotEmpty) userName = profile.name.trim();
          if (profile.email.trim().isNotEmpty) userEmail = profile.email.trim();
        }
      } catch (_) {}

      final ticket = SupportTicket(
        id: '',
        userId: user.uid,
        userName: userName.isEmpty ? 'Cliente' : userName,
        userEmail: userEmail,
        userRole: widget.userRole,
        orderId: widget.initialOrderId,
        category: result.category,
        subject: result.subject,
        description: result.description,
        photo: result.photo,
        status: SupportStatus.open,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final createdId = await AppServices.firestore.createSupportTicket(ticket);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chamado enviado ao SAC! Acompanhe a resposta aqui.'),
          backgroundColor: Color(0xFF2E7D32),
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SupportTicketChatPage(
            ticket: SupportTicket(
              id: createdId,
              userId: ticket.userId,
              userName: ticket.userName,
              userEmail: ticket.userEmail,
              userRole: ticket.userRole,
              orderId: ticket.orderId,
              category: ticket.category,
              subject: ticket.subject,
              description: ticket.description,
              photo: ticket.photo,
              status: SupportStatus.open,
              createdAt: ticket.createdAt,
              updatedAt: ticket.updatedAt,
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível abrir o chamado. Tente novamente.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppServices.auth.currentUser;
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: const AppLiquidGlassAppBar(
        title: Text('Ajuda e SAC'),
      ),
      body: user == null
          ? Center(
              child: Text(
                'Faça login para acessar o suporte.',
                style: TextStyle(color: mutedColor, fontSize: 14),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Interactive3DTiltCard(
                        maxTilt: 0.045,
                        borderRadius: 22,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF0F1117),
                                Color(0xFF231018),
                                Color(0xFFB51623),
                              ],
                              stops: [0.0, 0.52, 1.0],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: const Icon(
                                      Icons.support_agent_rounded,
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Text(
                                      'Central de Ajuda TrazAi',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                widget.initialOrderId != null
                                    ? 'Precisa de ajuda com seu pedido em ${widget.initialOrderLabel ?? 'loja'}? Fale com nossa equipe de suporte.'
                                    : 'Teve algum problema com um pedido, entrega ou pagamento? Nossa equipe de SAC está pronta para ajudar.',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  fontSize: 13.5,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: MotionPressScale(
                                  child: FilledButton.icon(
                                    key: const Key(
                                      'open_new_support_ticket_button',
                                    ),
                                    onPressed: _openNewTicketSheet,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppPalette.crimson,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.add_comment_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Solicitar ajuda da plataforma',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Meus chamados',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: inkColor,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<List<SupportTicket>>(
                        stream: AppServices.firestore
                            .streamUserSupportTickets(user.uid),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting &&
                              !snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(
                                color: AppPalette.crimson,
                              ),
                            );
                          }

                          final tickets = snapshot.data ?? const [];
                          if (tickets.isEmpty) {
                            return Center(
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        color:
                                            AppPalette.subtleSurfaceOf(context),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Icon(
                                        Icons.headset_mic_outlined,
                                        size: 34,
                                        color: mutedColor,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      'Nenhum chamado aberto',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: inkColor,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Toque no botão acima para falar com o SAC da plataforma.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: mutedColor,
                                        fontSize: 13.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }

                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: tickets.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final ticket = tickets[index];
                              return MotionStagger(
                                index: index,
                                child: InkWell(
                                  onTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => SupportTicketChatPage(
                                          ticket: ticket,
                                        ),
                                      ),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(18),
                                  child: AppLiquidGlassSurface(
                                    borderRadius: 18,
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                ticket.subject,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 15,
                                                  color: inkColor,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: _statusBg(
                                                  context,
                                                  ticket.status,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                SupportStatus.label(
                                                  ticket.status,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: _statusFg(
                                                    context,
                                                    ticket.status,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${ticket.category} • ${_formatDate(ticket.updatedAt)}',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: mutedColor,
                                                ),
                                              ),
                                            ),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              size: 18,
                                              color: mutedColor,
                                            ),
                                          ],
                                        ),
                                        if (ticket.adminReply != null &&
                                            ticket.adminReply!
                                                .trim()
                                                .isNotEmpty) ...[
                                          const SizedBox(height: 10),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(11),
                                            decoration: BoxDecoration(
                                              color: AppPalette.selectedChipOf(
                                                context,
                                                light: AppPalette.emeraldSoft,
                                                dark: const Color(0xFF143A26),
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: isDark
                                                    ? const Color(0xFF166534)
                                                    : const Color(0xFFBBF7D0),
                                              ),
                                            ),
                                            child: Text(
                                              'SAC: ${ticket.adminReply}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                height: 1.35,
                                                fontWeight: FontWeight.w600,
                                                color: isDark
                                                    ? const Color(0xFF86EFAC)
                                                    : const Color(0xFF166534),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _NewSupportTicketSheet extends StatefulWidget {
  const _NewSupportTicketSheet({
    required this.categories,
    this.initialOrderId,
    this.initialOrderLabel,
  });

  final List<String> categories;
  final String? initialOrderId;
  final String? initialOrderLabel;

  @override
  State<_NewSupportTicketSheet> createState() => _NewSupportTicketSheetState();
}

class _NewSupportTicketSheetState extends State<_NewSupportTicketSheet> {
  final _formKey = GlobalKey<FormState>();
  final _subjectController = TextEditingController();
  final _descriptionController = TextEditingController();
  late String _selectedCategory;
  String? _photo;
  bool _picking = false;

  Future<void> _attachPhoto() async {
    setState(() => _picking = true);
    try {
      final photo = await AppServices.images.pickImageAsDataUrl(
        source: AppImageSource.gallery,
        storageScope: StorageUploadScope.supportPhoto,
        maxWidth: 640,
        maxHeight: 640,
        imageQuality: 75,
        maxChars: 200000,
      );
      if (mounted && photo != null) setState(() => _photo = photo);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppServices.i18n.t('help_photo_error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.categories.first;
    if (widget.initialOrderLabel != null) {
      _subjectController.text = _selectedCategory;
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop((
      category: _selectedCategory,
      subject: _subjectController.text.trim(),
      description: _descriptionController.text.trim(),
      photo: _photo,
    ));
  }

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    String? counterText,
  }) {
    final borderColor = AppPalette.borderOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      counterText: counterText,
      labelStyle: TextStyle(color: mutedColor, fontWeight: FontWeight.w500),
      hintStyle: TextStyle(color: mutedColor.withValues(alpha: 0.78)),
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
        borderSide: const BorderSide(color: AppPalette.crimson, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);
    final accentColor = AppPalette.crimsonTextOf(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Abrir chamado no SAC',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: inkColor,
                ),
              ),
              if (widget.initialOrderId != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Referente ao pedido #${widget.initialOrderId!.substring(0, widget.initialOrderId!.length > 6 ? 6 : widget.initialOrderId!.length).toUpperCase()}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: mutedColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.categories.map((cat) {
                  final selected = _selectedCategory == cat;
                  return ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    backgroundColor: AppPalette.subtleSurfaceOf(context),
                    selectedColor: AppPalette.selectedChipOf(context),
                    checkmarkColor: accentColor,
                    side: BorderSide(
                      color: selected ? AppPalette.crimson : borderColor,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? accentColor : inkColor,
                    ),
                    onSelected: (_) => setState(() {
                      _selectedCategory = cat;
                      if (widget.initialOrderId != null) _subjectController.text = cat;
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('support_subject_field'),
                controller: _subjectController,
                maxLength: 120,
                style: TextStyle(color: inkColor, fontWeight: FontWeight.w500),
                decoration: _fieldDecoration(
                  context,
                  label: 'Assunto',
                  hint: 'Ex.: Item faltando no meu pedido',
                  counterText: '',
                ),
                validator: (value) {
                  if ((value?.trim().length ?? 0) < 3) {
                    return 'Informe o assunto do chamado';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('support_description_field'),
                controller: _descriptionController,
                maxLines: 4,
                maxLength: 1000,
                style: TextStyle(color: inkColor, fontWeight: FontWeight.w500),
                decoration: _fieldDecoration(
                  context,
                  label: 'Descreva o que aconteceu',
                  hint: 'Conte os detalhes para o nosso SAC ajudar rápido...',
                ),
                validator: (value) {
                  if ((value?.trim().length ?? 0) < 6) {
                    return 'Descreva o problema com mais detalhes';
                  }
                  return null;
                },
              ),
              if (widget.initialOrderId != null) ...[
                if (_photo != null)
                  AppImage(imageUrl: _photo, height: 140, fallback: const SizedBox.shrink()),
                OutlinedButton.icon(
                  onPressed: _picking ? null : _photo == null ? _attachPhoto : () => setState(() => _photo = null),
                  icon: Icon(_photo == null ? Icons.add_photo_alternate_outlined : Icons.delete_outline),
                  label: Text(AppServices.i18n.t(_photo == null ? 'help_attach' : 'help_remove')),
                ),
              ],
              const SizedBox(height: 16),
              MotionPressScale(
                child: SizedBox(
                  height: 50,
                  child: FilledButton(
                    key: const Key('submit_support_ticket_button'),
                    onPressed: _picking ? null : _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppPalette.crimsonDark,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Enviar para o SAC',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SupportTicketChatPage extends StatefulWidget {
  const SupportTicketChatPage({super.key, required this.ticket});

  final SupportTicket ticket;

  @override
  State<SupportTicketChatPage> createState() => _SupportTicketChatPageState();
}

class _SupportTicketChatPageState extends State<SupportTicketChatPage> {
  final TextEditingController _msgController = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _msgController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgController.text.trim();
    final user = AppServices.auth.currentUser;
    if (text.isEmpty || user == null || _isSending) return;

    setState(() => _isSending = true);
    try {
      await AppServices.firestore.sendSupportMessage(
        widget.ticket.id,
        senderId: user.uid,
        senderName: widget.ticket.userName,
        senderRole: 'usuario',
        text: text,
      );
      _msgController.clear();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível enviar a mensagem.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final inkColor = AppPalette.inkOf(context);
    final mutedColor = AppPalette.mutedOf(context);
    final borderColor = AppPalette.borderOf(context);
    final accentColor = AppPalette.crimsonTextOf(context);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.ticket.subject,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            Text(
              'SAC TrazAi • ${SupportStatus.label(widget.ticket.status)}',
              style: const TextStyle(fontSize: 11.5, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: StreamBuilder<List<SupportMessage>>(
                  stream: AppServices.firestore
                      .streamSupportMessages(widget.ticket.id),
                  builder: (context, snapshot) {
                    final messages = snapshot.data ?? const [];
                    if (messages.isEmpty) {
                      return Center(
                        child: Text(
                          'Aguardando atendimento do SAC...',
                          style: TextStyle(color: mutedColor, fontSize: 14),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final isMine = !msg.isSupport;
                        return Align(
                          alignment: isMine
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            constraints: const BoxConstraints(maxWidth: 340),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? AppPalette.crimson
                                  : AppPalette.surfaceOf(context),
                              borderRadius: BorderRadius.circular(16),
                              border: isMine
                                  ? null
                                  : Border.all(color: borderColor),
                              boxShadow: isDark
                                  ? null
                                  : [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.04),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  msg.isSupport
                                      ? 'Suporte TrazAi'
                                      : msg.senderName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        isMine ? Colors.white70 : accentColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  msg.text,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: isMine ? Colors.white : inkColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
          if (widget.ticket.isClosed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppPalette.subtleSurfaceOf(context),
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Text(
                'Este chamado foi encerrado pelo suporte.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: mutedColor,
                ),
              ),
            )
          else
            AppLiquidGlassSurface(
              useBackdropBlur: true,
              blurSigma: 20,
              borderRadius: 0,
              padding: EdgeInsets.zero,
              child: SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _msgController,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(),
                              style: TextStyle(color: inkColor, fontSize: 14),
                              decoration: InputDecoration(
                                hintText: 'Responder ao SAC...',
                                hintStyle: TextStyle(color: mutedColor),
                                filled: true,
                                fillColor: AppPalette.subtleSurfaceOf(context),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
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
                                  borderSide: const BorderSide(
                                    color: AppPalette.crimson,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: IconButton.filled(
                              onPressed: _isSending ? null : _send,
                              style: IconButton.styleFrom(
                                backgroundColor: AppPalette.crimsonDark,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

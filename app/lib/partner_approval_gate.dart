import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'courier_documents_page.dart';
import 'login_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'support_page.dart';
import 'theme/app_motion.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';

/// Porta de aprovação estilo iFood para parceiros (Restaurante e Motoboy).
/// Escuta em tempo real o documento `users/{uid}`: libera automaticamente o app
/// no instante em que o administrador aprova o cadastro no painel web, ou bloqueia
/// e exibe alerta imediato caso seja recusado ou suspenso.
class PartnerApprovalGate extends StatefulWidget {
  const PartnerApprovalGate({
    super.key,
    required this.roleLabel,
    required this.child,
    this.initialProfile,
  });

  final String roleLabel;
  final Widget child;
  final UserProfile? initialProfile;

  @override
  State<PartnerApprovalGate> createState() => _PartnerApprovalGateState();
}

class _PartnerApprovalGateState extends State<PartnerApprovalGate> {
  StreamSubscription<UserProfile?>? _profileSub;
  UserProfile? _profile;
  bool _loaded = false;
  String? _lastNotifiedAlertKey;
  bool _wasBlocked = false;
  bool _dialogShowing = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialProfile != null) {
      _profile = widget.initialProfile;
      _loaded = true;
      _wasBlocked = widget.initialProfile!.isSuspended ||
          widget.initialProfile!.isRejected;
    }
    _listenProfile();
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    super.dispose();
  }

  void _listenProfile() {
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    _profileSub =
        AppServices.firestore.streamUserProfile(user.uid).listen((profile) {
      if (!mounted) return;

      final previousWasBlocked = _wasBlocked;
      final isNowBlocked =
          profile != null && (profile.isSuspended || profile.isRejected);
      final isNowApproved = profile != null && profile.isApproved;

      setState(() {
        _profile = profile;
        _loaded = true;
        _wasBlocked = isNowBlocked;
      });

      if (isNowBlocked) {
        final alertKey =
            '${profile.approvalStatus}:${profile.approvalReason ?? ''}';
        if (_lastNotifiedAlertKey != alertKey) {
          _lastNotifiedAlertKey = alertKey;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _handlePartnerBlockedAlert(profile);
          });
        }
      } else if (isNowApproved && previousWasBlocked) {
        _lastNotifiedAlertKey = null;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Sua conta de ${widget.roleLabel} foi reativada pela gestão!',
              ),
              backgroundColor: AppPalette.emerald,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }, onError: (_) {
      if (mounted && !_loaded) {
        setState(() => _loaded = true);
      }
    });
  }

  void _handlePartnerBlockedAlert(UserProfile profile) {
    if (!mounted) return;
    // Fecha qualquer tela filha aberta acima do portão para exibir o bloqueio na hora.
    Navigator.of(context).popUntil((route) => route.isFirst);
    AppServices.sound.playNewOrderAlert(force: true);

    if (_dialogShowing) return;
    _dialogShowing = true;

    final isSuspended = profile.isSuspended;
    final reason = profile.approvalReason?.trim() ?? '';

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final isDarkDialog = AppPalette.isDark(dialogContext);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: Icon(
            isSuspended
                ? Icons.pause_circle_filled_rounded
                : Icons.cancel_rounded,
            color: isDarkDialog
                ? const Color(0xFFFF6873)
                : const Color(0xFFC62828),
            size: 44,
          ),
          title: Text(
            isSuspended ? 'Aviso: Conta suspensa' : 'Cadastro recusado',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isSuspended
                    ? 'Seu acesso como ${widget.roleLabel} foi suspenso temporariamente pela administração do TrazAi.'
                    : 'Seu cadastro como ${widget.roleLabel} foi recusado pela administração do TrazAi.',
                style: const TextStyle(height: 1.4),
              ),
              if (reason.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.selectedChipOf(
                      dialogContext,
                      light: const Color(0xFFFFEBEE),
                      dark: const Color(0xFF3A151B),
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDarkDialog
                          ? const Color(0xFFEF4444).withValues(alpha: 0.4)
                          : const Color(0xFFEF9A9A),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Motivo informado:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isDarkDialog
                              ? const Color(0xFFFF858E)
                              : const Color(0xFFC62828),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        reason,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDarkDialog
                              ? const Color(0xFFFECACA)
                              : const Color(0xFF7F1D1D),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _openSupport(profile);
              },
              child: const Text('Falar com o SAC'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.crimsonDark,
              ),
              child: const Text('Entendi'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      _dialogShowing = false;
    });
  }

  void _openSupport(UserProfile profile) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SupportPage(userRole: profile.accountType),
      ),
    );
  }

  void _openCourierDocuments(UserProfile profile) {
    Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => CourierDocumentsPage(profile: profile),
      ),
    );
  }

  Future<void> _signOut() async {
    try {
      await AppServices.auth.signOut();
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppServices.auth.currentUser;
    if (user == null) {
      return const LoginPage();
    }

    if (!_loaded) {
      return Scaffold(
        backgroundColor: AppPalette.canvasOf(context),
        body: const Center(
          child: CircularProgressIndicator(color: AppPalette.crimson),
        ),
      );
    }

    final profile = _profile;
    if (profile == null || profile.isApproved) {
      return widget.child;
    }

    return _buildStatusScreen(profile);
  }

  Widget _buildStatusScreen(UserProfile profile) {
    final isDark = AppPalette.isDark(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final isPending = profile.isPendingApproval;
    final isSuspended = profile.isSuspended;
    final isRejected = profile.isRejected;

    final Color accentColor;
    final Color bgTint;
    final IconData badgeIcon;
    final String title;
    final String subtitle;

    if (isPending) {
      if (profile.isMotoboy && profile.isDocumentsRejected) {
        accentColor =
            isDark ? const Color(0xFFFF6873) : const Color(0xFFC62828);
        bgTint = AppPalette.selectedChipOf(
          context,
          light: const Color(0xFFFFEBEE),
          dark: const Color(0xFF3A151B),
        );
        badgeIcon = Icons.badge_outlined;
        title = 'Reenvie seus documentos';
        subtitle =
            'A equipe do TrazAi pediu ajustes nos seus documentos (RG/CNH e selfie) para liberar seu acesso.';
      } else if (profile.isMotoboy && profile.needsDocumentSubmission) {
        accentColor =
            isDark ? const Color(0xFFFF6873) : const Color(0xFFEA1D2C);
        bgTint = AppPalette.selectedChipOf(
          context,
          light: const Color(0xFFFFEBEE),
          dark: const Color(0xFF3A151B),
        );
        badgeIcon = Icons.verified_user_outlined;
        title = 'Envie seus documentos';
        subtitle =
            'Para começar a fazer entregas no TrazAi, envie fotos da sua habilitação, documento de identidade, selfie e documento da moto.';
      } else {
        accentColor =
            isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
        bgTint = AppPalette.selectedChipOf(
          context,
          light: const Color(0xFFFFF8E1),
          dark: const Color(0xFF2B2112),
        );
        badgeIcon = Icons.hourglass_top_rounded;
        title = 'Cadastro em análise';
        subtitle =
            'Sua conta de ${widget.roleLabel} foi recebida e está aguardando aprovação do administrador do TrazAi.';
      }
    } else if (isSuspended) {
      accentColor = isDark ? const Color(0xFFFF6873) : const Color(0xFFC62828);
      bgTint = AppPalette.selectedChipOf(
        context,
        light: const Color(0xFFFFEBEE),
        dark: const Color(0xFF3A151B),
      );
      badgeIcon = Icons.pause_circle_filled_rounded;
      title = 'Conta suspensa';
      subtitle =
          'Seu acesso como ${widget.roleLabel} foi pausado temporariamente pela equipe de gestão.';
    } else {
      accentColor = isDark ? const Color(0xFFFF6873) : const Color(0xFFC62828);
      bgTint = AppPalette.selectedChipOf(
        context,
        light: const Color(0xFFFFEBEE),
        dark: const Color(0xFF3A151B),
      );
      badgeIcon = Icons.cancel_rounded;
      title = 'Cadastro recusado';
      subtitle =
          'Seu cadastro como ${widget.roleLabel} não foi aprovado no momento.';
    }

    final reason = profile.approvalReason?.trim() ?? '';

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(
        title: Text('TrazAi • ${widget.roleLabel}'),
        actions: [
          TextButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sair'),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFFF6B76),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: MotionEntrance(
                offsetY: 16,
                child: Interactive3DTiltCard(
                  maxTilt: 0.045,
                  borderRadius: 24,
                  child: AppLiquidGlassSurface(
                    key: const Key('partner_approval_gate_card'),
                    padding: const EdgeInsets.all(24),
                    borderRadius: 24,
                    useBackdropBlur: true,
                    accentBorderColor: accentColor.withValues(
                      alpha: isDark ? 0.36 : 0.24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: bgTint,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              badgeIcon,
                              size: 40,
                              color: accentColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            color: muted,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: subtle,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: ink,
                                ),
                              ),
                              if (profile.email.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  profile.email,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: muted,
                                  ),
                                ),
                              ],
                              if (profile.isMotoboy &&
                                  (profile.vehicle?.isNotEmpty == true ||
                                      profile.vehiclePlate?.isNotEmpty ==
                                          true)) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (profile.vehicle?.isNotEmpty == true)
                                      Chip(
                                        avatar: const Icon(
                                          Icons.two_wheeler_rounded,
                                          size: 16,
                                        ),
                                        label: Text(profile.vehicle!),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    if (profile.vehiclePlate?.isNotEmpty ==
                                        true)
                                      Chip(
                                        avatar: const Icon(
                                          Icons.pin_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          'Placa ${profile.vehiclePlate!}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (isPending) ...[
                          const SizedBox(height: 20),
                          _buildStepRow(
                            context,
                            icon: Icons.check_circle_rounded,
                            color: isDark
                                ? const Color(0xFF4ADE80)
                                : const Color(0xFF2E7D32),
                            title: '1. Cadastro enviado',
                            subtitle:
                                'Seus dados foram registrados com sucesso.',
                          ),
                          const SizedBox(height: 12),
                          if (profile.isMotoboy) ...[
                            _buildStepRow(
                              context,
                              icon: profile.isDocumentsApproved
                                  ? Icons.check_circle_rounded
                                  : profile.isDocumentsRejected
                                  ? Icons.error_rounded
                                  : profile.isDocumentsInReview
                                  ? Icons.check_circle_rounded
                                  : Icons.upload_file_rounded,
                              color: profile.isDocumentsApproved ||
                                      profile.isDocumentsInReview
                                  ? (isDark
                                      ? const Color(0xFF4ADE80)
                                      : const Color(0xFF2E7D32))
                                  : profile.isDocumentsRejected
                                  ? (isDark
                                      ? const Color(0xFFFF6873)
                                      : const Color(0xFFC62828))
                                  : (isDark
                                      ? const Color(0xFFFF6873)
                                      : const Color(0xFFEA1D2C)),
                              title: profile.isDocumentsInReview
                                  ? '2. Documentos enviados'
                                  : profile.isDocumentsApproved
                                  ? '2. Documentos verificados'
                                  : profile.isDocumentsRejected
                                  ? '2. Reenvio de documentos necessário'
                                  : '2. Envie RG/CNH, selfie e veículo',
                              subtitle: profile.isDocumentsInReview
                                  ? 'Seus documentos privados estão na fila de conferência.'
                                  : profile.isDocumentsApproved
                                  ? 'Identidade e habilitação validadas.'
                                  : profile.isDocumentsRejected
                                  ? (profile.documentsRejectionReason
                                              ?.trim()
                                              .isNotEmpty ??
                                          false)
                                      ? 'Motivo: ${profile.documentsRejectionReason!.trim()}'
                                      : 'Corrija as fotos e envie novamente.'
                                  : 'Envie as fotos dos seus documentos para liberar a análise.',
                            ),
                            const SizedBox(height: 12),
                            _buildStepRow(
                              context,
                              icon: profile.isDocumentsInReview
                                  ? Icons.pending_actions_rounded
                                  : Icons.verified_outlined,
                              color: profile.isDocumentsInReview
                                  ? (isDark
                                      ? const Color(0xFFFBBF24)
                                      : const Color(0xFFD97706))
                                  : muted,
                              title: '3. Análise e liberação automática',
                              subtitle:
                                  'Assim que aprovado pelo gestor, seu acesso abre na hora.',
                            ),
                            const SizedBox(height: 18),
                            if (profile.needsDocumentSubmission)
                              SizedBox(
                                height: 48,
                                child: FilledButton.icon(
                                  key: const Key(
                                    'partner_gate_send_documents_button',
                                  ),
                                  onPressed: () =>
                                      _openCourierDocuments(profile),
                                  icon: const Icon(Icons.badge_rounded),
                                  label: Text(
                                    profile.isDocumentsRejected
                                        ? 'Reenviar documentos corrigidos'
                                        : 'Enviar documentos (RG/CNH e Selfie)',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppPalette.crimsonDark,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              )
                            else
                              SizedBox(
                                height: 46,
                                child: OutlinedButton.icon(
                                  key: const Key(
                                    'partner_gate_send_documents_button',
                                  ),
                                  onPressed: () =>
                                      _openCourierDocuments(profile),
                                  icon: const Icon(Icons.description_outlined),
                                  label: const Text(
                                    'Ver ou atualizar documentos enviados',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: ink,
                                    side: BorderSide(color: border),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                          ] else ...[
                            _buildStepRow(
                              context,
                              icon: Icons.pending_actions_rounded,
                              color: isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFD97706),
                              title: '2. Análise do administrador',
                              subtitle:
                                  'Nossa equipe está validando seu perfil no painel de gestão.',
                            ),
                            const SizedBox(height: 12),
                            _buildStepRow(
                              context,
                              icon: Icons.verified_outlined,
                              color: muted,
                              title: '3. Liberação automática',
                              subtitle:
                                  'Assim que aprovado, esta tela libera seu acesso na hora.',
                            ),
                          ],
                        ],
                        if ((isRejected || isSuspended) &&
                            reason.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppPalette.selectedChipOf(
                                context,
                                light: const Color(0xFFFFEBEE),
                                dark: const Color(0xFF3A151B),
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFFEF4444)
                                        .withValues(alpha: 0.4)
                                    : const Color(0xFFEF9A9A),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Motivo informado pela gestão:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isDark
                                        ? const Color(0xFFFF858E)
                                        : const Color(0xFFC62828),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  reason,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? const Color(0xFFFECACA)
                                        : const Color(0xFF7F1D1D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (isRejected || isSuspended) ...[
                          const SizedBox(height: 18),
                          SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              key: const Key('partner_gate_support_button'),
                              onPressed: () => _openSupport(profile),
                              icon: const Icon(Icons.support_agent_rounded),
                              label: const Text('Falar com o SAC / Suporte'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppPalette.obsidian,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton.icon(
                            onPressed: _signOut,
                            icon: const Icon(Icons.logout_rounded),
                            label: const Text('Sair e entrar com outra conta'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark
                                  ? const Color(0xFFFF6873)
                                  : const Color(0xFFEA1D2C),
                              side: BorderSide(
                                color: isDark
                                    ? const Color(0xFFFF6873)
                                    : const Color(0xFFEA1D2C),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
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
        ),
      ),
    );
  }

  Widget _buildStepRow(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: AppPalette.inkOf(context),
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.mutedOf(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

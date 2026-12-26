import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/image_picker_service.dart';
import 'services/region_service.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';

class CourierDocumentsPage extends StatefulWidget {
  const CourierDocumentsPage({
    super.key,
    this.profile,
  });

  final UserProfile? profile;

  @override
  State<CourierDocumentsPage> createState() => _CourierDocumentsPageState();
}

class _CourierDocumentsPageState extends State<CourierDocumentsPage> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _taxIdController = TextEditingController();
  final _identityDocController = TextEditingController();
  final _driverLicenseController = TextEditingController();
  final _licenseExpiryController = TextEditingController();
  final _vehiclePlateController = TextEditingController();

  late AppRegion _region;
  late String _selectedCategory;
  String? _cnhFrontImage;
  String? _cnhBackOrRgImage;
  String? _selfieWithDocImage;
  String? _vehicleDocImage;
  bool _lgpdConsent = false;
  bool _isLoadingExisting = true;
  bool _isSubmitting = false;
  String? _pickingSlot;
  UserProfile? _profile;

  @override
  void initState() {
    super.initState();
    _profile = widget.profile;
    _region = AppRegion.fromCode(
      widget.profile?.countryCode ?? AppServices.region.code,
    );
    _selectedCategory = _region.driverLicenseCategories.first;
    _fullNameController.text = widget.profile?.name ?? '';
    _vehiclePlateController.text = widget.profile?.vehiclePlate ?? '';
    _licenseExpiryController.text = widget.profile?.cnhExpiryDate ?? '';
    _loadExisting();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _taxIdController.dispose();
    _identityDocController.dispose();
    _driverLicenseController.dispose();
    _licenseExpiryController.dispose();
    _vehiclePlateController.dispose();
    super.dispose();
  }

  Future<void> _loadExisting() async {
    final user = AppServices.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoadingExisting = false);
      return;
    }
    try {
      final profile =
          _profile ?? await AppServices.firestore.getUserProfile(user.uid);
      final existing =
          await AppServices.firestore.getCourierKycDocuments(user.uid);
      if (!mounted) return;
      setState(() {
        if (profile != null) {
          _profile = profile;
          _region = AppRegion.fromCode(profile.countryCode);
          if (_fullNameController.text.trim().isEmpty) {
            _fullNameController.text = profile.name;
          }
          if (_vehiclePlateController.text.trim().isEmpty &&
              (profile.vehiclePlate?.isNotEmpty ?? false)) {
            _vehiclePlateController.text = profile.vehiclePlate!;
          }
        }
        if (existing != null) {
          _region = AppRegion.fromCode(existing.countryCode);
          _fullNameController.text = existing.fullName;
          _taxIdController.text = existing.nationalTaxId;
          _identityDocController.text = existing.identityDocNumber ?? '';
          _driverLicenseController.text = existing.driverLicenseNumber;
          if (_region.driverLicenseCategories
              .contains(existing.driverLicenseCategory)) {
            _selectedCategory = existing.driverLicenseCategory;
          } else {
            _selectedCategory = _region.driverLicenseCategories.first;
          }
          _licenseExpiryController.text = existing.driverLicenseExpiry;
          if (existing.vehiclePlate?.isNotEmpty ?? false) {
            _vehiclePlateController.text = existing.vehiclePlate!;
          }
          if (existing.cnhFrontImage.isNotEmpty) {
            _cnhFrontImage = existing.cnhFrontImage;
          }
          if (existing.cnhBackOrRgImage.isNotEmpty) {
            _cnhBackOrRgImage = existing.cnhBackOrRgImage;
          }
          if (existing.selfieWithDocImage.isNotEmpty) {
            _selfieWithDocImage = existing.selfieWithDocImage;
          }
          if (existing.vehicleDocImage.isNotEmpty) {
            _vehicleDocImage = existing.vehicleDocImage;
          }
          _lgpdConsent = existing.lgpdConsent;
        } else if (!_region.driverLicenseCategories
            .contains(_selectedCategory)) {
          _selectedCategory = _region.driverLicenseCategories.first;
        }
        _isLoadingExisting = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingExisting = false);
    }
  }

  Future<void> _pickPhotoForSlot(String slot, AppImageSource source) async {
    if (_pickingSlot != null || _isSubmitting) return;
    setState(() => _pickingSlot = slot);
    try {
      final dataUrl = await AppServices.images.pickImageAsDataUrl(
        source: source,
        maxWidth: 680,
        maxHeight: 540,
        imageQuality: 52,
        maxChars: 200000,
      );
      if (!mounted || dataUrl == null) return;
      setState(() {
        switch (slot) {
          case 'cnh_front':
            _cnhFrontImage = dataUrl;
            break;
          case 'cnh_back':
            _cnhBackOrRgImage = dataUrl;
            break;
          case 'selfie':
            _selfieWithDocImage = dataUrl;
            break;
          case 'vehicle_doc':
            _vehicleDocImage = dataUrl;
            break;
        }
      });
    } on ImagePickFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingSlot = null);
    }
  }

  void _openSourcePicker(String slot, String title) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tire uma foto nítida em local iluminado, sem reflexos ou cortes.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppPalette.mutedOf(sheetContext),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  key: Key('kyc_source_camera_$slot'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.camera_alt_rounded,
                    color: AppPalette.crimson,
                  ),
                  title: const Text('Tirar foto com a câmera'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickPhotoForSlot(slot, AppImageSource.camera);
                  },
                ),
                ListTile(
                  key: Key('kyc_source_gallery_$slot'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: AppPalette.crimson,
                  ),
                  title: const Text('Escolher da galeria'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickPhotoForSlot(slot, AppImageSource.gallery);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool get _hasAllPhotos =>
      (_cnhFrontImage?.isNotEmpty ?? false) &&
      (_cnhBackOrRgImage?.isNotEmpty ?? false) &&
      (_selfieWithDocImage?.isNotEmpty ?? false) &&
      (_vehicleDocImage?.isNotEmpty ?? false);

  bool _isValidExpiryFormat(String raw) {
    final trimmed = raw.trim();
    final mmYyyy = RegExp(r'^(0[1-9]|1[0-2])\/(20\d{2})$').firstMatch(trimmed);
    if (mmYyyy != null) {
      final month = int.parse(mmYyyy.group(1)!);
      final year = int.parse(mmYyyy.group(2)!);
      final now = DateTime.now();
      return year > now.year || (year == now.year && month >= now.month);
    }
    final ddMmYyyy =
        RegExp(r'^(0[1-9]|[12]\d|3[01])\/(0[1-9]|1[0-2])\/(20\d{2})$')
            .firstMatch(trimmed);
    if (ddMmYyyy != null) {
      final day = int.parse(ddMmYyyy.group(1)!);
      final month = int.parse(ddMmYyyy.group(2)!);
      final year = int.parse(ddMmYyyy.group(3)!);
      final dt = DateTime(year, month, day);
      final today = DateTime.now();
      return !dt.isBefore(DateTime(today.year, today.month, today.day));
    }
    return false;
  }

  Future<void> _submitDocuments() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (!_hasAllPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Envie todas as 4 fotos obrigatórias (habilitação, verso/RG, selfie e documento do veículo).',
          ),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!_lgpdConsent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Confirme a autorização LGPD/RGPD para enviar os documentos.',
          ),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() => _isSubmitting = true);
    try {
      final formattedTaxId = _region.formatPersonalTaxId(_taxIdController.text);
      final rawPlate = _vehiclePlateController.text.trim();
      final formattedPlate =
          rawPlate.isNotEmpty ? _region.formatVehiclePlate(rawPlate) : '';

      final docs = CourierKycDocuments(
        uid: user.uid,
        countryCode: _region.code,
        fullName: _fullNameController.text.trim(),
        nationalTaxId: formattedTaxId,
        identityDocNumber: _identityDocController.text.trim(),
        driverLicenseNumber: _driverLicenseController.text.trim().toUpperCase(),
        driverLicenseCategory: _selectedCategory,
        driverLicenseExpiry: _licenseExpiryController.text.trim(),
        vehiclePlate: formattedPlate,
        cnhFrontImage: _cnhFrontImage!,
        cnhBackOrRgImage: _cnhBackOrRgImage!,
        selfieWithDocImage: _selfieWithDocImage!,
        vehicleDocImage: _vehicleDocImage!,
        lgpdConsent: _lgpdConsent,
      );

      await AppServices.firestore.submitCourierKycDocuments(user.uid, docs);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Documentos enviados! Nossa equipe vai validar e liberar sua conta.',
          ),
          backgroundColor: Color(0xFF16A34A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível enviar seus documentos agora. Tente novamente.',
          ),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
  }) {
    final borderColor = AppPalette.borderOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: AppPalette.mutedOf(context)),
      prefixIcon: Icon(icon),
      filled: true,
      fillColor: AppPalette.subtleSurfaceOf(context),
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
        borderSide: const BorderSide(color: AppPalette.crimson, width: 1.5),
      ),
    );
  }

  Widget _buildStatusBanner(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final status = _profile?.documentsStatus;
    final reason = _profile?.documentsRejectionReason?.trim() ?? '';

    Color bg;
    Color border;
    Color accent;
    IconData icon;
    String title;
    String subtitle;

    if (status == CourierKycStatus.approved) {
      bg = AppPalette.selectedChipOf(
        context,
        light: const Color(0xFFF0FDF4),
        dark: const Color(0xFF143A26),
      );
      border = isDark
          ? const Color(0xFF22C55E).withValues(alpha: 0.38)
          : const Color(0xFF86EFAC);
      accent = isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
      icon = Icons.verified_user_rounded;
      title = 'Documentação aprovada';
      subtitle =
          'Seus documentos estão verificados. Você pode atualizar abaixo se renovar sua ${_region.driverLicenseShort}.';
    } else if (status == CourierKycStatus.underReview) {
      bg = AppPalette.selectedChipOf(
        context,
        light: const Color(0xFFFFFBEB),
        dark: const Color(0xFF2B2112),
      );
      border = isDark
          ? const Color(0xFFF59E0B).withValues(alpha: 0.38)
          : const Color(0xFFFCD34D);
      accent = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      icon = Icons.hourglass_top_rounded;
      title = 'Documentos em análise';
      subtitle =
          'Recebemos seus documentos com segurança. O administrador revisará em breve.';
    } else if (status == CourierKycStatus.rejected) {
      bg = AppPalette.selectedChipOf(
        context,
        light: const Color(0xFFFEF2F2),
        dark: const Color(0xFF3A151B),
      );
      border = isDark
          ? const Color(0xFFEF4444).withValues(alpha: 0.4)
          : const Color(0xFFFCA5A5);
      accent = isDark ? const Color(0xFFFF6873) : const Color(0xFFB91C1C);
      icon = Icons.error_outline_rounded;
      title = 'Reenvio de documentos solicitado';
      subtitle = reason.isNotEmpty
          ? 'Motivo da gestão: $reason'
          : 'Revise as fotos e os dados informados abaixo e envie novamente.';
    } else {
      bg = AppPalette.selectedChipOf(
        context,
        light: const Color(0xFFEFF6FF),
        dark: const Color(0xFF16253E),
      );
      border = isDark
          ? const Color(0xFF3B82F6).withValues(alpha: 0.38)
          : const Color(0xFFBFDBFE);
      accent = isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
      icon = Icons.badge_outlined;
      title = 'Envie seus documentos para ativação';
      subtitle =
          'Por segurança, todos os motoboys passam por verificação de identidade (${_region.countryName}) antes de aceitar corridas.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppPalette.inkOf(context),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoCard(
    BuildContext context, {
    required Key cardKey,
    required String slot,
    required String title,
    required String subtitle,
    required IconData icon,
    required String? imageUrl,
  }) {
    final isDark = AppPalette.isDark(context);
    final border = AppPalette.borderOf(context);
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    final isPicking = _pickingSlot == slot;
    final successColor =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
    final crimsonText = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;

    return Material(
      color: AppPalette.surfaceOf(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: cardKey,
        onTap: isPicking ? null : () => _openSourcePicker(slot, title),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: hasImage
                  ? successColor.withValues(alpha: 0.45)
                  : border,
              width: hasImage ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: hasImage
                      ? AppPalette.selectedChipOf(
                          context,
                          light: const Color(0xFFF0FDF4),
                          dark: const Color(0xFF143A26),
                        )
                      : AppPalette.subtleSurfaceOf(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: border),
                ),
                clipBehavior: Clip.antiAlias,
                child: isPicking
                    ? const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppPalette.crimson,
                          ),
                        ),
                      )
                    : hasImage
                        ? AppImage(
                            imageUrl: imageUrl,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                            fallback: Icon(icon, color: AppPalette.crimson),
                          )
                        : Icon(
                            icon,
                            color: AppPalette.mutedOf(context),
                            size: 30,
                          ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppPalette.inkOf(context),
                            ),
                          ),
                        ),
                        if (hasImage)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.selectedChipOf(
                                context,
                                light: const Color(0xFFDCFCE7),
                                dark: const Color(0xFF143A26),
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Anexada',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: successColor,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.mutedOf(context),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      hasImage
                          ? 'Toque para trocar a foto'
                          : 'Toque para enviar foto',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: crimsonText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final crimsonText = isDark ? const Color(0xFFFF6873) : AppPalette.crimson;

    final photoCount = [
      _cnhFrontImage,
      _cnhBackOrRgImage,
      _selfieWithDocImage,
      _vehicleDocImage,
    ].where((p) => p != null && p.isNotEmpty).length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Scaffold(
        backgroundColor: AppPalette.canvasOf(context),
        appBar: AppBar(
          title: const Text('Verificação de Documentos'),
          backgroundColor: AppPalette.obsidian,
          foregroundColor: Colors.white,
          systemOverlayStyle: AppTheme.darkHeaderOverlayStyle,
        ),
        body: _isLoadingExisting
            ? const Center(
                child: CircularProgressIndicator(color: AppPalette.crimson),
              )
            : Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildStatusBanner(context),
                                const SizedBox(height: 20),
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: surface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.assignment_ind_rounded,
                                            color: AppPalette.crimson,
                                            size: 20,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              '1. Dados oficiais (${_region.countryName})',
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                                color: ink,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? AppPalette.darkSubtleSurface
                                                  : AppPalette.obsidian,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: isDark
                                                  ? Border.all(color: border)
                                                  : null,
                                            ),
                                            child: Text(
                                              _region.code,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      TextFormField(
                                        key: const Key('kyc_full_name_field'),
                                        controller: _fullNameController,
                                        textCapitalization:
                                            TextCapitalization.words,
                                        decoration: _fieldDecoration(
                                          context,
                                          label:
                                              'Nome completo (igual ao documento)',
                                          hint: 'Ex.: Carlos Eduardo Silva',
                                          icon: Icons.person_outline_rounded,
                                        ),
                                        validator: (v) {
                                          if (v == null ||
                                              v.trim().length < 3) {
                                            return 'Informe seu nome completo';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        key: const Key('kyc_tax_id_field'),
                                        controller: _taxIdController,
                                        keyboardType: TextInputType.number,
                                        decoration: _fieldDecoration(
                                          context,
                                          label: _region.personalTaxIdLabel,
                                          hint: _region.personalTaxIdHint,
                                          icon: Icons.badge_outlined,
                                        ),
                                        validator: (v) {
                                          if (v == null ||
                                              !_region.isValidPersonalTaxId(
                                                  v)) {
                                            return _region.personalTaxIdError;
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        key: const Key(
                                          'kyc_identity_doc_field',
                                        ),
                                        controller: _identityDocController,
                                        textCapitalization:
                                            TextCapitalization.characters,
                                        decoration: _fieldDecoration(
                                          context,
                                          label: _region.identityDocLabel,
                                          hint: _region.identityDocHint,
                                          icon: Icons.credit_card_outlined,
                                        ),
                                        validator: (v) {
                                          if (v == null ||
                                              v.trim().length < 4) {
                                            return 'Informe o número do documento de identidade';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        key: const Key(
                                          'kyc_driver_license_field',
                                        ),
                                        controller: _driverLicenseController,
                                        textCapitalization:
                                            TextCapitalization.characters,
                                        decoration: _fieldDecoration(
                                          context,
                                          label: _region.driverLicenseLabel,
                                          hint: _region.driverLicenseHint,
                                          icon: Icons.directions_bike_rounded,
                                        ),
                                        validator: (v) {
                                          if (v == null ||
                                              !_region
                                                  .isValidDriverLicense(v)) {
                                            return _region.driverLicenseError;
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        'Categoria da ${_region.driverLicenseShort}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: ink,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: _region
                                            .driverLicenseCategories
                                            .map((cat) {
                                          final selected =
                                              _selectedCategory == cat;
                                          return ChoiceChip(
                                            label: Text(
                                              cat,
                                              style: TextStyle(
                                                fontWeight: selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: selected
                                                    ? crimsonText
                                                    : ink,
                                              ),
                                            ),
                                            selected: selected,
                                            backgroundColor:
                                                AppPalette.subtleSurfaceOf(
                                              context,
                                            ),
                                            selectedColor:
                                                AppPalette.selectedChipOf(
                                              context,
                                            ),
                                            side: BorderSide(
                                              color: selected
                                                  ? AppPalette.crimson
                                                      .withValues(alpha: 0.45)
                                                  : border,
                                            ),
                                            onSelected: (_) => setState(
                                              () => _selectedCategory = cat,
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                      const SizedBox(height: 16),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextFormField(
                                              key: const Key(
                                                'kyc_license_expiry_field',
                                              ),
                                              controller:
                                                  _licenseExpiryController,
                                              keyboardType:
                                                  TextInputType.datetime,
                                              decoration: _fieldDecoration(
                                                context,
                                                label: 'Validade (MM/AAAA)',
                                                hint: '10/2029',
                                                icon: Icons.event_outlined,
                                              ),
                                              validator: (v) {
                                                if (v == null ||
                                                    !_isValidExpiryFormat(v)) {
                                                  return 'Use MM/AAAA válida';
                                                }
                                                return null;
                                              },
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: TextFormField(
                                              key: const Key(
                                                'kyc_vehicle_plate_field',
                                              ),
                                              controller:
                                                  _vehiclePlateController,
                                              textCapitalization:
                                                  TextCapitalization.characters,
                                              decoration: _fieldDecoration(
                                                context,
                                                label: _region.plateLabel,
                                                hint: _region.plateHint,
                                                icon: Icons.pin_outlined,
                                              ),
                                              validator: (v) {
                                                if (v == null ||
                                                    !_region
                                                        .isValidVehiclePlate(
                                                            v)) {
                                                  return _region
                                                      .plateValidationError;
                                                }
                                                return null;
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      '2. Fotos obrigatórias',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: ink,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: photoCount == 4
                                            ? AppPalette.selectedChipOf(
                                                context,
                                                light: const Color(0xFFDCFCE7),
                                                dark: const Color(0xFF143A26),
                                              )
                                            : AppPalette.subtleSurfaceOf(
                                                context,
                                              ),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: photoCount == 4
                                              ? (isDark
                                                      ? const Color(0xFF22C55E)
                                                      : const Color(0xFF86EFAC))
                                                  .withValues(alpha: 0.45)
                                              : border,
                                        ),
                                      ),
                                      child: Text(
                                        '$photoCount / 4 anexadas',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: photoCount == 4
                                              ? (isDark
                                                  ? const Color(0xFF4ADE80)
                                                  : const Color(0xFF15803D))
                                              : muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                _buildPhotoCard(
                                  context,
                                  cardKey: const Key('kyc_pick_cnh_front'),
                                  slot: 'cnh_front',
                                  title:
                                      '${_region.driverLicenseShort} — Frente',
                                  subtitle:
                                      'Foto aberta mostrando sua foto e dados de habilitação.',
                                  icon: Icons.badge_rounded,
                                  imageUrl: _cnhFrontImage,
                                ),
                                const SizedBox(height: 12),
                                _buildPhotoCard(
                                  context,
                                  cardKey: const Key('kyc_pick_cnh_back'),
                                  slot: 'cnh_back',
                                  title: _region == AppRegion.pt
                                      ? 'Cartão de Cidadão / Verso da Carta'
                                      : 'CNH (Verso) ou RG',
                                  subtitle:
                                      'Mostre o verso da habilitação ou seu documento de identidade oficial.',
                                  icon: Icons.credit_card_rounded,
                                  imageUrl: _cnhBackOrRgImage,
                                ),
                                const SizedBox(height: 12),
                                _buildPhotoCard(
                                  context,
                                  cardKey: const Key('kyc_pick_selfie'),
                                  slot: 'selfie',
                                  title: 'Selfie segurando o documento',
                                  subtitle:
                                      'Segure o documento ao lado do rosto em ambiente claro para prova de vida.',
                                  icon: Icons.face_retouching_natural_rounded,
                                  imageUrl: _selfieWithDocImage,
                                ),
                                const SizedBox(height: 12),
                                _buildPhotoCard(
                                  context,
                                  cardKey: const Key('kyc_pick_vehicle_doc'),
                                  slot: 'vehicle_doc',
                                  title: _region.vehicleDocLabel,
                                  subtitle:
                                      'Foto nítida comprovando a placa/matrícula do veículo cadastrado.',
                                  icon: Icons.two_wheeler_rounded,
                                  imageUrl: _vehicleDocImage,
                                ),
                                const SizedBox(height: 16),
                                Material(
                                  color: surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(color: border),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: CheckboxListTile(
                                    key: const Key(
                                      'kyc_lgpd_consent_checkbox',
                                    ),
                                    value: _lgpdConsent,
                                    onChanged: (v) => setState(
                                      () => _lgpdConsent = v ?? false,
                                    ),
                                    activeColor: AppPalette.crimson,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    title: Text(
                                      'Autorização de privacidade (LGPD / RGPD)',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: ink,
                                      ),
                                    ),
                                    subtitle: Text(
                                      'Autorizo o armazenamento privado destes documentos exclusivamente para verificação de identidade e segurança no TrazAi.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: muted,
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
                  SafeArea(
                    top: false,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      decoration: BoxDecoration(
                        color: surface,
                        border: Border(top: BorderSide(color: border)),
                        boxShadow: isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 12,
                                  offset: const Offset(0, -4),
                                ),
                              ],
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final isWide = constraints.maxWidth >= 520;
                              final button = SizedBox(
                                width: isWide ? null : double.infinity,
                                height: 50,
                                child: MotionPressScale(
                                  child: FilledButton.icon(
                                    key: const Key('submit_courier_kyc_button'),
                                    onPressed:
                                        _isSubmitting ? null : _submitDocuments,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppPalette.crimson,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 24,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: _isSubmitting
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.4,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.verified_user_rounded,
                                          ),
                                    label: Text(
                                      _isSubmitting
                                          ? 'Enviando documentos...'
                                          : 'Enviar documentos para análise',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                              return isWide
                                  ? Align(
                                      alignment: Alignment.centerRight,
                                      child: button,
                                    )
                                  : button;
                            },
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

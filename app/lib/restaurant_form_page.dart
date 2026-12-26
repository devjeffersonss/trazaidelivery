import 'package:material_ui/material_ui.dart';

import 'models/catalog_models.dart';
import 'restaurant_menu_page.dart';
import 'services/app_services.dart';
import 'services/image_picker_service.dart';
import 'services/location_service.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';
import 'widgets/delivery_3d_card.dart';

class RestaurantFormPage extends StatefulWidget {
  const RestaurantFormPage({super.key, this.restaurant});

  final RestaurantModel? restaurant;

  @override
  State<RestaurantFormPage> createState() => _RestaurantFormPageState();
}

class _RestaurantFormPageState extends State<RestaurantFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _shakeController = MotionShakeController();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _addressController;
  late final TextEditingController _deliveryTimeController;
  late final TextEditingController _openingHoursController;
  late final TextEditingController _promoTagController;

  late String _selectedCategory;
  bool _isOpen = true;
  bool _autoScheduleEnabled = false;
  late Map<String, DaySchedule> _weeklySchedule;
  double _cashbackPercent = 0.0;
  String? _logoUrl;
  double? _latitude;
  double? _longitude;
  bool _isSaving = false;
  bool _isLocating = false;
  bool _isPickingLogo = false;

  bool get _isEditing => widget.restaurant != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.restaurant;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descriptionController =
        TextEditingController(text: existing?.description ?? '');
    _addressController = TextEditingController(text: existing?.address ?? '');
    _deliveryTimeController =
        TextEditingController(text: existing?.deliveryTime ?? '25-35 min');
    _openingHoursController =
        TextEditingController(text: existing?.openingHours ?? '08:00 - 22:00');
    _promoTagController =
        TextEditingController(text: existing?.promoTag ?? 'Novo no app');
    _selectedCategory = existing?.category ?? 'Mercado';
    _isOpen = existing?.isOpen ?? true;
    _autoScheduleEnabled = existing?.autoScheduleEnabled ?? false;
    _weeklySchedule = existing != null && existing.weeklySchedule.isNotEmpty
        ? Map<String, DaySchedule>.from(existing.weeklySchedule)
        : DaySchedule.defaultWeek();
    _cashbackPercent = existing?.cashbackPercent ?? 0.0;
    _logoUrl = existing?.logoUrl;
    _latitude = existing?.latitude;
    _longitude = existing?.longitude;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _deliveryTimeController.dispose();
    _openingHoursController.dispose();
    _promoTagController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo(AppImageSource source) async {
    if (_isPickingLogo || _isSaving) return;
    setState(() => _isPickingLogo = true);
    try {
      final dataUrl = await AppServices.images.pickImageAsDataUrl(
        source: source,
        maxWidth: 240,
        maxHeight: 240,
        imageQuality: 40,
        maxChars: 80000,
      );
      if (!mounted || dataUrl == null) return;
      setState(() => _logoUrl = dataUrl);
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
      if (mounted) setState(() => _isPickingLogo = false);
    }
  }

  Future<void> _pickLogoUrl() async {
    final url = await showImageUrlInputDialog(
      context,
      title: 'Link da logo do estabelecimento',
      initialUrl: _logoUrl,
    );
    if (!mounted || url == null) return;
    setState(() => _logoUrl = url);
  }

  Future<void> _fillAddressWithGps() async {
    if (_isLocating) return;
    setState(() => _isLocating = true);
    try {
      final result = await AppServices.location.getCurrentAddress();
      if (result.details.region?.code != (widget.restaurant?.countryCode ?? AppServices.region.code) ||
          result.details.street.isEmpty) {
        throw const LocationFailure('Confira a região da loja e informe o endereço manualmente.');
      }
      if (!mounted) return;
      setState(() {
        _addressController.text = result.address;
        _latitude = result.latitude;
        _longitude = result.longitude;
      });
    } on LocationFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível detectar o endereço pelo GPS.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _save() async {
    if (_isSaving || _isLocating) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }

    final user = AppServices.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Faça login para cadastrar um estabelecimento.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final promo = _promoTagController.text.trim().isEmpty
        ? 'Novo no app'
        : _promoTagController.text.trim();

    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        final updated = RestaurantModel(
          id: widget.restaurant!.id,
          ownerId: widget.restaurant!.ownerId,
          name: _nameController.text.trim(),
          category: _selectedCategory,
          description: _descriptionController.text.trim(),
          address: _addressController.text.trim(),
          deliveryTime: _deliveryTimeController.text.trim(),
          deliveryFee: 0.0,
          distance: widget.restaurant!.distance,
          promoTag: promo,
          rating: widget.restaurant!.rating,
          logoUrl: _logoUrl,
          latitude: _latitude,
          longitude: _longitude,
          isOpen: _isOpen,
          openingHours: _openingHoursController.text.trim().isEmpty
              ? '08:00 - 22:00'
              : _openingHoursController.text.trim(),
          autoScheduleEnabled: _autoScheduleEnabled,
          weeklySchedule: _weeklySchedule,
          cashbackPercent: _cashbackPercent,
          countryCode: widget.restaurant!.countryCode,
          createdAt: widget.restaurant!.createdAt,
        );
        await AppServices.firestore.updateRestaurant(updated);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Estabelecimento atualizado!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop();
      } else {
        final model = RestaurantModel(
          id: '',
          ownerId: user.uid,
          name: _nameController.text.trim(),
          category: _selectedCategory,
          description: _descriptionController.text.trim(),
          address: _addressController.text.trim(),
          deliveryTime: _deliveryTimeController.text.trim(),
          deliveryFee: 0.0,
          distance: '2,5 km',
          promoTag: promo,
          rating: 5.0,
          logoUrl: _logoUrl,
          latitude: _latitude,
          longitude: _longitude,
          isOpen: _isOpen,
          openingHours: _openingHoursController.text.trim().isEmpty
              ? '08:00 - 22:00'
              : _openingHoursController.text.trim(),
          autoScheduleEnabled: _autoScheduleEnabled,
          weeklySchedule: _weeklySchedule,
          cashbackPercent: _cashbackPercent,
          countryCode: AppServices.region.code,
        );
        final createdId = await AppServices.firestore.createRestaurant(model);
        if (!mounted) return;
        final saved = RestaurantModel(
          id: createdId,
          countryCode: model.countryCode,
          ownerId: model.ownerId,
          name: model.name,
          category: model.category,
          description: model.description,
          address: model.address,
          deliveryTime: model.deliveryTime,
          deliveryFee: 0.0,
          distance: model.distance,
          promoTag: model.promoTag,
          rating: model.rating,
          logoUrl: model.logoUrl,
          latitude: model.latitude,
          longitude: model.longitude,
          isOpen: model.isOpen,
          openingHours: model.openingHours,
          createdAt: DateTime.now(),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Estabelecimento cadastrado! Agora adicione produtos.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => RestaurantMenuPage(restaurant: saved),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erro ao salvar estabelecimento. Tente novamente.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  InputDecoration _inputDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final borderColor = AppPalette.borderOf(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: TextStyle(color: AppPalette.mutedOf(context)),
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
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

  @override
  Widget build(BuildContext context) {
    final isDark = AppPalette.isDark(context);
    final surface = AppPalette.surfaceOf(context);
    final subtle = AppPalette.subtleSurfaceOf(context);
    final border = AppPalette.borderOf(context);
    final ink = AppPalette.inkOf(context);
    final muted = AppPalette.mutedOf(context);
    final dangerColor =
        isDark ? const Color(0xFFFF6873) : const Color(0xFFC62828);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Editar Estabelecimento' : 'Cadastrar Estabelecimento',
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: MotionEntrance(
                    offsetY: 16,
                    child: MotionShake(
                      controller: _shakeController,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: border),
                          boxShadow: isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.05),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Logo do estabelecimento',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Interactive3DTiltCard(
                                    maxTilt: 0.08,
                                    borderRadius: 18,
                                    child: Container(
                                      width: 78,
                                      height: 78,
                                      clipBehavior: Clip.antiAlias,
                                      decoration: BoxDecoration(
                                        color: AppCategories.styleFor(
                                          _selectedCategory,
                                        ).accentColor.withValues(
                                              alpha: isDark ? 0.18 : 0.14,
                                            ),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(color: border),
                                      ),
                                      child: _isPickingLogo
                                          ? const Center(
                                              child: SizedBox(
                                                width: 24,
                                                height: 24,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: AppPalette.crimson,
                                                ),
                                              ),
                                            )
                                          : AppImage(
                                              imageUrl: _logoUrl,
                                              width: 78,
                                              height: 78,
                                              borderRadius:
                                                  BorderRadius.circular(17),
                                              fallback: Icon(
                                                AppCategories.styleFor(
                                                  _selectedCategory,
                                                ).icon,
                                                size: 36,
                                                color: AppCategories.styleFor(
                                                  _selectedCategory,
                                                ).accentColor,
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          key: const Key(
                                            'restaurant_logo_gallery_button',
                                          ),
                                          onPressed:
                                              _isSaving || _isPickingLogo
                                                  ? null
                                                  : () => _pickLogo(
                                                        AppImageSource.gallery,
                                                      ),
                                          icon: const Icon(
                                            Icons.photo_library_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Galeria'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed:
                                              _isSaving || _isPickingLogo
                                                  ? null
                                                  : () => _pickLogo(
                                                        AppImageSource.camera,
                                                      ),
                                          icon: const Icon(
                                            Icons.camera_alt_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Câmera'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed:
                                              _isSaving || _isPickingLogo
                                                  ? null
                                                  : _pickLogoUrl,
                                          icon: const Icon(
                                            Icons.link_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('Link'),
                                        ),
                                        if (_logoUrl != null &&
                                            _logoUrl!.trim().isNotEmpty)
                                          TextButton.icon(
                                            onPressed: _isSaving
                                                ? null
                                                : () => setState(
                                                      () => _logoUrl = null,
                                                    ),
                                            style: TextButton.styleFrom(
                                              foregroundColor: dangerColor,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 16,
                                            ),
                                            label: const Text('Remover'),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              TextFormField(
                                controller: _nameController,
                                enabled: !_isSaving,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Nome do estabelecimento',
                                  hint: 'Ex.: Cantina da Nonna',
                                  icon: Icons.storefront_outlined,
                                ),
                                validator: (value) {
                                  final text = value?.trim() ?? '';
                                  if (text.length < 2) {
                                    return 'Informe o nome do estabelecimento';
                                  }
                                  if (text.length > 100) {
                                    return 'Máximo de 100 caracteres';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Categoria',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: AppCategories.selectable.map((cat) {
                                  final selected =
                                      _selectedCategory == cat.label;
                                  return ChoiceChip(
                                    label: Text(cat.label),
                                    avatar: Icon(
                                      cat.icon,
                                      size: 18,
                                      color: selected
                                          ? Colors.white
                                          : cat.accentColor,
                                    ),
                                    selected: selected,
                                    backgroundColor: subtle,
                                    selectedColor: AppPalette.crimson,
                                    side: BorderSide(
                                      color: selected
                                          ? AppPalette.crimson
                                          : border,
                                    ),
                                    labelStyle: TextStyle(
                                      color: selected ? Colors.white : ink,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                    onSelected: _isSaving
                                        ? null
                                        : (_) => setState(
                                              () =>
                                                  _selectedCategory = cat.label,
                                            ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _descriptionController,
                                enabled: !_isSaving,
                                maxLines: 2,
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Descrição (opcional)',
                                  hint:
                                      'Ex.: Massas artesanais e pizzas no forno a lenha',
                                  icon: Icons.description_outlined,
                                ),
                                validator: (value) {
                                  if ((value?.trim().length ?? 0) > 300) {
                                    return 'Máximo de 300 caracteres';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _addressController,
                                enabled: !_isSaving && !_isLocating,
                                onChanged: (_) {
                                  _latitude = _longitude = null;
                                },
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Endereço do estabelecimento',
                                  hint: 'Ex.: Av. Brasil, 500 - Centro',
                                  icon: Icons.location_on_outlined,
                                  suffixIcon: IconButton(
                                    tooltip: 'Usar localização atual',
                                    onPressed: _isLocating || _isSaving
                                        ? null
                                        : _fillAddressWithGps,
                                    icon: _isLocating
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppPalette.crimson,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.my_location_rounded,
                                            color: AppPalette.crimson,
                                          ),
                                  ),
                                ),
                                validator: (value) {
                                  final text = value?.trim() ?? '';
                                  if (text.length < 4) {
                                    return 'Informe o endereço do estabelecimento';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _deliveryTimeController,
                                enabled: !_isSaving,
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Tempo estimado de entrega',
                                  hint: 'Ex.: 25-35 min',
                                  icon: Icons.schedule_rounded,
                                ),
                                validator: (value) {
                                  if ((value?.trim() ?? '').isEmpty) {
                                    return 'Informe o tempo estimado';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFFFF8E1),
                                    dark: const Color(0xFF2B2112),
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFFF59E0B)
                                            .withValues(alpha: 0.38)
                                        : const Color(0xFFFFE082),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.route_rounded,
                                      color: isDark
                                          ? const Color(0xFFFBBF24)
                                          : const Color(0xFFD97706),
                                      size: 22,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Entrega calculada pela plataforma (por km)',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: isDark
                                                  ? const Color(0xFFFDE68A)
                                                  : const Color(0xFF92400E),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'O valor da corrida é definido automaticamente pelo TrazAi conforme a distância em km até o cliente. Taxa da plataforma: 10% sobre os itens vendidos.',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: ink,
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _openingHoursController,
                                enabled: !_isSaving,
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Horário de funcionamento',
                                  hint: 'Ex.: Seg a Dom • 08:00 - 22:00',
                                  icon: Icons.schedule_rounded,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Material(
                                type: MaterialType.transparency,
                                child: SwitchListTile(
                                  value: _isOpen,
                                  onChanged: _isSaving
                                      ? null
                                      : (val) => setState(() => _isOpen = val),
                                  contentPadding: EdgeInsets.zero,
                                  activeTrackColor: AppPalette.emerald,
                                  title: Text(
                                    AppServices.i18n.t('store_enable_orders'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: ink,
                                    ),
                                  ),
                                  subtitle: _autoScheduleEnabled
                                      ? Text(
                                          AppServices.i18n.t(
                                            _isOpen
                                                ? 'store_schedule'
                                                : 'store_resume_schedule',
                                          ),
                                          style: TextStyle(color: muted),
                                        )
                                      : null,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: subtle,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Material(
                                      type: MaterialType.transparency,
                                      child: SwitchListTile(
                                        key: const Key(
                                          'restaurant_auto_schedule_switch',
                                        ),
                                        value: _autoScheduleEnabled,
                                        onChanged: _isSaving
                                            ? null
                                            : (v) => setState(
                                                  () =>
                                                      _autoScheduleEnabled = v,
                                                ),
                                        contentPadding: EdgeInsets.zero,
                                        activeTrackColor: AppPalette.crimson,
                                        title: Text(
                                          'Horários automáticos por dia',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color: ink,
                                          ),
                                        ),
                                        subtitle: Text(
                                          'Abre e fecha a loja automaticamente conforme a agenda semanal.',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_autoScheduleEnabled) ...[
                                      const Divider(height: 14),
                                      ...DaySchedule.weekDays.map((day) {
                                        final slot = _weeklySchedule[day.$1] ??
                                            const DaySchedule();
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 6),
                                          child: Row(
                                            children: [
                                              SizedBox(
                                                width: 42,
                                                child: Text(
                                                  day.$2,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12.5,
                                                    color: ink,
                                                  ),
                                                ),
                                              ),
                                              Switch(
                                                value: slot.enabled,
                                                activeTrackColor:
                                                    AppPalette.emerald,
                                                onChanged: (v) => setState(() {
                                                  _weeklySchedule[day.$1] =
                                                      DaySchedule(
                                                    enabled: v,
                                                    open: slot.open,
                                                    close: slot.close,
                                                  );
                                                }),
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  slot.enabled
                                                      ? '${slot.open} às ${slot.close}'
                                                      : AppServices.i18n
                                                          .t('closed_label'),
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    color: slot.enabled
                                                        ? ink
                                                        : muted,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              if (slot.enabled)
                                                TextButton(
                                                  onPressed: () async {
                                                    final openPicked =
                                                        await showTimePicker(
                                                      context: context,
                                                      initialTime:
                                                          const TimeOfDay(
                                                        hour: 8,
                                                        minute: 0,
                                                      ),
                                                      helpText:
                                                          'Abertura (${day.$2})',
                                                    );
                                                    if (openPicked == null ||
                                                        !context.mounted) {
                                                      return;
                                                    }
                                                    final closePicked =
                                                        await showTimePicker(
                                                      context: context,
                                                      initialTime:
                                                          const TimeOfDay(
                                                        hour: 22,
                                                        minute: 0,
                                                      ),
                                                      helpText:
                                                          'Fechamento (${day.$2})',
                                                    );
                                                    if (closePicked == null ||
                                                        !mounted) {
                                                      return;
                                                    }
                                                    String fmt(TimeOfDay t) =>
                                                        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
                                                    setState(() {
                                                      _weeklySchedule[day.$1] =
                                                          DaySchedule(
                                                        enabled: true,
                                                        open: fmt(openPicked),
                                                        close: fmt(closePicked),
                                                      );
                                                    });
                                                  },
                                                  child: const Text(
                                                    'Ajustar',
                                                    style:
                                                        TextStyle(fontSize: 12),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFF0FDF4),
                                    dark: const Color(0xFF143A26),
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF22C55E)
                                            .withValues(alpha: 0.35)
                                        : const Color(0xFFBBF7D0),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.savings_outlined,
                                          size: 18,
                                          color: isDark
                                              ? const Color(0xFF4ADE80)
                                              : const Color(0xFF15803D),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Cashback / Fidelidade da loja',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                              color: isDark
                                                  ? const Color(0xFFBBF7D0)
                                                  : const Color(0xFF14532D),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Devolva um percentual em créditos para o cliente voltar a comprar na plataforma.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: muted,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: const [0.0, 3.0, 5.0, 10.0]
                                          .map((pct) {
                                        final selected =
                                            (_cashbackPercent - pct).abs() <
                                                0.01;
                                        return ChoiceChip(
                                          key: Key(
                                            'cashback_pct_${pct.toInt()}',
                                          ),
                                          label: Text(
                                            pct == 0
                                                ? 'Sem cashback'
                                                : '${pct.toInt()}%',
                                            style: TextStyle(
                                              fontWeight: selected
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              fontSize: 12,
                                              color: selected
                                                  ? (isDark
                                                      ? const Color(0xFF4ADE80)
                                                      : const Color(0xFF14532D))
                                                  : ink,
                                            ),
                                          ),
                                          selected: selected,
                                          backgroundColor: surface,
                                          selectedColor:
                                              AppPalette.selectedChipOf(
                                            context,
                                            light: const Color(0xFFBBF7D0),
                                            dark: const Color(0xFF164A2E),
                                          ),
                                          side: BorderSide(
                                            color: selected
                                                ? (isDark
                                                    ? const Color(0xFF4ADE80)
                                                    : const Color(0xFF22C55E))
                                                : border,
                                          ),
                                          onSelected: (_) => setState(
                                            () => _cashbackPercent = pct,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _promoTagController,
                                enabled: !_isSaving,
                                textInputAction: TextInputAction.done,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Selo de destaque',
                                  hint: 'Ex.: Novo no app, Mais pedido',
                                  icon: Icons.local_offer_outlined,
                                ),
                                validator: (value) {
                                  if ((value?.trim().length ?? 0) > 40) {
                                    return 'Máximo de 40 caracteres';
                                  }
                                  return null;
                                },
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
                          child: FilledButton(
                            onPressed: _isSaving ? null : _save,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppPalette.crimson,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _isEditing
                                        ? 'Salvar alterações'
                                        : 'Cadastrar estabelecimento',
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
    );
  }
}

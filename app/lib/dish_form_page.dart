import 'package:material_ui/material_ui.dart';

import 'models/catalog_models.dart';
import 'services/app_services.dart';
import 'services/image_picker_service.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';
import 'widgets/sale_window.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';

class DishFormPage extends StatefulWidget {
  const DishFormPage({
    super.key,
    required this.restaurant,
    this.dish,
  });

  final RestaurantModel restaurant;
  final DishModel? dish;

  @override
  State<DishFormPage> createState() => _DishFormPageState();
}

class _DishFormPageState extends State<DishFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _shakeController = MotionShakeController();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priceController;
  late final TextEditingController _originalPriceController;
  late final TextEditingController _prepTimeController;

  late String _selectedCategory;
  late bool _available;
  String? _saleWindow;
  late bool _isFlashDeal;
  late List<DishOption> _options;
  late List<DishOptionGroup> _optionGroups;
  late bool _trackStock;
  late final TextEditingController _stockController;
  final _optionNameCtrl = TextEditingController();
  final _optionPriceCtrl = TextEditingController();
  String? _imageUrl;
  bool _isSaving = false;
  bool _isPickingImage = false;

  bool get _isEditing => widget.dish != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.dish;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descriptionController =
        TextEditingController(text: existing?.description ?? '');
    _priceController = TextEditingController(
      text: existing != null
          ? existing.price.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _originalPriceController = TextEditingController(
      text: existing?.originalPrice != null
          ? existing!.originalPrice!.toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    _prepTimeController = TextEditingController(
      text: existing?.prepTime ?? widget.restaurant.deliveryTime,
    );
    _selectedCategory = existing?.category ?? widget.restaurant.category;
    _available = existing?.available ?? true;
    _saleWindow = existing?.saleWindow;
    _isFlashDeal = existing?.isFlashDeal ?? false;
    _options = List<DishOption>.from(existing?.options ?? const []);
    _optionGroups =
        List<DishOptionGroup>.from(existing?.optionGroups ?? const []);
    _trackStock = existing?.stockQuantity != null;
    _stockController = TextEditingController(
      text: existing?.stockQuantity?.toString() ?? '10',
    );
    _imageUrl = existing?.imageUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _originalPriceController.dispose();
    _prepTimeController.dispose();
    _stockController.dispose();
    _optionNameCtrl.dispose();
    _optionPriceCtrl.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _openAddGroupDialog() async {
    final groupNameCtrl = TextEditingController();
    final itemNameCtrl = TextEditingController();
    final itemPriceCtrl = TextEditingController();
    bool isRequired = true;
    int maxSelect = 1;
    final items = <DishOption>[];

    final created = await showDialog<DishOptionGroup>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Novo grupo de adicionais'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('option_group_name_field'),
                      controller: groupNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome do grupo',
                        hintText: 'Ex.: Escolha a proteína ou Molho',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      key: const Key('option_group_required_switch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Obrigatório escolher',
                        style: TextStyle(fontSize: 13.5),
                      ),
                      value: isRequired,
                      onChanged: (v) => setDialogState(() => isRequired = v),
                    ),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Máximo de seleções:',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        IconButton(
                          onPressed: maxSelect > 1
                              ? () => setDialogState(() => maxSelect--)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text(
                          '$maxSelect',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          onPressed: maxSelect < 10
                              ? () => setDialogState(() => maxSelect++)
                              : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    const Divider(),
                    const Text(
                      'Opções deste grupo',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            key: const Key('option_group_item_name_field'),
                            controller: itemNameCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Ex.: Carne / Frango',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            key: const Key('option_group_item_price_field'),
                            controller: itemPriceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              hintText: '+ ${AppServices.region.currencySymbol} 0',
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('option_group_add_item_btn'),
                          onPressed: () {
                            final n = itemNameCtrl.text.trim();
                            if (n.isEmpty) return;
                            final p = _parsePrice(itemPriceCtrl.text) ?? 0.0;
                            setDialogState(() {
                              items.add(
                                DishOption(
                                  name: n,
                                  extraPrice: p < 0 ? 0.0 : p,
                                ),
                              );
                              itemNameCtrl.clear();
                              itemPriceCtrl.clear();
                            });
                          },
                          icon: const Icon(
                            Icons.add_circle_rounded,
                            color: AppPalette.crimson,
                          ),
                        ),
                      ],
                    ),
                    if (items.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: items.asMap().entries.map((entry) {
                          final it = entry.value;
                          final priceStr = it.extraPrice > 0
                              ? ' (+${AppServices.region.formatPrice(it.extraPrice)})'
                              : '';
                          return Chip(
                            label: Text('${it.name}$priceStr'),
                            onDeleted: () => setDialogState(
                              () => items.removeAt(entry.key),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  key: const Key('option_group_confirm_btn'),
                  onPressed: () {
                    final gName = groupNameCtrl.text.trim();
                    if (gName.isEmpty || items.isEmpty) return;
                    Navigator.of(dialogCtx).pop(
                      DishOptionGroup(
                        name: gName,
                        minSelect: isRequired ? 1 : 0,
                        maxSelect: maxSelect,
                        items: List<DishOption>.from(items),
                      ),
                    );
                  },
                  child: const Text('Adicionar grupo'),
                ),
              ],
            );
          },
        );
      },
    );

    groupNameCtrl.dispose();
    itemNameCtrl.dispose();
    itemPriceCtrl.dispose();

    if (created != null && mounted) {
      setState(() => _optionGroups.add(created));
    }
  }

  void _addOption() {
    final name = _optionNameCtrl.text.trim();
    if (name.isEmpty) return;
    final extra = _parsePrice(_optionPriceCtrl.text) ?? 0.0;
    setState(() {
      _options.add(DishOption(name: name, extraPrice: extra < 0 ? 0.0 : extra));
      _optionNameCtrl.clear();
      _optionPriceCtrl.clear();
    });
  }

  double? _parsePrice(String raw) {
    final normalized = raw
        .trim()
        .replaceAll('R\$', '')
        .replaceAll('€', '')
        .replaceAll(',', '.');
    return double.tryParse(normalized);
  }

  Future<void> _pickImage(AppImageSource source) async {
    if (_isPickingImage || _isSaving) return;
    setState(() => _isPickingImage = true);
    try {
      final dataUrl = await AppServices.images.pickImageAsDataUrl(
        source: source,
        maxWidth: 960,
        maxHeight: 960,
        imageQuality: 80,
        maxChars: catalogMaxChars,
        storageScope: StorageUploadScope.dishPhoto,
        filePrefix: 'dish',
      );
      if (!mounted || dataUrl == null) return;
      setState(() => _imageUrl = dataUrl);
    } on ImagePickFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppServices.i18n.t(e.message)),
          backgroundColor: const Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _pickImageUrl() async {
    final url = await showImageUrlInputDialog(
      context,
      title: 'Link da foto do produto',
      initialUrl: _imageUrl,
    );
    if (!mounted || url == null || _isPickingImage || _isSaving) return;
    setState(() => _isPickingImage = true);
    try {
      final image = await AppServices.images.importCatalogImage(
        url, scope: StorageUploadScope.dishPhoto,
      );
      if (mounted) setState(() => _imageUrl = image);
    } on ImagePickFailure catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppServices.i18n.t(e.message))),
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _save() async {
    if (_isSaving || _isPickingImage) return;
    if (!_formKey.currentState!.validate()) {
      _shakeController.trigger();
      return;
    }

    final user = AppServices.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Faça login para cadastrar produtos.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final price = _parsePrice(_priceController.text) ?? 0.0;
    final rawOriginalPrice = _parsePrice(_originalPriceController.text);
    final validOriginalPrice =
        rawOriginalPrice != null && rawOriginalPrice > price
            ? rawOriginalPrice
            : null;
    final parsedStock = _trackStock
        ? (int.tryParse(_stockController.text.trim()) ?? 0).clamp(0, 99999)
        : null;
    final effectiveAvailable =
        parsedStock != null && parsedStock <= 0 ? false : _available;

    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        final updated = DishModel(
          id: widget.dish!.id,
          ownerId: widget.dish!.ownerId,
          restaurantId: widget.dish!.restaurantId,
          restaurantName: widget.restaurant.name,
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          category: _selectedCategory,
          price: price,
          originalPrice: validOriginalPrice,
          isFlashDeal: _isFlashDeal,
          prepTime: _prepTimeController.text.trim(),
          rating: widget.dish!.rating,
          imageUrl: _imageUrl,
          available: effectiveAvailable,
          options: _options,
          optionGroups: _optionGroups,
          stockQuantity: parsedStock,
          saleWindow: _saleWindow,
          createdAt: widget.dish!.createdAt,
        );
        await AppServices.firestore.updateDish(updated);
      } else {
        final created = DishModel(
          id: '',
          ownerId: user.uid,
          restaurantId: widget.restaurant.id,
          restaurantName: widget.restaurant.name,
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          category: _selectedCategory,
          price: price,
          originalPrice: validOriginalPrice,
          isFlashDeal: _isFlashDeal,
          prepTime: _prepTimeController.text.trim(),
          rating: 5.0,
          imageUrl: _imageUrl,
          available: effectiveAvailable,
          options: _options,
          optionGroups: _optionGroups,
          stockQuantity: parsedStock,
          saleWindow: _saleWindow,
        );
        await AppServices.firestore.createDish(created);
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Produto atualizado com sucesso!'
                : 'Produto cadastrado no catálogo!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erro ao salvar o produto. Tente novamente.'),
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
    final categoryStyle = AppCategories.styleFor(_selectedCategory);
    final hasImage = (_imageUrl?.trim().isNotEmpty ?? false);

    return Scaffold(
      backgroundColor: AppPalette.canvasOf(context),
      appBar: AppLiquidGlassAppBar(
        title: Text(
          _isEditing ? 'Editar Produto' : 'Cadastrar Produto',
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
                      child: AppLiquidGlassSurface(
                        borderRadius: 24,
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Estabelecimento: ${widget.restaurant.name}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: muted,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Foto do produto (aparece na tela principal)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Interactive3DTiltCard(
                                maxTilt: 0.055,
                                borderRadius: 16,
                                child: ProductPhoto(
                                  imageUrl: _isPickingImage ? null : _imageUrl,
                                  accentColor: categoryStyle.accentColor,
                                  fallback: _isPickingImage
                                      ? const Center(
                                          child: CircularProgressIndicator(
                                            color: AppPalette.crimson,
                                          ),
                                        )
                                      : Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                categoryStyle.icon,
                                                size: 46,
                                                color:
                                                    categoryStyle.accentColor,
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                'Adicione uma foto do produto',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: muted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                AppServices.i18n.t('catalog_image_hint'),
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    key: const Key('dish_pick_gallery_button'),
                                    onPressed: _isSaving || _isPickingImage
                                        ? null
                                        : () =>
                                            _pickImage(AppImageSource.gallery),
                                    icon: const Icon(
                                      Icons.photo_library_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Galeria'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _isSaving || _isPickingImage
                                        ? null
                                        : () =>
                                            _pickImage(AppImageSource.camera),
                                    icon: const Icon(
                                      Icons.camera_alt_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Câmera'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _isSaving || _isPickingImage
                                        ? null
                                        : _pickImageUrl,
                                    icon: const Icon(
                                      Icons.link_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Link'),
                                  ),
                                  if (hasImage)
                                    TextButton.icon(
                                      onPressed: _isSaving || _isPickingImage
                                          ? null
                                          : () =>
                                              setState(() => _imageUrl = null),
                                      style: TextButton.styleFrom(
                                        foregroundColor: dangerColor,
                                      ),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Remover'),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _nameController,
                                enabled: !_isSaving,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Nome do produto',
                                  hint: 'Ex.: Lasanha Bolonhesa Artesanal',
                                  icon: Icons.fastfood_outlined,
                                ),
                                validator: (value) {
                                  final text = value?.trim() ?? '';
                                  if (text.length < 2) {
                                    return 'Informe o nome do produto';
                                  }
                                  if (text.length > 100) {
                                    return 'Máximo de 100 caracteres';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _descriptionController,
                                enabled: !_isSaving,
                                maxLines: 3,
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Descrição / Ingredientes',
                                  hint:
                                      'Ex.: Massa fresca, molho bolonhesa e queijo gratinado',
                                  icon: Icons.notes_rounded,
                                ),
                                validator: (value) {
                                  if ((value?.trim().length ?? 0) > 300) {
                                    return 'Máximo de 300 caracteres';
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
                                controller: _priceController,
                                enabled: !_isSaving,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                textInputAction: TextInputAction.next,
                                decoration: _inputDecoration(
                                  context,
                                  label:
                                      'Preço (${AppServices.region.currencySymbol})',
                                  hint: 'Ex.: 39,90',
                                  icon: Icons.attach_money_rounded,
                                ),
                                validator: (value) {
                                  final price = _parsePrice(value ?? '');
                                  if (price == null ||
                                      price <= 0 ||
                                      price > 10000) {
                                    return 'Informe um preço válido maior que 0';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppPalette.selectedChipOf(
                                    context,
                                    light: const Color(0xFFFFF7ED),
                                    dark: const Color(0xFF2E1A0E),
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFFF97316)
                                            .withValues(alpha: 0.38)
                                        : const Color(0xFFFED7AA),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.local_offer_rounded,
                                          size: 18,
                                          color: isDark
                                              ? const Color(0xFFFB923C)
                                              : const Color(0xFFEA580C),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Promoção & Oferta de Hoje (opcional)',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13.5,
                                              color: isDark
                                                  ? const Color(0xFFFDBA74)
                                                  : const Color(0xFF9A3412),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      key: const Key(
                                        'dish_original_price_field',
                                      ),
                                      controller: _originalPriceController,
                                      enabled: !_isSaving,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                      textInputAction: TextInputAction.next,
                                      decoration: _inputDecoration(
                                        context,
                                        label:
                                            'Preço anterior riscado (${AppServices.region.currencySymbol})',
                                        hint:
                                            'Ex.: 49,90 (deve ser maior que o preço atual)',
                                        icon: Icons.sell_outlined,
                                      ),
                                      validator: (value) {
                                        final raw = value?.trim() ?? '';
                                        if (raw.isEmpty) return null;
                                        final orig = _parsePrice(raw);
                                        final current =
                                            _parsePrice(_priceController.text) ??
                                                0;
                                        if (orig == null || orig <= current) {
                                          return 'Informe um valor maior que o preço atual';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 4),
                                    Material(
                                      type: MaterialType.transparency,
                                      child: SwitchListTile(
                                        key: const Key(
                                          'dish_flash_deal_switch',
                                        ),
                                        contentPadding: EdgeInsets.zero,
                                        activeTrackColor:
                                            const Color(0xFFEA580C),
                                        title: Text(
                                          'Destacar em Ofertas de Hoje',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: ink,
                                          ),
                                        ),
                                        subtitle: Text(
                                          'Exibe este produto no carrossel promocional da tela inicial',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                        value: _isFlashDeal,
                                        onChanged: _isSaving
                                            ? null
                                            : (v) => setState(
                                                  () => _isFlashDeal = v,
                                                ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _prepTimeController,
                                enabled: !_isSaving,
                                textInputAction: TextInputAction.done,
                                decoration: _inputDecoration(
                                  context,
                                  label: 'Tempo de preparo',
                                  hint: 'Ex.: 20-30 min',
                                  icon: Icons.timer_outlined,
                                ),
                                validator: (value) {
                                  if ((value?.trim() ?? '').isEmpty) {
                                    return 'Informe o tempo de preparo';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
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
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.tune_rounded,
                                          size: 18,
                                          color: AppPalette.crimson,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Variações e Adicionais (opcional)',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 3,
                                          child: TextField(
                                            controller: _optionNameCtrl,
                                            decoration: InputDecoration(
                                              hintText:
                                                  'Ex.: Tamanho G / Adicional',
                                              hintStyle: TextStyle(
                                                color: muted,
                                              ),
                                              filled: true,
                                              fillColor: surface,
                                              isDense: true,
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: BorderSide(
                                                  color: border,
                                                ),
                                              ),
                                              enabledBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: BorderSide(
                                                  color: border,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          flex: 2,
                                          child: TextField(
                                            controller: _optionPriceCtrl,
                                            keyboardType: const TextInputType
                                                .numberWithOptions(
                                              decimal: true,
                                            ),
                                            decoration: InputDecoration(
                                              hintText:
                                                  '+ ${AppServices.region.currencySymbol} 0,00',
                                              hintStyle: TextStyle(
                                                color: muted,
                                              ),
                                              filled: true,
                                              fillColor: surface,
                                              isDense: true,
                                              border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: BorderSide(
                                                  color: border,
                                                ),
                                              ),
                                              enabledBorder: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                borderSide: BorderSide(
                                                  color: border,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton.filled(
                                          onPressed: _addOption,
                                          style: IconButton.styleFrom(
                                            backgroundColor: isDark
                                                ? AppPalette.crimson
                                                : AppPalette.obsidian,
                                          ),
                                          icon: const Icon(
                                            Icons.add_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (_options.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children:
                                            _options.asMap().entries.map((e) {
                                          final opt = e.value;
                                          final priceStr = opt.extraPrice > 0
                                              ? ' (+${AppServices.region.formatPrice(opt.extraPrice)})'
                                              : '';
                                          return Chip(
                                            label: Text('${opt.name}$priceStr'),
                                            onDeleted: () {
                                              setState(
                                                () => _options.removeAt(e.key),
                                              );
                                            },
                                          );
                                        }).toList(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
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
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.checklist_rounded,
                                          size: 18,
                                          color: AppPalette.crimson,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Grupos obrigatórios e opcionais',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          key: const Key(
                                            'add_option_group_button',
                                          ),
                                          onPressed: _isSaving
                                              ? null
                                              : _openAddGroupDialog,
                                          icon: const Icon(
                                            Icons.add_rounded,
                                            size: 17,
                                          ),
                                          label: const Text('Novo grupo'),
                                        ),
                                      ],
                                    ),
                                    if (_optionGroups.isEmpty)
                                      Text(
                                        'Ex.: "Escolha 1 molho (obrigatório)" ou "Até 3 adicionais (opcional)".',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: muted,
                                        ),
                                      )
                                    else
                                      ..._optionGroups
                                          .asMap()
                                          .entries
                                          .map((entry) {
                                        final idx = entry.key;
                                        final g = entry.value;
                                        return Container(
                                          margin: const EdgeInsets.only(top: 8),
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: surface,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(color: border),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '${g.name} • ${g.isRequired ? 'Obrigatório' : 'Opcional'} (máx. ${g.maxSelect})',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: ink,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      g.items
                                                          .map((i) => i.name)
                                                          .join(', '),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: muted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                onPressed: () => setState(
                                                  () => _optionGroups
                                                      .removeAt(idx),
                                                ),
                                                icon: Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 18,
                                                  color: dangerColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: subtle,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: border),
                                ),
                                child: Column(
                                  children: [
                                    Material(
                                      type: MaterialType.transparency,
                                      child: SwitchListTile(
                                        key: const Key(
                                          'dish_track_stock_switch',
                                        ),
                                        value: _trackStock,
                                        onChanged: _isSaving
                                            ? null
                                            : (v) => setState(
                                                  () => _trackStock = v,
                                                ),
                                        contentPadding: EdgeInsets.zero,
                                        activeTrackColor: AppPalette.crimson,
                                        title: Text(
                                          'Controlar estoque deste produto',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                            color: ink,
                                          ),
                                        ),
                                        subtitle: Text(
                                          'Pausa automaticamente no app quando chegar a 0.',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_trackStock) ...[
                                      const SizedBox(height: 8),
                                      TextFormField(
                                        key: const Key(
                                          'dish_stock_quantity_field',
                                        ),
                                        controller: _stockController,
                                        keyboardType: TextInputType.number,
                                        decoration: _inputDecoration(
                                          context,
                                          label: 'Quantidade em estoque',
                                          hint: 'Ex.: 20',
                                          icon: Icons.inventory_2_outlined,
                                        ),
                                        validator: (v) {
                                          if (!_trackStock) return null;
                                          final parsed =
                                              int.tryParse(v?.trim() ?? '');
                                          if (parsed == null || parsed < 0) {
                                            return 'Informe uma quantidade válida (0 ou mais)';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              ListTile(
                                key: const Key('dish_sale_window'),
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.schedule_rounded),
                                title: Text(AppServices.i18n.t('menu_window')),
                                subtitle: Text(
                                  _saleWindow ??
                                      AppServices.i18n.t('window_all'),
                                ),
                                trailing: const Icon(Icons.edit_outlined),
                                onTap: _isSaving
                                    ? null
                                    : () async {
                                        final value = await chooseSaleWindow(
                                          context,
                                          _saleWindow,
                                        );
                                        if (mounted && value != null) {
                                          setState(
                                            () => _saleWindow = value.isEmpty
                                                ? null
                                                : value,
                                          );
                                        }
                                      },
                              ),
                              Material(
                                type: MaterialType.transparency,
                                child: SwitchListTile(
                                  value: _available,
                                  onChanged: _isSaving
                                      ? null
                                      : (val) =>
                                          setState(() => _available = val),
                                  contentPadding: EdgeInsets.zero,
                                  activeTrackColor: AppPalette.crimson,
                                  title: Text(
                                    'Disponível para pedidos',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: ink,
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
          ),
          SafeArea(
            top: false,
            child: AppLiquidGlassSurface(
              useBackdropBlur: true,
              blurSigma: 20,
              borderRadius: 0,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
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
                            onPressed: _isSaving || _isPickingImage ? null : _save,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppPalette.crimsonDark,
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
                                        : 'Cadastrar produto',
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

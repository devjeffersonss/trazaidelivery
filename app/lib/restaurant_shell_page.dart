import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'services/kds_browser.dart';

import 'fiscal_settings_page.dart';
import 'login_page.dart';
import 'models/catalog_models.dart';
import 'restaurant_finance_page.dart';
import 'restaurant_form_page.dart';
import 'restaurant_menu_page.dart';
import 'restaurant_orders_page.dart';
import 'restaurants_portal_page.dart';
import 'services/app_services.dart';
import 'services/firestore_service.dart';
import 'services/image_picker_service.dart';
import 'support_page.dart';
import 'theme/app_motion.dart';
import 'widgets/app_image.dart';
import 'widgets/delivery_3d_card.dart';
import 'widgets/liquid_glass_ui.dart';
import 'widgets/platform_live_widgets.dart';
import 'widgets/region_selector.dart';

class RestaurantShellPage extends StatefulWidget {
  const RestaurantShellPage({super.key});

  @override
  State<RestaurantShellPage> createState() => _RestaurantShellPageState();
}

class _RestaurantShellPageState extends State<RestaurantShellPage> {
  StreamSubscription<List<DeliveryOrder>>? _ordersAlertSub;
  StreamSubscription<List<RestaurantModel>>? _storesStatusSub;
  final Set<String> _knownOrderIds = {};
  final Set<String> _notifiedSuspendedStoreKeys = {};
  List<RestaurantModel> _suspendedStores = const [];
  bool _initializedOrdersStream = false;
  bool _storeSuspensionDialogOpen = false;

  int _selectedIndex = 0;
  String _ownerName = 'Estabelecimento';
  String _ownerEmail = '';
  String _ownerPixKey = '';
  String _ownerTaxId = '';
  String _ownerLegalName = '';
  String _ownerTaxRegime = '';
  String _ownerStateRegistration = '';
  String? _ownerPhotoUrl;
  bool _isUpdatingPhoto = false;

  @override
  void initState() {
    super.initState();
    _loadOwnerInfo();
    _listenForNewOrders();
    _listenForSuspendedStores();
  }

  @override
  void dispose() {
    _ordersAlertSub?.cancel();
    _storesStatusSub?.cancel();
    super.dispose();
  }

  void _listenForSuspendedStores() {
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    _storesStatusSub = AppServices.firestore
        .streamOwnerRestaurants(user.uid)
        .listen((stores) {
      if (!mounted) return;
      final suspended = stores
          .where((s) => s.isSuspended || s.approvalStatus == 'recusado')
          .toList();

      RestaurantModel? newlySuspended;
      for (final store in suspended) {
        final key =
            '${store.id}:${store.approvalStatus}:${store.approvalReason ?? ''}';
        if (!_notifiedSuspendedStoreKeys.contains(key)) {
          _notifiedSuspendedStoreKeys.add(key);
          newlySuspended ??= store;
        }
      }

      setState(() => _suspendedStores = suspended);

      if (newlySuspended != null) {
        final target = newlySuspended;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _showStoreSuspendedDialog(target);
        });
      }
    }, onError: (_) {});
  }

  void _showStoreSuspendedDialog(RestaurantModel store) {
    if (!mounted || _storeSuspensionDialogOpen) return;
    _storeSuspensionDialogOpen = true;
    AppServices.sound.playNewOrderAlert(force: true);

    final reason = store.approvalReason?.trim() ?? '';
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: const Icon(
            Icons.store_mall_directory_rounded,
            color: Color(0xFFC62828),
            size: 44,
          ),
          title: const Text(
            'Aviso: Estabelecimento suspenso',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'O estabelecimento "${store.name}" foi suspenso pela gestão do TrazAi e está temporariamente oculto para os clientes.',
                style: const TextStyle(height: 1.4),
              ),
              if (reason.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFEF9A9A)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Motivo informado:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: Color(0xFFC62828),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        reason,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF7F1D1D),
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
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SupportPage(userRole: 'restaurante'),
                  ),
                );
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
      _storeSuspensionDialogOpen = false;
    });
  }

  Widget _buildSuspendedStoresBanner() {
    final first = _suspendedStores.first;
    final names = _suspendedStores.map((s) => s.name).join(', ');
    final reason = first.approvalReason?.trim() ?? '';

    return Material(
      key: const Key('suspended_store_banner'),
      color: const Color(0xFFB91C1C),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          child: Row(
            children: [
              const Icon(
                Icons.pause_circle_filled_rounded,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _suspendedStores.length == 1
                          ? 'Estabelecimento suspenso: $names'
                          : 'Estabelecimentos suspensos: $names',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      reason.isNotEmpty
                          ? 'Motivo: $reason'
                          : 'Sua loja está oculta para clientes até regularização.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const SupportPage(userRole: 'restaurante'),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text(
                  'SAC',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _listenForNewOrders() {
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    _ordersAlertSub = AppServices.firestore
        .streamRestaurantOwnerOrders(user.uid)
        .listen((orders) {
      if (!_initializedOrdersStream) {
        _knownOrderIds.addAll(orders.map((o) => o.id));
        _initializedOrdersStream = true;
        return;
      }

      DeliveryOrder? newestPending;
      for (final order in orders) {
        if (!_knownOrderIds.contains(order.id)) {
          _knownOrderIds.add(order.id);
          if (order.status == OrderStatus.waitingRestaurant) {
            newestPending ??= order;
          }
        }
      }

      if (newestPending != null && mounted) {
        AppServices.sound.playNewOrderAlert();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                'Novo pedido de ${newestPending.customerName} (${newestPending.restaurantName})!',
              ),
              backgroundColor: const Color(0xFF2E7D32),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 4),
              persist: false,
              action: SnackBarAction(
                label: 'Ver pedido',
                textColor: Colors.white,
                onPressed: () {
                  if (mounted) {
                    setState(() => _selectedIndex = 0);
                  }
                },
              ),
            ),
          );
      }
    }, onError: (_) {});
  }

  Future<void> _loadOwnerInfo() async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    setState(() {
      _ownerName = (user.displayName?.trim().isNotEmpty ?? false)
          ? user.displayName!.trim()
          : 'Estabelecimento';
      _ownerEmail = user.email ?? '';
    });

    try {
      final profile = await AppServices.firestore.getUserProfile(user.uid);
      if (!mounted || profile == null) return;
      setState(() {
        if (profile.name.trim().isNotEmpty) {
          _ownerName = profile.name;
        }
        if (profile.email.trim().isNotEmpty) {
          _ownerEmail = profile.email;
        }
        if (profile.photoUrl != null && profile.photoUrl!.trim().isNotEmpty) {
          _ownerPhotoUrl = profile.photoUrl;
        }
        if (profile.pixKey != null && profile.pixKey!.trim().isNotEmpty) {
          _ownerPixKey = profile.pixKey!.trim();
        }
        if (profile.taxId != null && profile.taxId!.trim().isNotEmpty) {
          _ownerTaxId = profile.taxId!.trim();
        }
        if (profile.legalName != null && profile.legalName!.trim().isNotEmpty) {
          _ownerLegalName = profile.legalName!.trim();
        }
        if (profile.taxRegime != null && profile.taxRegime!.trim().isNotEmpty) {
          _ownerTaxRegime = profile.taxRegime!.trim();
        }
        if (profile.stateRegistration != null &&
            profile.stateRegistration!.trim().isNotEmpty) {
          _ownerStateRegistration = profile.stateRegistration!.trim();
        }
      });
    } catch (_) {}
  }

  Future<void> _openFiscalSettings(List<RestaurantModel> stores) async {
    final result = await Navigator.of(context).push<
        ({
          String taxId,
          String legalName,
          String taxRegime,
          String stateRegistration,
        })>(
      MaterialPageRoute(
        builder: (_) => FiscalSettingsPage(
          initialTaxId: _ownerTaxId,
          initialLegalName: _ownerLegalName,
          initialTaxRegime: _ownerTaxRegime,
          initialStateRegistration: _ownerStateRegistration,
          restaurantIds: stores.map((s) => s.id).toList(),
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _ownerTaxId = result.taxId;
        _ownerLegalName = result.legalName;
        _ownerTaxRegime = result.taxRegime;
        _ownerStateRegistration = result.stateRegistration;
      });
    }
  }

  Future<void> _editOwnerPixKey() async {
    final user = AppServices.auth.currentUser;
    if (user == null) return;
    final region = AppServices.region.current;
    final ctrl = TextEditingController(text: _ownerPixKey);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${region.payoutMethodLabel} para repasses'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: region.payoutHint,
            prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Salvar dados'),
          ),
        ],
      ),
    );
    if (saved == null || !mounted) return;
    try {
      await AppServices.firestore.updateUserPixKey(user.uid, saved);
      if (!mounted) return;
      setState(() => _ownerPixKey = saved);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${region.payoutMethodLabel} salvo com sucesso!'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {}
  }

  Future<void> _changeOwnerPhoto() async {
    if (_isUpdatingPhoto) return;
    final user = AppServices.auth.currentUser;
    if (user == null) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return AppLiquidGlassSheet(
          borderRadius: 26,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Foto do perfil',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppPalette.inkOf(sheetContext),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.photo_library_outlined,
                      color: Color(0xFFEA1D2C),
                    ),
                    title: const Text('Escolher da galeria'),
                    onTap: () => Navigator.of(sheetContext).pop('gallery'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.camera_alt_outlined,
                      color: Color(0xFFEA1D2C),
                    ),
                    title: const Text('Tirar foto com a câmera'),
                    onTap: () => Navigator.of(sheetContext).pop('camera'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.link_rounded,
                      color: Color(0xFFEA1D2C),
                    ),
                    title: const Text('Usar link de imagem (URL)'),
                    onTap: () => Navigator.of(sheetContext).pop('url'),
                  ),
                  if (_ownerPhotoUrl != null && _ownerPhotoUrl!.isNotEmpty)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_outline_rounded,
                        color: AppPalette.isDark(sheetContext)
                            ? const Color(0xFFFF6873)
                            : Colors.red.shade700,
                      ),
                      title: Text(
                        'Remover foto atual',
                        style: TextStyle(
                          color: AppPalette.isDark(sheetContext)
                              ? const Color(0xFFFF6873)
                              : Colors.red.shade700,
                        ),
                      ),
                      onTap: () => Navigator.of(sheetContext).pop('remove'),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (!mounted || action == null) return;

    String? nextPhoto;
    if (action == 'remove') {
      nextPhoto = null;
    } else if (action == 'url') {
      final url = await showImageUrlInputDialog(
        context,
        title: 'Link da foto de perfil',
        initialUrl: _ownerPhotoUrl,
      );
      if (!mounted || url == null) return;
      nextPhoto = url;
    } else {
      try {
        final dataUrl = await AppServices.images.pickImageAsDataUrl(
          source: action == 'camera'
              ? AppImageSource.camera
              : AppImageSource.gallery,
          maxWidth: 480,
          maxHeight: 480,
          imageQuality: 78,
          maxChars: 240000,
          storageScope: StorageUploadScope.avatar,
          filePrefix: 'store_owner_avatar',
        );
        if (!mounted || dataUrl == null) return;
        nextPhoto = dataUrl;
      } on ImagePickFailure catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: const Color(0xFFC62828),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }

    setState(() => _isUpdatingPhoto = true);
    try {
      await AppServices.firestore.updateUserPhoto(user.uid, nextPhoto);
      if (!mounted) return;
      setState(() => _ownerPhotoUrl = nextPhoto);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erro ao atualizar foto de perfil.'),
          backgroundColor: Color(0xFFC62828),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdatingPhoto = false);
    }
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
    final isWide = MediaQuery.sizeOf(context).width >= 900;

    final mainContent = Column(
      children: [
        if (_suspendedStores.isNotEmpty) _buildSuspendedStoresBanner(),
        const PlatformAnnouncementsStrip(
          role: 'restaurante',
          padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
        ),
        Expanded(
          child: IndexedStack(
            index: _selectedIndex,
            children: [
              const RestaurantOrdersPage(embedded: true),
              const RestaurantsPortalPage(embedded: true),
              const RestaurantFinancePage(),
              SafeArea(
                top: false,
                child: _buildRestaurantProfileTab(user?.uid),
              ),
            ],
          ),
        ),
      ],
    );

    Widget wrapWithNav(int activeOrdersCount) {
      if (isWide) {
        return Scaffold(
          backgroundColor: AppPalette.canvasOf(context),
          body: Row(
            children: [
              _buildDesktopSidebar(activeOrdersCount),
              Expanded(child: mainContent),
            ],
          ),
        );
      }
      return Scaffold(
        backgroundColor: AppPalette.canvasOf(context),
        extendBody: true,
        body: mainContent,
        bottomNavigationBar: _buildNavBar(activeOrdersCount),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: user == null
          ? wrapWithNav(0)
          : StreamBuilder<List<DeliveryOrder>>(
              stream: AppServices.firestore
                  .streamRestaurantOwnerOrders(user.uid),
              builder: (context, snapshot) {
                final pendingCount = (snapshot.data ?? const [])
                    .where((o) => OrderStatus.isActive(o.status))
                    .length;
                return wrapWithNav(pendingCount);
              },
            ),
    );
  }

  Widget _buildDesktopSidebar(int activeOrdersCount) {
    Widget navItem({
      required int index,
      required IconData icon,
      required String label,
      int badge = 0,
    }) {
      final selected = _selectedIndex == index;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: Material(
          color: selected
              ? AppPalette.crimson.withValues(alpha: 0.22)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _selectedIndex = index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 21,
                    color: selected ? const Color(0xFFFF6B76) : Colors.white60,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: selected ? Colors.white : Colors.white70,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (badge > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppPalette.crimson,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          key: const Key('restaurant_desktop_sidebar'),
          width: 248,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF0F1117).withValues(alpha: 0.92),
                const Color(0xFF171C2A).withValues(alpha: 0.90),
              ],
            ),
            border: Border(
              right: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
                width: 0.9,
              ),
            ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/brand/trazai-icone.png',
                        width: 42,
                        height: 42,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TrazAi Loja',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              'Modo Monitor • Web',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: AppLiquidGlassPill(
                    darkOverlay: true,
                    borderRadius: 10,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    tintColor: const Color(0xFF16A34A).withValues(alpha: 0.20),
                    child: const Row(
                      children: [
                        MotionPulseDot(color: Color(0xFF4ADE80), size: 7),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Recebendo pedidos ao vivo',
                            style: TextStyle(
                              color: Color(0xFF86EFAC),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 16),
            navItem(
              index: 0,
              icon: Icons.monitor_rounded,
              label: 'Monitor de Pedidos',
              badge: activeOrdersCount,
            ),
            if (kIsWeb && _selectedIndex == 0) ...[
              TextButton.icon(
                icon: const Icon(Icons.install_desktop_rounded),
                label: Text(AppServices.i18n.t('kds_install')),
                onPressed: () async {
                  final installed = await installKds().catchError((_) => false);
                  if (mounted && !installed) {
                    ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppServices.i18n.t('kds_install_hint'))));
                  }
                },
              ),
              TextButton.icon(
                icon: const Icon(Icons.fullscreen_rounded),
                label: Text(AppServices.i18n.t('kds_fullscreen')),
                onPressed: () async {
                  try { await toggleFullscreen(); } catch (_) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(AppServices.i18n.t('kds_fullscreen_error'))));
                    }
                  }
                },
              ),
            ],
            navItem(
              index: 1,
              icon: Icons.storefront_rounded,
              label: 'Meus Estabelecimentos',
            ),
            navItem(
              index: 2,
              icon: Icons.bar_chart_rounded,
              label: 'Financeiro',
            ),
            navItem(
              index: 3,
              icon: Icons.tune_rounded,
              label: 'Perfil & Fiscal',
            ),
            const Spacer(),
            const Divider(color: Colors.white12, height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AppAvatar(
                        photoUrl: _ownerPhotoUrl,
                        fallbackIcon: Icons.storefront_rounded,
                        radius: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _ownerName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (_ownerEmail.isNotEmpty)
                              Text(
                                _ownerEmail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _signOut,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Sair da conta'),
                  ),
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

  Widget _buildNavBar(int activeOrdersCount) {
    return AppLiquidGlassNavBar(
      selectedIndex: _selectedIndex,
      onDestinationSelected: (index) =>
          setState(() => _selectedIndex = index),
      destinations: [
        NavigationDestination(
          icon: Badge(
            isLabelVisible: activeOrdersCount > 0,
            label: Text('$activeOrdersCount'),
            backgroundColor: const Color(0xFFEA1D2C),
            child: const Icon(Icons.receipt_long_outlined),
          ),
          selectedIcon: Badge(
            isLabelVisible: activeOrdersCount > 0,
            label: Text('$activeOrdersCount'),
            backgroundColor: const Color(0xFFEA1D2C),
            child: const Icon(Icons.receipt_long_rounded),
          ),
          label: 'Pedidos',
        ),
        const NavigationDestination(
          icon: Icon(Icons.storefront_outlined),
          selectedIcon: Icon(Icons.storefront_rounded),
          label: 'Lojas',
        ),
        const NavigationDestination(
          icon: Icon(Icons.bar_chart_outlined),
          selectedIcon: Icon(Icons.bar_chart_rounded),
          label: 'Financeiro',
        ),
        const NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(Icons.person_rounded),
          label: 'Perfil',
        ),
      ],
    );
  }

  Widget _buildRestaurantProfileTab(String? uid) {
    final border = AppPalette.borderOf(context);
    final divider = Divider(height: 1, color: border);
    final logoutColor = AppPalette.selectedChipOf(
      context,
      light: AppPalette.crimsonDark,
      dark: const Color(0xFFFF858E),
    );
    return Column(
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF0F1117).withValues(alpha: 0.92),
                    const Color(0xFF1B2030).withValues(alpha: 0.90),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
                border: Border(
                  bottom: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 0.9,
                  ),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Perfil do Estabelecimento',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 14),
                      MotionEntrance(
                        offsetY: 12,
                        child: Interactive3DTiltCard(
                          maxTilt: 0.055,
                          borderRadius: 22,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(22),
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF1A1F2E),
                                  Color(0xFF33111B),
                                  AppPalette.crimson,
                                ],
                                stops: [0.0, 0.55, 1.0],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: _changeOwnerPhoto,
                                  child: Stack(
                                    children: [
                                      AppAvatar(
                                        photoUrl: _ownerPhotoUrl,
                                        fallbackIcon: Icons.storefront_rounded,
                                        radius: 30,
                                      ),
                                      Positioned(
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          padding: const EdgeInsets.all(5),
                                          decoration: BoxDecoration(
                                            color: AppPalette.crimson,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.camera_alt_rounded,
                                            size: 13,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _ownerName,
                                        style: const TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                      if (_ownerEmail.isNotEmpty)
                                        Text(
                                          _ownerEmail,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 13,
                                          ),
                                        ),
                                      const SizedBox(height: 6),
                                      AppLiquidGlassPill(
                                        darkOverlay: true,
                                        borderRadius: 10,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 3,
                                        ),
                                        tintColor: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                        child: const Text(
                                          'Conta Estabelecimento',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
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
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
          if (uid != null)
            StreamBuilder<List<RestaurantModel>>(
              stream: AppServices.firestore.streamOwnerRestaurants(uid),
              builder: (context, snapshot) {
                final stores = snapshot.data ?? const [];
                return AppLiquidGlassSurface(
                  borderRadius: 18,
                  child: Card(
                    color: AppPalette.surfaceOf(context),
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.storefront_outlined),
                        title: Text(
                          'Estabelecimentos cadastrados (${stores.length})',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => setState(() => _selectedIndex = 1),
                      ),
                      divider,
                      ListTile(
                        leading: const Icon(Icons.add_business_outlined),
                        title: const Text('Cadastrar novo estabelecimento'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const RestaurantFormPage(),
                            ),
                          );
                        },
                      ),
                      if (stores.isNotEmpty) ...[
                        divider,
                        ListTile(
                          leading: const Icon(Icons.restaurant_menu_rounded),
                          title: Text('Catálogo de ${stores.first.name}'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    RestaurantMenuPage(restaurant: stores.first),
                              ),
                            );
                          },
                        ),
                      ],
                      divider,
                      RegionSettingsTile(
                        userRole: 'restaurante',
                        onRegionChanged: (_) => setState(() {}),
                      ),
                      divider,
                      ListTile(
                        key: const Key('restaurant_fiscal_settings_tile'),
                        leading: Icon(
                          Icons.account_balance_rounded,
                          color: _ownerTaxId.isNotEmpty
                              ? AppPalette.emerald
                              : const Color(0xFFD97706),
                        ),
                        title: Text(
                          'Configurações fiscais (${AppServices.region.current.taxIdLabel})',
                        ),
                        subtitle: Text(
                          _ownerTaxId.isNotEmpty
                              ? '${AppServices.region.current.taxIdLabel}: $_ownerTaxId${_ownerTaxRegime.isNotEmpty ? ' • $_ownerTaxRegime' : ''}'
                              : 'Toque para cadastrar ${AppServices.region.current.taxIdLabel} e dados fiscais',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openFiscalSettings(stores),
                      ),
                      divider,
                      ListTile(
                        leading: const Icon(
                          Icons.account_balance_wallet_rounded,
                          color: AppPalette.emerald,
                        ),
                        title: Text(
                          '${AppServices.region.current.payoutMethodLabel} para repasses',
                        ),
                        subtitle: Text(
                          _ownerPixKey.isNotEmpty
                              ? _ownerPixKey
                              : 'Toque para cadastrar ${AppServices.region.current.payoutMethodLabel}',
                        ),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: _editOwnerPixKey,
                      ),
                      divider,
                      ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: const Text('Pedidos recebidos'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => setState(() => _selectedIndex = 0),
                      ),
                      divider,
                      Material(
                        type: MaterialType.transparency,
                        child: SwitchListTile(
                          secondary: Icon(
                            AppServices.sound.enabled
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_off_outlined,
                          ),
                          title: const Text('Som de novos pedidos'),
                          subtitle: Text(
                            AppServices.sound.enabled
                                ? 'Toca campainha ao chegar pedido'
                                : 'Alertas sonoros silenciados',
                          ),
                          value: AppServices.sound.enabled,
                          activeTrackColor: const Color(0xFFEA1D2C),
                          onChanged: (value) {
                            setState(() => AppServices.sound.enabled = value);
                          },
                        ),
                      ),
                      divider,
                      ListTile(
                        key: const Key('test_order_sound_button'),
                        leading: const Icon(Icons.volume_up_outlined),
                        title: const Text('Testar som de notificação'),
                        trailing: const Icon(Icons.play_arrow_rounded),
                        onTap: () {
                          AppServices.sound.playNewOrderAlert(force: true);
                        },
                      ),
                      divider,
                      ListTile(
                        leading: Icon(Icons.logout_rounded, color: logoutColor),
                        title: Text(
                          'Sair da conta',
                          style: TextStyle(
                            color: logoutColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onTap: _signOut,
                      ),
                    ],
                  ),
                  ),
                );
              },
            ),
            if (uid != null) ...[
              const SizedBox(height: 14),
              StreamBuilder<List<PayoutModel>>(
                stream: AppServices.firestore.streamUserPayouts(uid),
                builder: (context, pSnap) {
                  final payouts = (pSnap.data ?? const <PayoutModel>[])
                      .where((p) => p.countryCode == AppServices.region.code)
                      .toList();
                  final ink = AppPalette.inkOf(context);
                  return AppLiquidGlassSurface(
                    borderRadius: 18,
                    child: Card(
                      color: AppPalette.surfaceOf(context),
                      margin: EdgeInsets.zero,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.account_balance_wallet_rounded,
                                  color: AppPalette.emerald,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  AppServices.region.current.payoutSectionTitle,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: ink,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (payouts.isEmpty)
                              Text(
                                'Os repasses lançados pelo TrazAi Gestor aparecerão aqui em tempo real.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppPalette.mutedOf(context),
                                ),
                              )
                            else
                              ...payouts.take(6).map(
                                (p) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    p.periodLabel.isNotEmpty
                                        ? p.periodLabel
                                        : 'Repasse TrazAi',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: ink,
                                    ),
                                  ),
                                  subtitle: Text(
                                    AppServices.i18n.t(p.status == 'duplicado'
                                              ? 'payout_duplicate'
                                              : p.isPaid ? 'payout_paid' : 'payout_pending'),
                                    style: TextStyle(
                                      color: p.isPaid
                                          ? AppPalette.selectedChipOf(
                                              context,
                                              light: const Color(0xFF116B3A),
                                              dark: const Color(0xFF86EFAC),
                                            )
                                          : AppPalette.selectedChipOf(
                                              context,
                                              light: const Color(0xFF92400E),
                                              dark: const Color(0xFFFBBF24),
                                            ),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  trailing: Text(
                                    AppServices.region.formatPrice(p.amount),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
            ],
          ),
        ),
      ],
    );
  }
}

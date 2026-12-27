import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../services/store_clock.dart';

String catalogSearchKey(String text) => text
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[áàãâä]'), 'a')
    .replaceAll(RegExp(r'[éèêë]'), 'e')
    .replaceAll(RegExp(r'[íìîï]'), 'i')
    .replaceAll(RegExp(r'[óòõôö]'), 'o')
    .replaceAll(RegExp(r'[úùûü]'), 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '');

class CategoryStyle {
  const CategoryStyle({
    required this.label,
    required this.icon,
    required this.backgroundColor,
    required this.accentColor,
  });

  final String label;
  final IconData icon;
  final Color backgroundColor;
  final Color accentColor;
}

class AppCategories {
  AppCategories._();

  static const List<CategoryStyle> allWithTodos = [
    CategoryStyle(
      label: 'Todos',
      icon: Icons.grid_view_rounded,
      backgroundColor: Color(0xFFFFEBEE),
      accentColor: Color(0xFFEA1D2C),
    ),
    ...selectable,
  ];

  static const List<CategoryStyle> selectable = [
    CategoryStyle(
      label: 'Mercado',
      icon: Icons.shopping_cart_rounded,
      backgroundColor: Color(0xFFE8F5E9),
      accentColor: Color(0xFF2E7D32),
    ),
    CategoryStyle(
      label: 'Farmácia',
      icon: Icons.local_pharmacy_rounded,
      backgroundColor: Color(0xFFE3F2FD),
      accentColor: Color(0xFF1565C0),
    ),
    CategoryStyle(
      label: 'Bebidas',
      icon: Icons.local_drink_rounded,
      backgroundColor: Color(0xFFE0F7FA),
      accentColor: Color(0xFF00838F),
    ),
    CategoryStyle(
      label: 'Alimentação',
      icon: Icons.lunch_dining_rounded,
      backgroundColor: Color(0xFFFFF3E0),
      accentColor: Color(0xFFE65100),
    ),
    CategoryStyle(
      label: 'Pet Shop',
      icon: Icons.pets_rounded,
      backgroundColor: Color(0xFFF3E5F5),
      accentColor: Color(0xFF7B1FA2),
    ),
    CategoryStyle(
      label: 'Conveniência',
      icon: Icons.local_convenience_store_rounded,
      backgroundColor: Color(0xFFFCE4EC),
      accentColor: Color(0xFFC2185B),
    ),
    CategoryStyle(
      label: 'Eletrônicos',
      icon: Icons.devices_rounded,
      backgroundColor: Color(0xFFEDE7F6),
      accentColor: Color(0xFF4527A0),
    ),
    CategoryStyle(
      label: 'Outros',
      icon: Icons.category_rounded,
      backgroundColor: Color(0xFFF1F5F9),
      accentColor: Color(0xFF475569),
    ),
  ];

  static const List<CategoryStyle> _legacyCategories = [
    CategoryStyle(
      label: 'Lanches',
      icon: Icons.lunch_dining_rounded,
      backgroundColor: Color(0xFFFFF3E0),
      accentColor: Color(0xFFE65100),
    ),
    CategoryStyle(
      label: 'Pizza',
      icon: Icons.local_pizza_rounded,
      backgroundColor: Color(0xFFFCE4EC),
      accentColor: Color(0xFFC2185B),
    ),
    CategoryStyle(
      label: 'Japonesa',
      icon: Icons.ramen_dining_rounded,
      backgroundColor: Color(0xFFE8F5E9),
      accentColor: Color(0xFF2E7D32),
    ),
    CategoryStyle(
      label: 'Brasileira',
      icon: Icons.rice_bowl_rounded,
      backgroundColor: Color(0xFFE3F2FD),
      accentColor: Color(0xFF1565C0),
    ),
    CategoryStyle(
      label: 'Doces',
      icon: Icons.icecream_rounded,
      backgroundColor: Color(0xFFF3E5F5),
      accentColor: Color(0xFF7B1FA2),
    ),
  ];

  static CategoryStyle styleFor(String category) {
    for (final item in selectable) {
      if (item.label == category) return item;
    }
    for (final item in _legacyCategories) {
      if (item.label == category) return item;
    }
    return selectable.first;
  }
}

class DaySchedule {
  const DaySchedule({
    this.enabled = true,
    this.open = '08:00',
    this.close = '22:00',
  });

  final bool enabled;
  final String open;
  final String close;

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'open': open,
        'close': close,
      };

  factory DaySchedule.fromMap(Map<String, dynamic> data) {
    // Um dia inválido não deve interromper o catálogo de todas as lojas.
    if ((data['enabled'] != null && data['enabled'] is! bool) ||
        (data['open'] != null && data['open'] is! String) ||
        (data['close'] != null && data['close'] is! String)) {
      return const DaySchedule(enabled: false);
    }
    return DaySchedule(
      enabled: data['enabled'] as bool? ?? true,
      open: (data['open'] as String?)?.trim().isNotEmpty == true
          ? (data['open'] as String).trim()
          : '08:00',
      close: (data['close'] as String?)?.trim().isNotEmpty == true
          ? (data['close'] as String).trim()
          : '22:00',
    );
  }

  static const List<(String key, String label)> weekDays = [
    ('mon', 'Seg'),
    ('tue', 'Ter'),
    ('wed', 'Qua'),
    ('thu', 'Qui'),
    ('fri', 'Sex'),
    ('sat', 'Sáb'),
    ('sun', 'Dom'),
  ];

  static String keyForWeekday(int weekday) {
    switch (weekday) {
      case DateTime.monday:
        return 'mon';
      case DateTime.tuesday:
        return 'tue';
      case DateTime.wednesday:
        return 'wed';
      case DateTime.thursday:
        return 'thu';
      case DateTime.friday:
        return 'fri';
      case DateTime.saturday:
        return 'sat';
      case DateTime.sunday:
      default:
        return 'sun';
    }
  }

  static Map<String, DaySchedule> defaultWeek() => {
        for (final d in weekDays) d.$1: const DaySchedule(),
      };
}

class RestaurantModel {
  const RestaurantModel({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.category,
    required this.description,
    required this.address,
    required this.deliveryTime,
    required this.deliveryFee,
    required this.distance,
    required this.promoTag,
    required this.rating,
    this.logoUrl,
    this.latitude,
    this.longitude,
    this.isOpen = true,
    this.openingHours = '08:00 - 22:00',
    this.autoScheduleEnabled = false,
    this.weeklySchedule = const {},
    this.cashbackPercent = 0.0,
    this.countryCode = 'BR',
    this.taxId,
    this.legalName,
    this.taxRegime,
    this.stateRegistration,
    this.approvalStatus = 'aprovado',
    this.approvalReason,
    this.createdAt,
    this.isCustom = true,
  });

  final String id;
  final String ownerId;
  final String name;
  final String category;
  final String description;
  final String address;
  final String deliveryTime;
  final double deliveryFee;
  final String distance;
  final String promoTag;
  final double rating;
  final String? logoUrl;
  final double? latitude;
  final double? longitude;
  final bool isOpen;
  final String openingHours;
  final bool autoScheduleEnabled;
  final Map<String, DaySchedule> weeklySchedule;
  final double cashbackPercent;
  final String countryCode;
  final String? taxId;
  final String? legalName;
  final String? taxRegime;
  final String? stateRegistration;
  final String approvalStatus;
  final String? approvalReason;
  final DateTime? createdAt;
  final bool isCustom;

  bool get isApproved => approvalStatus == 'aprovado';
  bool get isSuspended => approvalStatus == 'suspenso';
  bool get isPendingApproval => approvalStatus == 'pendente';
  bool get hasCashback => cashbackPercent > 0;

  bool get usesSchedule => autoScheduleEnabled && weeklySchedule.isNotEmpty;
  bool get withinOpeningHours => _withinOpeningHours(null);

  DateTime localTime([DateTime? instant]) => StoreClock.localTime(
        countryCode: countryCode,
        latitude: latitude,
        longitude: longitude,
        instant: instant,
      );

  /// Sem argumento, usa o relógio da loja. Uma referência UTC representa
  /// um instante absoluto. Uma hora local explícita já é a hora da loja.
  bool effectiveIsOpen([DateTime? now]) =>
      isApproved && isOpen && _withinOpeningHours(now);

  bool _withinOpeningHours(DateTime? now) {
    if (!usesSchedule) return true;
    final ref = now != null && !now.isUtc ? now : localTime(now);
    final currentMins = ref.hour * 60 + ref.minute;
    bool covers(int weekday, {required bool previousDay}) {
      final slot = weeklySchedule[DaySchedule.keyForWeekday(weekday)];
      if (slot == null || !slot.enabled) return false;
      final open = _parseMinutes(slot.open);
      final close = _parseMinutes(slot.close);
      if (open == null || close == null) return false;
      if (previousDay) return close < open && currentMins < close;
      return currentMins >= open && (close < open || currentMins < close);
    }

    // Segunda às 01h pode ainda fazer parte do turno de domingo.
    final previous = ref.weekday == DateTime.monday ? DateTime.sunday : ref.weekday - 1;
    return covers(ref.weekday, previousDay: false) ||
        covers(previous, previousDay: true);
  }

  static int? _parseMinutes(String hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final min = int.tryParse(m.group(2)!);
    if (h == null || min == null || h > 23 || min > 59) return null;
    return h * 60 + min;
  }

  IconData get icon => AppCategories.styleFor(category).icon;
  Color get brandColor => AppCategories.styleFor(category).accentColor;

  factory RestaurantModel.fromMap(String id, Map<String, dynamic> data) {
    final createdAtRaw = data['createdAt'];
    final rawSchedule = data['weeklySchedule'];
    final parsedSchedule = <String, DaySchedule>{};
    if (rawSchedule is Map) {
      rawSchedule.forEach((key, value) {
        if (key is String && value is Map) {
          parsedSchedule[key] = DaySchedule.fromMap(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }
    return RestaurantModel(
      id: id,
      ownerId: data['ownerId'] as String? ?? '',
      name: data['name'] as String? ?? '',
      category: data['category'] as String? ?? 'Mercado',
      description: data['description'] as String? ?? '',
      address: data['address'] as String? ?? '',
      deliveryTime: data['deliveryTime'] as String? ?? '25-35 min',
      deliveryFee: (data['deliveryFee'] as num?)?.toDouble() ?? 0.0,
      distance: data['distance'] as String? ?? '1,0 km',
      promoTag: data['promoTag'] as String? ?? 'Novo no app',
      rating: (data['rating'] as num?)?.toDouble() ?? 5.0,
      logoUrl: data['logoUrl'] as String?,
      latitude: (data['latitude'] as num?)?.toDouble(),
      longitude: (data['longitude'] as num?)?.toDouble(),
      isOpen: data['isOpen'] as bool? ?? true,
      openingHours:
          (data['openingHours'] as String?)?.trim().isNotEmpty == true
              ? (data['openingHours'] as String).trim()
              : '08:00 - 22:00',
      autoScheduleEnabled: data['autoScheduleEnabled'] as bool? ?? false,
      weeklySchedule: parsedSchedule,
      cashbackPercent:
          ((data['cashbackPercent'] as num?)?.toDouble() ?? 0.0)
              .clamp(0.0, 30.0),
      countryCode:
          (data['countryCode'] as String?)?.trim().toUpperCase() == 'PT'
              ? 'PT'
              : 'BR',
      taxId: data['taxId'] as String?,
      legalName: data['legalName'] as String?,
      taxRegime: data['taxRegime'] as String?,
      stateRegistration: data['stateRegistration'] as String?,
      approvalStatus: data['approvalStatus'] as String? ?? 'aprovado',
      approvalReason: data['approvalReason'] as String?,
      createdAt:
          createdAtRaw is Timestamp ? createdAtRaw.toDate() : DateTime.now(),
      isCustom: true,
    );
  }
}

class DishOption {
  const DishOption({
    required this.name,
    this.extraPrice = 0.0,
  });

  final String name;
  final double extraPrice;

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'extraPrice': extraPrice,
      };

  factory DishOption.fromMap(Map<String, dynamic> data) {
    return DishOption(
      name: (data['name'] as String?)?.trim() ?? '',
      extraPrice: (data['extraPrice'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class DishOptionGroup {
  const DishOptionGroup({
    required this.name,
    this.minSelect = 0,
    this.maxSelect = 1,
    this.items = const [],
  });

  final String name;
  final int minSelect;
  final int maxSelect;
  final List<DishOption> items;

  bool get isRequired => minSelect > 0;

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'minSelect': minSelect,
        'maxSelect': maxSelect < minSelect ? minSelect : maxSelect,
        'items': items.map((i) => i.toMap()).toList(),
      };

  factory DishOptionGroup.fromMap(Map<String, dynamic> data) {
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => DishOption.fromMap(Map<String, dynamic>.from(e)))
        .where((i) => i.name.isNotEmpty)
        .toList();
    final minSel = ((data['minSelect'] as num?)?.toInt() ?? 0).clamp(0, 20);
    final maxSel =
        ((data['maxSelect'] as num?)?.toInt() ?? 1).clamp(minSel == 0 ? 1 : minSel, 20);
    return DishOptionGroup(
      name: (data['name'] as String?)?.trim() ?? '',
      minSelect: minSel,
      maxSelect: maxSel,
      items: items,
    );
  }
}

class DishModel {
  const DishModel({
    required this.id,
    required this.ownerId,
    required this.restaurantId,
    required this.restaurantName,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.prepTime,
    required this.rating,
    this.originalPrice,
    this.isFlashDeal = false,
    this.imageUrl,
    this.available = true,
    this.options = const [],
    this.optionGroups = const [],
    this.stockQuantity,
    this.saleWindow,
    this.createdAt,
    this.isCustom = true,
  });

  final String id;
  final String ownerId;
  final String restaurantId;
  final String restaurantName;
  final String name;
  final String description;
  final String category;
  final double price;
  final double? originalPrice;
  final bool isFlashDeal;
  final String prepTime;
  final double rating;
  final String? imageUrl;
  final bool available;
  final List<DishOption> options;
  final List<DishOptionGroup> optionGroups;
  final int? stockQuantity;
  final String? saleWindow;

  bool isOnMenu(RestaurantModel store, [DateTime? instant]) {
    if (!isInStock || !store.effectiveIsOpen(instant)) return false;
    final window = saleWindow;
    if (window == null || window.isEmpty) return true;
    final parts = window.split('-');
    if (parts.length != 2) return false;
    final start = RestaurantModel._parseMinutes(parts.first);
    final end = RestaurantModel._parseMinutes(parts.last);
    if (start == null || end == null || start == end) return false;
    final local = store.localTime(instant);
    final now = local.hour * 60 + local.minute;
    return start < end ? now >= start && now < end : now >= start || now < end;
  }

  final DateTime? createdAt;
  final bool isCustom;

  bool get isInStock => available && (stockQuantity == null || stockQuantity! > 0);
  String get menuSection {
    final text = catalogSearchKey('$name $category');
    if (RegExp(r'combo|kit |menu ').hasMatch(text)) return 'menu_combos';
    if (RegExp(r'sobremesa|doce|bolo|pudim|sorvete|gelado|acai|brigadeiro').hasMatch(text)) {
      return 'menu_desserts';
    }
    if (RegExp(r'bebida|agua|cafe|suco|refrigerante|cerveja|vinho|sumo|cola').hasMatch(text)) {
      return 'menu_drinks';
    }
    return category == 'Alimentação' ? 'menu_dishes' : 'menu_products';
  }

  bool get hasPromo =>
      originalPrice != null && originalPrice! > price + 0.01 && price > 0;
  int get discountPercent =>
      hasPromo ? (((1 - (price / originalPrice!)) * 100).round().clamp(1, 95)) : 0;
  bool get hasRequiredOptionGroups =>
      optionGroups.any((g) => g.isRequired && g.items.isNotEmpty);

  IconData get icon => AppCategories.styleFor(category).icon;
  Color get accentColor => AppCategories.styleFor(category).accentColor;

  factory DishModel.fromMap(String id, Map<String, dynamic> data) {
    final createdAtRaw = data['createdAt'];
    final rawOptions = data['options'] as List<dynamic>? ?? const [];
    final parsedOptions = rawOptions
        .whereType<Map>()
        .map((e) => DishOption.fromMap(Map<String, dynamic>.from(e)))
        .where((o) => o.name.isNotEmpty)
        .toList();
    final rawGroups = data['optionGroups'] as List<dynamic>? ?? const [];
    final parsedGroups = rawGroups
        .whereType<Map>()
        .map((e) => DishOptionGroup.fromMap(Map<String, dynamic>.from(e)))
        .where((g) => g.name.isNotEmpty && g.items.isNotEmpty)
        .toList();
    final rawStock = data['stockQuantity'];
    final parsedStock = rawStock is num ? rawStock.toInt() : null;

    return DishModel(
      id: id,
      ownerId: data['ownerId'] as String? ?? '',
      restaurantId: data['restaurantId'] as String? ?? '',
      restaurantName: data['restaurantName'] as String? ?? '',
      name: data['name'] as String? ?? '',
      description: data['description'] as String? ?? '',
      category: data['category'] as String? ?? 'Mercado',
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
      originalPrice: (data['originalPrice'] as num?)?.toDouble(),
      isFlashDeal: data['isFlashDeal'] as bool? ?? false,
      prepTime: data['prepTime'] as String? ?? '20-30 min',
      rating: (data['rating'] as num?)?.toDouble() ?? 5.0,
      imageUrl: data['imageUrl'] as String?,
      available: data['available'] as bool? ?? true,
      options: parsedOptions,
      optionGroups: parsedGroups,
      stockQuantity: parsedStock,
      saleWindow: data['saleWindow'] as String?,
      createdAt:
          createdAtRaw is Timestamp ? createdAtRaw.toDate() : DateTime.now(),
      isCustom: true,
    );
  }
}

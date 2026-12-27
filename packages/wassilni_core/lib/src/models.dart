// Data models shared by all Wassilni apps. Field names follow the database.

import 'i18n.dart';
import 'labels.dart';
import 'theme.dart';

DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();
double _d(dynamic v) => v == null ? 0 : (v as num).toDouble();
double? _dn(dynamic v) => v == null ? null : (v as num).toDouble();

/// The text in the app's language: Hebrew / English when the admin wrote one, else Arabic.
String? _inLang(String? ar, String? he, String? en) {
  final t = switch (AppLang.current.value) { 'he' => he, 'en' => en, _ => null };
  return (t != null && t.trim().isNotEmpty) ? t : ar;
}

String? _blank(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

enum UserRole { admin, staff, customer, storeOwner, courier }

UserRole roleFromDb(String? r) => switch (r) {
      'admin' => UserRole.admin,
      'staff' => UserRole.staff,
      'store_owner' => UserRole.storeOwner,
      'courier' => UserRole.courier,
      _ => UserRole.customer,
    };

String roleToDb(UserRole r) => switch (r) {
      UserRole.admin => 'admin',
      UserRole.staff => 'staff',
      UserRole.storeOwner => 'store_owner',
      UserRole.courier => 'courier',
      UserRole.customer => 'customer',
    };

/// Admin sections an employee can be given.
const staffPermissions = <String, String>{
  'orders': 'الطلبات والتنبيهات',
  'stores': 'المتاجر والمنتجات',
  'couriers': 'الكباتن',
  'offers': 'العروض والإعلانات',
  'complaints': 'الشكاوى والدعم',
  'finance': 'الميزانيات والتسويات',
  'settings': 'الإعدادات وأسعار التوصيل',
};

class AppUser {
  final String id;
  final String name;
  final String phone;
  final UserRole role;
  final List<String> permissions; // staff only
  final String? avatarUrl; // own profile photo
  final String? email;
  final bool notifyOffers; // offers and discounts notifications
  const AppUser(
      {required this.id,
      required this.name,
      required this.phone,
      required this.role,
      this.permissions = const [],
      this.avatarUrl,
      this.email,
      this.notifyOffers = true});
  AppUser copyWith(
          {String? name,
          String? phone,
          String? avatarUrl,
          bool clearAvatar = false,
          String? email,
          bool clearEmail = false,
          bool? notifyOffers}) =>
      AppUser(
          id: id,
          name: name ?? this.name,
          phone: phone ?? this.phone,
          role: role,
          permissions: permissions,
          avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
          email: clearEmail ? null : (email ?? this.email),
          notifyOffers: notifyOffers ?? this.notifyOffers);

  /// Admin team = manager + employees.
  bool get isAdminTeam => role == UserRole.admin || role == UserRole.staff;
  bool get isManager => role == UserRole.admin;
  bool can(String perm) => role == UserRole.admin || (role == UserRole.staff && permissions.contains(perm));
}

class Area {
  final String id;
  final String name;
  final String code;
  final bool isActive;
  final int sortOrder;
  final double? centerLat;
  final double? centerLng;
  const Area(
      {required this.id,
      required this.name,
      required this.code,
      this.isActive = true,
      this.sortOrder = 0,
      this.centerLat,
      this.centerLng});
  factory Area.fromJson(Map<String, dynamic> j) => Area(
      id: j['id'],
      name: j['name'],
      code: j['code'],
      isActive: j['is_active'] ?? true,
      sortOrder: j['sort_order'] ?? 0,
      centerLat: _dn(j['center_lat']),
      centerLng: _dn(j['center_lng']));
  Area copyWith({String? name, String? code, bool? isActive}) => Area(
      id: id,
      name: name ?? this.name,
      code: code ?? this.code,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder,
      centerLat: centerLat,
      centerLng: centerLng);
}

class DeliveryFee {
  final String id;
  final String fromAreaId;
  final String toAreaId;
  final String vehicleType; // motorcycle | car
  final double fee;
  final bool isActive;
  const DeliveryFee(
      {required this.id,
      required this.fromAreaId,
      required this.toAreaId,
      required this.vehicleType,
      required this.fee,
      this.isActive = true});
  factory DeliveryFee.fromJson(Map<String, dynamic> j) => DeliveryFee(
      id: j['id'],
      fromAreaId: j['from_area_id'],
      toAreaId: j['to_area_id'],
      vehicleType: j['vehicle_type'],
      fee: _d(j['fee']),
      isActive: j['is_active'] ?? true);
  DeliveryFee copyWith({double? fee, bool? isActive}) => DeliveryFee(
      id: id,
      fromAreaId: fromAreaId,
      toAreaId: toAreaId,
      vehicleType: vehicleType,
      fee: fee ?? this.fee,
      isActive: isActive ?? this.isActive);
}

/// A browse section. [group] is 'food' («مطاعم») or 'shops' («متاجر»).
class StoreCategory {
  final String id;
  final String slug;
  final String name; // Arabic
  final String? nameHe;
  final String? nameEn;
  final String? icon; // a name from L.icons
  final String? imageUrl; // photo on the home tile (icon is the fallback)
  final String group;
  final int sortOrder;
  final bool isActive;
  const StoreCategory({
    required this.id,
    required this.slug,
    required this.name,
    this.nameHe,
    this.nameEn,
    this.icon,
    this.imageUrl,
    this.group = 'food',
    this.sortOrder = 0,
    this.isActive = true,
  });
  factory StoreCategory.fromJson(Map<String, dynamic> j) => StoreCategory(
        id: j['id'],
        slug: j['slug'],
        name: j['name'],
        nameHe: j['name_he'],
        nameEn: j['name_en'],
        icon: j['icon'],
        imageUrl: j['image_url'],
        group: j['group_key'] ?? 'food',
        sortOrder: j['sort_order'] ?? 0,
        isActive: j['is_active'] ?? true,
      );
  /// The name in the app's language (customer screens).
  String get label => _inLang(name, nameHe, nameEn)!;
  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'name_he': _blank(nameHe),
        'name_en': _blank(nameEn),
        'icon': icon,
        'image_url': imageUrl,
        'group_key': group,
        'sort_order': sortOrder,
        'is_active': isActive,
      };
  StoreCategory copyWith(
          {String? name,
          String? nameHe, // '' clears (same for nameEn)
          String? nameEn,
          String? icon,
          String? imageUrl,
          bool clearImage = false,
          String? group,
          int? sortOrder,
          bool? isActive}) =>
      StoreCategory(
        id: id,
        slug: slug,
        name: name ?? this.name,
        nameHe: _blank(nameHe ?? this.nameHe),
        nameEn: _blank(nameEn ?? this.nameEn),
        icon: icon ?? this.icon,
        imageUrl: clearImage ? null : (imageUrl ?? this.imageUrl),
        group: group ?? this.group,
        sortOrder: sortOrder ?? this.sortOrder,
        isActive: isActive ?? this.isActive,
      );
}

class Store {
  final String id;
  final String name;
  final String? description;
  final String? categoryId; // main category
  final String? categorySlug;
  final List<String> extraCategoryIds; // also listed in these sections
  final bool isComingSoon; // «قريبًا»: listed, not orderable yet
  final String areaId;
  final List<String> servedAreaIds;
  final bool isOpen;
  final bool isFeatured;
  final bool isApproved;
  final bool isSuspended;
  final bool pickupEnabled;
  final bool scheduledOrdersEnabled;
  final int avgPrepMinutes;
  final double rating;
  final int ratingCount;
  final int completedOrders;
  final DateTime createdAt;
  final String? logoUrl;
  final String? coverUrl; // wide photo at the top of the store page
  final bool hoursEnabled; // opens and closes by itself on its weekly hours
  final DateTime? busyUntil; // «مشغول» until then (not taking orders)
  final DateTime? opensAt; // closed now; opens by itself then (from the store's hours)
  final DateTime? closesAt; // open now; closes by itself then (null: no hours, or open all day)
  // admin-only
  final String? phone;
  final String? addressText;
  final String? ownerId;
  final double? commissionPct;
  final double? lat;
  final double? lng;

  const Store({
    required this.id,
    required this.name,
    this.description,
    this.categoryId,
    this.categorySlug,
    this.extraCategoryIds = const [],
    this.isComingSoon = false,
    required this.areaId,
    this.servedAreaIds = const [],
    this.isOpen = false,
    this.isFeatured = false,
    this.isApproved = true,
    this.isSuspended = false,
    this.pickupEnabled = true,
    this.scheduledOrdersEnabled = false,
    this.avgPrepMinutes = 20,
    this.rating = 0,
    this.ratingCount = 0,
    this.completedOrders = 0,
    required this.createdAt,
    this.logoUrl,
    this.coverUrl,
    this.hoursEnabled = false,
    this.busyUntil,
    this.opensAt,
    this.closesAt,
    this.phone,
    this.addressText,
    this.ownerId,
    this.commissionPct,
    this.lat,
    this.lng,
  });

  bool get isBusy => busyUntil != null && busyUntil!.isAfter(DateTime.now());
  String get statusLabel => isOpen ? tr('مفتوح') : (isBusy ? tr('مشغول') : tr('مغلق'));
  /// open | busy | closed
  String get status => isBusy ? 'busy' : (isOpen ? 'open' : 'closed');

  /// When a closed or busy store takes orders again, for customers. Null if unknown.
  String? get reopenText {
    if (isBusy) return tr('المتجر مشغول حاليًا، وبيرجع يستقبل طلبات الساعة {0}.', [L.time(busyUntil!)]);
    final t = opensAt;
    if (isOpen || t == null) return null;
    final now = DateTime.now();
    final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final day = switch (days) { 0 => tr('اليوم'), 1 => tr('بكرا'), _ => L.date(t) };
    return tr('المتجر مغلق حاليًا، وبيفتح {0} الساعة {1}.', [day, L.time(t)]);
  }

  /// Closes within the hour (store card shows «يغلق قريبًا»).
  bool get closingSoon => isOpen && closesAt != null && closesAt!.difference(DateTime.now()).inMinutes <= 60;

  /// Short line for store cards: «مفتوح حتى 22:00», «يغلق قريبًا الساعة 15:00»,
  /// «مشغول حتى 14:30», «مغلق · بيفتح بكرا 09:00».
  ({String label, String? detail, String status}) get hoursLine {
    if (isComingSoon) return (label: tr('قريبًا'), detail: null, status: 'soon');
    if (isBusy) return (label: tr('مشغول'), detail: tr('حتى {0}', [L.time(busyUntil!)]), status: 'busy');
    if (isOpen) {
      if (closingSoon) return (label: tr('يغلق قريبًا'), detail: tr('الساعة {0}', [L.time(closesAt!)]), status: 'soon');
      return (label: tr('مفتوح'), detail: closesAt == null ? null : tr('حتى {0}', [L.time(closesAt!)]), status: 'open');
    }
    final t = opensAt;
    if (t == null) return (label: tr('مغلق'), detail: null, status: 'closed');
    final now = DateTime.now();
    final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final day = switch (days) { 0 => '', 1 => tr('بكرا '), _ => '${L.date(t)} ' };
    return (label: tr('مغلق'), detail: tr('بيفتح {0}{1}', [day, L.time(t)]), status: 'closed');
  }

  bool get isNew => isNewWithin(30);
  bool isNewWithin(int days) => DateTime.now().difference(createdAt).inDays <= days;
  List<String> get categoryIds => [if (categoryId != null) categoryId!, ...extraCategoryIds.where((c) => c != categoryId)];
  bool inCategory(String id) => categoryIds.contains(id);
  bool serves(String areaId) => areaId == this.areaId || servedAreaIds.contains(areaId);

  factory Store.fromJson(Map<String, dynamic> j) => Store(
        id: j['id'],
        name: j['name'],
        description: j['description'],
        categoryId: j['category_id'],
        categorySlug: j['category_slug'],
        extraCategoryIds: [
          for (final c in ((j['category_ids'] as List?) ?? const []).cast<String>())
            if (c != j['category_id']) c
        ],
        isComingSoon: j['is_coming_soon'] ?? false,
        areaId: j['area_id'],
        servedAreaIds: ((j['served_area_ids'] as List?) ?? const []).cast<String>(),
        isOpen: j['is_open'] ?? false,
        isFeatured: j['is_featured'] ?? false,
        isApproved: j['is_approved'] ?? true,
        isSuspended: j['is_suspended'] ?? false,
        pickupEnabled: j['pickup_enabled'] ?? true,
        scheduledOrdersEnabled: j['scheduled_orders_enabled'] ?? false,
        avgPrepMinutes: j['avg_prep_minutes'] ?? 20,
        rating: _d(j['rating_avg']),
        ratingCount: j['rating_count'] ?? 0,
        completedOrders: j['completed_orders'] ?? 0,
        createdAt: _dt(j['created_at']) ?? DateTime.now(),
        logoUrl: j['logo_url'],
        coverUrl: j['cover_url'],
        hoursEnabled: j['hours_enabled'] ?? false,
        busyUntil: _dt(j['busy_until']),
        opensAt: _dt(j['opens_at'] ?? j['closed_until']),
        closesAt: _dt(j['closes_at']),
        phone: j['phone'],
        addressText: j['address_text'],
        ownerId: j['owner_id'],
        commissionPct: _dn(j['commission_pct']),
        lat: _dn(j['latitude']),
        lng: _dn(j['longitude']),
      );

  Store copyWith({
    String? name,
    String? description,
    String? categoryId,
    String? categorySlug,
    List<String>? extraCategoryIds,
    bool? isComingSoon,
    String? areaId,
    List<String>? servedAreaIds,
    bool? isOpen,
    bool? isFeatured,
    bool? isApproved,
    bool? isSuspended,
    bool? pickupEnabled,
    bool? scheduledOrdersEnabled,
    int? avgPrepMinutes,
    String? phone,
    String? addressText,
    double? commissionPct,
    bool clearCommission = false,
    int? completedOrders,
    DateTime? busyUntil,
    DateTime? opensAt,
    DateTime? closesAt,
    bool clearStatus = false,
    String? logoUrl,
    bool clearLogo = false,
    String? coverUrl,
    bool clearCover = false,
  }) =>
      Store(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        categoryId: categoryId ?? this.categoryId,
        categorySlug: categorySlug ?? this.categorySlug,
        extraCategoryIds: extraCategoryIds ?? this.extraCategoryIds,
        isComingSoon: isComingSoon ?? this.isComingSoon,
        areaId: areaId ?? this.areaId,
        servedAreaIds: servedAreaIds ?? this.servedAreaIds,
        isOpen: isOpen ?? this.isOpen,
        isFeatured: isFeatured ?? this.isFeatured,
        isApproved: isApproved ?? this.isApproved,
        isSuspended: isSuspended ?? this.isSuspended,
        pickupEnabled: pickupEnabled ?? this.pickupEnabled,
        scheduledOrdersEnabled: scheduledOrdersEnabled ?? this.scheduledOrdersEnabled,
        avgPrepMinutes: avgPrepMinutes ?? this.avgPrepMinutes,
        rating: rating,
        ratingCount: ratingCount,
        completedOrders: completedOrders ?? this.completedOrders,
        createdAt: createdAt,
        logoUrl: clearLogo ? null : (logoUrl ?? this.logoUrl),
        coverUrl: clearCover ? null : (coverUrl ?? this.coverUrl),
        hoursEnabled: hoursEnabled,
        busyUntil: clearStatus ? null : (busyUntil ?? this.busyUntil),
        opensAt: clearStatus ? null : (opensAt ?? this.opensAt),
        closesAt: clearStatus ? null : (closesAt ?? this.closesAt),
        phone: phone ?? this.phone,
        addressText: addressText ?? this.addressText,
        ownerId: ownerId,
        commissionPct: clearCommission ? null : (commissionPct ?? this.commissionPct),
        lat: lat,
        lng: lng,
      );
}

/// An ad banner on the customer home (sliding at the top, and between sections).
class HomeBanner {
  final String id;
  final String imageUrl; // Arabic picture (and the fallback)
  final String? imageUrlHe; // the same ad drawn in Hebrew / English, optional
  final String? imageUrlEn;
  final String? title;
  final String? titleHe;
  final String? titleEn;
  final String? storeId; // tapping opens this store
  final String group; // food | shops | all
  final String placement; // top | bottom: which home slider it shows in
  final int sortOrder;
  final bool isActive;
  final DateTime? startsAt;
  final DateTime? endsAt;
  const HomeBanner({
    required this.id,
    required this.imageUrl,
    this.imageUrlHe,
    this.imageUrlEn,
    this.title,
    this.titleHe,
    this.titleEn,
    this.storeId,
    this.group = 'food',
    this.placement = 'top',
    this.sortOrder = 0,
    this.isActive = true,
    this.startsAt,
    this.endsAt,
  });
  bool showsIn(String g) => group == 'all' || group == g;

  /// Picture and title in the app's language (customer home).
  String get localImageUrl => _inLang(imageUrl, imageUrlHe, imageUrlEn)!;
  String? get localTitle => _inLang(title, titleHe, titleEn);
  bool get isLive {
    final now = DateTime.now();
    return isActive && (startsAt == null || !startsAt!.isAfter(now)) && (endsAt == null || endsAt!.isAfter(now));
  }

  factory HomeBanner.fromJson(Map<String, dynamic> j) => HomeBanner(
        id: j['id'],
        imageUrl: j['image_url'],
        imageUrlHe: j['image_url_he'],
        imageUrlEn: j['image_url_en'],
        title: j['title'],
        titleHe: j['title_he'],
        titleEn: j['title_en'],
        storeId: j['store_id'],
        group: j['group_key'] ?? 'food',
        placement: j['placement'] ?? 'top',
        sortOrder: j['sort_order'] ?? 0,
        isActive: j['is_active'] ?? true,
        startsAt: _dt(j['starts_at']),
        endsAt: _dt(j['ends_at']),
      );
  Map<String, dynamic> toJson() => {
        'image_url': imageUrl,
        'image_url_he': _blank(imageUrlHe),
        'image_url_en': _blank(imageUrlEn),
        'title': title,
        'title_he': _blank(titleHe),
        'title_en': _blank(titleEn),
        'store_id': storeId,
        'group_key': group,
        'placement': placement,
        'sort_order': sortOrder,
        'is_active': isActive,
        'starts_at': startsAt?.toUtc().toIso8601String(),
        'ends_at': endsAt?.toUtc().toIso8601String(),
      };
  HomeBanner copyWith(
          {String? imageUrl,
          String? imageUrlHe, // '' clears (same for the other he/en fields)
          String? imageUrlEn,
          String? title,
          String? titleHe,
          String? titleEn,
          String? storeId,
          bool clearStore = false,
          String? group,
          String? placement,
          int? sortOrder,
          bool? isActive}) =>
      HomeBanner(
        id: id,
        imageUrl: imageUrl ?? this.imageUrl,
        imageUrlHe: _blank(imageUrlHe ?? this.imageUrlHe),
        imageUrlEn: _blank(imageUrlEn ?? this.imageUrlEn),
        title: title ?? this.title,
        titleHe: _blank(titleHe ?? this.titleHe),
        titleEn: _blank(titleEn ?? this.titleEn),
        storeId: clearStore ? null : (storeId ?? this.storeId),
        group: group ?? this.group,
        placement: placement ?? this.placement,
        sortOrder: sortOrder ?? this.sortOrder,
        isActive: isActive ?? this.isActive,
        startsAt: startsAt,
        endsAt: endsAt,
      );
}

class ProductSection {
  final String id;
  final String storeId;
  final String name;
  final int sortOrder;
  const ProductSection({required this.id, required this.storeId, required this.name, this.sortOrder = 0});
  factory ProductSection.fromJson(Map<String, dynamic> j) =>
      ProductSection(id: j['id'], storeId: j['store_id'], name: j['name'], sortOrder: j['sort_order'] ?? 0);
}

class Product {
  final String id;
  final String storeId;
  final String? sectionId;
  final String name;
  final String? description;
  final double price;
  final bool isAvailable;
  final String approvalStatus; // pending | approved | rejected
  final double discountPct;
  final String? imageUrl;
  final List<ProductSize> sizes; // empty = one price
  final List<String> addonIds; // store add-ons offered with this product
  const Product({
    required this.id,
    required this.storeId,
    this.sectionId,
    required this.name,
    this.description,
    required this.price,
    this.isAvailable = true,
    this.approvalStatus = 'approved',
    this.discountPct = 0,
    this.imageUrl,
    this.sizes = const [],
    this.addonIds = const [],
  });
  bool get hasSizes => sizes.isNotEmpty;
  bool get hasOptions => sizes.isNotEmpty || addonIds.isNotEmpty;
  double get finalPrice => double.parse((price * (1 - discountPct / 100)).toStringAsFixed(2));
  factory Product.fromJson(Map<String, dynamic> j, {double discount = 0}) => Product(
        id: j['id'],
        storeId: j['store_id'],
        sectionId: j['category_id'],
        name: j['name'],
        description: j['description'],
        price: _d(j['price']),
        isAvailable: j['is_available'] ?? true,
        approvalStatus: j['approval_status'] ?? 'approved',
        discountPct: discount,
        imageUrl: j['image_url'],
        sizes: ([
          for (final z in ((j['product_sizes'] as List?) ?? const [])) ProductSize.fromJson(z as Map<String, dynamic>)
        ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder))),
        addonIds: [for (final a in ((j['product_addons'] as List?) ?? const [])) a['addon_id'] as String],
      );
  Product copyWith({String? name, String? description, double? price, bool? isAvailable, String? approvalStatus,
          double? discountPct, String? sectionId, List<ProductSize>? sizes, List<String>? addonIds,
          String? imageUrl, bool clearImage = false}) =>
      Product(
        id: id,
        storeId: storeId,
        sectionId: sectionId ?? this.sectionId,
        name: name ?? this.name,
        description: description ?? this.description,
        price: price ?? this.price,
        isAvailable: isAvailable ?? this.isAvailable,
        approvalStatus: approvalStatus ?? this.approvalStatus,
        discountPct: discountPct ?? this.discountPct,
        imageUrl: clearImage ? null : (imageUrl ?? this.imageUrl),
        sizes: sizes ?? this.sizes,
        addonIds: addonIds ?? this.addonIds,
      );
}

/// One size of a product with its own price. Codes: S M L XL XXL.
class ProductSize {
  final String id;
  final String code; // the size's name, from the store's size list (old data: S/M/L/XL/XXL)
  final double price;
  final bool isAvailable;
  final int sortOrder;
  const ProductSize({this.id = '', required this.code, required this.price, this.isAvailable = true, this.sortOrder = 0});
  factory ProductSize.fromJson(Map<String, dynamic> j) => ProductSize(
      id: j['id'] ?? '',
      code: j['size_code'],
      price: _d(j['price']),
      isAvailable: j['is_available'] ?? true,
      sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0);
  Map<String, dynamic> toJson() => {'code': code, 'price': price, 'available': isAvailable};
  ProductSize copyWith({double? price, bool? isAvailable}) => ProductSize(
      id: id, code: code, price: price ?? this.price, isAvailable: isAvailable ?? this.isAvailable, sortOrder: sortOrder);
}

/// One entry of a store's own size list (عصائر: صغير/وسط/كبير…, مطاعم: ساندويش/وجبة…).
class StoreSize {
  final String id; // empty = not saved yet
  final String storeId;
  final String name;
  final int sortOrder;
  const StoreSize({this.id = '', required this.storeId, required this.name, this.sortOrder = 0});
  factory StoreSize.fromJson(Map<String, dynamic> j) => StoreSize(
      id: j['id'], storeId: j['store_id'] ?? '', name: j['name'] ?? '', sortOrder: (j['sort_order'] as num?)?.toInt() ?? 0);
  StoreSize copyWith({String? name, int? sortOrder}) =>
      StoreSize(id: id, storeId: storeId, name: name ?? this.name, sortOrder: sortOrder ?? this.sortOrder);
}

/// A paid extra the store offers (قشطة، كاشو، عسل…). The admin picks which
/// products show it; the store can mark it unavailable.
class StoreAddon {
  final String id;
  final String storeId;
  final String name;
  final double price;
  final bool isAvailable;
  final int sortOrder;
  const StoreAddon(
      {required this.id, required this.storeId, required this.name, required this.price, this.isAvailable = true, this.sortOrder = 0});
  factory StoreAddon.fromJson(Map<String, dynamic> j) => StoreAddon(
      id: j['id'],
      storeId: j['store_id'] ?? '',
      name: j['name'] ?? '',
      price: _d(j['price']),
      isAvailable: j['is_available'] ?? true,
      sortOrder: j['sort_order'] ?? 0);
  Map<String, dynamic> toJson() =>
      {'id': id, 'store_id': storeId, 'name': name, 'price': price, 'is_available': isAvailable, 'sort_order': sortOrder};
  StoreAddon copyWith({String? name, double? price, bool? isAvailable}) => StoreAddon(
      id: id,
      storeId: storeId,
      name: name ?? this.name,
      price: price ?? this.price,
      isAvailable: isAvailable ?? this.isAvailable,
      sortOrder: sortOrder);
}

class Offer {
  final String id;
  final String storeId;
  final String? storeName;
  final String? productId;
  final String title;
  final String? description;
  final double discountPct;
  final DateTime startsAt;
  final DateTime endsAt;
  final String status; // pending | approved | rejected | cancelled
  final bool isPaid;
  final double price;
  const Offer({
    required this.id,
    required this.storeId,
    this.storeName,
    this.productId,
    required this.title,
    this.description,
    required this.discountPct,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    this.isPaid = false,
    this.price = 0,
  });
  bool get isActive => status == 'approved' && DateTime.now().isAfter(startsAt) && DateTime.now().isBefore(endsAt);
  factory Offer.fromJson(Map<String, dynamic> j) => Offer(
        id: j['id'],
        storeId: j['store_id'],
        storeName: j['stores']?['name'] ?? j['store_name'],
        productId: j['product_id'],
        title: j['title'],
        description: j['description'],
        discountPct: _d(j['discount_pct']),
        startsAt: _dt(j['starts_at'])!,
        endsAt: _dt(j['ends_at'])!,
        status: j['status'],
        isPaid: j['is_paid'] ?? false,
        price: _d(j['price']),
      );
  Offer copyWith({String? status}) => Offer(
      id: id,
      storeId: storeId,
      storeName: storeName,
      productId: productId,
      title: title,
      description: description,
      discountPct: discountPct,
      startsAt: startsAt,
      endsAt: endsAt,
      status: status ?? this.status,
      isPaid: isPaid,
      price: price);
}

class Address {
  final String id;
  final String areaId;
  final String label;
  final String details;
  final double? lat;
  final double? lng;
  final bool isDefault;
  const Address(
      {required this.id,
      required this.areaId,
      required this.label,
      required this.details,
      this.lat,
      this.lng,
      this.isDefault = false});
  factory Address.fromJson(Map<String, dynamic> j) => Address(
      id: j['id'],
      areaId: j['area_id'],
      label: j['label'],
      details: j['details'] ?? '',
      lat: _dn(j['latitude']),
      lng: _dn(j['longitude']),
      isDefault: j['is_default'] ?? false);
}

class OrderItem {
  final String? id;
  final String? productId;
  final String name;
  final double unitPrice; // size price + add-ons, before discount
  final double discountPct;
  final int quantity;
  final double lineTotal;
  final String? notes;
  final String? sizeCode;
  final List<({String name, double price})> addons;
  const OrderItem(
      {this.id,
      this.productId,
      required this.name,
      required this.unitPrice,
      this.discountPct = 0,
      required this.quantity,
      required this.lineTotal,
      this.notes,
      this.sizeCode,
      this.addons = const []});
  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
      id: j['id'],
      productId: j['product_id'],
      name: j['product_name'],
      unitPrice: _d(j['unit_price']),
      discountPct: _d(j['discount_pct']),
      quantity: j['quantity'],
      lineTotal: _d(j['line_total']),
      notes: j['notes'],
      sizeCode: j['size_code'],
      addons: [
        for (final a in ((j['addons'] as List?) ?? const [])) (name: (a['name'] ?? '') as String, price: _d(a['price']))
      ]);

  /// "فخفخينا · كبير L"
  String get title => sizeCode == null ? name : '$name · ${L.sizeLabel(sizeCode!)}';

  /// "+ قشطة، عسل" or null
  String? get addonsText => addons.isEmpty ? null : '+ ${addons.map((a) => a.name).join('، ')}';

  /// "فخفخينا · كبير L + قشطة، عسل"
  String get fullText => addonsText == null ? title : '$title $addonsText';
}

class StatusEvent {
  final String status;
  final DateTime at;
  final String? note;
  const StatusEvent(this.status, this.at, [this.note]);
  factory StatusEvent.fromJson(Map<String, dynamic> j) => StatusEvent(j['status'], _dt(j['created_at'])!, j['notes']);
}

class ChangeRequest {
  final String id;
  final String description;
  final double? newTotal;
  final DateTime expiresAt;
  final String status;

  /// admin: the team proposed it · store: the store marked items it doesn't have.
  final String source;

  /// Store requests: the order items that leave the order if the customer agrees.
  final List<String> removedItemIds;

  /// Store requests: single add-ons that leave their item (the item stays).
  final List<({String itemId, String name})> removedAddons;
  const ChangeRequest(
      {required this.id,
      required this.description,
      this.newTotal,
      required this.expiresAt,
      this.status = 'pending',
      this.source = 'admin',
      this.removedItemIds = const [],
      this.removedAddons = const []});
  bool get fromStore => source == 'store';
  factory ChangeRequest.fromJson(Map<String, dynamic> j) => ChangeRequest(
      id: j['id'],
      description: j['description'],
      newTotal: _dn(j['new_total']),
      expiresAt: _dt(j['expires_at'])!,
      status: j['status'] ?? 'pending',
      source: j['source'] ?? 'admin',
      removedItemIds: [for (final x in (j['removed_item_ids'] as List?) ?? const []) x as String],
      removedAddons: [
        for (final x in (j['removed_addons'] as List?) ?? const [])
          (itemId: x['item_id'] as String, name: x['name'] as String)
      ]);

  ChangeRequest withStatus(String s) => ChangeRequest(
      id: id,
      description: description,
      newTotal: newTotal,
      expiresAt: expiresAt,
      status: s,
      source: source,
      removedItemIds: removedItemIds,
      removedAddons: removedAddons);
}

/// Order kinds: store_order | store_courier_request | personal_parcel
/// Statuses: pending_review, pending_store, preparing, ready, awaiting_courier,
///           picked_up, delivered, cancelled, rejected, on_hold
class Order {
  final String id;
  final int number;
  final String kind;
  final String status;
  final String fulfillment; // delivery | pickup
  final String? customerId;
  final String? storeId;
  final String? storeName;
  final String? courierId;
  final String? courierName;
  final String? courierPhone;
  final String? customerName;
  final String? customerPhone;
  final String? recipientName;
  final String? recipientPhone;
  final String? pickupAreaId;
  final String? pickupText;
  final String? dropoffAreaId;
  final String? dropoffText;
  final String? parcelDescription;
  final String? parcelSize;
  final bool parcelFragile;
  final double subtotal;
  final double discountTotal;
  final double deliveryFee;
  final double total;
  final String? couponCode;
  final double couponDiscount; // coupon off the products
  final double deliveryDiscount; // free / cheaper delivery (store offer or coupon)
  final String feePayer;
  final String paymentMethod; // cash | card
  final String paymentStatus;
  final double storeCommissionAmount;
  final double? courierEarning;
  final double? platformDeliveryShare;
  final String? notes;
  final int? prepMinutes;
  final DateTime? scheduledFor;
  final DateTime? expectedReadyAt;
  final DateTime createdAt;
  final DateTime? deliveredAt;
  final String? cancelReason;
  final String? rejectReason;
  final String vehicleType;
  final DateTime? feeOverrideAt;
  final String? feeOverrideReason;
  final List<OrderItem> items;
  final List<StatusEvent> history;
  final ChangeRequest? pendingChange;
  final bool rated;

  const Order({
    required this.id,
    required this.number,
    required this.kind,
    required this.status,
    this.fulfillment = 'delivery',
    this.customerId,
    this.storeId,
    this.storeName,
    this.courierId,
    this.courierName,
    this.courierPhone,
    this.customerName,
    this.customerPhone,
    this.recipientName,
    this.recipientPhone,
    this.pickupAreaId,
    this.pickupText,
    this.dropoffAreaId,
    this.dropoffText,
    this.parcelDescription,
    this.parcelSize,
    this.parcelFragile = false,
    this.subtotal = 0,
    this.discountTotal = 0,
    this.deliveryFee = 0,
    this.total = 0,
    this.couponCode,
    this.couponDiscount = 0,
    this.deliveryDiscount = 0,
    this.feePayer = 'customer',
    this.paymentMethod = 'cash',
    this.paymentStatus = 'pending',
    this.storeCommissionAmount = 0,
    this.courierEarning,
    this.platformDeliveryShare,
    this.notes,
    this.prepMinutes,
    this.scheduledFor,
    this.expectedReadyAt,
    required this.createdAt,
    this.deliveredAt,
    this.cancelReason,
    this.rejectReason,
    this.vehicleType = 'motorcycle',
    this.feeOverrideAt,
    this.feeOverrideReason,
    this.items = const [],
    this.history = const [],
    this.pendingChange,
    this.rated = false,
  });

  bool get isFinished => const {'delivered', 'cancelled', 'rejected'}.contains(status);

  /// Scheduled order the store already confirmed: when it should start preparing it.
  DateTime? get prepStartsAt => scheduledFor == null || expectedReadyAt == null
      ? null
      : expectedReadyAt!.subtract(Duration(minutes: prepMinutes ?? 0));

  /// Confirmed scheduled order that is not yet time to prepare.
  bool get waitsForSchedule => status == 'preparing' && (prepStartsAt?.isAfter(DateTime.now()) ?? false);
  bool get isActive => !isFinished;
  bool get isParcel => kind == 'personal_parcel';
  bool get canCustomerCancel =>
      (kind == 'store_order' && status == 'pending_store') ||
      (kind == 'personal_parcel' && (status == 'pending_review' || status == 'awaiting_courier'));
  bool get awaitingPriceConfirmation => status == 'pending_review' && feeOverrideAt != null;

  factory Order.fromJson(Map<String, dynamic> j) => Order(
        id: j['id'],
        number: (j['order_number'] as num).toInt(),
        kind: j['kind'],
        status: j['status'],
        fulfillment: j['fulfillment'] ?? 'delivery',
        customerId: j['customer_id'],
        storeId: j['store_id'],
        storeName: j['stores']?['name'],
        courierId: j['courier_id'],
        courierName: j['courier']?['full_name'],
        courierPhone: j['courier']?['phone'],
        customerName: j['customer_name'],
        customerPhone: j['customer_phone'],
        recipientName: j['recipient_name'],
        recipientPhone: j['recipient_phone'],
        pickupAreaId: j['pickup_area_id'],
        pickupText: j['pickup_text'],
        dropoffAreaId: j['dropoff_area_id'],
        dropoffText: j['dropoff_text'],
        parcelDescription: j['parcel_description'],
        parcelSize: j['parcel_size'],
        parcelFragile: j['parcel_fragile'] ?? false,
        subtotal: _d(j['subtotal']),
        discountTotal: _d(j['discount_total']),
        deliveryFee: _d(j['delivery_fee']),
        total: _d(j['total']),
        couponCode: j['coupon_code'],
        couponDiscount: _d(j['coupon_discount'] ?? 0),
        deliveryDiscount: _d(j['delivery_discount'] ?? 0),
        feePayer: j['fee_payer'] ?? 'customer',
        paymentMethod: j['payment_method'] ?? 'cash',
        paymentStatus: j['payment_status'] ?? 'pending',
        storeCommissionAmount: _d(j['store_commission_amount']),
        courierEarning: _dn(j['courier_earning']),
        platformDeliveryShare: _dn(j['platform_delivery_share']),
        notes: j['customer_notes'],
        prepMinutes: j['prep_minutes'],
        scheduledFor: _dt(j['scheduled_for']),
        expectedReadyAt: _dt(j['expected_ready_at']),
        createdAt: _dt(j['created_at'])!,
        deliveredAt: _dt(j['delivered_at']),
        cancelReason: j['cancel_reason'],
        rejectReason: j['reject_reason'],
        vehicleType: j['vehicle_type'] ?? 'motorcycle',
        feeOverrideAt: _dt(j['fee_override_at']),
        feeOverrideReason: j['fee_override_reason'],
        items: ((j['order_items'] as List?) ?? const [])
            .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        history: (((j['order_status_history'] as List?) ?? const [])
                .map((e) => StatusEvent.fromJson(e as Map<String, dynamic>))
                .toList())
          ..sort((a, b) => a.at.compareTo(b.at)),
        pendingChange: (() {
          final l = ((j['order_change_requests'] as List?) ?? const [])
              .cast<Map<String, dynamic>>()
              .where((e) => e['status'] == 'pending');
          return l.isEmpty ? null : ChangeRequest.fromJson(l.first);
        })(),
        // ratings.order_id is unique, so PostgREST embeds it as one object (or null).
        rated: switch (j['ratings']) { List l => l.isNotEmpty, Map _ => true, _ => false },
      );
}

class AdminAlert {
  final String id;
  final String type;
  final String message;
  final String? orderId;
  final int? orderNumber;
  final String status; // open | resolved
  final String? resolutionNote;
  final DateTime createdAt;
  final DateTime? resolvedAt;
  const AdminAlert({
    required this.id,
    required this.type,
    required this.message,
    this.orderId,
    this.orderNumber,
    this.status = 'open',
    this.resolutionNote,
    required this.createdAt,
    this.resolvedAt,
  });
  bool get isOpen => status == 'open';
  factory AdminAlert.fromJson(Map<String, dynamic> j) => AdminAlert(
        id: j['id'],
        type: j['type'],
        message: j['message'],
        orderId: j['order_id'],
        orderNumber: (j['orders']?['order_number'] as num?)?.toInt(),
        status: j['status'],
        resolutionNote: j['resolution_note'],
        createdAt: _dt(j['created_at'])!,
        resolvedAt: _dt(j['resolved_at']),
      );
}

class Courier {
  final String id;
  final String name;
  final String phone;
  final String vehicleType;
  final String vehicleOwner; // own | company
  final String? vehiclePlate;
  final double? platformPct;
  final double? dailyWage;
  final String? licenseNumber;
  final DateTime? licenseExpiry;
  final String documentsStatus;
  final bool isApproved;
  final bool isSuspended;
  final String? suspensionReason;
  final bool isOnline;
  final bool isBusy;
  final double rating;
  final int ratingCount;
  final bool isInvite; // invited by admin but hasn't signed in yet
  const Courier({
    required this.id,
    required this.name,
    required this.phone,
    this.vehicleType = 'motorcycle',
    this.vehicleOwner = 'own',
    this.vehiclePlate,
    this.platformPct,
    this.dailyWage,
    this.licenseNumber,
    this.licenseExpiry,
    this.documentsStatus = 'pending',
    this.isApproved = false,
    this.isSuspended = false,
    this.suspensionReason,
    this.isOnline = false,
    this.isBusy = false,
    this.rating = 0,
    this.ratingCount = 0,
    this.isInvite = false,
  });
  factory Courier.fromJson(Map<String, dynamic> j, {bool busy = false}) => Courier(
        id: j['user_id'],
        name: j['profiles']?['full_name'] ?? '',
        phone: j['profiles']?['phone'] ?? '',
        vehicleType: j['vehicle_type'],
        vehicleOwner: j['vehicle_owner'],
        vehiclePlate: j['vehicle_plate'],
        platformPct: _dn(j['platform_pct']),
        dailyWage: _dn(j['daily_wage']),
        licenseNumber: j['license_number'],
        licenseExpiry: j['license_expiry'] == null ? null : DateTime.parse(j['license_expiry']),
        documentsStatus: j['documents_status'],
        isApproved: j['is_approved'] ?? false,
        isSuspended: j['is_suspended'] ?? false,
        suspensionReason: j['suspension_reason'],
        isOnline: j['is_online'] ?? false,
        isBusy: busy,
        rating: _d(j['rating_avg']),
        ratingCount: j['rating_count'] ?? 0,
      );
  Courier copyWith({
    bool? isApproved,
    bool? isSuspended,
    String? suspensionReason,
    bool? isOnline,
    bool? isBusy,
    String? documentsStatus,
    double? platformPct,
    bool clearPct = false,
    double? dailyWage,
    bool clearWage = false,
    String? vehicleOwner,
    String? vehicleType,
    DateTime? licenseExpiry,
  }) =>
      Courier(
        id: id,
        name: name,
        phone: phone,
        vehicleType: vehicleType ?? this.vehicleType,
        vehicleOwner: vehicleOwner ?? this.vehicleOwner,
        vehiclePlate: vehiclePlate,
        platformPct: clearPct ? null : (platformPct ?? this.platformPct),
        dailyWage: clearWage ? null : (dailyWage ?? this.dailyWage),
        licenseNumber: licenseNumber,
        licenseExpiry: licenseExpiry ?? this.licenseExpiry,
        documentsStatus: documentsStatus ?? this.documentsStatus,
        isApproved: isApproved ?? this.isApproved,
        isSuspended: isSuspended ?? this.isSuspended,
        suspensionReason: suspensionReason ?? this.suspensionReason,
        isOnline: isOnline ?? this.isOnline,
        isBusy: isBusy ?? this.isBusy,
        rating: rating,
        ratingCount: ratingCount,
        isInvite: isInvite,
      );
}

class ComplaintMessage {
  final String? authorName;
  final bool fromAdmin;
  final String body;
  final bool isInternal;
  final DateTime at;
  const ComplaintMessage(
      {this.authorName, required this.fromAdmin, required this.body, this.isInternal = false, required this.at});
}

class Complaint {
  final String id;
  final int number;
  final String subject;
  final String category;
  final String submitterRole;
  final String? submitterName;
  final String? orderId;
  final int? orderNumber;
  final String status; // new | in_review | awaiting_reply | resolved | closed
  final DateTime createdAt;
  final List<ComplaintMessage> messages;
  const Complaint({
    required this.id,
    required this.number,
    required this.subject,
    required this.category,
    required this.submitterRole,
    this.submitterName,
    this.orderId,
    this.orderNumber,
    required this.status,
    required this.createdAt,
    this.messages = const [],
  });
  Complaint copyWith({String? status, List<ComplaintMessage>? messages}) => Complaint(
      id: id,
      number: number,
      subject: subject,
      category: category,
      submitterRole: submitterRole,
      submitterName: submitterName,
      orderId: orderId,
      orderNumber: orderNumber,
      status: status ?? this.status,
      createdAt: createdAt,
      messages: messages ?? this.messages);
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final DateTime at;
  final bool read;
  final Map<String, dynamic> data;
  const AppNotification(
      {required this.id, required this.title, required this.body, required this.at, this.read = false, this.data = const {}});
}

/// Everything the admin can change from «إعدادات المنصة» and «إعدادات التوصيل».
class PlatformSettings {
  String platformName;
  String slogan;
  String supportWhatsapp;
  String supportMessage;
  double storeCommissionPct;
  double courierPlatformPctOwn;
  double courierPlatformPctCompany;
  String companyCourierPayMode; // percent | daily_wage
  double companyCourierDailyWage;
  String storeSettlementCycle; // weekly | monthly
  String courierSettlementCycle; // daily | weekly | monthly
  bool cardPaymentEnabled;
  bool carDeliveryEnabled;
  bool personalParcelEnabled;
  bool storeCourierRequestEnabled;
  int storeResponseAlertSeconds;
  int courierAcceptTimeoutSeconds;
  int dispatchLeadMinutes;
  int storeDelayAlertMinutes;
  int courierNearMeters;
  int modifiedOrderTimeoutMinutes;
  String modifiedOrderTimeoutAction; // cancel | keep_original
  int freeOffersPer30Days;
  int newStoreDays; // «جديد في وصّللي»
  String workingHours; // «ساعات العمل» in the customer menu, e.g. 08:00 - 02:00
  String termsText; // terms and privacy shown to customers
  bool savedCardsEnabled; // «بطاقاتي» in the customer app, switched by the admin
  bool couponsEnabled; // discount codes at checkout
  bool freeDeliveryEnabled; // stores' free / half-price delivery offers
  // «حدّث التطبيق» in the customer app: phones with a lower build number see it (0 = off)
  int customerMinBuildAndroid;
  int customerMinBuildIos;
  String customerUpdateUrlAndroid;
  String customerUpdateUrlIos;
  bool customerUpdateRequired; // true: the app can't be used until it is updated
  // the same for the store and captain apps (Android only)
  int storeMinBuildAndroid;
  String storeUpdateUrlAndroid;
  bool storeUpdateRequired;
  int courierMinBuildAndroid;
  String courierUpdateUrlAndroid;
  bool courierUpdateRequired;

  PlatformSettings({
    this.platformName = Brand.name,
    this.slogan = 'اطلبها... وبتوصلك لعندك!',
    this.supportWhatsapp = '+970590000000',
    this.supportMessage = 'فريق ${Brand.name} جاهز لمساعدتك',
    this.storeCommissionPct = 10,
    this.courierPlatformPctOwn = 12,
    this.courierPlatformPctCompany = 50,
    this.companyCourierPayMode = 'percent',
    this.companyCourierDailyWage = 100,
    this.storeSettlementCycle = 'monthly',
    this.courierSettlementCycle = 'monthly',
    this.cardPaymentEnabled = false,
    this.carDeliveryEnabled = false,
    this.personalParcelEnabled = true,
    this.storeCourierRequestEnabled = true,
    this.storeResponseAlertSeconds = 20,
    this.courierAcceptTimeoutSeconds = 20,
    this.dispatchLeadMinutes = 10,
    this.storeDelayAlertMinutes = 10,
    this.courierNearMeters = 500,
    this.modifiedOrderTimeoutMinutes = 30,
    this.modifiedOrderTimeoutAction = 'cancel',
    this.freeOffersPer30Days = 1,
    this.newStoreDays = 30,
    this.workingHours = '08:00 - 02:00',
    this.termsText = '',
    this.savedCardsEnabled = false,
    this.couponsEnabled = false,
    this.freeDeliveryEnabled = false,
    this.customerMinBuildAndroid = 0,
    this.customerMinBuildIos = 0,
    this.customerUpdateUrlAndroid = '',
    this.customerUpdateUrlIos = '',
    this.customerUpdateRequired = false,
    this.storeMinBuildAndroid = 0,
    this.storeUpdateUrlAndroid = '',
    this.storeUpdateRequired = false,
    this.courierMinBuildAndroid = 0,
    this.courierUpdateUrlAndroid = '',
    this.courierUpdateRequired = false,
  });

  factory PlatformSettings.fromJson(Map<String, dynamic> j) => PlatformSettings(
        platformName: j['platform_name'] ?? Brand.name,
        slogan: j['platform_slogan'] ?? '',
        supportWhatsapp: j['support_whatsapp'] ?? '',
        supportMessage: j['support_message'] ?? '',
        storeCommissionPct: _d(j['store_commission_pct'] ?? 10),
        courierPlatformPctOwn: _d(j['courier_platform_pct_own'] ?? 12),
        courierPlatformPctCompany: _d(j['courier_platform_pct_company'] ?? 50),
        companyCourierPayMode: j['company_courier_pay_mode'] ?? 'percent',
        companyCourierDailyWage: _d(j['company_courier_daily_wage'] ?? 100),
        storeSettlementCycle: j['store_settlement_cycle'] ?? 'monthly',
        courierSettlementCycle: j['courier_settlement_cycle'] ?? 'monthly',
        cardPaymentEnabled: j['card_payment_enabled'] ?? false,
        carDeliveryEnabled: j['car_delivery_enabled'] ?? false,
        personalParcelEnabled: j['personal_parcel_enabled'] ?? true,
        storeCourierRequestEnabled: j['store_courier_request_enabled'] ?? true,
        storeResponseAlertSeconds: j['store_response_alert_seconds'] ?? 20,
        courierAcceptTimeoutSeconds: j['courier_accept_timeout_seconds'] ?? 20,
        dispatchLeadMinutes: j['dispatch_lead_minutes'] ?? 10,
        storeDelayAlertMinutes: j['store_delay_alert_minutes'] ?? 10,
        courierNearMeters: j['courier_near_meters'] ?? 500,
        modifiedOrderTimeoutMinutes: j['modified_order_timeout_minutes'] ?? 30,
        modifiedOrderTimeoutAction: j['modified_order_timeout_action'] ?? 'cancel',
        freeOffersPer30Days: j['free_offers_per_30_days'] ?? 1,
        newStoreDays: j['new_store_days'] ?? 30,
        workingHours: j['working_hours'] ?? '08:00 - 02:00',
        termsText: j['terms_text'] ?? '',
        savedCardsEnabled: j['saved_cards_enabled'] ?? false,
        couponsEnabled: j['coupons_enabled'] ?? false,
        freeDeliveryEnabled: j['free_delivery_enabled'] ?? false,
        customerMinBuildAndroid: j['customer_min_build_android'] ?? 0,
        customerMinBuildIos: j['customer_min_build_ios'] ?? 0,
        customerUpdateUrlAndroid: j['customer_update_url_android'] ?? '',
        customerUpdateUrlIos: j['customer_update_url_ios'] ?? '',
        customerUpdateRequired: j['customer_update_required'] ?? false,
        storeMinBuildAndroid: j['store_min_build_android'] ?? 0,
        storeUpdateUrlAndroid: j['store_update_url_android'] ?? '',
        storeUpdateRequired: j['store_update_required'] ?? false,
        courierMinBuildAndroid: j['courier_min_build_android'] ?? 0,
        courierUpdateUrlAndroid: j['courier_update_url_android'] ?? '',
        courierUpdateRequired: j['courier_update_required'] ?? false,
      );

  Map<String, dynamic> toJson() => {
        'platform_name': platformName,
        'platform_slogan': slogan,
        'support_whatsapp': supportWhatsapp,
        'support_message': supportMessage,
        'store_commission_pct': storeCommissionPct,
        'courier_platform_pct_own': courierPlatformPctOwn,
        'courier_platform_pct_company': courierPlatformPctCompany,
        'company_courier_pay_mode': companyCourierPayMode,
        'company_courier_daily_wage': companyCourierDailyWage,
        'store_settlement_cycle': storeSettlementCycle,
        'courier_settlement_cycle': courierSettlementCycle,
        'card_payment_enabled': cardPaymentEnabled,
        'car_delivery_enabled': carDeliveryEnabled,
        'personal_parcel_enabled': personalParcelEnabled,
        'store_courier_request_enabled': storeCourierRequestEnabled,
        'store_response_alert_seconds': storeResponseAlertSeconds,
        'courier_accept_timeout_seconds': courierAcceptTimeoutSeconds,
        'dispatch_lead_minutes': dispatchLeadMinutes,
        'store_delay_alert_minutes': storeDelayAlertMinutes,
        'courier_near_meters': courierNearMeters,
        'modified_order_timeout_minutes': modifiedOrderTimeoutMinutes,
        'modified_order_timeout_action': modifiedOrderTimeoutAction,
        'free_offers_per_30_days': freeOffersPer30Days,
        'new_store_days': newStoreDays,
        'working_hours': workingHours,
        'terms_text': termsText,
        'saved_cards_enabled': savedCardsEnabled,
        'coupons_enabled': couponsEnabled,
        'free_delivery_enabled': freeDeliveryEnabled,
        'customer_min_build_android': customerMinBuildAndroid,
        'customer_min_build_ios': customerMinBuildIos,
        'customer_update_url_android': customerUpdateUrlAndroid,
        'customer_update_url_ios': customerUpdateUrlIos,
        'customer_update_required': customerUpdateRequired,
        'store_min_build_android': storeMinBuildAndroid,
        'store_update_url_android': storeUpdateUrlAndroid,
        'store_update_required': storeUpdateRequired,
        'courier_min_build_android': courierMinBuildAndroid,
        'courier_update_url_android': courierUpdateUrlAndroid,
        'courier_update_required': courierUpdateRequired,
      };

  PlatformSettings copy() => PlatformSettings.fromJson(toJson());
}

class DashboardStats {
  final int newOrders;
  final int activeOrders;
  final int openStores;
  final int onlineCouriers;
  final int freeCouriers;
  final int openAlerts;
  final int todayOrders;
  final int todayDelivered;
  final double todaySales;
  final double todayPlatformRevenue;
  final int pendingProducts;
  final int pendingOffers;
  final int openComplaints;
  const DashboardStats({
    this.newOrders = 0,
    this.activeOrders = 0,
    this.openStores = 0,
    this.onlineCouriers = 0,
    this.freeCouriers = 0,
    this.openAlerts = 0,
    this.todayOrders = 0,
    this.todayDelivered = 0,
    this.todaySales = 0,
    this.todayPlatformRevenue = 0,
    this.pendingProducts = 0,
    this.pendingOffers = 0,
    this.openComplaints = 0,
  });
  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
        newOrders: j['new_orders'] ?? 0,
        activeOrders: j['active_orders'] ?? 0,
        openStores: j['open_stores'] ?? 0,
        onlineCouriers: j['online_couriers'] ?? 0,
        freeCouriers: j['free_couriers'] ?? 0,
        openAlerts: j['open_alerts'] ?? 0,
        todayOrders: j['today_orders'] ?? 0,
        todayDelivered: j['today_delivered'] ?? 0,
        todaySales: _d(j['today_sales']),
        todayPlatformRevenue: _d(j['today_platform_revenue']),
        pendingProducts: j['pending_products'] ?? 0,
        pendingOffers: j['pending_offers'] ?? 0,
        openComplaints: j['open_complaints'] ?? 0,
      );
}

class PartyBalance {
  final String id;
  final String name;
  final int count; // orders or deliveries
  final double amount; // sales or earnings
  final double balance; // + platform owes them, - they owe the platform
  const PartyBalance(
      {required this.id, required this.name, required this.count, required this.amount, required this.balance});
}

class FinanceReport {
  final double commissions;
  final double deliveryShare;
  final double ads;
  final List<PartyBalance> stores;
  final List<PartyBalance> couriers;
  const FinanceReport(
      {this.commissions = 0, this.deliveryShare = 0, this.ads = 0, this.stores = const [], this.couriers = const []});
  double get platformTotal => commissions + deliveryShare + ads;
  factory FinanceReport.fromJson(Map<String, dynamic> j) {
    final p = (j['platform'] as Map?) ?? const {};
    return FinanceReport(
      commissions: _d(p['commissions']),
      deliveryShare: _d(p['delivery_share']),
      ads: _d(p['ads']),
      stores: ((j['stores'] as List?) ?? const [])
          .map((e) => PartyBalance(
              id: e['id'], name: e['name'], count: e['orders'] ?? 0, amount: _d(e['sales']), balance: _d(e['balance'])))
          .toList(),
      couriers: ((j['couriers'] as List?) ?? const [])
          .map((e) => PartyBalance(
              id: e['id'],
              name: e['name'],
              count: e['deliveries'] ?? 0,
              amount: _d(e['earnings']),
              balance: _d(e['balance'])))
          .toList(),
    );
  }
}

/// A line in the customer's cart (kept on the phone).
class CartLine {
  final Product product;
  int quantity;
  String? notes;
  final ProductSize? size;
  final List<StoreAddon> addons;
  CartLine(this.product, this.quantity, {this.notes, this.size, this.addons = const []});

  /// Same product with another size or other add-ons is another line.
  String get key => [product.id, size?.code ?? '', ...(addons.map((a) => a.id).toList()..sort())].join('|');
  double get basePrice => size?.price ?? product.price;
  double get addonsPrice => addons.fold(0.0, (a, x) => a + x.price);
  double get unitPrice => basePrice + addonsPrice; // before discount
  double get discountPerUnit => basePrice * product.discountPct / 100; // offers discount the product, not add-ons
  double get unitFinal => double.parse((unitPrice - discountPerUnit).toStringAsFixed(2));
  String get title => size == null ? product.name : '${product.name} · ${L.sizeLabel(size!.code)}';
  String? get addonsText => addons.isEmpty ? null : '+ ${addons.map((a) => a.name).join('، ')}';
}

/// Where a parcel is picked up / dropped off.
class Place {
  final String areaId;
  final String text;
  final double? lat;
  final double? lng;
  const Place({required this.areaId, required this.text, this.lat, this.lng});
  Map<String, dynamic> toJson() => {'area_id': areaId, 'text': text, 'lat': lat, 'lng': lng};
}


// =====================================================================
// Phase 2: staff, store app, captain app
// =====================================================================

class StaffMember {
  final String id; // profile id, or the phone for a pending invite
  final String name;
  final String phone;
  final List<String> permissions;
  final bool isInvite;
  const StaffMember(
      {required this.id, required this.name, required this.phone, this.permissions = const [], this.isInvite = false});
}

/// The store owner's own store (no commission or admin-only flags).
class MyStore {
  final String id;
  final String name;
  final String? areaId;
  final String? areaName;
  final String? addressText;
  final bool isOpen;
  final bool isApproved;
  final bool isSuspended;
  final int avgPrepMinutes;
  final double rating;
  final int completedOrders;
  final String? logoUrl;
  final String? coverUrl;
  final bool hoursEnabled; // opens and closes by itself on its weekly hours
  final DateTime? busyUntil;
  final DateTime? closedUntil; // closed by hand; reopens by itself then
  final DateTime? closesAt; // open now; closes by itself then
  final int ratingCount;
  const MyStore({
    required this.id,
    required this.name,
    this.areaId,
    this.areaName,
    this.addressText,
    this.isOpen = false,
    this.isApproved = true,
    this.isSuspended = false,
    this.avgPrepMinutes = 20,
    this.rating = 0,
    this.completedOrders = 0,
    this.logoUrl,
    this.coverUrl,
    this.hoursEnabled = false,
    this.busyUntil,
    this.closedUntil,
    this.closesAt,
    this.ratingCount = 0,
  });
  bool get isBusy => busyUntil != null && busyUntil!.isAfter(DateTime.now());
  /// open | busy | closed
  String get status => isBusy ? 'busy' : (isOpen ? 'open' : 'closed');
  factory MyStore.fromJson(Map<String, dynamic> j) => MyStore(
        id: j['id'],
        name: j['name'] ?? '',
        areaId: j['area_id'],
        areaName: j['area_name'],
        addressText: j['address_text'],
        isOpen: j['is_open'] ?? false,
        isApproved: j['is_approved'] ?? false,
        isSuspended: j['is_suspended'] ?? false,
        avgPrepMinutes: j['avg_prep_minutes'] ?? 20,
        rating: _d(j['rating_avg']),
        completedOrders: j['completed_orders'] ?? 0,
        logoUrl: j['logo_url'],
        coverUrl: j['cover_url'],
        hoursEnabled: j['hours_enabled'] ?? false,
        busyUntil: _dt(j['busy_until']),
        closedUntil: _dt(j['closed_until']),
        closesAt: _dt(j['closes_at']),
        ratingCount: j['rating_count'] ?? 0,
      );
  MyStore copyWith({bool? isOpen}) => MyStore(
      id: id,
      name: name,
      areaId: areaId,
      areaName: areaName,
      addressText: addressText,
      isOpen: isOpen ?? this.isOpen,
      isApproved: isApproved,
      isSuspended: isSuspended,
      avgPrepMinutes: avgPrepMinutes,
      rating: rating,
      completedOrders: completedOrders,
      logoUrl: logoUrl,
      coverUrl: coverUrl,
      hoursEnabled: hoursEnabled,
      busyUntil: busyUntil,
      closedUntil: closedUntil,
      closesAt: closesAt,
      ratingCount: ratingCount);
}

/// Store sales between two dates (delivered orders, products after discounts).
class SalesReport {
  final String unit; // hour | day | month
  final int orders;
  final double total;
  final double cash;
  final double card;
  final int rejected;
  final List<({String key, int orders, double total})> buckets;
  const SalesReport(
      {this.unit = 'day', this.orders = 0, this.total = 0, this.cash = 0, this.card = 0, this.rejected = 0, this.buckets = const []});
  factory SalesReport.fromJson(Map<String, dynamic> j) => SalesReport(
        unit: j['unit'] ?? 'day',
        orders: (j['orders'] as num?)?.toInt() ?? 0,
        total: _d(j['total']),
        cash: _d(j['cash']),
        card: _d(j['card']),
        rejected: (j['rejected'] as num?)?.toInt() ?? 0,
        buckets: [
          for (final b in (j['buckets'] as List? ?? const []))
            (key: '${b['k']}', orders: (b['orders'] as num?)?.toInt() ?? 0, total: _d(b['total'])),
        ],
      );
}

/// One day of a store's weekly hours. weekday: 0 = Sunday … 6 = Saturday; times "HH:mm".
/// Closing earlier than opening = runs past midnight; the same time = open all day.
class StoreHours {
  final int weekday;
  final String opens;
  final String closes;
  const StoreHours(this.weekday, this.opens, this.closes);
  factory StoreHours.fromJson(Map<String, dynamic> j) =>
      StoreHours(j['weekday'] as int, (j['opens_at'] as String).substring(0, 5), (j['closes_at'] as String).substring(0, 5));
  Map<String, dynamic> toJson() => {'weekday': weekday, 'opens': opens, 'closes': closes};
}

class SettlementLine {
  final DateTime at;
  final double amount; // + platform paid the party, - the party paid the platform
  final String method;
  const SettlementLine(this.at, this.amount, this.method);
  factory SettlementLine.fromJson(Map<String, dynamic> j) =>
      SettlementLine(_dt(j['date'])!, _d(j['amount']), j['method'] ?? 'cash');
}

/// Store account for one settlement period: invoice totals only.
class StoreAccount {
  final DateTime periodStart;
  final DateTime periodEnd;
  final String cycle;
  final int orders;
  final double productsTotal;
  final List<SettlementLine> settlements;
  const StoreAccount(
      {required this.periodStart,
      required this.periodEnd,
      this.cycle = 'monthly',
      this.orders = 0,
      this.productsTotal = 0,
      this.settlements = const []});
  factory StoreAccount.fromJson(Map<String, dynamic> j) => StoreAccount(
        periodStart: DateTime.parse(j['period_start']),
        periodEnd: DateTime.parse(j['period_end']),
        cycle: j['cycle'] ?? 'monthly',
        orders: j['orders'] ?? 0,
        productsTotal: _d(j['products_total']),
        settlements: ((j['settlements'] as List?) ?? const [])
            .map((e) => SettlementLine.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class WalletDay {
  final DateTime day;
  final int deliveries;
  final double amount;
  const WalletDay(this.day, this.deliveries, this.amount);
}

/// Captain "today" card: totals only, never per-order earnings.
/// Licence and ID photos a captain sent, and what the admin team decided.
class CourierDocuments {
  final String id;
  final String courierId;
  final String courierName;
  final String courierPhone;

  /// Storage paths (demo: the image itself as a data: link). Show with [Backend.courierDocumentUrl].
  final String licenseFront;
  final String? licenseBack;
  final String idCard;
  final String? licenseNumber;
  final DateTime licenseExpiry;
  final String? nationalId;
  final String status; // pending | approved | rejected
  final String? rejectReason;
  final DateTime createdAt;
  final DateTime? reviewedAt;
  const CourierDocuments({
    required this.id,
    required this.courierId,
    this.courierName = '',
    this.courierPhone = '',
    required this.licenseFront,
    this.licenseBack,
    required this.idCard,
    this.licenseNumber,
    required this.licenseExpiry,
    this.nationalId,
    this.status = 'pending',
    this.rejectReason,
    required this.createdAt,
    this.reviewedAt,
  });
  bool get isPending => status == 'pending';
  factory CourierDocuments.fromJson(Map<String, dynamic> j, {String name = '', String phone = ''}) => CourierDocuments(
        id: j['id'],
        courierId: j['courier_id'],
        courierName: name,
        courierPhone: phone,
        licenseFront: j['license_front'],
        licenseBack: j['license_back'],
        idCard: j['id_card'],
        licenseNumber: j['license_number'],
        licenseExpiry: DateTime.parse(j['license_expiry']),
        nationalId: j['national_id'],
        status: j['status'] ?? 'pending',
        rejectReason: j['reject_reason'],
        createdAt: _dt(j['created_at'])!,
        reviewedAt: _dt(j['reviewed_at']),
      );
  CourierDocuments reviewed(bool approve, String? reason) => CourierDocuments(
        id: id,
        courierId: courierId,
        courierName: courierName,
        courierPhone: courierPhone,
        licenseFront: licenseFront,
        licenseBack: licenseBack,
        idCard: idCard,
        licenseNumber: licenseNumber,
        licenseExpiry: licenseExpiry,
        nationalId: nationalId,
        status: approve ? 'approved' : 'rejected',
        rejectReason: approve ? null : reason,
        createdAt: createdAt,
        reviewedAt: DateTime.now(),
      );
}

class CourierToday {
  final int delivered;
  final int missed; // declined or let expire today
  final int? acceptancePct; // last 30 days, null when no offers yet
  final double earned;
  const CourierToday({this.delivered = 0, this.missed = 0, this.acceptancePct, this.earned = 0});
  factory CourierToday.fromJson(Map<String, dynamic> j) => CourierToday(
        delivered: j['delivered'] ?? 0,
        missed: j['missed'] ?? 0,
        acceptancePct: (j['acceptance_pct'] as num?)?.round(),
        earned: _d(j['earned']),
      );
}

/// A captain's cash for one day: float («عهدة»), cash collected from customers,
/// cash paid to stores, and what he should hand over (all but his own share).
class CourierCash {
  final String courierId;
  final String name;
  final String phone;
  final double floatAmount;
  final double collected;
  final double paidToStores;
  final double inHand;
  final double courierShare;
  final double toHandOver;
  final int deliveries;
  final int openOrders;
  final double? receivedAmount;
  final DateTime? receivedAt;
  const CourierCash(
      {this.courierId = '',
      this.name = '',
      this.phone = '',
      this.floatAmount = 0,
      this.collected = 0,
      this.paidToStores = 0,
      this.inHand = 0,
      this.courierShare = 0,
      this.toHandOver = 0,
      this.deliveries = 0,
      this.openOrders = 0,
      this.receivedAmount,
      this.receivedAt});
  bool get received => receivedAt != null;
  factory CourierCash.fromJson(Map<String, dynamic> j) => CourierCash(
        courierId: j['courier_id'] ?? '',
        name: j['courier_name'] ?? '',
        phone: j['phone'] ?? '',
        floatAmount: _d(j['float_amount']),
        collected: _d(j['collected']),
        paidToStores: _d(j['paid_to_stores']),
        inHand: _d(j['in_hand']),
        courierShare: _d(j['courier_share']),
        toHandOver: _d(j['to_hand_over']),
        deliveries: j['deliveries'] ?? 0,
        openOrders: j['open_orders'] ?? 0,
        receivedAmount: j['received_amount'] == null ? null : _d(j['received_amount']),
        receivedAt: j['received_at'] == null ? null : DateTime.parse(j['received_at']).toLocal(),
      );
}

/// Captain wallet: balance and daily totals, never order details or percentages.
class CourierWallet {
  final double balance; // + the platform owes the captain, - the captain owes the platform
  final DateTime periodStart;
  final DateTime periodEnd;
  final int periodDeliveries;
  final List<WalletDay> days;
  final List<SettlementLine> settlements;
  const CourierWallet(
      {this.balance = 0,
      required this.periodStart,
      required this.periodEnd,
      this.periodDeliveries = 0,
      this.days = const [],
      this.settlements = const []});
  factory CourierWallet.fromJson(Map<String, dynamic> j) => CourierWallet(
        balance: _d(j['balance']),
        periodStart: DateTime.parse(j['period_start']),
        periodEnd: DateTime.parse(j['period_end']),
        periodDeliveries: j['period_deliveries'] ?? 0,
        days: ((j['days'] as List?) ?? const [])
            .map((e) => WalletDay(DateTime.parse(e['day']), e['deliveries'] ?? 0, _d(e['amount'])))
            .toList(),
        settlements: ((j['settlements'] as List?) ?? const [])
            .map((e) => SettlementLine.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// What a captain knows about himself.
class CourierMe {
  final String id;
  final String name;
  final String phone;
  final bool isApproved;
  final bool isSuspended;
  final String? suspensionReason;
  final bool isOnline;
  final double rating;
  final int ratingCount;
  final DateTime? licenseExpiry;
  const CourierMe({
    required this.id,
    required this.name,
    required this.phone,
    this.isApproved = false,
    this.isSuspended = false,
    this.suspensionReason,
    this.isOnline = false,
    this.rating = 0,
    this.ratingCount = 0,
    this.licenseExpiry,
  });
  factory CourierMe.fromJson(Map<String, dynamic> j) => CourierMe(
        id: j['user_id'],
        name: j['full_name'] ?? '',
        phone: j['phone'] ?? '',
        isApproved: j['is_approved'] ?? false,
        isSuspended: j['is_suspended'] ?? false,
        suspensionReason: j['suspension_reason'],
        isOnline: j['is_online'] ?? false,
        rating: _d(j['rating_avg']),
        ratingCount: j['rating_count'] ?? 0,
        licenseExpiry: j['license_expiry'] == null ? null : DateTime.parse(j['license_expiry']),
      );
}

/// A delivery job as the captain sees it: an offer (limited preview) or an assigned task.
class CourierTask {
  final String id; // order id
  final int number;
  final String kind;
  final String status;
  final String paymentMethod;
  final String feePayer;
  final double deliveryFee;
  final double total;
  final double? payStoreAmount; // cash orders: captain pays the store this
  final String? parcelDescription;
  final String? parcelSize;
  final bool parcelFragile;
  final String? notes;
  final DateTime? expectedReadyAt;
  final DateTime? readyAt;
  final DateTime? pickedUpAt;
  final DateTime? deliveredAt;
  final DateTime createdAt;
  final String? storeName;
  final String? storePhone;
  final String? pickupText;
  final double? pickupLat;
  final double? pickupLng;
  final String? pickupArea;
  final String? dropoffArea;
  final String? dropoffName;
  final String? dropoffPhone;
  final String? dropoffText;
  final double? dropoffLat;
  final double? dropoffLng;
  final String? offerId;
  final DateTime? offerExpiresAt;
  final double? offerDistanceM;
  final bool assigned;
  final List<OrderItem> items;
  const CourierTask({
    required this.id,
    required this.number,
    required this.kind,
    required this.status,
    this.paymentMethod = 'cash',
    this.feePayer = 'customer',
    this.deliveryFee = 0,
    this.total = 0,
    this.payStoreAmount,
    this.parcelDescription,
    this.parcelSize,
    this.parcelFragile = false,
    this.notes,
    this.expectedReadyAt,
    this.readyAt,
    this.pickedUpAt,
    this.deliveredAt,
    required this.createdAt,
    this.storeName,
    this.storePhone,
    this.pickupText,
    this.pickupLat,
    this.pickupLng,
    this.pickupArea,
    this.dropoffArea,
    this.dropoffName,
    this.dropoffPhone,
    this.dropoffText,
    this.dropoffLat,
    this.dropoffLng,
    this.offerId,
    this.offerExpiresAt,
    this.offerDistanceM,
    this.assigned = false,
    this.items = const [],
  });
  bool get isOffer => !assigned && offerId != null;
  bool get isParcel => kind != 'store_order';
  bool get isDone => const {'delivered', 'cancelled', 'rejected'}.contains(status);

  /// What the captain collects from the customer on delivery (cash).
  double get collectFromCustomer {
    if (paymentMethod == 'card') return 0;
    if (kind == 'store_order') return total;
    return feePayer == 'recipient' ? deliveryFee : 0;
  }

  factory CourierTask.fromJson(Map<String, dynamic> j) => CourierTask(
        id: j['id'],
        number: (j['order_number'] as num).toInt(),
        kind: j['kind'],
        status: j['status'],
        paymentMethod: j['payment_method'] ?? 'cash',
        feePayer: j['fee_payer'] ?? 'customer',
        deliveryFee: _d(j['delivery_fee']),
        total: _d(j['total']),
        payStoreAmount: _dn(j['pay_store_amount']),
        parcelDescription: j['parcel_description'],
        parcelSize: j['parcel_size'],
        parcelFragile: j['parcel_fragile'] ?? false,
        notes: j['customer_notes'],
        expectedReadyAt: _dt(j['expected_ready_at']),
        readyAt: _dt(j['ready_at']),
        pickedUpAt: _dt(j['picked_up_at']),
        deliveredAt: _dt(j['delivered_at']),
        createdAt: _dt(j['created_at'])!,
        storeName: j['store_name'],
        storePhone: j['store_phone'],
        pickupText: j['pickup_text'],
        pickupLat: _dn(j['pickup_lat']),
        pickupLng: _dn(j['pickup_lng']),
        pickupArea: j['pickup_area'],
        dropoffArea: j['dropoff_area'],
        dropoffName: j['dropoff_name'],
        dropoffPhone: j['dropoff_phone'],
        dropoffText: j['dropoff_text'],
        dropoffLat: _dn(j['dropoff_lat']),
        dropoffLng: _dn(j['dropoff_lng']),
        offerId: j['offer_id'],
        offerExpiresAt: _dt(j['offer_expires_at']),
        offerDistanceM: _dn(j['offer_distance_m']),
        assigned: j['assigned'] ?? false,
        items: ((j['order_items'] as List?) ?? const [])
            .map((e) => OrderItem.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Statement of one store or captain for a period (admin).
class PartyStatement {
  final double opening;
  final double movements;
  final double closing;
  final Map<String, double> byType;
  final List<SettlementLine> settlements;
  const PartyStatement(
      {this.opening = 0, this.movements = 0, this.closing = 0, this.byType = const {}, this.settlements = const []});
  factory PartyStatement.fromJson(Map<String, dynamic> j) => PartyStatement(
        opening: _d(j['opening']),
        movements: _d(j['movements']),
        closing: _d(j['closing']),
        byType: ((j['by_type'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, _d(v))),
        settlements: ((j['settlements'] as List?) ?? const [])
            .map((e) => SettlementLine.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// Period (one day, week Saturday→Friday, or calendar month) that contains [day].
({DateTime start, DateTime end}) settlementPeriod(String cycle, [DateTime? day]) {
  final d = day ?? DateTime.now();
  final today = DateTime(d.year, d.month, d.day);
  if (cycle == 'daily') return (start: today, end: today);
  if (cycle == 'weekly') {
    final back = (today.weekday + 1) % 7; // Saturday = 0
    final start = today.subtract(Duration(days: back));
    return (start: start, end: start.add(const Duration(days: 6)));
  }
  return (start: DateTime(d.year, d.month, 1), end: DateTime(d.year, d.month + 1, 0));
}

/// A discount code made in the admin dashboard.
class Coupon {
  final String id;
  final String code;
  final String? title;
  final String kind; // percent | amount | free_delivery
  final double value;
  final double? maxDiscount;
  final double minOrder;
  final String? storeId; // null = every store
  final bool newCustomersOnly;
  final int? maxUses;
  final int perCustomerLimit;
  final String fundedBy; // platform | store
  final DateTime? endsAt;
  final bool isActive;
  final int used; // orders that used it (admin list)
  const Coupon({
    this.id = '',
    required this.code,
    this.title,
    this.kind = 'amount',
    this.value = 0,
    this.maxDiscount,
    this.minOrder = 0,
    this.storeId,
    this.newCustomersOnly = false,
    this.maxUses,
    this.perCustomerLimit = 1,
    this.fundedBy = 'platform',
    this.endsAt,
    this.isActive = true,
    this.used = 0,
  });

  String get describe => switch (kind) {
        'percent' => tr('خصم {0}%{1}', [value.toStringAsFixed(0), maxDiscount != null ? tr(' (حتى {0})', [L.money(maxDiscount!)]) : '']),
        'free_delivery' => tr('توصيل مجاني'),
        _ => tr('خصم {0}', [L.money(value)]),
      };

  factory Coupon.fromJson(Map<String, dynamic> j) => Coupon(
        id: j['id'],
        code: j['code'],
        title: j['title'],
        kind: j['kind'] ?? 'amount',
        value: _d(j['value'] ?? 0),
        maxDiscount: j['max_discount'] == null ? null : _d(j['max_discount']),
        minOrder: _d(j['min_order'] ?? 0),
        storeId: j['store_id'],
        newCustomersOnly: j['new_customers_only'] ?? false,
        maxUses: j['max_uses'],
        perCustomerLimit: j['per_customer_limit'] ?? 1,
        fundedBy: j['funded_by'] ?? 'platform',
        endsAt: _dt(j['ends_at']),
        isActive: j['is_active'] ?? true,
        used: switch (j['orders']) { List l when l.isNotEmpty => (l.first['count'] ?? 0) as int, _ => 0 },
      );
  Map<String, dynamic> toJson() => {
        'code': code.trim().toUpperCase(),
        'title': title,
        'kind': kind,
        'value': value,
        'max_discount': maxDiscount,
        'min_order': minOrder,
        'store_id': storeId,
        'new_customers_only': newCustomersOnly,
        'max_uses': maxUses,
        'per_customer_limit': perCustomerLimit,
        'funded_by': fundedBy,
        'ends_at': endsAt?.toUtc().toIso8601String(),
        'is_active': isActive,
      };
  Coupon copyWith({bool? isActive}) => Coupon(
        id: id, code: code, title: title, kind: kind, value: value, maxDiscount: maxDiscount, minOrder: minOrder,
        storeId: storeId, newCustomersOnly: newCustomersOnly, maxUses: maxUses, perCustomerLimit: perCustomerLimit,
        fundedBy: fundedBy, endsAt: endsAt, isActive: isActive ?? this.isActive, used: used);
}

/// What a coupon gives on this cart, or why it does not.
class CouponQuote {
  final bool ok;
  final String message;
  final String code;
  final String kind;
  final double discount;
  const CouponQuote({required this.ok, this.message = '', this.code = '', this.kind = '', this.discount = 0});
  bool get isDelivery => kind == 'free_delivery';
  factory CouponQuote.fromJson(Map<String, dynamic> j) => CouponQuote(
        ok: j['ok'] == true,
        message: j['message'] ?? '',
        code: j['code'] ?? '',
        kind: j['kind'] ?? '',
        discount: _d(j['discount'] ?? 0),
      );
}

/// A store's delivery offer: free or half-price delivery above a minimum.
class StoreDeliveryOffer {
  final String storeId;
  final String kind; // free | half
  final double minOrder;
  final String fundedBy; // store | platform
  const StoreDeliveryOffer({required this.storeId, this.kind = 'free', this.minOrder = 0, this.fundedBy = 'store'});
  /// How much of [fee] it takes off for [products] worth of items.
  double discountFor(double products, double fee) =>
      products < minOrder || fee <= 0 ? 0 : (kind == 'free' ? fee : (fee / 2 * 100).round() / 100);
  String get label => kind == 'free'
      ? (minOrder > 0 ? tr('توصيل مجاني فوق {0}', [L.money(minOrder)]) : tr('توصيل مجاني'))
      : (minOrder > 0 ? tr('نص سعر التوصيل فوق {0}', [L.money(minOrder)]) : tr('نص سعر التوصيل'));
  factory StoreDeliveryOffer.fromJson(Map<String, dynamic> j) => StoreDeliveryOffer(
        storeId: j['store_id'],
        kind: j['kind'] ?? 'free',
        minOrder: _d(j['min_order'] ?? 0),
        fundedBy: j['funded_by'] ?? 'store',
      );
  Map<String, dynamic> toJson() => {'store_id': storeId, 'kind': kind, 'min_order': minOrder, 'funded_by': fundedBy};
}

/// «ادعُ صاحبك»: what the friend and the inviter get (set by the admin).
class ReferralProgram {
  final bool enabled;
  final Coupon friend; // reward shape only (kind, value, maxDiscount, minOrder)
  final Coupon inviter;
  final int validDays;
  const ReferralProgram({
    this.enabled = false,
    this.friend = const Coupon(code: '', kind: 'amount', value: 10),
    this.inviter = const Coupon(code: '', kind: 'amount', value: 10),
    this.validDays = 30,
  });
  factory ReferralProgram.fromJson(Map<String, dynamic> j) => ReferralProgram(
        enabled: j['enabled'] ?? false,
        friend: Coupon(
          code: '',
          kind: j['friend_kind'] ?? 'amount',
          value: _d(j['friend_value'] ?? 0),
          maxDiscount: _dn(j['friend_max']),
          minOrder: _d(j['friend_min_order'] ?? 0),
        ),
        inviter: Coupon(
          code: '',
          kind: j['inviter_kind'] ?? 'amount',
          value: _d(j['inviter_value'] ?? 0),
          maxDiscount: _dn(j['inviter_max']),
          minOrder: _d(j['inviter_min_order'] ?? 0),
        ),
        validDays: j['valid_days'] ?? 30,
      );
  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'friend_kind': friend.kind,
        'friend_value': friend.kind == 'free_delivery' ? 0 : friend.value,
        'friend_max': friend.kind == 'percent' ? friend.maxDiscount : null,
        'friend_min_order': friend.minOrder,
        'inviter_kind': inviter.kind,
        'inviter_value': inviter.kind == 'free_delivery' ? 0 : inviter.value,
        'inviter_max': inviter.kind == 'percent' ? inviter.maxDiscount : null,
        'inviter_min_order': inviter.minOrder,
        'valid_days': validDays,
      };
  ReferralProgram copyWith({bool? enabled, Coupon? friend, Coupon? inviter, int? validDays}) => ReferralProgram(
        enabled: enabled ?? this.enabled,
        friend: friend ?? this.friend,
        inviter: inviter ?? this.inviter,
        validDays: validDays ?? this.validDays,
      );
}

/// A gift coupon that belongs to one customer.
class GiftCoupon {
  final String code;
  final String? title;
  final Coupon shape;
  final DateTime? endsAt;
  final bool used;
  const GiftCoupon({required this.code, this.title, required this.shape, this.endsAt, this.used = false});
  bool get expired => endsAt != null && endsAt!.isBefore(DateTime.now());
  bool get usable => !used && !expired;
  factory GiftCoupon.fromJson(Map<String, dynamic> j) => GiftCoupon(
        code: j['code'],
        title: j['title'],
        shape: Coupon.fromJson({...j, 'id': ''}),
        endsAt: _dt(j['ends_at']),
        used: j['used'] ?? false,
      );
}

/// The customer's invite code, how many friends joined, and their gifts.
class MyReferral {
  final String code;
  final int invited;
  final int rewarded;
  final bool canRedeem; // new customer who hasn't used a friend's code yet
  final List<GiftCoupon> coupons;
  const MyReferral({required this.code, this.invited = 0, this.rewarded = 0, this.canRedeem = false, this.coupons = const []});
  factory MyReferral.fromJson(Map<String, dynamic> j) => MyReferral(
        code: j['code'],
        invited: (j['invited'] as num?)?.toInt() ?? 0,
        rewarded: (j['rewarded'] as num?)?.toInt() ?? 0,
        canRedeem: j['can_redeem'] ?? false,
        coupons: [for (final c in (j['coupons'] as List? ?? const [])) GiftCoupon.fromJson(Map<String, dynamic>.from(c))],
      );
}

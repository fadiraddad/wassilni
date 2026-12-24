import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';

import 'backend.dart';
import 'demo_documents.dart';
import 'labels.dart';
import 'models.dart';
import 'phone.dart';
import 'theme.dart';
import 'search.dart' show matchesSearch;

/// In-memory backend with demo data. Lets anyone try the apps without any
/// account or server. The same rules as the database are applied here
/// (prices from the menu, fees from the zone table, cancel only before the
/// store accepts, 20-second captain offers...). When [simulate] is on, the
/// store and captains react by themselves so the order tracking moves.
class DemoBackend extends Backend {
  DemoBackend({required this.role, this.simulate = true}) {
    _seed();
  }

  final UserRole role;
  final bool simulate;
  @override
  bool get isDemo => true;

  static const demoOtp = '123456';
  final _rnd = Random(7);
  int _id = 0;
  String _nid(String p) => '$p-${++_id}';
  int _orderNo = 1040;
  int _complaintNo = 503;

  AppUser? _user;
  final _areas = <Area>[];
  final _fees = <DeliveryFee>[];
  final _cats = <StoreCategory>[];
  final _addons = <StoreAddon>[];
  final _storeSizes = <StoreSize>[];
  final _hours = <String, List<StoreHours>>{};
  final _hoursOn = <String>{};
  final _holidays = <String, List<DateTime>>{};
  final _closedUntil = <String, DateTime>{};
  Timer? _statusTimer;
  final _stores = <Store>[];
  final _sections = <ProductSection>[];
  final _products = <Product>[];
  final _offers = <Offer>[];
  // demo: coupons and delivery offers are on so the design can be tried
  final _coupons = <Coupon>[
    const Coupon(id: 'cp1', code: 'WELCOME10', title: 'أهلين بوصّللي', kind: 'amount', value: 10, minOrder: 30,
        newCustomersOnly: true),
    const Coupon(id: 'cp2', code: 'FREE', title: 'توصيل مجاني', kind: 'free_delivery', minOrder: 40),
  ];
  // «ادعُ صاحبك» (on in the demo so it can be tried; SAMI23 is a demo friend's code)
  var _referral = const ReferralProgram(enabled: true);
  final _giftOwner = <String, String>{}; // gift coupon code → customer id
  final _inviteCodes = <String, String>{'demo-friend': 'SAMI23'}; // customer id → invite code
  final _invitedBy = <String, String>{}; // invitee → inviter
  final _rewardedInvites = <String>{};
  final _deliveryOffers = <String, StoreDeliveryOffer>{
    's1': const StoreDeliveryOffer(storeId: 's1', kind: 'free', minOrder: 50),
    's2': const StoreDeliveryOffer(storeId: 's2', kind: 'half'),
  };
  final _banners = <HomeBanner>[
    const HomeBanner(id: 'bn1', imageUrl: 'demo:0', title: 'وجبة البركة العائلية بـ 60 ₪',
        titleHe: 'ארוחה משפחתית של אל-ברכה ב־60 ₪',
        titleEn: 'Al-Baraka family meal for 60 ₪', storeId: 's1', sortOrder: 1),
    const HomeBanner(id: 'bn2', imageUrl: 'demo:1', title: 'عصير طبيعي كل يوم · خصم 20%',
        titleHe: 'מיץ טבעי כל יום · 20% הנחה',
        titleEn: 'Fresh juice every day · 20% off', storeId: 's2', sortOrder: 2),
    const HomeBanner(
        id: 'bn3', imageUrl: 'demo:2', title: 'شاورما الغربية: وجبة عائلية مع بطاطا',
        titleHe: 'שווארמה אל-ע׳רביה: ארוחה משפחתית עם צ׳יפס',
        titleEn: 'Al-Gharbiya shawarma: family meal with fries', storeId: 's5', placement: 'bottom', sortOrder: 3),
    const HomeBanner(
        id: 'bn4', imageUrl: 'demo:3', title: 'حلويات السلطان: كنافة سخنة كل يوم',
        titleHe: 'ממתקי אל-סולטאן: כנאפה חמה כל יום',
        titleEn: 'Al-Sultan sweets: hot knafeh every day', storeId: 's4', placement: 'bottom', sortOrder: 4),
    const HomeBanner(
        id: 'bn5', imageUrl: 'demo:1', title: 'سوبر ماركت المدينة: كل أغراض البيت لعندك',
        titleHe: 'סופרמרקט אל-מדינה: כל מה שהבית צריך עד אליך',
        titleEn: 'Al-Madina supermarket: everything for home, delivered', storeId: 's3', group: 'shops', sortOrder: 5),
  ];
  final _addresses = <Address>[];
  final _orders = <Order>[];
  final _alerts = <AdminAlert>[];
  final _couriers = <Courier>[];
  final _complaints = <Complaint>[];
  final _notifications = <AppNotification>[];
  final _changeRequests = <String, ChangeRequest>{}; // order id → request
  final _ledger = <({String party, String? id, double amount, DateTime at, String type})>[];
  final _timers = <Timer>[];
  PlatformSettings _settings = PlatformSettings(savedCardsEnabled: true, couponsEnabled: true, freeDeliveryEnabled: true);

  Future<T> _delay<T>(T v) => Future.delayed(const Duration(milliseconds: 120), () => v);

  void _requireUser() {
    if (_user == null) throw AppException('يجب تسجيل الدخول أولاً');
  }

  void _requireAdmin() {
    if (!(_user?.isAdminTeam ?? false)) throw AppException('ليس لديك صلاحية لهذا الإجراء');
  }

  void _requirePerm(String perm) {
    _requireAdmin();
    if (!_user!.can(perm)) throw AppException('ليس لديك صلاحية لهذا القسم');
  }

  // =====================================================================
  // Demo data (same as supabase/seed.sql)
  // =====================================================================
  void _seed() {
    final now = DateTime.now();
    _areas.addAll(const [
      Area(id: 'east', name: 'برطعة الشرقية', code: 'BARTA_E', sortOrder: 1, centerLat: 32.4728, centerLng: 35.0985),
      Area(id: 'west', name: 'برطعة الغربية', code: 'BARTA_W', sortOrder: 2, centerLat: 32.4765, centerLng: 35.0855),
    ]);
    void fee(String f, String t, String v, double x, bool a) =>
        _fees.add(DeliveryFee(id: _nid('fee'), fromAreaId: f, toAreaId: t, vehicleType: v, fee: x, isActive: a));
    fee('east', 'east', 'motorcycle', 10, true);
    fee('west', 'west', 'motorcycle', 15, true);
    fee('east', 'west', 'motorcycle', 15, true);
    fee('west', 'east', 'motorcycle', 15, true);
    fee('east', 'east', 'car', 20, false);
    fee('west', 'west', 'car', 25, false);
    fee('east', 'west', 'car', 25, false);
    fee('west', 'east', 'car', 25, false);

    // browse sections, same list as migration 20261219000300_browse_sections.sql
    const food = [
      ('burgers', 'برجر وساندويشات', 'lunch_dining'), ('shawarma', 'شاورما', 'kebab_dining'),
      ('pizza', 'بيتزا وأكل إيطالي', 'local_pizza'), ('meals', 'وجبات وساندويشات', 'fastfood'),
      ('broasted', 'بروستيد', 'set_meal'), ('grills', 'مشاوي', 'outdoor_grill'),
      ('asian', 'أكل باكستاني / آسيوي', 'ramen_dining'), ('home_food', 'أكل بيتي', 'soup_kitchen'),
      ('hummus_falafel', 'حمص فلافل', 'egg_alt'), ('pastries', 'معجنات', 'bakery_dining'),
      ('restaurants', 'مطاعم', 'restaurant'), ('smoked_meat', 'لحوم مدخنة', 'whatshot'),
      ('arabic_sweets', 'حلويات شرقية', 'cookie'), ('cakes', 'كيك ومخبوزات', 'cake'),
      ('drinks_sweets', 'حلويات / مشروبات', 'local_cafe'), ('ice_cream', 'بوظة', 'icecream'),
      ('seafood', 'أكل بحري', 'phishing'), ('healthy', 'أكل صحي', 'eco'),
    ];
    const shops = [
      ('books', 'كتب وقرطاسيات', 'menu_book'), ('sport', 'سبورت', 'sports_soccer'),
      ('fashion', 'أزياء وموضة', 'checkroom'), ('electronics', 'إلكترونيات', 'devices'),
      ('gifts', 'هدايا وشوكولاتة', 'card_giftcard'), ('pets', 'مستلزمات للحيوانات', 'pets'),
      ('beauty', 'عناية شخصية وتجميل', 'spa'), ('work_tools', 'معدات عمل', 'construction'),
      ('roastery', 'محامص ومكسرات', 'grain'), ('vegetables', 'خضروات وفواكه', 'nutrition'),
      ('butcher', 'أسماك ولحوم', 'set_meal'), ('grocery', 'ماركت', 'local_grocery_store'),
      ('pharmacy', 'صيدليات', 'local_pharmacy'), ('bakery', 'مخابز', 'breakfast_dining'),
      ('home_kitchen', 'المنزل والمطبخ', 'kitchen'),
    ];
    const names = {
      'burgers': ('המבורגרים וכריכים', 'Burgers & sandwiches'),
      'shawarma': ('שווארמה', 'Shawarma'),
      'pizza': ('פיצה ואוכל איטלקי', 'Pizza & Italian'),
      'meals': ('ארוחות וכריכים', 'Meals & sandwiches'),
      'broasted': ('עוף מטוגן', 'Fried chicken'),
      'grills': ('גריל', 'Grills'),
      'asian': ('אוכל פקיסטני / אסייתי', 'Pakistani / Asian'),
      'home_food': ('אוכל ביתי', 'Home cooking'),
      'hummus_falafel': ('חומוס פלאפל', 'Hummus & falafel'),
      'pastries': ('מאפים', 'Pastries'),
      'restaurants': ('מסעדות', 'Restaurants'),
      'smoked_meat': ('בשרים מעושנים', 'Smoked meat'),
      'arabic_sweets': ('מתוקים מזרחיים', 'Arabic sweets'),
      'cakes': ('עוגות ומאפים', 'Cakes & bakes'),
      'drinks_sweets': ('קינוחים / משקאות', 'Sweets & drinks'),
      'ice_cream': ('גלידה', 'Ice cream'),
      'seafood': ('פירות ים', 'Seafood'),
      'healthy': ('אוכל בריא', 'Healthy food'),
      'books': ('ספרים וציוד משרדי', 'Books & stationery'),
      'sport': ('ספורט', 'Sport'),
      'fashion': ('אופנה', 'Fashion'),
      'electronics': ('אלקטרוניקה', 'Electronics'),
      'gifts': ('מתנות ושוקולד', 'Gifts & chocolate'),
      'pets': ('מוצרים לחיות מחמד', 'Pet supplies'),
      'beauty': ('טיפוח ויופי', 'Beauty & personal care'),
      'work_tools': ('כלי עבודה', 'Work tools'),
      'roastery': ('קלייה ואגוזים', 'Roastery & nuts'),
      'vegetables': ('ירקות ופירות', 'Fruit & vegetables'),
      'butcher': ('דגים ובשר', 'Fish & meat'),
      'grocery': ('מרקט', 'Market'),
      'pharmacy': ('בתי מרקחת', 'Pharmacies'),
      'bakery': ('מאפיות', 'Bakeries'),
      'home_kitchen': ('בית ומטבח', 'Home & kitchen'),
    };
    var order = 0;
    for (final (group, list) in [('food', food), ('shops', shops)]) {
      for (final (slug, name, icon) in list) {
        order += 10;
        _cats.add(StoreCategory(
            id: 'c_$slug', slug: slug, name: name, nameHe: names[slug]?.$1, nameEn: names[slug]?.$2,
            icon: icon, group: group, sortOrder: order));
      }
    }

    Store st(String id, String name, String desc, String cat, String area, bool open,
            {bool featured = false, int prep = 20, double rating = 4.5, int rc = 30, int done = 50, int age = 100,
            bool sched = false, List<String> also = const [], bool soon = false, double? lat, double? lng}) =>
        Store(
          id: id,
          name: name,
          description: desc,
          categoryId: 'c_$cat',
          categorySlug: cat,
          extraCategoryIds: [for (final a in also) 'c_$a'],
          isComingSoon: soon,
          areaId: area,
          servedAreaIds: const ['east', 'west'],
          isOpen: open && !soon,
          isFeatured: featured,
          avgPrepMinutes: prep,
          rating: rating,
          ratingCount: rc,
          completedOrders: done,
          createdAt: now.subtract(Duration(days: age)),
          scheduledOrdersEnabled: sched && !soon,
          phone: '+97059000${id.substring(1).padLeft(4, '0')}',
          addressText: 'برطعة',
          lat: lat ?? (area == 'east' ? 32.4725 : 32.4772),
          lng: lng ?? (area == 'east' ? 35.0985 : 35.0848),
        );
    _stores.addAll([
      st('s1', 'مطعم البركة', 'مشاوي وبرغر ووجبات عائلية', 'restaurants', 'east', true,
          featured: true, prep: 25, rating: 4.8, rc: 120, done: 340, age: 200, sched: true, also: ['grills', 'burgers'],
          lat: 32.4722, lng: 35.0975),
      st('s2', 'عصائر الفواكه', 'عصائر طازجة وكوكتيلات', 'drinks_sweets', 'east', true,
          prep: 10, rating: 4.7, rc: 85, done: 210, age: 120, lat: 32.4735, lng: 35.0990),
      st('s3', 'سوبر ماركت المدينة', 'كل احتياجات البيت', 'grocery', 'east', true,
          prep: 15, rating: 4.9, rc: 60, done: 150, age: 90, sched: true, lat: 32.4715, lng: 35.1002),
      st('s4', 'حلويات السلطان', 'كنافة وحلويات عربية', 'arabic_sweets', 'east', false,
          prep: 15, rating: 4.6, rc: 40, done: 95, age: 5, lat: 32.4731, lng: 35.0968),
      st('s5', 'شاورما الغربية', 'شاورما وفلافل', 'shawarma', 'west', true,
          prep: 20, rating: 4.5, rc: 30, done: 70, age: 3, also: ['hummus_falafel'], lat: 32.4770, lng: 35.0850),
      st('s6', 'بيتزا روما', 'بيتزا على الحطب', 'pizza', 'west', false, age: 0, soon: true),
      st('s7', 'برغر هاوس', 'برغر مشوي على الفحم', 'burgers', 'west', true,
          featured: true, prep: 20, rating: 4.7, rc: 25, done: 60, age: 12, lat: 32.4766, lng: 35.0861),
      st('s8', 'بروستد الطازج', 'بروستد ووجبات عائلية', 'broasted', 'east', true,
          prep: 20, rating: 4.4, rc: 18, done: 40, age: 60, also: ['meals'], lat: 32.4741, lng: 35.0979),
      st('s9', 'بوظة الثلج', 'بوظة عربية وإيطالية', 'ice_cream', 'west', true,
          prep: 5, rating: 4.8, rc: 33, done: 80, age: 150, lat: 32.4779, lng: 35.0839),
      st('s10', 'صيدلية الشفاء', 'أدوية ومستلزمات عناية', 'pharmacy', 'east', true,
          prep: 10, rating: 4.9, rc: 22, done: 45, age: 300, also: ['beauty'], lat: 32.4719, lng: 35.0995),
      st('s11', 'مكتبة الطالب', 'قرطاسية وكتب مدرسية', 'books', 'west', true,
          prep: 10, rating: 4.6, rc: 12, done: 20, age: 8, lat: 32.4775, lng: 35.0855),
      st('s12', 'خضار أبو أحمد', 'خضار وفواكه طازجة كل يوم', 'vegetables', 'east', true,
          prep: 10, rating: 4.7, rc: 40, done: 120, age: 220, lat: 32.4728, lng: 35.0960),
      st('s13', 'محمص النخبة', 'قهوة ومكسرات محمصة', 'roastery', 'west', true,
          prep: 10, rating: 4.8, rc: 28, done: 65, age: 20, also: ['gifts'], lat: 32.4768, lng: 35.0844),
      st('s14', 'عالم الإلكترونيات', 'إكسسوارات جوال وكهربائيات', 'electronics', 'east', false, age: 0, soon: true),
    ]);

    void menu(String store, String section, List<(String, String?, double)> items) {
      final sec = ProductSection(id: _nid('sec'), storeId: store, name: section);
      _sections.add(sec);
      for (final (n, d, p) in items) {
        _products.add(Product(id: _nid('p'), storeId: store, sectionId: sec.id, name: n, description: d, price: p));
      }
    }

    menu('s1', 'برغر', [
      ('وجبة برغر لحم', 'برغر لحم مع بطاطا ومشروب', 20),
      ('برغر دجاج كرسبي', 'صدر دجاج مقرمش مع صوص خاص', 18),
      ('دبل برغر', 'قطعتين لحم مع جبنة شيدر', 28),
    ]);
    menu('s1', 'مشاوي', [
      ('نص كيلو مشاوي مشكل', 'كباب وشيش طاووق مع خبز وسلطات', 55),
      ('سيخ شيش طاووق', 'سيخ واحد مع خبز', 12),
    ]);
    menu('s1', 'مقبلات', [('بطاطا مقلية', 'صحن وسط', 8), ('حمص', 'صحن حمص بالطحينة', 10)]);
    menu('s2', 'عصائر', [('عصير مانجا', 'طازج 500 مل', 10), ('عصير برتقال', 'طازج 500 مل', 9), ('ليمون ونعنع', 'بارد 500 مل', 8)]);
    menu('s2', 'كوكتيلات', [
      ('فخفخينا', 'فواكه مشكلة مع قشطة وعسل', 10),
      ('كوكتيل فواكه', 'فواكه موسمية مع قشطة', 15),
      ('أفوكادو بالعسل', 'مع مكسرات', 18),
    ]);
    menu('s3', 'ألبان وأجبان', [('حليب طازج 1 لتر', null, 7), ('لبنة 500 غرام', null, 12), ('جبنة بيضاء', 'نص كيلو', 20)]);
    menu('s3', 'خبز ومعجنات', [('ربطة خبز', null, 5)]);
    menu('s3', 'مشروبات', [('مياه معدنية 6 قناني', null, 10), ('كولا 1.5 لتر', null, 7)]);
    menu('s4', 'كنافة', [('كنافة نابلسية', 'ربع كيلو', 15)]);
    menu('s4', 'حلويات شرقية', [('بقلاوة مشكلة', 'ربع كيلو', 20)]);
    menu('s5', 'شاورما', [('ساندويش شاورما دجاج', null, 12), ('وجبة شاورما عربي', 'مع بطاطا وثومية', 25)]);
    menu('s5', 'فلافل', [('ساندويش فلافل', null, 6)]);
    menu('s7', 'برغر', [('برغر كلاسيك', 'لحم مشوي مع خس وبندورة', 22), ('برغر جبنة مزدوج', null, 30)]);
    menu('s8', 'بروستد', [('وجبة بروستد 4 قطع', 'مع بطاطا وثومية', 28), ('وجبة عائلية 12 قطعة', null, 75)]);
    menu('s9', 'بوظة', [('بوظة عربية بالفستق', 'كاسة وسط', 12), ('بوظة إيطالية', 'سكوبين', 10)]);
    menu('s10', 'مستلزمات', [('مسكن ألم', 'علبة', 12), ('معقم يدين', '250 مل', 9)]);
    menu('s11', 'قرطاسية', [('دفتر 100 ورقة', null, 6), ('علبة ألوان', '24 لون', 15)]);
    menu('s12', 'خضار', [('بندورة 1 كيلو', null, 5), ('خيار 1 كيلو', null, 4)]);
    menu('s12', 'فواكه', [('موز 1 كيلو', null, 8), ('تفاح 1 كيلو', null, 9)]);
    menu('s13', 'قهوة', [('قهوة عربية مع هيل', 'ربع كيلو', 18)]);
    menu('s13', 'مكسرات', [('مكسرات مشكلة', 'نص كيلو', 35)]);
    // sizes and add-ons (juice store)
    _addons.addAll(const [
      StoreAddon(id: 'ad1', storeId: 's2', name: 'قشطة', price: 2, sortOrder: 1),
      StoreAddon(id: 'ad2', storeId: 's2', name: 'كاشو', price: 2, sortOrder: 2),
      StoreAddon(id: 'ad3', storeId: 's2', name: 'عسل', price: 2, sortOrder: 3),
      StoreAddon(id: 'ad4', storeId: 's1', name: 'جبنة إضافية', price: 3, sortOrder: 1),
      StoreAddon(id: 'ad5', storeId: 's1', name: 'صوص حار', price: 1, sortOrder: 2),
    ]);
    for (final (storeId, names) in [
      ('s2', L.sizeTemplates['عصائر وكوكتيلات']!),
      ('s1', ['ساندويش', 'وجبة']),
    ]) {
      for (final (n, name) in names.indexed) {
        _storeSizes.add(StoreSize(id: 'ss_${storeId}_$n', storeId: storeId, name: name, sortOrder: n + 1));
      }
    }
    for (var i = 0; i < _products.length; i++) {
      final p = _products[i];
      if (p.name == 'فخفخينا') {
        _products[i] = p.copyWith(sizes: [
          for (final (n, (code, price)) in [('صغير', 10.0), ('وسط', 13.0), ('كبير', 16.0), ('كبير جدًا', 20.0), ('دبل', 25.0)].indexed)
            ProductSize(id: 'sz_${p.id}_$code', code: code, price: price, sortOrder: n + 1)
        ], addonIds: ['ad1', 'ad2', 'ad3']);
      } else if (p.name == 'كوكتيل فواكه') {
        _products[i] = p.copyWith(addonIds: ['ad1', 'ad2', 'ad3']);
      } else if (p.storeId == 's1' && p.name.contains('برغر')) {
        _products[i] = p.copyWith(addonIds: ['ad4', 'ad5']);
      }
    }
    _products.add(Product(
        id: _nid('p'),
        storeId: 's1',
        sectionId: _sections.first.id,
        name: 'برغر بالفطر',
        description: 'منتج جديد مقترح من المطعم',
        price: 24,
        approvalStatus: 'pending'));

    final mango = _products.firstWhere((p) => p.name == 'عصير مانجا');
    _offers.addAll([
      Offer(
          id: _nid('of'),
          storeId: 's2',
          storeName: 'عصائر الفواكه',
          productId: mango.id,
          title: 'خصم 20% على عصير المانجا',
          description: 'لفترة محدودة',
          discountPct: 20,
          startsAt: now.subtract(const Duration(days: 1)),
          endsAt: now.add(const Duration(days: 30)),
          status: 'approved'),
      Offer(
          id: _nid('of'),
          storeId: 's1',
          storeName: 'مطعم البركة',
          title: 'خصم 15% على كل الوجبات يوم الجمعة',
          discountPct: 15,
          startsAt: now.add(const Duration(days: 2)),
          endsAt: now.add(const Duration(days: 3)),
          status: 'pending'),
    ]);

    _addresses.addAll(const [
      Address(
          id: 'ad1',
          areaId: 'east',
          label: 'البيت',
          details: 'قرب المسجد الكبير، الطابق الثاني',
          lat: 32.4741,
          lng: 35.0999,
          isDefault: true),
      Address(id: 'ad2', areaId: 'west', label: 'بيت أهلي', details: 'الحارة الشمالية، بجانب الدكان', lat: 32.4779, lng: 35.0841),
    ]);

    _couriers.addAll([
      Courier(
          id: 'k1',
          name: 'محمد الكابتن',
          phone: '+970590000021',
          vehiclePlate: '12-345-67',
          licenseNumber: 'L-1001',
          licenseExpiry: now.add(const Duration(days: 400)),
          documentsStatus: 'approved',
          isApproved: true,
          isOnline: true,
          rating: 4.9,
          ratingCount: 50),
      Courier(
          id: 'k2',
          name: 'خالد الكابتن',
          phone: '+970590000022',
          vehiclePlate: '23-456-78',
          licenseNumber: 'L-1002',
          licenseExpiry: now.add(const Duration(days: 200)),
          documentsStatus: 'approved',
          isApproved: true,
          isOnline: true,
          rating: 4.7,
          ratingCount: 31),
      Courier(
          id: 'k3',
          name: 'سامر الكابتن',
          phone: '+970590000023',
          vehicleOwner: 'company',
          vehiclePlate: '34-567-89',
          licenseNumber: 'L-1003',
          licenseExpiry: now.add(const Duration(days: 30)),
          documentsStatus: 'approved',
          isApproved: true,
          rating: 4.8,
          ratingCount: 12),
      Courier(
          id: 'k4',
          name: 'يوسف (بانتظار الاعتماد)',
          phone: '+970590000024',
          licenseNumber: 'L-1004',
          licenseExpiry: now.add(const Duration(days: 600)),
          documentsStatus: 'pending'),
    ]);
    // the captain waiting for approval sent his licence and ID photos
    _courierDocs.add(CourierDocuments(
        id: _nid('doc'),
        courierId: 'k4',
        courierName: 'يوسف (بانتظار الاعتماد)',
        courierPhone: '+970590000024',
        licenseFront: demoLicenseImage,
        licenseBack: demoLicenseBackImage,
        idCard: demoIdImage,
        licenseNumber: 'L-1004',
        licenseExpiry: now.add(const Duration(days: 600)),
        nationalId: '401234567',
        createdAt: now.subtract(const Duration(hours: 2))));

    // A few past/active orders so the admin dashboard is not empty
    if (role == UserRole.admin || role == UserRole.staff) _seedAdminOrders(now);
    if (role == UserRole.storeOwner) _seedStoreOrders(now);
    if (role == UserRole.courier) _seedCourierHistory(now);
  }

  void _seedAdminOrders(DateTime now) {
    Order mk(String storeId, List<(String, int)> lines, String status,
        {int minsAgo = 5, String? courier, String area = 'east', String? reject, String? cancel, String customer = 'أحمد'}) {
      final store = _stores.firstWhere((s) => s.id == storeId);
      final items = lines.map((l) {
        final p = _products.firstWhere((p) => p.name == l.$1);
        return OrderItem(productId: p.id, name: p.name, unitPrice: p.price, quantity: l.$2, lineTotal: p.price * l.$2);
      }).toList();
      final sub = items.fold<double>(0, (a, b) => a + b.lineTotal);
      final fee = _feeFor(store.areaId, area) ?? 10;
      final created = now.subtract(Duration(minutes: minsAgo));
      final c = courier == null ? null : _couriers.firstWhere((k) => k.id == courier);
      final o = Order(
        id: _nid('o'),
        number: ++_orderNo,
        kind: 'store_order',
        status: status,
        storeId: storeId,
        storeName: store.name,
        customerId: 'cust',
        customerName: customer,
        customerPhone: '+970590000002',
        pickupAreaId: store.areaId,
        dropoffAreaId: area,
        dropoffText: area == 'east' ? 'البيت - قرب المسجد الكبير' : 'الحارة الشمالية',
        subtotal: sub,
        deliveryFee: fee,
        total: sub + fee,
        storeCommissionAmount: sub * _settings.storeCommissionPct / 100,
        courierId: c?.id,
        courierName: c?.name,
        courierPhone: c?.phone,
        createdAt: created,
        prepMinutes: status == 'pending_store' ? null : 20,
        expectedReadyAt: status == 'pending_store' ? null : created.add(const Duration(minutes: 20)),
        deliveredAt: status == 'delivered' ? created.add(const Duration(minutes: 35)) : null,
        paymentStatus: status == 'delivered' ? 'collected' : 'pending',
        courierEarning: null,
        platformDeliveryShare: null,
        rejectReason: reject,
        cancelReason: cancel,
        history: [
          StatusEvent('pending_store', created),
          if (status != 'pending_store' && status != 'rejected' && status != 'cancelled')
            StatusEvent('preparing', created.add(const Duration(minutes: 1)), 'مدة التجهيز 20 دقيقة'),
          if (c != null) StatusEvent('courier_assigned', created.add(const Duration(minutes: 8)), 'قبل الكابتن المهمة'),
          if (status == 'picked_up' || status == 'delivered')
            StatusEvent('picked_up', created.add(const Duration(minutes: 21))),
          if (status == 'delivered') StatusEvent('delivered', created.add(const Duration(minutes: 35))),
          if (status == 'rejected') StatusEvent('rejected', created.add(const Duration(minutes: 1)), 'سبب الرفض: $reject'),
          if (status == 'cancelled') StatusEvent('cancelled', created.add(const Duration(minutes: 2)), cancel),
        ],
      );
      _orders.add(o);
      if (status == 'delivered') {
        _recordFinance(o);
      }
      return o;
    }

    mk('s1', [('وجبة برغر لحم', 2), ('بطاطا مقلية', 1)], 'delivered', minsAgo: 75, courier: 'k1');
    mk('s3', [('حليب طازج 1 لتر', 2), ('ربطة خبز', 1)], 'delivered', minsAgo: 60, courier: 'k2', area: 'west', customer: 'ليلى');
    mk('s2', [('كوكتيل فواكه', 2)], 'delivered', minsAgo: 50, courier: 'k1', customer: 'رامي');
    mk('s5', [('وجبة شاورما عربي', 1)], 'rejected', minsAgo: 40, area: 'west', reject: 'ضغط الطلبات', customer: 'سمر');
    mk('s1', [('نص كيلو مشاوي مشكل', 1)], 'picked_up', minsAgo: 30, courier: 'k2', customer: 'محمود');
    mk('s3', [('مياه معدنية 6 قناني', 1)], 'preparing', minsAgo: 8, customer: 'هبة');
    final late = mk('s2', [('عصير برتقال', 3)], 'pending_store', minsAgo: 2, customer: 'علي');
    _alerts.add(AdminAlert(
        id: _nid('al'),
        type: 'store_no_response',
        message: 'عصائر الفواكه لم يستجب للطلب رقم ${late.number} — اتصل بالمتجر لإبلاغه',
        orderId: late.id,
        orderNumber: late.number,
        createdAt: now.subtract(const Duration(minutes: 1))));
    final rej = _orders.firstWhere((o) => o.status == 'rejected');
    _alerts.add(AdminAlert(
        id: _nid('al'),
        type: 'store_rejected',
        message: 'رفض شاورما الغربية الطلب رقم ${rej.number} — السبب: ضغط الطلبات. تواصل مع الزبون لتوضيح الأمر أو اقتراح متجر بديل.',
        orderId: rej.id,
        orderNumber: rej.number,
        createdAt: rej.createdAt.add(const Duration(minutes: 1))));
    _alerts.add(AdminAlert(
        id: _nid('al'),
        type: 'new_product',
        message: 'منتج جديد بانتظار الموافقة: برغر بالفطر',
        createdAt: now.subtract(const Duration(hours: 3))));
    _complaints.add(Complaint(
      id: _nid('cm'),
      number: ++_complaintNo,
      subject: 'الطلب وصل بارد',
      category: 'late_order',
      submitterRole: 'customer',
      submitterName: 'رامي',
      orderId: _orders[2].id,
      orderNumber: _orders[2].number,
      status: 'new',
      createdAt: now.subtract(const Duration(minutes: 50)),
      messages: [
        ComplaintMessage(
            authorName: 'رامي', fromAdmin: false, body: 'الكوكتيل وصل دافي وتأخر شوي', at: now.subtract(const Duration(minutes: 50)))
      ],
    ));
  }

  // =====================================================================
  // Auth
  // =====================================================================
  @override
  AppUser? get currentUser => _user;

  @override
  Future<void> sendOtp(String phone) async {
    if (phone.replaceAll(RegExp(r'\D'), '').length < 9) throw AppException('أدخل رقم هاتف صحيح');
    await _delay(null);
  }

  @override
  Future<void> verifyOtp(String phone, String code, {String? fullName}) async {
    await _delay(null);
    if (code.trim() != demoOtp) throw AppException('رمز التحقق غير صحيح (في النسخة التجريبية الرمز هو $demoOtp)');
    final (id, name) = switch (role) {
      UserRole.admin => ('admin', 'مدير ${Brand.name}'),
      UserRole.staff => ('staff1', 'سارة الموظفة'),
      UserRole.storeOwner => ('owner1', 'صاحب مطعم البركة'),
      UserRole.courier => ('k1', 'محمد الكابتن'),
      UserRole.customer => ('cust', 'أحمد'),
    };
    _user = AppUser(
      id: id,
      name: (fullName?.trim().isNotEmpty ?? false) ? fullName!.trim() : name,
      phone: phone,
      role: role,
      permissions: role == UserRole.staff ? const ['orders', 'complaints'] : const [],
    );
    notifyListeners();
    if (simulate && role == UserRole.storeOwner) _startStoreSimulation();
    if (simulate && role == UserRole.courier) _startCourierSimulation();
  }

  @override
  Future<void> signOut() async {
    _user = null;
    notifyListeners();
  }

  @override
  Future<void> updateMyProfile({String? name, String? email, bool? notifyOffers}) async {
    _requireUser();
    final e = email?.trim();
    if (e != null && e.isNotEmpty && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      throw AppException('البريد الإلكتروني غير صحيح');
    }
    _user = _user!.copyWith(
        name: name?.trim(), email: (e?.isEmpty ?? true) ? null : e, clearEmail: e != null && e.isEmpty, notifyOffers: notifyOffers);
    notifyListeners();
  }

  String? _pendingPhone;

  @override
  Future<void> startPhoneChange(String phone) async {
    _requireUser();
    if (!isValidMobile(phone)) throw AppException('رقم الهاتف غير صحيح');
    _pendingPhone = normalizePhone(phone);
    await _delay(null);
  }

  @override
  Future<void> confirmPhoneChange(String phone, String code) async {
    _requireUser();
    if (code.trim() != demoOtp) throw AppException('رمز التحقق غير صحيح (في النسخة التجريبية الرمز هو $demoOtp)');
    _user = _user!.copyWith(phone: _pendingPhone ?? normalizePhone(phone));
    _pendingPhone = null;
    notifyListeners();
  }

  @override
  Future<void> deleteMyAccount() async {
    _requireUser();
    if (_user!.role != UserRole.customer) throw AppException('حذف الحساب من التطبيق للزبائن بس. تواصل مع الإدارة.');
    if (_orders.any((o) => o.customerId == _user!.id && o.isActive)) {
      throw AppException('عندك طلب لسا ما خلص. احذف الحساب بعد ما يوصل.');
    }
    _addresses.clear();
    await signOut();
  }

  @override
  Future<void> updateMyName(String name) async {
    _requireUser();
    _user = _user!.copyWith(name: name);
    notifyListeners();
  }

  @override
  Future<String> uploadMyPhoto(Uint8List bytes, {String contentType = 'image/jpeg'}) async {
    _requireUser();
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }

  @override
  Future<void> setMyAvatar(String? url) async {
    _requireUser();
    _user = _user!.copyWith(avatarUrl: url, clearAvatar: url == null);
    notifyListeners();
  }

  @override
  Future<void> storeSetLogo(String storeId, String? url) async {
    _requireStore(storeId);
    final i = _stores.indexWhere((s) => s.id == storeId);
    _stores[i] = _stores[i].copyWith(logoUrl: url, clearLogo: url == null);
    notifyListeners();
  }

  // =====================================================================
  // Shared
  // =====================================================================
  @override
  Future<List<Area>> areas({bool includeInactive = false}) =>
      _delay(_areas.where((a) => includeInactive || a.isActive).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  @override
  Future<List<DeliveryFee>> deliveryFees() => _delay(List.of(_fees));

  @override
  Future<List<StoreCategory>> categories() => _delay(
      (_cats.where((c) => c.isActive || (_user?.isAdminTeam ?? false)).toList())..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  @override
  Future<PlatformSettings> settings() => _delay(_settings.copy());

  double? _feeFor(String from, String to, [String vehicle = 'motorcycle']) {
    final aOk = _areas.any((a) => a.id == from && a.isActive) && _areas.any((a) => a.id == to && a.isActive);
    if (!aOk) return null;
    final f = _fees.where((f) => f.fromAreaId == from && f.toAreaId == to && f.vehicleType == vehicle && f.isActive);
    return f.isEmpty ? null : f.first.fee;
  }

  @override
  Future<double?> quoteFee(String fromAreaId, String toAreaId, {String vehicle = 'motorcycle'}) =>
      _delay(_feeFor(fromAreaId, toAreaId, vehicle));

  // =====================================================================
  // Customer
  // =====================================================================
  double _discountFor(Product p) {
    var best = 0.0;
    for (final o in _offers) {
      if (o.storeId == p.storeId && o.isActive && (o.productId == null || o.productId == p.id)) {
        best = max(best, o.discountPct);
      }
    }
    return best;
  }

  @override
  Future<List<Store>> stores({String? categorySlug}) => _delay(_stores
      .where((s) =>
          (s.isApproved || s.isComingSoon) &&
          !s.isSuspended &&
          !_archived.contains(s.id) &&
          (categorySlug == null || s.inCategory('c_$categorySlug') || _cats.any((c) => c.slug == categorySlug && s.inCategory(c.id))))
      .map(_withClosing)
      .toList());

  /// «مفتوح حتى …» on demo cards: today's closing time from the hours, or a made-up one.
  Store _withClosing(Store s) {
    if (!s.isOpen || s.isBusy) return s;
    final now = DateTime.now();
    if (_hoursOn.contains(s.id)) {
      final h = (_hours[s.id] ?? const <StoreHours>[]).where((x) => x.weekday == now.weekday % 7).firstOrNull;
      if (h == null || h.opens == h.closes) return s;
      final p = h.closes.split(':').map(int.parse).toList();
      var t = DateTime(now.year, now.month, now.day, p[0], p[1]);
      if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
      return s.copyWith(closesAt: t);
    }
    final i = _stores.indexOf(s);
    final t = DateTime(now.year, now.month, now.day, now.hour).add(Duration(minutes: 30 + 90 * (i % 5)));
    return s.copyWith(closesAt: t);
  }

  @override
  Future<List<HomeBanner>> homeBanners() async {
    final all = [..._banners]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return _delay((_user?.isAdminTeam ?? false) ? all : all.where((b) => b.isLive).toList());
  }

  @override
  Future<HomeBanner> saveBanner(HomeBanner b) async {
    _requirePerm('offers');
    if (b.imageUrl.isEmpty) throw AppException('اختار صورة للبنر');
    final saved = b.id.isEmpty
        ? HomeBanner(
            id: _nid('bn'), imageUrl: b.imageUrl, imageUrlHe: b.imageUrlHe, imageUrlEn: b.imageUrlEn,
            title: b.title, titleHe: b.titleHe, titleEn: b.titleEn, storeId: b.storeId, group: b.group,
            placement: b.placement, sortOrder: b.sortOrder, isActive: b.isActive)
        : b;
    final i = _banners.indexWhere((x) => x.id == b.id);
    i < 0 ? _banners.add(saved) : _banners[i] = saved;
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteBanner(String id) async {
    _requirePerm('offers');
    _banners.removeWhere((b) => b.id == id);
    notifyListeners();
  }

  @override
  Future<String> uploadHomeImage(String folder, Uint8List bytes, {String contentType = 'image/jpeg'}) async {
    _requireAdmin();
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }

  @override
  Future<Store> store(String id) => _delay(_stores.firstWhere((s) => s.id == id));

  @override
  Future<List<ProductSection>> sections(String storeId) => _delay(_sections.where((s) => s.storeId == storeId).toList());

  @override
  Future<List<Product>> products(String storeId) => _delay(_products
      .where((p) => p.storeId == storeId && p.approvalStatus == 'approved')
      .map((p) => p.copyWith(discountPct: _discountFor(p)))
      .toList());

  @override
  Future<List<Offer>> activeOffers() => _delay(_offers.where((o) => o.isActive).toList());

  @override
  Future<List<Address>> myAddresses() => _delay(_user == null ? <Address>[] : List.of(_addresses));

  @override
  Future<Address> addAddress(
      {required String areaId, required String label, required String details, double? lat, double? lng}) async {
    _requireUser();
    final a = Address(id: _nid('ad'), areaId: areaId, label: label, details: details, lat: lat, lng: lng);
    _addresses.add(a);
    notifyListeners();
    return _delay(a);
  }

  @override
  Future<void> deleteAddress(String id) async {
    _addresses.removeWhere((a) => a.id == id);
    notifyListeners();
  }

  @override
  Future<Order> placeOrder({
    required String storeId,
    required List<CartLine> lines,
    required String fulfillment,
    String? addressId,
    required String customerName,
    required String customerPhone,
    required String paymentMethod,
    String? notes,
    DateTime? scheduledFor,
    String? couponCode,
  }) async {
    _requireUser();
    await _delay(null);
    if (customerName.trim().isEmpty || customerPhone.trim().isEmpty) throw AppException('الاسم ورقم الهاتف مطلوبان');
    if (paymentMethod == 'card' && !_settings.cardPaymentEnabled) throw AppException('الدفع بالبطاقة غير متاح حاليًا');
    final store = _stores.firstWhere((s) => s.id == storeId);
    if (!store.isApproved || store.isSuspended || store.isComingSoon) throw AppException('المتجر غير متاح');
    if (scheduledFor == null && !store.isOpen) throw AppException('المتجر مغلق حاليًا، يمكنك إكمال الطلب عند فتحه');
    if (scheduledFor != null) {
      if (!store.scheduledOrdersEnabled) throw AppException('هذا المتجر لا يقبل الطلبات المجدولة');
      if (scheduledFor.isBefore(DateTime.now().add(const Duration(minutes: 30)))) {
        throw AppException('الطلب المجدول يجب أن يكون بعد نصف ساعة على الأقل');
      }
      if (!_scheduleOk(store, fulfillment, scheduledFor)) throw AppException('المتجر ما بيشتغل بهاد الوقت، اختار وقت ثاني');
    }
    if (lines.isEmpty) throw AppException('السلة فارغة');
    Address? addr;
    var fee = 0.0;
    if (fulfillment == 'delivery') {
      addr = _addresses.where((a) => a.id == addressId).firstOrNull;
      if (addr == null) throw AppException('اختر عنوان التوصيل');
      if (!store.serves(addr.areaId)) throw AppException('هذا المتجر لا يوصّل إلى منطقتك');
      fee = _feeFor(store.areaId, addr.areaId) ?? (throw AppException('التوصيل غير متاح لهذه المنطقة حاليًا'));
    }
    var sub = 0.0, disc = 0.0;
    final items = <OrderItem>[];
    for (final l in lines) {
      final p = _products.firstWhere((x) => x.id == l.product.id,
          orElse: () => throw AppException('منتج غير موجود في هذا المتجر'));
      if (p.storeId != storeId || p.approvalStatus != 'approved') throw AppException('منتج غير موجود في هذا المتجر');
      if (!p.isAvailable) throw AppException('المنتج «${p.name}» غير متوفر حاليًا');
      var base = p.price;
      ProductSize? size;
      if (p.hasSizes) {
        size = p.sizes.where((z) => z.code == l.size?.code).firstOrNull;
        if (size == null) throw AppException('اختر حجم «${p.name}»');
        if (!size.isAvailable) throw AppException('حجم ${size.code} من «${p.name}» غير متوفر حاليًا');
        base = size.price;
      }
      final adds = <StoreAddon>[];
      for (final a in l.addons) {
        final cur = _addons.where((x) => x.id == a.id && p.addonIds.contains(x.id)).firstOrNull;
        if (cur == null) throw AppException('إضافة غير موجودة لهذا المنتج');
        if (!cur.isAvailable) throw AppException('الإضافة «${cur.name}» غير متوفرة حاليًا');
        if (!adds.any((x) => x.id == cur.id)) adds.add(cur);
      }
      final addSum = adds.fold(0.0, (a, x) => a + x.price);
      final d = _discountFor(p);
      sub += (base + addSum) * l.quantity;
      disc += _r2(base * l.quantity * d / 100);
      items.add(OrderItem(
          productId: p.id,
          name: p.name,
          unitPrice: base + addSum,
          discountPct: d,
          quantity: l.quantity,
          lineTotal: _r2(base * l.quantity * (1 - d / 100) + addSum * l.quantity),
          notes: l.notes,
          sizeCode: size?.code,
          addons: [for (final a in adds) (name: a.name, price: a.price)]));
    }
    final pct = store.commissionPct ?? _settings.storeCommissionPct;
    var dDisc = _settings.freeDeliveryEnabled ? (_deliveryOffers[storeId]?.discountFor(sub - disc, fee) ?? 0.0) : 0.0;
    var cDisc = 0.0;
    String? code;
    if (couponCode != null && couponCode.trim().isNotEmpty) {
      final q = _quoteCoupon(couponCode, storeId, sub - disc, fee - dDisc);
      if (!q.ok) throw AppException(q.message);
      code = q.code;
      q.isDelivery ? dDisc += q.discount : cDisc = q.discount;
    }
    final now = DateTime.now();
    final o = Order(
      id: _nid('o'),
      number: ++_orderNo,
      kind: 'store_order',
      status: 'pending_store',
      fulfillment: fulfillment,
      customerId: _user!.id,
      storeId: storeId,
      storeName: store.name,
      customerName: customerName.trim(),
      customerPhone: customerPhone.trim(),
      pickupAreaId: store.areaId,
      pickupText: store.name,
      dropoffAreaId: addr?.areaId,
      dropoffText: addr == null ? null : '${addr.label} - ${addr.details}',
      subtotal: sub,
      discountTotal: disc,
      deliveryFee: fee,
      total: _r2(sub - disc - cDisc + fee - dDisc),
      couponCode: code,
      couponDiscount: cDisc,
      deliveryDiscount: dDisc,
      paymentMethod: paymentMethod,
      storeCommissionAmount: _r2((sub - disc) * pct / 100),
      notes: notes?.trim().isEmpty ?? true ? null : notes!.trim(),
      scheduledFor: scheduledFor,
      createdAt: now,
      items: items,
      history: [StatusEvent('pending_store', now)],
    );
    _orders.insert(0, o);
    notifyListeners();
    if (simulate) _simulateStoreOrder(o.id);
    return o;
  }

  double _r2(double v) => double.parse(v.toStringAsFixed(2));

  @override
  Future<Order> createParcel({
    required Place pickup,
    required Place dropoff,
    required String recipientName,
    required String recipientPhone,
    required String description,
    required String size,
    required bool fragile,
    required String customerName,
    required String customerPhone,
    required String feePayer,
    required String paymentMethod,
    String? notes,
  }) async {
    _requireUser();
    await _delay(null);
    if (!_settings.personalParcelEnabled) throw AppException('خدمة إرسال الطرود متوقفة حاليًا');
    if (description.trim().isEmpty) throw AppException('وصف محتويات الطرد مطلوب');
    if (recipientName.trim().isEmpty || recipientPhone.trim().isEmpty) throw AppException('اسم المستلم ورقم هاتفه مطلوبان');
    double? fee;
    if (size != 'oversized') {
      fee = _feeFor(pickup.areaId, dropoff.areaId) ?? (throw AppException('التوصيل غير متاح بين هاتين المنطقتين'));
    }
    final now = DateTime.now();
    final o = Order(
      id: _nid('o'),
      number: ++_orderNo,
      kind: 'personal_parcel',
      status: size == 'oversized' ? 'pending_review' : 'awaiting_courier',
      customerId: _user!.id,
      customerName: customerName,
      customerPhone: customerPhone,
      recipientName: recipientName,
      recipientPhone: recipientPhone,
      pickupAreaId: pickup.areaId,
      pickupText: pickup.text,
      dropoffAreaId: dropoff.areaId,
      dropoffText: dropoff.text,
      parcelDescription: description,
      parcelSize: size,
      parcelFragile: fragile,
      deliveryFee: fee ?? 0,
      total: fee ?? 0,
      feePayer: feePayer,
      paymentMethod: paymentMethod,
      notes: notes,
      createdAt: now,
      history: [StatusEvent(size == 'oversized' ? 'pending_review' : 'awaiting_courier', now)],
    );
    _orders.insert(0, o);
    if (size == 'oversized') {
      _alerts.add(AdminAlert(
          id: _nid('al'),
          type: 'oversized_parcel',
          message: 'طرد كبير رقم ${o.number} يحتاج مراجعة وتوفير سيارة. تواصل مع الزبون لتحديد السعر.',
          orderId: o.id,
          orderNumber: o.number,
          createdAt: now));
      if (simulate) {
        // in the demo the "admin" prices it after a few seconds
        _later(6, () => _setParcelPrice(o.id, 40, 'car', 'اتفاق هاتفي مع الزبون (تجريبي)'));
      }
    } else if (simulate) {
      _simulateCourier(o.id, fromStatus: 'awaiting_courier');
    }
    notifyListeners();
    return o;
  }

  @override
  Future<List<Order>> myOrders() =>
      _delay(_orders.where((o) => o.customerId == _user?.id).map(_withChange).toList());

  Order _withChange(Order o) {
    final r = _changeRequests[o.id];
    if (r == null || r.status != 'pending') return o;
    return _copy(o, pendingChange: r);
  }

  @override
  Future<Order> order(String id) => _delay(_withChange(_orders.firstWhere((o) => o.id == id)));

  @override
  Future<Map<String, dynamic>> tracking(String orderId) async {
    final o = _orders.firstWhere((o) => o.id == orderId);
    final c = o.courierId == null ? null : _couriers.firstWhere((k) => k.id == o.courierId);
    return _delay({
      'status': o.status,
      'courier': c == null || o.isFinished
          ? null
          : {'name': c.name, 'vehicle_type': c.vehicleType, 'rating': c.rating},
    });
  }

  @override
  Future<void> cancelMyOrder(String orderId, {String? reason}) async {
    final o = _orders.firstWhere((o) => o.id == orderId && o.customerId == _user?.id);
    if (!o.canCustomerCancel) throw AppException('لا يمكن إلغاء الطلب بعد قبول المتجر، تواصل مع الدعم');
    _update(orderId, 'cancelled', note: reason ?? 'ألغاه الزبون', cancelReason: reason ?? 'ألغاه الزبون');
  }

  @override
  Future<void> confirmParcelPrice(String orderId) async {
    final o = _orders.firstWhere((o) => o.id == orderId);
    if (!o.awaitingPriceConfirmation) throw AppException('لا يوجد سعر بانتظار التأكيد');
    _update(orderId, 'awaiting_courier', note: 'وافق الزبون على السعر ${o.deliveryFee} ₪');
    if (simulate) _simulateCourier(orderId, fromStatus: 'awaiting_courier');
  }

  @override
  Future<void> respondToChange(String requestId, bool approve) async {
    final e = _changeRequests.entries.firstWhere((e) => e.value.id == requestId);
    final o = _orders.firstWhere((o) => o.id == e.key);
    if (e.value.status != 'pending') throw AppException('انتهت صلاحية هذا التعديل');
    _changeRequests[e.key] = e.value.withStatus(approve ? 'approved' : 'rejected');
    final prev = _holdPrev.remove(o.id) ?? 'preparing';
    if (e.value.fromStore) {
      if (!approve) {
        _update(o.id, 'cancelled',
            note: 'الزبون ما بدّه الطلب بدون الأصناف الناقصة', cancelReason: 'الزبون ما بدّه الطلب بدون الأصناف الناقصة');
        return;
      }
      final left = _withoutAddons(o.items, e.value.removedItemIds, e.value.removedAddons);
      final sub = left.fold<double>(0, (a, i) => a + i.unitPrice * i.quantity);
      final disc = left.fold<double>(0, (a, i) => a + i.unitPrice * i.quantity - i.lineTotal);
      _replace(_copy(o, items: left, subtotal: sub, discountTotal: disc, total: e.value.newTotal));
      _update(o.id, prev, note: 'وافق الزبون على الطلب بدون الأصناف الناقصة');
      return;
    }
    final back = prev == 'rejected' ? 'pending_store' : prev;
    if (approve && e.value.newTotal != null) {
      _replace(_copy(o,
          total: e.value.newTotal,
          subtotal: max(0, e.value.newTotal! - o.deliveryFee),
          discountTotal: 0));
    }
    _update(o.id, back,
        note: approve ? 'وافق الزبون على التعديل: ${e.value.description}' : 'رفض الزبون التعديل — بقي الطلب كما هو');
  }

  /// Demo order items carry no ids: the store app names them «#index».
  List<OrderItem> _itemsWithout(List<OrderItem> items, List<String> ids) =>
      [for (var k = 0; k < items.length; k++) if (!ids.contains(items[k].id ?? '#$k')) items[k]];

  /// The items left, with the missing add-ons taken off (price and list).
  List<OrderItem> _withoutAddons(List<OrderItem> items, List<String> ids, List<({String itemId, String name})> addons) => [
        for (var k = 0; k < items.length; k++)
          if (!ids.contains(items[k].id ?? '#$k'))
            () {
              final i = items[k];
              final key = i.id ?? '#$k';
              final out = i.addons.where((a) => addons.any((x) => x.itemId == key && x.name == a.name));
              if (out.isEmpty) return i;
              final cut = out.fold<double>(0, (s, a) => s + a.price);
              return OrderItem(
                  id: i.id,
                  productId: i.productId,
                  name: i.name,
                  unitPrice: i.unitPrice - cut,
                  discountPct: i.discountPct,
                  quantity: i.quantity,
                  lineTotal: i.lineTotal - cut * i.quantity,
                  notes: i.notes,
                  sizeCode: i.sizeCode,
                  addons: [for (final a in i.addons) if (!out.contains(a)) a]);
            }()
      ];

  @override
  Future<void> rateOrder(String orderId, int courierStars, {int? storeStars, String? comment}) async {
    final o = _orders.firstWhere((o) => o.id == orderId);
    if (o.status != 'delivered') throw AppException('يمكن التقييم بعد التسليم فقط');
    _replace(_copy(o, rated: true));
  }

  @override
  Future<void> remindWhenOpen(String storeId) async {
    // In the demo, the closed store "opens" after 15 seconds to show the reminder.
    if (!simulate) return;
    _later(15, () {
      final i = _stores.indexWhere((s) => s.id == storeId);
      if (i < 0 || _stores[i].isOpen) return;
      _stores[i] = _stores[i].copyWith(isOpen: true);
      _notify('المتجر الذي اخترته أصبح مفتوحًا!',
          'أضفت منتجات من ${_stores[i].name} إلى سلتك، يمكنك الآن إكمال طلبك.', {'type': 'store_opened', 'store_id': storeId});
    });
  }

  @override
  Future<List<AppNotification>> notifications() => _delay(List.of(_notifications.reversed));

  @override
  Future<void> markNotificationsRead() async {
    for (var i = 0; i < _notifications.length; i++) {
      final n = _notifications[i];
      _notifications[i] = AppNotification(id: n.id, title: n.title, body: n.body, at: n.at, read: true, data: n.data);
    }
    notifyListeners();
  }

  @override
  Future<void> submitComplaint({required String subject, required String body, String category = 'other', String? orderId}) async {
    _requireUser();
    if (body.trim().isEmpty) throw AppException('اكتب تفاصيل الشكوى');
    final o = orderId == null ? null : _orders.firstWhere((x) => x.id == orderId);
    final c = Complaint(
      id: _nid('cm'),
      number: ++_complaintNo,
      subject: subject.trim().isEmpty ? 'شكوى' : subject.trim(),
      category: category,
      submitterRole: roleToDb(_user!.role),
      submitterName: _user!.name,
      orderId: orderId,
      orderNumber: o?.number,
      status: 'new',
      createdAt: DateTime.now(),
      messages: [ComplaintMessage(authorName: _user!.name, fromAdmin: false, body: body.trim(), at: DateTime.now())],
    );
    _complaints.insert(0, c);
    _alerts.add(AdminAlert(
        id: _nid('al'),
        type: 'complaint',
        message: 'شكوى جديدة رقم ${c.number}: ${c.subject}',
        orderId: orderId,
        orderNumber: o?.number,
        createdAt: DateTime.now()));
    notifyListeners();
    if (simulate && (role == UserRole.customer || role == UserRole.courier)) {
      _later(8, () {
        final i = _complaints.indexWhere((x) => x.id == c.id);
        _complaints[i] = _complaints[i].copyWith(status: 'in_review', messages: [
          ..._complaints[i].messages,
          ComplaintMessage(
              authorName: 'إدارة ${Brand.name}', fromAdmin: true, body: 'وصلتنا رسالتك وبنتابعها هسا، شكرًا لصبرك 🙏', at: DateTime.now()),
        ]);
        notifyListeners();
      });
    }
  }

  @override
  Future<List<Complaint>> myComplaints() =>
      _delay(_complaints.where((c) => c.submitterName == _user?.name && _user != null && c.submitterRole == roleToDb(_user!.role)).toList());

  // =====================================================================
  // Simulation (demo only): the store and the captain act on their own
  // =====================================================================
  void _later(int seconds, void Function() f) => _timers.add(Timer(Duration(seconds: seconds), f));

  void _simulateStoreOrder(String id) {
    _later(5, () {
      final o = _orders.firstWhere((o) => o.id == id);
      if (o.status != 'pending_store') return;
      final at = o.scheduledFor;
      if (at != null) {
        // scheduled: the store confirms now and prepares near the time
        const prep = 30;
        final ready = o.fulfillment == 'delivery' ? at.subtract(const Duration(minutes: 15)) : at;
        _replace(_copy(o, prepMinutes: prep, expectedReadyAt: ready));
        _update(id, 'preparing', note: 'تم تأكيد الطلب المجدول، مدة التجهيز $prep دقيقة');
        _notify('المتجر قبل طلبك', 'تم تأكيد طلبك المجدول رقم ${o.number}', {'type': 'store_accepted', 'order_id': id});
        return;
      }
      final prep = 1; // minutes, short for the demo
      _replace(_copy(o, prepMinutes: prep, expectedReadyAt: DateTime.now().add(Duration(minutes: prep))));
      _update(id, 'preparing', note: 'مدة التجهيز $prep دقيقة');
      _notify('المتجر قبل طلبك', 'طلبك رقم ${o.number} قيد التجهيز', {'type': 'store_accepted', 'order_id': id});
      if (o.fulfillment == 'pickup') {
        _later(20, () {
          _update(id, 'ready');
          _notify('طلبك جاهز للاستلام', 'طلبك رقم ${o.number} جاهز، تفضّل استلمه من المتجر',
              {'type': 'ready_for_pickup', 'order_id': id});
        });
        return;
      }
      _simulateCourier(id, fromStatus: 'preparing');
    });
  }

  void _simulateCourier(String id, {required String fromStatus}) {
    // offer → accept → (ready) → pickup → near → delivered
    _later(6, () {
      final o = _orders.firstWhere((o) => o.id == id);
      if (o.isFinished || o.status == 'on_hold') return;
      final free = _couriers.where((c) => c.isOnline && c.isApproved && !c.isSuspended && !_busy(c.id)).toList();
      if (free.isEmpty) {
        _alerts.add(AdminAlert(
            id: _nid('al'),
            type: 'no_courier',
            message: 'لا يوجد كابتن متاح للطلب رقم ${o.number}',
            orderId: id,
            orderNumber: o.number,
            createdAt: DateTime.now()));
        notifyListeners();
        return;
      }
      final c = free[_rnd.nextInt(free.length)];
      _replace(_copy(o, courierId: c.id, courierName: c.name, courierPhone: c.phone,
          history: [...o.history, StatusEvent('courier_assigned', DateTime.now(), 'قبل الكابتن المهمة')]));
      notifyListeners();
      final readyIn = o.kind == 'store_order' ? 14 : 0;
      if (readyIn > 0) _later(readyIn, () => _update(id, 'ready'));
      _later(readyIn + 8, () {
        if (_orders.firstWhere((o) => o.id == id).isFinished) return;
        _update(id, 'picked_up');
        _notify('الكابتن استلم طلبك', 'طلبك رقم ${o.number} في الطريق إليك', {'type': 'picked_up', 'order_id': id});
      });
      _later(readyIn + 18, () {
        if (_orders.firstWhere((o) => o.id == id).isFinished) return;
        _notify('الكابتن اقترب من موقعك', 'جهّز حالك، طلبك رقم ${o.number} صار قريب', {'type': 'courier_near', 'order_id': id});
      });
      _later(readyIn + 26, () {
        final cur = _orders.firstWhere((o) => o.id == id);
        if (cur.isFinished) return;
        _replace(_copy(cur, deliveredAt: DateTime.now(), paymentStatus: 'collected'));
        _update(id, 'delivered');
        _recordFinance(_orders.firstWhere((o) => o.id == id));
        _rewardInviter(cur.customerId);
        if (cur.isParcel) {
          _notify('تم تسليم الطرد', 'تم تسليم طردك رقم ${cur.number} بنجاح', {'type': 'delivered', 'order_id': id});
        } else {
          _notify('وصل طلبك', 'تم تسليم طلبك رقم ${cur.number}، بالهنا والعافية', {'type': 'delivered', 'order_id': id});
        }
      });
    });
  }

  bool _busy(String courierId) => _orders.any((o) => o.courierId == courierId && o.isActive);

  void _notify(String title, String body, Map<String, dynamic> data) {
    _notifications.add(AppNotification(id: _nid('n'), title: title, body: body, at: DateTime.now(), data: data));
    notifyListeners();
  }

  // =====================================================================
  // Order helpers
  // =====================================================================
  final _holdPrev = <String, String>{};

  void _replace(Order o) {
    final i = _orders.indexWhere((x) => x.id == o.id);
    _orders[i] = o;
  }

  void _update(String id, String status, {String? note, String? cancelReason, String? rejectReason}) {
    final o = _orders.firstWhere((o) => o.id == id);
    _replace(_copy(o,
        status: status,
        cancelReason: cancelReason,
        rejectReason: rejectReason,
        history: [...o.history, StatusEvent(status, DateTime.now(), note)]));
    notifyListeners();
  }

  Order _copy(Order o,
          {String? status,
          String? courierId,
          String? courierName,
          String? courierPhone,
          double? subtotal,
          double? discountTotal,
          double? deliveryFee,
          double? total,
          int? prepMinutes,
          DateTime? expectedReadyAt,
          DateTime? deliveredAt,
          String? paymentStatus,
          double? courierEarning,
          double? platformDeliveryShare,
          String? cancelReason,
          String? rejectReason,
          String? vehicleType,
          DateTime? feeOverrideAt,
          String? feeOverrideReason,
          List<StatusEvent>? history,
          ChangeRequest? pendingChange,
          List<OrderItem>? items,
          DateTime? scheduledFor,
          bool clearCourier = false,
          bool? rated}) =>
      Order(
        id: o.id,
        number: o.number,
        kind: o.kind,
        status: status ?? o.status,
        fulfillment: o.fulfillment,
        customerId: o.customerId,
        storeId: o.storeId,
        storeName: o.storeName,
        courierId: clearCourier ? null : (courierId ?? o.courierId),
        courierName: clearCourier ? null : (courierName ?? o.courierName),
        courierPhone: clearCourier ? null : (courierPhone ?? o.courierPhone),
        customerName: o.customerName,
        customerPhone: o.customerPhone,
        recipientName: o.recipientName,
        recipientPhone: o.recipientPhone,
        pickupAreaId: o.pickupAreaId,
        pickupText: o.pickupText,
        dropoffAreaId: o.dropoffAreaId,
        dropoffText: o.dropoffText,
        parcelDescription: o.parcelDescription,
        parcelSize: o.parcelSize,
        parcelFragile: o.parcelFragile,
        subtotal: subtotal ?? o.subtotal,
        discountTotal: discountTotal ?? o.discountTotal,
        deliveryFee: deliveryFee ?? o.deliveryFee,
        total: total ?? o.total,
        couponCode: o.couponCode,
        couponDiscount: o.couponDiscount,
        deliveryDiscount: o.deliveryDiscount,
        feePayer: o.feePayer,
        paymentMethod: o.paymentMethod,
        paymentStatus: paymentStatus ?? o.paymentStatus,
        storeCommissionAmount: o.storeCommissionAmount,
        courierEarning: courierEarning ?? o.courierEarning,
        platformDeliveryShare: platformDeliveryShare ?? o.platformDeliveryShare,
        notes: o.notes,
        prepMinutes: prepMinutes ?? o.prepMinutes,
        scheduledFor: scheduledFor ?? o.scheduledFor,
        expectedReadyAt: expectedReadyAt ?? o.expectedReadyAt,
        createdAt: o.createdAt,
        deliveredAt: deliveredAt ?? o.deliveredAt,
        cancelReason: cancelReason ?? o.cancelReason,
        rejectReason: rejectReason ?? o.rejectReason,
        vehicleType: vehicleType ?? o.vehicleType,
        feeOverrideAt: feeOverrideAt ?? o.feeOverrideAt,
        feeOverrideReason: feeOverrideReason ?? o.feeOverrideReason,
        items: items ?? o.items,
        history: history ?? o.history,
        pendingChange: pendingChange ?? o.pendingChange,
        rated: rated ?? o.rated,
      );

  // =====================================================================
  // Admin
  // =====================================================================
  @override
  Future<DashboardStats> dashboardStats() async {
    _requireAdmin();
    final today = DateTime.now();
    bool isToday(DateTime? d) => d != null && d.year == today.year && d.month == today.month && d.day == today.day;
    final delivered = _orders.where((o) => o.status == 'delivered' && isToday(o.deliveredAt));
    return _delay(DashboardStats(
      newOrders: _orders.where((o) => o.status == 'pending_store' || o.status == 'pending_review').length,
      activeOrders: _orders
          .where((o) => const {'preparing', 'ready', 'awaiting_courier', 'picked_up', 'on_hold'}.contains(o.status))
          .length,
      openStores: _stores.where((s) => s.isOpen && s.isApproved && !s.isSuspended).length,
      onlineCouriers: _couriers.where((c) => c.isOnline && !c.isSuspended).length,
      freeCouriers: _couriers.where((c) => c.isOnline && !c.isSuspended && !_busy(c.id)).length,
      openAlerts: _alerts.where((a) => a.isOpen).length,
      todayOrders: _orders.where((o) => isToday(o.createdAt)).length,
      todayDelivered: delivered.length,
      todaySales: delivered.fold(0.0, (a, o) => a + o.total),
      todayPlatformRevenue: _ledger.where((l) => l.party == 'platform' && isToday(l.at)).fold(0.0, (a, l) => a + l.amount),
      pendingProducts: _products.where((p) => p.approvalStatus == 'pending').length,
      pendingOffers: _offers.where((o) => o.status == 'pending').length,
      openComplaints: _complaints.where((c) => const {'new', 'in_review', 'awaiting_reply'}.contains(c.status)).length,
    ));
  }

  static const statusGroups = {
    'new': {'pending_store', 'pending_review'},
    'preparing': {'preparing', 'ready', 'on_hold'},
    'delivering': {'awaiting_courier', 'picked_up'},
    'done': {'delivered'},
    'cancelled': {'cancelled', 'rejected'},
  };

  @override
  Future<List<Order>> allOrders({String? statusGroup, String? search}) async {
    _requireAdmin();
    final g = statusGroups[statusGroup];
    final q = search?.trim() ?? '';
    return _delay(_orders
        .where((o) => g == null || g.contains(o.status))
        .where((o) =>
            q.isEmpty ||
            o.number.toString().contains(q) ||
            matchesSearch(q, [o.storeName, o.customerName, o.customerPhone, o.recipientName, o.recipientPhone]))
        .map(_withChange)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
  }

  @override
  Future<List<AdminAlert>> alerts({bool openOnly = true}) async {
    _requireAdmin();
    return _delay(_alerts.where((a) => !openOnly || a.isOpen).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
  }

  @override
  Future<void> resolveAlert(String alertId, String note) async {
    _requireAdmin();
    if (note.trim().isEmpty) throw AppException('سجّل الإجراء الذي اتخذته');
    final i = _alerts.indexWhere((a) => a.id == alertId);
    final a = _alerts[i];
    _alerts[i] = AdminAlert(
        id: a.id,
        type: a.type,
        message: a.message,
        orderId: a.orderId,
        orderNumber: a.orderNumber,
        status: 'resolved',
        resolutionNote: note.trim(),
        createdAt: a.createdAt,
        resolvedAt: DateTime.now());
    notifyListeners();
  }

  @override
  Future<void> adminCancelOrder(String orderId, String reason) async {
    _requireAdmin();
    if (reason.trim().isEmpty) throw AppException('سبب الإلغاء مطلوب');
    final o = _orders.firstWhere((o) => o.id == orderId);
    if (o.isFinished) throw AppException('الطلب منتهي');
    _update(orderId, 'cancelled', note: 'ألغته الإدارة: $reason', cancelReason: reason);
  }

  void _setParcelPrice(String orderId, double fee, String vehicle, String reason) {
    final o = _orders.firstWhere((o) => o.id == orderId);
    _replace(_copy(o,
        deliveryFee: fee,
        total: o.subtotal - o.discountTotal + fee,
        vehicleType: vehicle,
        feeOverrideAt: DateTime.now(),
        feeOverrideReason: reason,
        status: 'pending_review'));
    _notify('تم تحديد سعر التوصيل', 'سعر توصيل طردك رقم ${o.number} هو ${fee.toStringAsFixed(0)} ₪. افتح التطبيق لتأكيد الطلب.',
        {'type': 'price_set', 'order_id': orderId});
  }

  @override
  Future<void> adminSetParcelPrice(String orderId, double fee, String vehicle, String reason) async {
    _requireAdmin();
    if (reason.trim().isEmpty) throw AppException('سبب تعديل السعر مطلوب');
    _setParcelPrice(orderId, fee, vehicle, reason);
  }

  @override
  Future<void> adminProposeChange(String orderId, String description, double? newTotal) async {
    _requireAdmin();
    final o = _orders.firstWhere((o) => o.id == orderId);
    if (_changeRequests[orderId]?.status == 'pending') throw AppException('يوجد تعديل بانتظار رد الزبون');
    _changeRequests[orderId] = ChangeRequest(
        id: _nid('cr'),
        description: description,
        newTotal: newTotal,
        expiresAt: DateTime.now().add(Duration(minutes: _settings.modifiedOrderTimeoutMinutes)));
    _holdPrev[orderId] = o.status;
    _update(orderId, 'on_hold', note: 'بانتظار موافقة الزبون على تعديل: $description');
  }

  @override
  Future<void> adminRecordPhoneAnswer(String requestId, bool approve) => respondToChange(requestId, approve);

  @override
  Future<void> adminRedispatch(String orderId) async {
    _requireAdmin();
    final o = _orders.firstWhere((o) => o.id == orderId);
    _replace(_copy(o, clearCourier: true, history: [...o.history, StatusEvent(o.status, DateTime.now(), 'إعادة توزيع من الإدارة')]));
    notifyListeners();
    _simulateCourier(orderId, fromStatus: o.status);
  }

  @override
  Future<void> adminAssignCourier(String orderId, String courierId) async {
    _requireAdmin();
    if (_busy(courierId)) throw AppException('الكابتن لديه مهمة أخرى');
    final o = _orders.firstWhere((o) => o.id == orderId);
    final c = _couriers.firstWhere((c) => c.id == courierId);
    _replace(_copy(o,
        courierId: c.id,
        courierName: c.name,
        courierPhone: c.phone,
        history: [...o.history, StatusEvent('courier_assigned', DateTime.now(), 'تعيين يدوي من الإدارة')]));
    notifyListeners();
  }

  @override
  Future<List<Store>> adminStores() async {
    _requireAdmin();
    return _delay(_stores.where((s) => !_archived.contains(s.id)).toList());
  }

  @override
  Future<Store> saveStore(Store store, {String? ownerName, String? ownerPhone}) async {
    _requireAdmin();
    if (store.name.trim().isEmpty) throw AppException('اسم المتجر مطلوب');
    final i = _stores.indexWhere((s) => s.id == store.id);
    final cat = _cats.where((c) => c.id == store.categoryId).firstOrNull;
    var s = store.copyWith(categorySlug: cat?.slug);
    if (s.isComingSoon) s = s.copyWith(isOpen: false, scheduledOrdersEnabled: false);
    if (i < 0) {
      _stores.add(s);
    } else {
      _stores[i] = s;
    }
    notifyListeners();
    return s;
  }

  @override
  Future<StoreCategory> saveCategory(StoreCategory c) async {
    _requirePerm('stores');
    if (c.name.trim().isEmpty) throw AppException('اكتب اسم القسم');
    final i = _cats.indexWhere((x) => x.id == c.id);
    final saved = i < 0
        ? StoreCategory(
            id: 'c_${c.slug}', slug: c.slug, name: c.name.trim(), nameHe: c.nameHe, nameEn: c.nameEn,
            icon: c.icon, imageUrl: c.imageUrl, group: c.group,
            sortOrder: c.sortOrder, isActive: c.isActive)
        : c.copyWith(name: c.name.trim());
    if (i < 0) {
      _cats.add(saved);
    } else {
      _cats[i] = saved;
    }
    notifyListeners();
    return saved;
  }

  @override
  Future<void> deleteCategory(String categoryId) async {
    _requirePerm('stores');
    if (_stores.any((s) => s.categoryId == categoryId && !_archived.contains(s.id))) {
      throw AppException('في متاجر قسمها الأساسي هذا القسم. انقلها لقسم ثاني أو أخفِ القسم بدل حذفه');
    }
    _cats.removeWhere((c) => c.id == categoryId);
    for (var i = 0; i < _stores.length; i++) {
      if (_stores[i].extraCategoryIds.contains(categoryId)) {
        _stores[i] = _stores[i].copyWith(extraCategoryIds: _stores[i].extraCategoryIds.where((x) => x != categoryId).toList());
      }
    }
    notifyListeners();
  }

  @override
  Future<void> reorderCategories(List<String> idsInOrder) async {
    _requirePerm('stores');
    for (var n = 0; n < idsInOrder.length; n++) {
      final i = _cats.indexWhere((c) => c.id == idsInOrder[n]);
      if (i >= 0) _cats[i] = _cats[i].copyWith(sortOrder: (n + 1) * 10);
    }
    notifyListeners();
  }

  @override
  Future<List<Product>> adminProducts({String? storeId, String? approvalStatus}) async {
    _requireAdmin();
    return _delay(_products
        .where((p) => (storeId == null || p.storeId == storeId) && (approvalStatus == null || p.approvalStatus == approvalStatus))
        .toList());
  }

  @override
  Future<List<StoreAddon>> storeAddons(String storeId) async =>
      _delay(_addons.where((a) => a.storeId == storeId).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  @override
  Future<void> saveProductOptions(String productId, List<ProductSize> sizes, List<String> addonIds) async {
    _requirePerm('stores');
    final i = _products.indexWhere((p) => p.id == productId);
    if (i < 0) throw AppException('المنتج غير موجود');
    if (sizes.any((z) => z.price < 0)) throw AppException('سعر الحجم غير صحيح');
    final storeList = _storeSizes.where((z) => z.storeId == _products[i].storeId).toList();
    final list = <ProductSize>[];
    for (final z in sizes) {
      final ss = storeList.where((x) => x.name == z.code).firstOrNull;
      if (ss == null) throw AppException('الحجم «${z.code}» مش من أحجام هالمتجر');
      list.add(ProductSize(
          id: 'sz_${productId}_${z.code}', code: z.code, price: z.price, isAvailable: z.isAvailable, sortOrder: ss.sortOrder));
    }
    list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    var p = _products[i].copyWith(sizes: list, addonIds: List.of(addonIds));
    if (list.isNotEmpty) p = p.copyWith(price: list.map((z) => z.price).reduce(min));
    _products[i] = p;
    notifyListeners();
  }

  @override
  Future<StoreAddon> saveAddon(StoreAddon a) async {
    _requirePerm('stores');
    if (a.name.trim().isEmpty) throw AppException('اكتب اسم الإضافة');
    if (a.price < 0) throw AppException('السعر غير صحيح');
    final i = _addons.indexWhere((x) => x.id == a.id);
    final saved = i < 0
        ? StoreAddon(id: _nid('ad'), storeId: a.storeId, name: a.name.trim(), price: a.price, isAvailable: a.isAvailable,
            sortOrder: _addons.where((x) => x.storeId == a.storeId).length + 1)
        : a.copyWith(name: a.name.trim());
    if (i < 0) {
      _addons.add(saved);
    } else {
      _addons[i] = saved;
    }
    notifyListeners();
    return saved;
  }

  @override
  Future<List<StoreSize>> storeSizes(String storeId) async =>
      _delay(_storeSizes.where((z) => z.storeId == storeId).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  @override
  Future<void> saveStoreSizes(String storeId, List<StoreSize> sizes) async {
    _requirePerm('stores');
    final names = sizes.map((z) => z.name.trim()).toList();
    if (names.any((n) => n.isEmpty)) throw AppException('اكتب اسم كل حجم');
    if (names.toSet().length != names.length) throw AppException('في حجم مكرر');
    final old = {for (final z in _storeSizes.where((z) => z.storeId == storeId)) z.id: z};
    final saved = [
      for (final (i, z) in sizes.indexed)
        StoreSize(id: z.id.isEmpty ? _nid('ss') : z.id, storeId: storeId, name: z.name.trim(), sortOrder: i + 1)
    ];
    // products follow: renamed sizes get the new name and order, removed ones disappear
    final byOldName = <String, StoreSize?>{
      for (final o in old.values) o.name: saved.where((z) => z.id == o.id).firstOrNull,
    };
    for (var i = 0; i < _products.length; i++) {
      final p = _products[i];
      if (p.storeId != storeId || p.sizes.isEmpty) continue;
      final next = [
        for (final z in p.sizes)
          if (byOldName.containsKey(z.code) && byOldName[z.code] != null)
            ProductSize(id: z.id, code: byOldName[z.code]!.name, price: z.price, isAvailable: z.isAvailable,
                sortOrder: byOldName[z.code]!.sortOrder)
          else if (!byOldName.containsKey(z.code))
            z
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      _products[i] = p.copyWith(sizes: next);
    }
    _storeSizes
      ..removeWhere((z) => z.storeId == storeId)
      ..addAll(saved);
    notifyListeners();
  }

  @override
  Future<void> deleteAddon(String addonId) async {
    _requirePerm('stores');
    _addons.removeWhere((a) => a.id == addonId);
    for (var i = 0; i < _products.length; i++) {
      if (_products[i].addonIds.contains(addonId)) {
        _products[i] = _products[i].copyWith(addonIds: _products[i].addonIds.where((x) => x != addonId).toList());
      }
    }
    notifyListeners();
  }

  @override
  Future<void> deleteProduct(String productId) async {
    _requireAdmin();
    _products.removeWhere((p) => p.id == productId);
    notifyListeners();
  }

  @override
  Future<Product> saveProduct(Product product) async {
    _requireAdmin();
    if (product.name.trim().isEmpty) throw AppException('اسم المنتج مطلوب');
    if (product.price < 0) throw AppException('السعر غير صحيح');
    final i = _products.indexWhere((p) => p.id == product.id);
    if (i < 0) {
      _products.add(product);
    } else {
      _products[i] = product;
    }
    notifyListeners();
    return product;
  }

  @override
  Future<String> uploadProductImage(String storeId, Uint8List bytes, {String contentType = 'image/jpeg'}) async {
    _requireAdmin();
    // The demo keeps the photo in memory as a data address.
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }

  @override
  Future<void> reviewProduct(String productId, bool approve, {String? reason}) async {
    _requireAdmin();
    final i = _products.indexWhere((p) => p.id == productId);
    _products[i] = _products[i].copyWith(approvalStatus: approve ? 'approved' : 'rejected');
    notifyListeners();
  }

  @override
  Future<void> addSection(String storeId, String name) async {
    _requireAdmin();
    _sections.add(ProductSection(id: _nid('sec'), storeId: storeId, name: name));
    notifyListeners();
  }

  @override
  Future<void> renameSection(String sectionId, String name) async {
    _requireAdmin();
    final i = _sections.indexWhere((s) => s.id == sectionId);
    final s = _sections[i];
    _sections[i] = ProductSection(id: s.id, storeId: s.storeId, name: name.trim(), sortOrder: s.sortOrder);
    notifyListeners();
  }

  @override
  Future<void> deleteSection(String sectionId) async {
    _requireAdmin();
    if (_products.any((p) => p.sectionId == sectionId)) {
      throw AppException('القسم فيه منتجات. انقلها لقسم تاني أو احذفها أول');
    }
    _sections.removeWhere((s) => s.id == sectionId);
    notifyListeners();
  }

  CouponQuote _quoteCoupon(String raw, String storeId, double products, double fee) {
    CouponQuote no(String m) => CouponQuote(ok: false, message: m);
    final c = _coupons.where((x) => x.code == raw.trim().toUpperCase()).firstOrNull;
    final owner = c == null ? null : _giftOwner[c.code];
    if (c == null || !c.isActive || (owner != null && owner != _user?.id)) return no('الكود غير صحيح');
    if (owner == null && !_settings.couponsEnabled) return no('الكوبونات غير متاحة حاليًا');
    if (c.endsAt != null && c.endsAt!.isBefore(DateTime.now())) return no('الكود منتهي أو لم يبدأ بعد');
    if (c.storeId != null && c.storeId != storeId) return no('الكود خاص بمتجر آخر');
    if (products < c.minOrder) return no('الكود لطلبات من ${L.money(c.minOrder)} وأكثر');
    final mine = _orders.where((o) =>
        o.customerId == _user?.id && o.couponCode == c.code && !['cancelled', 'rejected'].contains(o.status));
    if (mine.length >= c.perCustomerLimit) return no('استخدمت هذا الكود من قبل');
    if (c.newCustomersOnly &&
        _orders.any((o) => o.customerId == _user?.id && o.kind == 'store_order' && !['cancelled', 'rejected'].contains(o.status))) {
      return no('الكود للطلب الأول فقط');
    }
    var d = switch (c.kind) {
      'percent' => _r2(products * c.value / 100),
      'amount' => min(c.value, products),
      _ => max(fee, 0.0),
    };
    if (c.maxDiscount != null && c.kind != 'free_delivery') d = min(d, c.maxDiscount!);
    if (d <= 0) return no(c.kind == 'free_delivery' ? 'التوصيل مجاني أصلًا لهذا الطلب' : 'الكود لا يعطي خصمًا على هذا الطلب');
    return CouponQuote(ok: true, code: c.code, kind: c.kind, discount: d);
  }

  /// Same rules as the database: ready time (15 minutes before for delivery) inside the hours,
  /// never on a day off, 08:00–23:00 for stores without hours, 30 minutes to 7 days ahead.
  bool _scheduleOk(Store store, String fulfillment, DateTime at) {
    final now = DateTime.now();
    if (at.isBefore(now.add(const Duration(minutes: 30))) || at.isAfter(now.add(const Duration(days: 7)))) return false;
    final r = fulfillment == 'delivery' ? at.subtract(const Duration(minutes: 15)) : at;
    final day = DateTime(r.year, r.month, r.day);
    if ((_holidays[store.id] ?? const <DateTime>[]).contains(day)) return false;
    int mins(String t) { final p = t.split(':').map(int.parse).toList(); return p[0] * 60 + p[1]; }
    final m = r.hour * 60 + r.minute;
    final hours = _hours[store.id] ?? const <StoreHours>[];
    if (!_hoursOn.contains(store.id) || hours.isEmpty) return m >= 8 * 60 && m <= 23 * 60;
    for (final h in hours) {
      final o = mins(h.opens), c = mins(h.closes);
      if (h.weekday == r.weekday % 7 && (o == c || (o < c && m >= o && m < c) || (o > c && m >= o))) return true;
      if (h.weekday == (r.weekday + 6) % 7 && o > c && m < c) return true;
    }
    return false;
  }

  @override
  Future<void> setMyLanguage(String lang) async {}

  @override
  Future<List<DateTime>> scheduledSlots(String storeId, String fulfillment) async {
    final store = _stores.firstWhere((s) => s.id == storeId);
    if (!store.scheduledOrdersEnabled) return _delay(const <DateTime>[]);
    final start = DateTime.now().add(const Duration(minutes: 30));
    const step = 30 * 60 * 1000;
    var t = DateTime.fromMillisecondsSinceEpoch((start.millisecondsSinceEpoch + step - 1) ~/ step * step);
    final out = <DateTime>[];
    for (; t.isBefore(DateTime.now().add(const Duration(days: 7))); t = t.add(const Duration(minutes: 30))) {
      if (_scheduleOk(store, fulfillment, t)) out.add(t);
    }
    return _delay(out);
  }

  @override
  Future<CouponQuote> checkCoupon(
      {required String code, required String storeId, required double products, required double fee}) async {
    _requireUser();
    return _delay(_quoteCoupon(code, storeId, products, fee));
  }

  @override
  Future<List<StoreDeliveryOffer>> deliveryOffers() async =>
      _delay(_settings.freeDeliveryEnabled || (_user?.isAdminTeam ?? false) ? _deliveryOffers.values.toList() : const []);

  @override
  Future<List<Coupon>> adminCoupons() async {
    _requirePerm('offers');
    return _delay([
      for (final c in _coupons.reversed.where((c) => !_giftOwner.containsKey(c.code)))
        Coupon.fromJson({
          ...c.toJson(),
          'id': c.id,
          'orders': [
            {'count': _orders.where((o) => o.couponCode == c.code).length}
          ],
        })
    ]);
  }

  @override
  Future<void> saveCoupon(Coupon c) async {
    _requirePerm('offers');
    final code = c.code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9_-]{3,20}$').hasMatch(code)) {
      throw AppException('الكود من 3 إلى 20 حرف إنجليزي أو رقم بدون مسافات');
    }
    if (_coupons.any((x) => x.code == code && x.id != c.id)) throw AppException('هذا الكود موجود');
    if (c.kind != 'free_delivery' && c.value <= 0) throw AppException('اكتب قيمة الخصم');
    if (c.kind == 'percent' && c.value > 100) throw AppException('النسبة لازم تكون 100% أو أقل');
    if (c.fundedBy == 'store' && c.storeId == null) throw AppException('كوبون على حساب المتجر لازم يكون لمتجر واحد');
    final saved = Coupon.fromJson({...c.toJson(), 'id': c.id.isEmpty ? _nid('cp') : c.id});
    final i = _coupons.indexWhere((x) => x.id == c.id);
    i < 0 ? _coupons.add(saved) : _coupons[i] = saved;
    notifyListeners();
  }

  String _gift(String owner, String title, Coupon shape, {required bool firstOrder}) {
    final rnd = Random();
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code = 'GIFT-${List.generate(6, (_) => abc[rnd.nextInt(abc.length)]).join()}';
    _coupons.add(Coupon(
      id: _nid('cp'),
      code: code,
      title: title,
      kind: shape.kind,
      value: shape.kind == 'free_delivery' ? 0 : shape.value,
      maxDiscount: shape.kind == 'percent' ? shape.maxDiscount : null,
      minOrder: shape.minOrder,
      newCustomersOnly: firstOrder,
      maxUses: 1,
      endsAt: DateTime.now().add(Duration(days: _referral.validDays)),
    ));
    _giftOwner[code] = owner;
    return code;
  }

  /// The inviter's gift once the friend's first order is done.
  void _rewardInviter(String? customerId) {
    final inviter = customerId == null ? null : _invitedBy[customerId];
    if (inviter == null || _rewardedInvites.contains(customerId) || !_referral.enabled) return;
    _rewardedInvites.add(customerId!);
    final code = _gift(inviter, 'هدية دعوة صاحبك', _referral.inviter, firstOrder: false);
    if (inviter == _user?.id) {
      _notify('صاحبك عمل أول طلب، وإلك هدية!', 'استعمل الكود $code على طلبك الجاي', {'type': 'referral_reward', 'code': code});
    }
  }

  @override
  Future<ReferralProgram> referralProgram() async => _delay(_referral);

  @override
  Future<void> saveReferralProgram(ReferralProgram p) async {
    _requirePerm('offers');
    for (final r in [p.friend, p.inviter]) {
      if (r.kind != 'free_delivery' && r.value <= 0) throw AppException('اكتب قيمة الهدية');
      if (r.kind == 'percent' && r.value > 100) throw AppException('النسبة لازم تكون 100% أو أقل');
    }
    _referral = p;
    notifyListeners();
  }

  @override
  Future<({int invited, int rewarded})> referralStats() async {
    _requirePerm('offers');
    return _delay((invited: _invitedBy.length, rewarded: _rewardedInvites.length));
  }

  @override
  Future<MyReferral> myReferral() async {
    _requireUser();
    final me = _user!.id;
    final rnd = Random();
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code = _inviteCodes.putIfAbsent(me, () => List.generate(6, (_) => abc[rnd.nextInt(abc.length)]).join());
    final hasOrders =
        _orders.any((o) => o.customerId == me && o.kind == 'store_order' && !['cancelled', 'rejected'].contains(o.status));
    return _delay(MyReferral(
      code: code,
      invited: _invitedBy.values.where((v) => v == me).length,
      rewarded: _invitedBy.entries.where((e) => e.value == me && _rewardedInvites.contains(e.key)).length,
      canRedeem: !_invitedBy.containsKey(me) && !hasOrders,
      coupons: [
        for (final c in _coupons.reversed.where((c) => _giftOwner[c.code] == me))
          GiftCoupon(
            code: c.code,
            title: c.title,
            shape: c,
            endsAt: c.endsAt,
            used: _orders.any((o) => o.couponCode == c.code && !['cancelled', 'rejected'].contains(o.status)),
          ),
      ],
    ));
  }

  @override
  Future<String> redeemReferral(String code) async {
    _requireUser();
    final me = _user!.id;
    if (!_referral.enabled) throw AppException('دعوة الأصحاب غير متاحة حاليًا');
    final inviter = _inviteCodes.entries.where((e) => e.value == code.trim().toUpperCase()).firstOrNull?.key;
    if (inviter == null) throw AppException('الكود غير صحيح');
    if (inviter == me) throw AppException('ما بتقدر تستعمل كودك');
    if (_invitedBy.containsKey(me)) throw AppException('استعملت كود صاحب من قبل');
    if (_orders.any((o) => o.customerId == me && o.kind == 'store_order' && !['cancelled', 'rejected'].contains(o.status))) {
      throw AppException('كود الصاحب للزبائن الجدد قبل أول طلب');
    }
    _invitedBy[me] = inviter;
    final gift = _gift(me, 'هدية من صاحبك', _referral.friend, firstOrder: true);
    notifyListeners();
    return _delay(gift);
  }

  @override
  Future<void> deleteCoupon(String id) async {
    _requirePerm('offers');
    _coupons.removeWhere((c) => c.id == id);
    notifyListeners();
  }

  @override
  Future<void> saveDeliveryOffer(String storeId, StoreDeliveryOffer? offer) async {
    _requirePerm('offers');
    offer == null
        ? _deliveryOffers.remove(storeId)
        : _deliveryOffers[storeId] =
            StoreDeliveryOffer(storeId: storeId, kind: offer.kind, minOrder: offer.minOrder, fundedBy: offer.fundedBy);
    notifyListeners();
  }

  @override
  Future<List<Offer>> adminOffers() async {
    _requireAdmin();
    return _delay(List.of(_offers));
  }

  @override
  Future<void> reviewOffer(String offerId, bool approve) async {
    _requireAdmin();
    final i = _offers.indexWhere((o) => o.id == offerId);
    _offers[i] = _offers[i].copyWith(status: approve ? 'approved' : 'rejected');
    notifyListeners();
  }

  @override
  Future<List<Courier>> couriers() async {
    _requireAdmin();
    return _delay(_couriers.map((c) => c.copyWith(isBusy: _busy(c.id))).toList());
  }

  @override
  Future<void> inviteCourier({
    required String name,
    required String phone,
    required String vehicleType,
    required String vehicleOwner,
    String? plate,
    String? licenseNumber,
    DateTime? licenseExpiry,
  }) async {
    _requireAdmin();
    if (name.trim().isEmpty || phone.trim().isEmpty) throw AppException('الاسم ورقم الهاتف مطلوبان');
    _couriers.add(Courier(
        id: _nid('k'),
        name: name.trim(),
        phone: phone.trim(),
        vehicleType: vehicleType,
        vehicleOwner: vehicleOwner,
        vehiclePlate: plate,
        licenseNumber: licenseNumber,
        licenseExpiry: licenseExpiry,
        isInvite: true));
    notifyListeners();
  }

  @override
  Future<void> updateCourier(Courier courier) async {
    _requireAdmin();
    final i = _couriers.indexWhere((c) => c.id == courier.id);
    _couriers[i] = courier;
    notifyListeners();
  }

  @override
  Future<void> saveArea(Area area) async {
    _requireAdmin();
    final i = _areas.indexWhere((a) => a.id == area.id);
    if (i < 0) {
      _areas.add(area);
      // create empty fee rows for the new area so the admin can price them
      for (final other in List.of(_areas)) {
        for (final pair in [(area.id, other.id), if (other.id != area.id) (other.id, area.id)]) {
          for (final v in ['motorcycle', 'car']) {
            _fees.add(DeliveryFee(id: _nid('fee'), fromAreaId: pair.$1, toAreaId: pair.$2, vehicleType: v, fee: 0, isActive: false));
          }
        }
      }
    } else {
      _areas[i] = area;
    }
    notifyListeners();
  }

  @override
  Future<void> saveFee(DeliveryFee fee) async {
    _requireAdmin();
    final i = _fees.indexWhere((f) => f.id == fee.id);
    _fees[i] = fee;
    notifyListeners();
  }

  @override
  Future<void> saveSettings(PlatformSettings settings) async {
    _requirePerm('settings');
    _settings = settings.copy();
    notifyListeners();
  }

  @override
  Future<List<Complaint>> allComplaints() async {
    _requireAdmin();
    return _delay(List.of(_complaints));
  }

  @override
  Future<void> updateComplaint(String complaintId, {String? status, String? reply, bool internal = false}) async {
    _requirePerm('complaints');
    if (status == 'closed' && !_user!.isManager) throw AppException('إغلاق الشكوى نهائيًا من صلاحية المدير فقط');
    final i = _complaints.indexWhere((c) => c.id == complaintId);
    final c = _complaints[i];
    _complaints[i] = c.copyWith(status: status, messages: [
      ...c.messages,
      if (reply != null && reply.trim().isNotEmpty)
        ComplaintMessage(authorName: 'الإدارة', fromAdmin: true, body: reply.trim(), isInternal: internal, at: DateTime.now()),
    ]);
    notifyListeners();
  }

  @override
  Future<FinanceReport> financeReport(DateTime from, DateTime to) async {
    _requirePerm('finance');
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
    bool inRange(DateTime? d) => d != null && !d.isBefore(DateTime(from.year, from.month, from.day)) && !d.isAfter(end);
    final done = _orders.where((o) => o.status == 'delivered' && inRange(o.deliveredAt));
    double bal(String party, String id) =>
        _ledger.where((l) => l.party == party && l.id == id && inRange(l.at)).fold(0.0, (a, l) => a + l.amount);
    return _delay(FinanceReport(
      commissions: _ledger
          .where((l) => l.party == 'platform' && l.type == 'store_commission' && inRange(l.at))
          .fold(0.0, (a, l) => a + l.amount),
      deliveryShare: _ledger
          .where((l) => l.party == 'platform' && (l.type == 'delivery_fee_platform' || l.type == 'daily_wage') && inRange(l.at))
          .fold(0.0, (a, l) => a + l.amount),
      stores: _stores.where((s) => !_archived.contains(s.id)).map((s) {
        final so = done.where((o) => o.storeId == s.id && o.kind == 'store_order');
        return PartyBalance(
            id: s.id,
            name: s.name,
            count: so.length,
            amount: so.fold(0.0, (a, o) => a + o.subtotal - o.discountTotal),
            balance: bal('store', s.id));
      }).toList(),
      couriers: _couriers.where((c) => !c.isInvite).map((c) {
        final co = done.where((o) => o.courierId == c.id);
        return PartyBalance(
            id: c.id,
            name: c.name,
            count: co.length,
            amount: co.fold(0.0, (a, o) => a + (o.courierEarning ?? 0)),
            balance: bal('courier', c.id));
      }).toList(),
    ));
  }

  @override
  Future<void> recordSettlement(
      {required String partyType, required String partyId, required DateTime from, required DateTime to,
      required double amount, required String method, String? notes}) async {
    _requireAdmin();
    _ledger.add((party: partyType, id: partyId, amount: -amount, at: DateTime.now(), type: 'settlement'));
    _settlements.add((party: partyType, id: partyId, amount: amount, at: DateTime.now(), method: method));
    notifyListeners();
  }

  // Captain cash floats (demo): same sums as courier_cash_rows in the database.
  final _floats = <String, ({double amount, double? received, DateTime? receivedAt})>{};
  String _floatKey(String courierId, DateTime d) => '$courierId|${d.year}-${d.month}-${d.day}';
  bool _sameDay(DateTime? a, DateTime d) => a != null && a.year == d.year && a.month == d.month && a.day == d.day;

  CourierCash _cashFor(Courier c, DateTime day) {
    final f = _floats[_floatKey(c.id, day)];
    final done = _orders.where((o) =>
        o.courierId == c.id && o.paymentMethod == 'cash' && o.status == 'delivered' && _sameDay(o.deliveredAt, day));
    final collected = _r2(done.fold(0.0, (a, o) => a + o.total));
    final paid = _r2(done.where((o) => o.kind == 'store_order').fold(0.0, (a, o) => a + o.subtotal - o.discountTotal));
    final share = _r2(done.fold(0.0, (a, o) => a + (o.courierEarning ?? 0)));
    final inHand = _r2((f?.amount ?? 0) + collected - paid);
    return CourierCash(
        courierId: c.id,
        name: c.name,
        phone: c.phone,
        floatAmount: f?.amount ?? 0,
        collected: collected,
        paidToStores: paid,
        inHand: inHand,
        courierShare: share,
        toHandOver: _r2(inHand - share),
        deliveries: done.length,
        openOrders: _orders.where((o) => o.courierId == c.id && o.status == 'picked_up').length,
        receivedAmount: f?.received,
        receivedAt: f?.receivedAt);
  }

  @override
  Future<List<CourierCash>> courierCash(DateTime day) async {
    _requireAdmin();
    return _delay([
      for (final c in _couriers)
        if (_floats.containsKey(_floatKey(c.id, day)) ||
            _orders.any((o) => o.courierId == c.id && _sameDay(o.deliveredAt, day)))
          _cashFor(c, day)
    ]);
  }

  @override
  Future<void> giveCourierFloat(String courierId, double amount, {String? notes}) async {
    _requireAdmin();
    final key = _floatKey(courierId, DateTime.now());
    if (_floats[key]?.receivedAt != null) throw AppException('تم استلام عهدة اليوم من الكابتن، ما بتقدر تعدّلها');
    if (amount < 0) throw AppException('المبلغ غير صحيح');
    _floats[key] = (amount: _r2(amount), received: null, receivedAt: null);
    notifyListeners();
  }

  @override
  Future<void> receiveCourierCash(String courierId, DateTime day, double amount,
      {String method = 'cash', String? notes}) async {
    _requireAdmin();
    final key = _floatKey(courierId, day);
    final f = _floats[key];
    if (f?.receivedAt != null) throw AppException('تم تسجيل الاستلام لهاليوم من قبل');
    final extra = _r2(amount - (f?.amount ?? 0));
    _floats[key] = (amount: f?.amount ?? 0, received: _r2(amount), receivedAt: DateTime.now());
    if (extra != 0) {
      _ledger.add((party: 'courier', id: courierId, amount: extra, at: DateTime.now(), type: 'settlement'));
      _settlements.add((party: 'courier', id: courierId, amount: -extra, at: DateTime.now(), method: method));
    }
    notifyListeners();
  }

  @override
  Future<CourierCash> courierMyCash() async {
    _requireCourier();
    return _delay(_cashFor(_me, DateTime.now()));
  }

  // =====================================================================
  // Money (demo): same rules as record_order_finance in the database
  // =====================================================================
  final _settlements = <({String party, String id, double amount, DateTime at, String method})>[];
  final _archived = <String>{};
  final _wageDays = <String>{};

  /// Platform share of a captain's delivery fee, in %.
  double _courierPct(String courierId) {
    final c = _couriers.firstWhere((c) => c.id == courierId);
    if (c.vehicleOwner == 'company' && _settings.companyCourierPayMode == 'daily_wage') return 100;
    return c.platformPct ??
        (c.vehicleOwner == 'company' ? _settings.courierPlatformPctCompany : _settings.courierPlatformPctOwn);
  }

  void _recordFinance(Order o) {
    final at = o.deliveredAt ?? DateTime.now();
    if (o.kind == 'store_order' && o.storeCommissionAmount > 0) {
      _ledger.add((party: 'store', id: o.storeId, amount: -o.storeCommissionAmount, at: at, type: 'store_commission'));
      _ledger.add((party: 'platform', id: null, amount: o.storeCommissionAmount, at: at, type: 'store_commission'));
    }
    // coupons and delivery offers: the funder carries the discount; on cash the captain collected less
    final promo = o.couponDiscount + o.deliveryDiscount;
    if (promo > 0) {
      if (o.paymentMethod == 'cash' && o.courierId != null) {
        _ledger.add((party: 'courier', id: o.courierId, amount: promo, at: at, type: 'promo_courier_credit'));
      }
      final couponByStore = _coupons.where((c) => c.code == o.couponCode).firstOrNull?.fundedBy == 'store';
      final deliveryByStore = (_deliveryOffers[o.storeId]?.fundedBy ?? 'platform') == 'store';
      for (final (amount, byStore) in [(o.couponDiscount, couponByStore), (o.deliveryDiscount, deliveryByStore)]) {
        if (amount <= 0) continue;
        _ledger.add(byStore
            ? (party: 'store', id: o.storeId, amount: -amount, at: at, type: 'promo_store')
            : (party: 'platform', id: null, amount: -amount, at: at, type: 'promo_platform'));
      }
    }
    if (o.courierId != null && o.deliveryFee > 0) {
      final pct = _courierPct(o.courierId!);
      final share = _r2(o.deliveryFee * pct / 100);
      _replace(_copy(o, courierEarning: _r2(o.deliveryFee - share), platformDeliveryShare: share));
      _ledger.add((
        party: 'courier',
        id: o.courierId,
        amount: o.paymentMethod == 'card' && o.kind == 'store_order' ? _r2(o.deliveryFee - share) : -share,
        at: at,
        type: o.paymentMethod == 'card' && o.kind == 'store_order' ? 'delivery_fee_courier' : 'delivery_fee_platform',
      ));
      _ledger.add((party: 'platform', id: null, amount: share, at: at, type: 'delivery_fee_platform'));
    }
  }

  // =====================================================================
  // Admin: staff, delete store, statements, daily wages
  // =====================================================================
  final _staff = <StaffMember>[
    const StaffMember(id: 'staff1', name: 'سارة الموظفة', phone: '+970590000003', permissions: ['orders', 'complaints']),
  ];

  @override
  Future<List<StaffMember>> staff() async {
    _requireAdmin();
    return _delay(List.of(_staff));
  }

  @override
  Future<void> setStaff({required String phone, required String name, required List<String> permissions}) async {
    if (!(_user?.isManager ?? false)) throw AppException('إدارة الموظفين من صلاحية المدير فقط');
    if (phone.trim().isEmpty) throw AppException('رقم الهاتف مطلوب');
    final i = _staff.indexWhere((m) => m.phone == phone.trim());
    final m = StaffMember(
        id: i < 0 ? _nid('st') : _staff[i].id,
        name: name.trim(),
        phone: phone.trim(),
        permissions: permissions,
        isInvite: i < 0 || _staff[i].isInvite);
    if (i < 0) {
      _staff.add(m);
    } else {
      _staff[i] = m;
    }
    notifyListeners();
  }

  @override
  Future<void> removeStaff(String userId) async {
    if (!(_user?.isManager ?? false)) throw AppException('إدارة الموظفين من صلاحية المدير فقط');
    _staff.removeWhere((m) => m.id == userId);
    notifyListeners();
  }

  @override
  Future<String> deleteStore(String storeId) async {
    _requirePerm('stores');
    if (_orders.any((o) => o.storeId == storeId)) {
      _archived.add(storeId);
      final i = _stores.indexWhere((s) => s.id == storeId);
      _stores[i] = _stores[i].copyWith(isSuspended: true, isOpen: false, isFeatured: false);
      notifyListeners();
      return 'archived';
    }
    _stores.removeWhere((s) => s.id == storeId);
    _products.removeWhere((p) => p.storeId == storeId);
    notifyListeners();
    return 'deleted';
  }

  @override
  Future<PartyStatement> partyStatement(String partyType, String partyId, DateTime from, DateTime to) async {
    _requirePerm('finance');
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
    final mine = _ledger.where((l) => l.party == partyType && l.id == partyId);
    final open = mine.where((l) => l.at.isBefore(start)).fold(0.0, (a, l) => a + l.amount);
    final inRange = mine.where((l) => !l.at.isBefore(start) && !l.at.isAfter(end)).toList();
    final byType = <String, double>{};
    for (final l in inRange) {
      final t = l.type == 'settlement' ? (l.amount <= 0 ? 'settlement_paid' : 'settlement_received') : l.type;
      byType[t] = _r2((byType[t] ?? 0) + l.amount);
    }
    final moves = inRange.fold(0.0, (a, l) => a + l.amount);
    return _delay(PartyStatement(
      opening: _r2(open),
      movements: _r2(moves),
      closing: _r2(open + moves),
      byType: byType,
      settlements: _settlements
          .where((x) => x.party == partyType && x.id == partyId && !x.at.isBefore(start) && !x.at.isAfter(end))
          .map((x) => SettlementLine(x.at, x.amount, x.method))
          .toList(),
    ));
  }

  @override
  Future<int> creditDailyWages(DateTime day) async {
    _requirePerm('finance');
    if (_settings.companyCourierPayMode != 'daily_wage') return 0;
    bool same(DateTime? a) => a != null && a.year == day.year && a.month == day.month && a.day == day.day;
    var n = 0;
    for (final c in _couriers.where((c) => c.vehicleOwner == 'company')) {
      final key = '${c.id}-${day.year}-${day.month}-${day.day}';
      if (_wageDays.contains(key)) continue;
      if (!_orders.any((o) => o.courierId == c.id && o.status == 'delivered' && same(o.deliveredAt))) continue;
      final wage = c.dailyWage ?? _settings.companyCourierDailyWage;
      if (wage <= 0) continue;
      _wageDays.add(key);
      final at = DateTime(day.year, day.month, day.day, 23, 59);
      _ledger.add((party: 'courier', id: c.id, amount: wage, at: at, type: 'daily_wage'));
      _ledger.add((party: 'platform', id: null, amount: -wage, at: at, type: 'daily_wage'));
      n++;
    }
    notifyListeners();
    return n;
  }

  // =====================================================================
  // Store app (demo: the owner of «مطعم البركة»)
  // =====================================================================
  static const _myStoreId = 's1';
  int _incoming = 0;

  void _requireStore(String storeId) {
    if (_user == null) throw AppException('يجب تسجيل الدخول أولاً');
    if (!(_user!.role == UserRole.storeOwner && storeId == _myStoreId) && !_user!.isAdminTeam) {
      throw AppException('ليس لديك صلاحية لهذا الإجراء');
    }
  }

  Order _storeOrderFor(String orderId) {
    final o = _orders.firstWhere((o) => o.id == orderId, orElse: () => throw AppException('الطلب غير موجود'));
    _requireStore(o.storeId ?? '');
    return o;
  }

  static const _storeActive = {'pending_store', 'preparing', 'ready', 'awaiting_courier', 'on_hold'};

  /// Same rules as the store_orders view: no phone, fee, commission or delivery status.
  Order _storeView(Order o) {
    final active = _storeActive.contains(o.status);
    final handed = o.status == 'picked_up' || o.status == 'delivered';
    final own = o.kind == 'store_courier_request';
    return Order(
      id: o.id,
      number: o.number,
      kind: o.kind,
      status: handed ? 'handed_over' : o.status,
      fulfillment: o.fulfillment,
      storeId: o.storeId,
      storeName: o.storeName,
      customerName: o.kind == 'store_order' && active ? o.customerName : null,
      recipientName: own ? o.recipientName : null,
      recipientPhone: own ? o.recipientPhone : null,
      dropoffText: own ? o.dropoffText : null,
      deliveryFee: own ? o.deliveryFee : 0,
      feePayer: own ? o.feePayer : 'customer',
      courierName: active ? o.courierName : null,
      courierPhone: active ? o.courierPhone : null,
      subtotal: o.subtotal,
      discountTotal: o.discountTotal,
      total: o.subtotal - o.discountTotal,
      paymentMethod: o.paymentMethod,
      notes: o.notes,
      scheduledFor: o.scheduledFor,
      prepMinutes: active ? o.prepMinutes : null,
      expectedReadyAt: active ? o.expectedReadyAt : null,
      createdAt: o.createdAt,
      rejectReason: o.rejectReason,
      items: o.items,
    );
  }

  Order _newStoreOrder(String storeId, List<(String, int)> lines, String customer,
      {String status = 'pending_store', DateTime? at, String area = 'east', String fulfillment = 'delivery', String? notes}) {
    final store = _stores.firstWhere((s) => s.id == storeId);
    final items = lines.map((l) {
      final p = _products.firstWhere((p) => p.name == l.$1);
      // demo customers take every add-on the product offers (so the store sees some)
      final adds = [for (final a in _addons) if (p.addonIds.contains(a.id)) (name: a.name, price: a.price)];
      final unit = p.price + adds.fold<double>(0, (s, a) => s + a.price);
      return OrderItem(productId: p.id, name: p.name, unitPrice: unit, quantity: l.$2, lineTotal: unit * l.$2, addons: adds);
    }).toList();
    final sub = items.fold<double>(0, (a, b) => a + b.lineTotal);
    final fee = fulfillment == 'pickup' ? 0.0 : (_feeFor(store.areaId, area) ?? 10);
    final created = at ?? DateTime.now();
    final o = Order(
      id: _nid('o'),
      number: ++_orderNo,
      kind: 'store_order',
      status: status,
      fulfillment: fulfillment,
      storeId: storeId,
      storeName: store.name,
      customerId: 'c-$customer',
      customerName: customer,
      customerPhone: '+970590001234',
      pickupAreaId: store.areaId,
      pickupText: store.name,
      dropoffAreaId: area,
      dropoffText: area == 'east' ? 'برطعة الشرقية - قرب المدرسة' : 'برطعة الغربية - الحارة الشمالية',
      subtotal: sub,
      deliveryFee: fee,
      total: sub + fee,
      storeCommissionAmount: _r2(sub * (store.commissionPct ?? _settings.storeCommissionPct) / 100),
      notes: notes,
      createdAt: created,
      items: items,
      history: [StatusEvent('pending_store', created)],
    );
    _orders.insert(0, o);
    return o;
  }

  void _seedStoreOrders(DateTime now) {
    final k2 = _couriers.firstWhere((c) => c.id == 'k2');
    for (final (lines, name, mins) in [
      ([('وجبة برغر لحم', 2), ('بطاطا مقلية', 1)], 'رامي', 26 * 60),
      ([('نص كيلو مشاوي مشكل', 1)], 'ليلى', 24 * 60),
      ([('دبل برغر', 1), ('حمص', 1)], 'محمود', 180),
      ([('برغر دجاج كرسبي', 3)], 'هبة', 95),
    ]) {
      final at = now.subtract(Duration(minutes: mins));
      final o = _newStoreOrder(_myStoreId, lines, name, at: at);
      _replace(_copy(o,
          status: 'delivered',
          prepMinutes: 20,
          courierId: k2.id,
          courierName: k2.name,
          courierPhone: k2.phone,
          deliveredAt: at.add(const Duration(minutes: 40))));
      _recordFinance(_orders.firstWhere((x) => x.id == o.id));
    }
    final rj = _newStoreOrder(_myStoreId, [('سيخ شيش طاووق', 4)], 'سمر', at: now.subtract(const Duration(minutes: 130)));
    _replace(_copy(rj, status: 'rejected', rejectReason: 'نفدت الكمية'));
    final prep = _newStoreOrder(_myStoreId, [('وجبة برغر لحم', 1), ('بطاطا مقلية', 2)], 'علي',
        at: now.subtract(const Duration(minutes: 6)), notes: 'بدون مخلل');
    _replace(_copy(prep,
        status: 'preparing',
        prepMinutes: 20,
        expectedReadyAt: now.add(const Duration(minutes: 14)),
        courierId: k2.id,
        courierName: k2.name,
        courierPhone: k2.phone));
    // a scheduled order the store already confirmed: tomorrow at 13:30, ready 13:15
    final t = now.add(const Duration(days: 1));
    final at = DateTime(t.year, t.month, t.day, 13, 30);
    final sc = _newStoreOrder(_myStoreId, [('نص كيلو مشاوي مشكل', 2), ('حمص', 2)], 'سلمى',
        at: now.subtract(const Duration(minutes: 40)), notes: 'عزومة، الله يعطيكم العافية');
    _replace(_copy(sc,
        status: 'preparing',
        scheduledFor: at,
        prepMinutes: 30,
        expectedReadyAt: at.subtract(const Duration(minutes: 15))));
  }

  void _startStoreSimulation() {
    final menus = [
      ([('وجبة برغر لحم', 2), ('بطاطا مقلية', 1)], 'أحمد', 'بدون بصل لو سمحت'),
      ([('نص كيلو مشاوي مشكل', 1), ('حمص', 2)], 'نور', null),
      ([('برغر دجاج كرسبي', 1)], 'يزن', null),
      ([('دبل برغر', 2), ('بطاطا مقلية', 2)], 'دينا', 'زيادة صوص'),
    ];
    void next(int sec) => _later(sec, () {
          if (_user?.role != UserRole.storeOwner || _incoming >= menus.length) return;
          final pending = _orders.where((o) => o.storeId == _myStoreId && o.status == 'pending_store').length;
          if (pending < 2) {
            final (lines, name, notes) = menus[_incoming++];
            _newStoreOrder(_myStoreId, lines, name, notes: notes, area: _incoming.isEven ? 'west' : 'east');
            notifyListeners();
          }
          next(45);
        });
    next(4);
  }

  /// Store side of an order after acceptance: captain assigned, picks it up when ready.
  void _simulateCourierForStore(String id) {
    if (!simulate) return;
    _later(5, () {
      final o = _orders.firstWhere((o) => o.id == id);
      if (o.isFinished || o.courierId != null || o.fulfillment == 'pickup') return;
      final c = _couriers.firstWhere((c) => c.id == 'k2');
      _replace(_copy(o,
          courierId: c.id,
          courierName: c.name,
          courierPhone: c.phone,
          history: [...o.history, StatusEvent('courier_assigned', DateTime.now(), 'قبل الكابتن المهمة')]));
      notifyListeners();
    });
  }

  @override
  Future<List<MyStore>> myStores() async {
    _requireUser();
    final s = _stores.firstWhere((s) => s.id == _myStoreId);
    return _delay([
      MyStore(
          id: s.id,
          name: s.name,
          areaId: s.areaId,
          areaName: _areas.firstWhere((a) => a.id == s.areaId).name,
          addressText: s.addressText,
          isOpen: s.isOpen,
          isApproved: s.isApproved,
          isSuspended: s.isSuspended,
          avgPrepMinutes: s.avgPrepMinutes,
          rating: s.rating,
          completedOrders: s.completedOrders,
          logoUrl: s.logoUrl,
          coverUrl: s.coverUrl,
          hoursEnabled: _hoursOn.contains(s.id),
          busyUntil: s.busyUntil,
          closedUntil: _closedUntil[s.id],
          closesAt: _withClosing(s).closesAt,
          ratingCount: s.ratingCount)
    ]);
  }

  @override
  Future<List<Order>> storeOrders(String storeId, {bool history = false}) async {
    _requireStore(storeId);
    return _delay(_orders
        .where((o) => o.storeId == storeId && _storeActive.contains(o.status) != history)
        .map(_storeView)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
  }

  @override
  Future<Order> storeOrder(String orderId) async => _delay(_storeView(_storeOrderFor(orderId)));

  @override
  Future<void> storeAccept(String orderId, int prepMinutes) async {
    final o = _storeOrderFor(orderId);
    if (o.status != 'pending_store') throw AppException('لا يمكن قبول هذا الطلب الآن');
    if (prepMinutes < 1 || prepMinutes > 180) throw AppException('حدد مدة تجهيز صحيحة');
    var ready = DateTime.now().add(Duration(minutes: prepMinutes));
    final at = o.scheduledFor;
    if (at != null) {
      final r = o.fulfillment == 'delivery' ? at.subtract(const Duration(minutes: 15)) : at;
      if (r.isAfter(ready)) ready = r;
    }
    _replace(_copy(o, prepMinutes: prepMinutes, expectedReadyAt: ready));
    _update(orderId, 'preparing',
        note: at == null ? 'مدة التجهيز $prepMinutes دقيقة' : 'تم تأكيد الطلب المجدول، مدة التجهيز $prepMinutes دقيقة');
    if (at == null) _simulateCourierForStore(orderId);
  }

  @override
  Future<void> storeMarkUnavailable(String orderId, List<String> itemIds,
      {List<({String itemId, String name})> addons = const []}) async {
    final o = _storeOrderFor(orderId);
    if (o.status != 'pending_store' && o.status != 'preparing') throw AppException('لا يمكن تعديل الطلب في هذه المرحلة');
    if (_changeRequests[orderId]?.status == 'pending') throw AppException('يوجد تعديل بانتظار رد الزبون');
    final kept = _itemsWithout(o.items, itemIds);
    if (itemIds.isEmpty && addons.isEmpty) throw AppException('اختار الأصناف الناقصة');
    if (kept.length != o.items.length - itemIds.length) throw AppException('اختار الأصناف الناقصة');
    if (kept.isEmpty) throw AppException('كل الأصناف ناقصة؟ ارفض الطلب بدل هيك');
    final left = _withoutAddons(o.items, itemIds, addons);
    final gone = [for (var k = 0; k < o.items.length; k++) if (itemIds.contains(o.items[k].id ?? '#$k')) o.items[k]];
    String nameOf(String id) {
      for (var k = 0; k < o.items.length; k++) {
        if ((o.items[k].id ?? '#$k') == id) return o.items[k].name;
      }
      return '';
    }
    final desc = 'غير متوفر عند المتجر: ${[
      ...gone.map((i) => '${i.quantity}× ${i.name}'),
      ...addons.map((a) => '${a.name} (${nameOf(a.itemId)})'),
    ].join('، ')}';
    final products = left.fold<double>(0, (a, i) => a + i.lineTotal);
    final req = ChangeRequest(
        id: _nid('cr'),
        description: desc,
        newTotal: products + o.deliveryFee,
        expiresAt: DateTime.now().add(Duration(minutes: _settings.modifiedOrderTimeoutMinutes)),
        source: 'store',
        removedItemIds: itemIds,
        removedAddons: addons);
    _changeRequests[orderId] = req;
    _holdPrev[orderId] = o.status;
    _update(orderId, 'on_hold', note: 'بانتظار موافقة الزبون: $desc');
    // the demo customer agrees after a few seconds
    if (simulate) {
      Future.delayed(const Duration(seconds: 6), () {
        final cur = _changeRequests[orderId];
        if (cur?.id == req.id && cur?.status == 'pending') respondToChange(req.id, true);
      });
    }
  }

  @override
  Future<void> storeReject(String orderId, String reason) async {
    final o = _storeOrderFor(orderId);
    if (reason.trim().isEmpty) throw AppException('سبب الرفض مطلوب');
    if (o.status != 'pending_store') throw AppException('لا يمكن رفض هذا الطلب الآن');
    _update(orderId, 'rejected', note: 'سبب الرفض: ${reason.trim()}', rejectReason: reason.trim());
    _alerts.add(AdminAlert(
        id: _nid('al'),
        type: 'store_rejected',
        message: 'رفض ${o.storeName} الطلب رقم ${o.number} — السبب: ${reason.trim()}',
        orderId: o.id,
        orderNumber: o.number,
        createdAt: DateTime.now()));
  }

  @override
  Future<void> storeUpdatePrep(String orderId, int minutesFromNow) async {
    final o = _storeOrderFor(orderId);
    if (o.status != 'preparing') throw AppException('الطلب ليس قيد التجهيز');
    _replace(_copy(o, expectedReadyAt: DateTime.now().add(Duration(minutes: minutesFromNow))));
    notifyListeners();
  }

  @override
  Future<void> storeMarkReady(String orderId) async {
    final o = _storeOrderFor(orderId);
    if (o.status != 'preparing') throw AppException('الطلب ليس قيد التجهيز');
    _update(orderId, 'ready');
    if (simulate && o.fulfillment == 'delivery') {
      _simulateCourierForStore(orderId);
      _later(10, () {
        final cur = _orders.firstWhere((x) => x.id == orderId);
        if (cur.status != 'ready') return;
        _update(orderId, 'picked_up');
        _later(15, () {
          final d = _orders.firstWhere((x) => x.id == orderId);
          if (d.status != 'picked_up') return;
          _replace(_copy(d, deliveredAt: DateTime.now(), paymentStatus: 'collected'));
          _update(orderId, 'delivered');
          _recordFinance(_orders.firstWhere((x) => x.id == orderId));
        });
      });
    }
  }

  @override
  Future<void> storeMarkCollected(String orderId) async {
    final o = _storeOrderFor(orderId);
    if (o.fulfillment != 'pickup' || o.status != 'ready') throw AppException('الطلب ليس جاهزًا للاستلام');
    _replace(_copy(o, deliveredAt: DateTime.now(), paymentStatus: 'collected'));
    _update(orderId, 'delivered', note: 'استلمه الزبون من المتجر');
    _recordFinance(_orders.firstWhere((x) => x.id == orderId));
  }

  @override
  Future<void> storeSetOpen(String storeId, bool open) async {
    await storeSetStatus(storeId, open ? 'open' : 'closed');
  }

  /// Next opening from the store's hours (demo: local time of the device).
  DateTime? _nextOpening(String storeId) {
    final hours = _hours[storeId] ?? const [];
    final now = DateTime.now();
    for (var d = 0; d <= 7; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      final h = hours.where((h) => h.weekday == day.weekday % 7).firstOrNull;
      if (h == null) continue;
      final p = h.opens.split(':');
      final t = DateTime(day.year, day.month, day.day, int.parse(p[0]), int.parse(p[1]));
      if (t.isAfter(now)) return t;
    }
    return null;
  }

  void _statusTick() {
    var changed = false;
    final now = DateTime.now();
    for (var i = 0; i < _stores.length; i++) {
      final s = _stores[i];
      final closed = _closedUntil[s.id];
      if (s.busyUntil != null && !s.busyUntil!.isAfter(now) || closed != null && !closed.isAfter(now)) {
        _closedUntil.remove(s.id);
        _stores[i] = s.copyWith(isOpen: true, clearStatus: true);
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  @override
  Future<DateTime?> storeSetStatus(String storeId, String status, {int? minutes}) async {
    _requireStore(storeId);
    final i = _stores.indexWhere((s) => s.id == storeId);
    _statusTimer ??= Timer.periodic(const Duration(seconds: 20), (_) => _statusTick());
    DateTime? until;
    switch (status) {
      case 'open':
        _closedUntil.remove(storeId);
        _stores[i] = _stores[i].copyWith(isOpen: true, clearStatus: true);
      case 'busy':
        if (minutes == null || minutes < 10 || minutes > 600) throw AppException('اختار مدة بين 10 دقائق و10 ساعات');
        until = DateTime.now().add(Duration(minutes: minutes));
        _closedUntil.remove(storeId);
        _stores[i] = _stores[i].copyWith(isOpen: false, clearStatus: true).copyWith(busyUntil: until);
      case 'closed':
        until = _hoursOn.contains(storeId) ? _nextOpening(storeId) : null;
        if (until != null) {
          _closedUntil[storeId] = until;
        } else {
          _closedUntil.remove(storeId);
        }
        _stores[i] = _stores[i].copyWith(isOpen: false, clearStatus: true).copyWith(opensAt: until);
      default:
        throw AppException('حالة غير معروفة');
    }
    notifyListeners();
    return until;
  }

  @override
  Future<void> storeSetCover(String storeId, String? url) async {
    _requireStore(storeId);
    final i = _stores.indexWhere((s) => s.id == storeId);
    _stores[i] = _stores[i].copyWith(coverUrl: url, clearCover: url == null);
    notifyListeners();
  }

  @override
  Future<List<DateTime>> storeHolidays(String storeId) async {
    _requireStore(storeId);
    final today = DateTime.now();
    final from = DateTime(today.year, today.month, today.day);
    return _delay([for (final d in _holidays[storeId] ?? const <DateTime>[]) if (!d.isBefore(from)) d]);
  }

  @override
  Future<void> saveStoreHolidays(String storeId, List<DateTime> days) async {
    _requireStore(storeId);
    if (days.length > 60) throw AppException('الحد الأقصى 60 يوم عطلة');
    _holidays[storeId] = {for (final d in days) DateTime(d.year, d.month, d.day)}.toList()..sort();
    notifyListeners();
  }

  @override
  Future<SalesReport> storeSalesReport(String storeId, DateTime from, DateTime to) async {
    _requireStore(storeId);
    final a = DateTime(from.year, from.month, from.day);
    final b = DateTime(to.year, to.month, to.day).add(const Duration(days: 1));
    bool inRange(DateTime t) => !t.isBefore(a) && t.isBefore(b);
    final done = _orders
        .where((o) => o.storeId == storeId && o.kind == 'store_order' && o.status == 'delivered' && inRange(o.deliveredAt ?? o.createdAt))
        .toList();
    final days = b.difference(a).inDays;
    final unit = days <= 1 ? 'hour' : (days <= 63 ? 'day' : 'month');
    String two(int n) => n.toString().padLeft(2, '0');
    String key(DateTime t) => switch (unit) {
          'hour' => two(t.hour),
          'day' => '${t.year}-${two(t.month)}-${two(t.day)}',
          _ => '${t.year}-${two(t.month)}',
        };
    final buckets = <String, (int, double)>{};
    double amount(Order o) => o.subtotal - o.discountTotal;
    for (final o in done) {
      final k = key(o.deliveredAt ?? o.createdAt);
      final (n, t) = buckets[k] ?? (0, 0.0);
      buckets[k] = (n + 1, t + amount(o));
    }
    final keys = buckets.keys.toList()..sort();
    return _delay(SalesReport(
      unit: unit,
      orders: done.length,
      total: done.fold(0.0, (x, o) => x + amount(o)),
      cash: done.where((o) => o.paymentMethod == 'cash').fold(0.0, (x, o) => x + amount(o)),
      card: done.where((o) => o.paymentMethod == 'card').fold(0.0, (x, o) => x + amount(o)),
      rejected: _orders.where((o) => o.storeId == storeId && o.status == 'rejected' && inRange(o.createdAt)).length,
      buckets: [for (final k in keys) (key: k, orders: buckets[k]!.$1, total: buckets[k]!.$2)],
    ));
  }

  @override
  Future<List<StoreHours>> storeHours(String storeId) async => _delay(List.of(_hours[storeId] ?? const <StoreHours>[]));

  @override
  Future<void> saveStoreHours(String storeId, bool enabled, List<StoreHours> hours) async {
    _requireStore(storeId);
    if (enabled && hours.isEmpty) throw AppException('حدد يوم واحد على الأقل');
    _hours[storeId] = List.of(hours);
    enabled ? _hoursOn.add(storeId) : _hoursOn.remove(storeId);
    notifyListeners();
  }

  @override
  Future<List<Product>> storeMenu(String storeId) async {
    _requireStore(storeId);
    return _delay(_products.where((p) => p.storeId == storeId && p.approvalStatus == 'approved').toList());
  }

  @override
  Future<void> storeSetSizeAvailable(String sizeId, bool available) async {
    final i = _products.indexWhere((p) => p.sizes.any((z) => z.id == sizeId));
    if (i < 0) throw AppException('الحجم غير موجود');
    if (!(_user?.isAdminTeam ?? false)) _requireStore(_products[i].storeId);
    _products[i] = _products[i].copyWith(sizes: [
      for (final z in _products[i].sizes) z.id == sizeId ? z.copyWith(isAvailable: available) : z
    ]);
    notifyListeners();
  }

  @override
  Future<void> storeSetAddonAvailable(String addonId, bool available) async {
    final i = _addons.indexWhere((a) => a.id == addonId);
    if (i < 0) throw AppException('الإضافة غير موجودة');
    if (!(_user?.isAdminTeam ?? false)) _requireStore(_addons[i].storeId);
    _addons[i] = _addons[i].copyWith(isAvailable: available);
    notifyListeners();
  }

  @override
  Future<void> storeSetProductAvailable(String productId, bool available) async {
    final i = _products.indexWhere((p) => p.id == productId);
    _requireStore(_products[i].storeId);
    _products[i] = _products[i].copyWith(isAvailable: available);
    notifyListeners();
  }

  @override
  Future<void> storeRequestCourier({
    required String storeId,
    required Place dropoff,
    required String recipientName,
    required String recipientPhone,
    required String description,
    required String feePayer,
    String? notes,
  }) async {
    _requireStore(storeId);
    if (!_settings.storeCourierRequestEnabled) throw AppException('الخدمة متوقفة حاليًا');
    if (recipientName.trim().isEmpty || recipientPhone.trim().isEmpty) throw AppException('اسم المستلم ورقم هاتفه مطلوبان');
    final store = _stores.firstWhere((s) => s.id == storeId);
    final fee = _feeFor(store.areaId, dropoff.areaId) ?? (throw AppException('التوصيل غير متاح لهذه المنطقة'));
    final now = DateTime.now();
    final o = Order(
      id: _nid('o'),
      number: ++_orderNo,
      kind: 'store_courier_request',
      status: 'awaiting_courier',
      storeId: storeId,
      storeName: store.name,
      recipientName: recipientName.trim(),
      recipientPhone: recipientPhone.trim(),
      pickupAreaId: store.areaId,
      pickupText: store.name,
      dropoffAreaId: dropoff.areaId,
      dropoffText: dropoff.text,
      parcelDescription: description,
      deliveryFee: fee,
      total: fee,
      feePayer: feePayer,
      notes: notes,
      createdAt: now,
      history: [StatusEvent('awaiting_courier', now)],
    );
    _orders.insert(0, o);
    notifyListeners();
    _simulateCourierForStore(o.id);
    if (simulate) {
      _later(15, () {
        if (_orders.firstWhere((x) => x.id == o.id).isFinished) return;
        _update(o.id, 'picked_up');
      });
    }
  }

  @override
  Future<StoreAccount> storeAccount(String storeId) async {
    _requireStore(storeId);
    final p = settlementPeriod(_settings.storeSettlementCycle);
    final end = p.end.add(const Duration(days: 1));
    final done = _orders.where((o) =>
        o.storeId == storeId &&
        o.kind == 'store_order' &&
        o.status == 'delivered' &&
        o.deliveredAt != null &&
        !o.deliveredAt!.isBefore(p.start) &&
        o.deliveredAt!.isBefore(end));
    return _delay(StoreAccount(
      periodStart: p.start,
      periodEnd: p.end,
      cycle: _settings.storeSettlementCycle,
      orders: done.length,
      productsTotal: done.fold(0.0, (a, o) => a + o.subtotal - o.discountTotal),
      settlements: _settlements
          .where((x) => x.party == 'store' && x.id == storeId)
          .map((x) => SettlementLine(x.at, x.amount, x.method))
          .toList(),
    ));
  }

  // =====================================================================
  // Captain app (demo: محمد الكابتن, own motorcycle)
  // =====================================================================
  static const _meCourier = 'k1';
  final _offersFor = <String, ({String offerId, DateTime expires, double distance})>{}; // order id → offer
  DateTime _lastOffer = DateTime.fromMillisecondsSinceEpoch(0);

  void _requireCourier() {
    if (_user?.role != UserRole.courier) throw AppException('ليس لديك صلاحية لهذا الإجراء');
  }

  Courier get _me => _couriers.firstWhere((c) => c.id == _meCourier);

  final _courierDocs = <CourierDocuments>[];

  @override
  Future<CourierDocuments?> myCourierDocuments() async {
    _requireCourier();
    final mine = _courierDocs.where((d) => d.courierId == _meCourier).toList();
    return _delay(mine.isEmpty ? null : mine.last);
  }

  @override
  Future<String> uploadCourierDocument(String kind, Uint8List bytes, {String contentType = 'image/jpeg'}) async {
    _requireCourier();
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }

  @override
  Future<void> submitCourierDocuments(
      {required String licenseFront,
      String? licenseBack,
      required String idCard,
      String? licenseNumber,
      required DateTime licenseExpiry,
      String? nationalId}) async {
    _requireCourier();
    final today = DateTime.now();
    if (!licenseExpiry.isAfter(DateTime(today.year, today.month, today.day))) {
      throw AppException('تاريخ انتهاء الرخصة لازم يكون بالمستقبل');
    }
    for (var i = 0; i < _courierDocs.length; i++) {
      final d = _courierDocs[i];
      if (d.courierId == _meCourier && d.isPending) _courierDocs[i] = d.reviewed(false, 'أرسل صورًا أحدث');
    }
    final me = _me;
    _courierDocs.add(CourierDocuments(
        id: _nid('doc'),
        courierId: me.id,
        courierName: me.name,
        courierPhone: me.phone,
        licenseFront: licenseFront,
        licenseBack: licenseBack,
        idCard: idCard,
        licenseNumber: licenseNumber,
        licenseExpiry: licenseExpiry,
        nationalId: nationalId,
        createdAt: DateTime.now()));
    final i = _couriers.indexWhere((c) => c.id == me.id);
    _couriers[i] = me.copyWith(documentsStatus: 'pending');
    notifyListeners();
  }

  @override
  Future<List<CourierDocuments>> courierDocumentRequests({bool pendingOnly = true}) async {
    _requirePerm('couriers');
    final list = pendingOnly ? _courierDocs.where((d) => d.isPending).toList() : _courierDocs.reversed.toList();
    return _delay(list);
  }

  @override
  Future<String> courierDocumentUrl(String path) async => path;

  @override
  Future<void> reviewCourierDocuments(String id, {required bool approve, String? reason}) async {
    _requirePerm('couriers');
    final i = _courierDocs.indexWhere((d) => d.id == id);
    final d = _courierDocs[i];
    if (!d.isPending) throw AppException('تمت مراجعة هذا الطلب سابقًا');
    if (!approve && (reason ?? '').trim().isEmpty) throw AppException('اكتب سبب الرفض للكابتن');
    _courierDocs[i] = d.reviewed(approve, reason?.trim());
    final c = _couriers.indexWhere((k) => k.id == d.courierId);
    if (c >= 0) {
      final k = _couriers[c];
      final licenceStop = k.isSuspended && k.suspensionReason == 'انتهت رخصة القيادة';
      _couriers[c] = approve
          ? k.copyWith(
              documentsStatus: 'approved',
              licenseExpiry: d.licenseExpiry,
              isSuspended: licenceStop ? false : null)
          : k.copyWith(documentsStatus: 'rejected');
    }
    notifyListeners();
  }

  @override
  Future<int> deleteCourierDocuments(String courierId) async {
    _requirePerm('couriers');
    final c = _couriers.indexWhere((k) => k.id == courierId);
    if (c < 0) throw AppException('الكابتن غير موجود');
    final k = _couriers[c];
    if (k.isApproved && !k.isSuspended) throw AppException('وقّف الكابتن أول، وبعدين احذف صوره');
    final before = _courierDocs.length;
    _courierDocs.removeWhere((d) => d.courierId == courierId);
    _couriers[c] = k.copyWith(documentsStatus: 'pending');
    notifyListeners();
    return _delay(before - _courierDocs.length);
  }

  void _seedCourierHistory(DateTime now) {
    // what a captain usually finds in «الإشعارات»
    _notifications.addAll([
      AppNotification(
          id: _nid('n'), title: 'عهدة اليوم', body: 'سجّلت الإدارة معك عهدة 200 ₪ لليوم',
          at: now.subtract(const Duration(hours: 5)), read: true, data: const {'type': 'courier_float'}),
      AppNotification(
          id: _nid('n'), title: 'مهمة جديدة من الإدارة', body: 'تم تعيينك للطلب رقم 1038',
          at: now.subtract(const Duration(hours: 3)), read: true, data: const {'type': 'assigned'}),
      AppNotification(
          id: _nid('n'), title: 'تم إلغاء المهمة', body: 'ألغى الزبون الطلب رقم 1040',
          at: now.subtract(const Duration(minutes: 40)), data: const {'type': 'cancelled'}),
    ]);
    final menus = [
      ('s1', [('وجبة برغر لحم', 1)]),
      ('s2', [('عصير مانجا', 2)]),
      ('s3', [('حليب طازج 1 لتر', 2), ('ربطة خبز', 1)]),
      ('s5', [('وجبة شاورما عربي', 2)]),
    ];
    var n = 0;
    for (var day = 6; day >= 0; day--) {
      for (var j = 0; j < 2 + day % 3; j++) {
        final (store, lines) = menus[n++ % menus.length];
        final at = day == 0
            ? now.subtract(Duration(hours: 1 + j, minutes: 40)) // a couple of deliveries earlier today
            : DateTime(now.year, now.month, now.day - day, 12 + j * 2, 15);
        final o = _newStoreOrder(store, lines, 'زبون ${n + 1}', at: at, area: n.isEven ? 'west' : 'east');
        _replace(_copy(o,
            status: 'delivered',
            courierId: _meCourier,
            courierName: _me.name,
            courierPhone: _me.phone,
            deliveredAt: at.add(const Duration(minutes: 35)),
            paymentStatus: 'collected'));
        _recordFinance(_orders.firstWhere((x) => x.id == o.id));
      }
    }
    // a settlement paid by the captain last week
    final paidAt = DateTime(now.year, now.month, now.day - 3, 18);
    _ledger.add((party: 'courier', id: _meCourier, amount: 5, at: paidAt, type: 'settlement'));
    _settlements.add((party: 'courier', id: _meCourier, amount: -5, at: paidAt, method: 'cash'));
  }

  void _startCourierSimulation() {
    _timers.add(Timer.periodic(const Duration(seconds: 2), (_) => _courierTick()));
  }

  void _courierTick() {
    if (_user?.role != UserRole.courier) return;
    final now = DateTime.now();
    // expired offers disappear (the order goes to the next captain)
    final expired = _offersFor.entries.where((e) => e.value.expires.isBefore(now)).map((e) => e.key).toList();
    for (final id in expired) {
      _offersFor.remove(id);
      _offersMissed++;
      _missedToday++;
      _orders.removeWhere((o) => o.id == id);
      _lastOffer = now;
    }
    if (expired.isNotEmpty) notifyListeners();
    final me = _me;
    if (!me.isOnline || me.isSuspended || !me.isApproved) return;
    if (_offersFor.isNotEmpty || _busy(_meCourier)) return;
    if (now.difference(_lastOffer).inSeconds < 8) return;
    // a new job close to the captain
    _lastOffer = now;
    final pick = _rnd.nextInt(4);
    late Order o;
    if (pick == 3) {
      o = Order(
        id: _nid('o'),
        number: ++_orderNo,
        kind: 'personal_parcel',
        status: 'awaiting_courier',
        customerId: 'c-x',
        customerName: 'منى',
        customerPhone: '+970590004321',
        recipientName: 'أم خالد',
        recipientPhone: '+970590008765',
        pickupAreaId: 'east',
        pickupText: 'برطعة الشرقية - بجانب البلدية',
        dropoffAreaId: 'west',
        dropoffText: 'برطعة الغربية - قرب الجامع',
        parcelDescription: 'كيس ملابس',
        parcelSize: 'small',
        deliveryFee: 15,
        total: 15,
        feePayer: 'recipient',
        createdAt: now,
        history: [StatusEvent('awaiting_courier', now)],
      );
      _orders.insert(0, o);
    } else {
      final (store, lines, name) = [
        ('s1', [('وجبة برغر لحم', 2), ('بطاطا مقلية', 1)], 'أحمد'),
        ('s2', [('كوكتيل فواكه', 2)], 'ريم'),
        ('s5', [('وجبة شاورما عربي', 1)], 'باسل'),
      ][pick];
      o = _newStoreOrder(store, lines, name, area: pick == 1 ? 'west' : 'east');
      _replace(_copy(o,
          status: 'preparing',
          prepMinutes: 10,
          expectedReadyAt: now.add(const Duration(minutes: 8)),
          history: [...o.history, StatusEvent('preparing', now, 'مدة التجهيز 10 دقائق')]));
    }
    _offersFor[o.id] = (
      offerId: _nid('off'),
      expires: now.add(Duration(seconds: _settings.courierAcceptTimeoutSeconds)),
      distance: 300.0 + _rnd.nextInt(1200),
    );
    notifyListeners();
  }

  CourierTask _task(Order o) {
    final offer = _offersFor[o.id];
    final assigned = o.courierId == _meCourier;
    final store = o.storeId == null ? null : _stores.firstWhere((s) => s.id == o.storeId);
    String? area(String? id) => id == null ? null : _areas.where((a) => a.id == id).firstOrNull?.name;
    return CourierTask(
      id: o.id,
      number: o.number,
      kind: o.kind,
      status: o.status,
      paymentMethod: o.paymentMethod,
      feePayer: o.feePayer,
      deliveryFee: o.deliveryFee,
      total: o.total,
      payStoreAmount: o.kind == 'store_order' && o.paymentMethod == 'cash' ? o.subtotal - o.discountTotal : null,
      parcelDescription: o.parcelDescription,
      parcelSize: o.parcelSize,
      parcelFragile: o.parcelFragile,
      notes: o.notes,
      expectedReadyAt: o.expectedReadyAt,
      deliveredAt: o.deliveredAt,
      createdAt: o.createdAt,
      storeName: store?.name,
      storePhone: assigned ? store?.phone : null,
      pickupText: o.pickupText ?? store?.name,
      pickupLat: store?.lat ?? 32.4728,
      pickupLng: store?.lng ?? 35.0985,
      pickupArea: area(o.pickupAreaId),
      dropoffArea: area(o.dropoffAreaId),
      dropoffName: assigned ? (o.recipientName ?? o.customerName) : null,
      dropoffPhone: assigned ? (o.recipientPhone ?? o.customerPhone) : null,
      dropoffText: assigned ? o.dropoffText : null,
      dropoffLat: o.dropoffAreaId == 'west' ? 32.4779 : 32.4741,
      dropoffLng: o.dropoffAreaId == 'west' ? 35.0841 : 35.0999,
      offerId: offer?.offerId,
      offerExpiresAt: offer?.expires,
      offerDistanceM: offer?.distance,
      assigned: assigned,
      items: o.items,
    );
  }

  @override
  Future<CourierMe> courierMe() async {
    _requireCourier();
    final c = _me;
    return _delay(CourierMe(
        id: c.id,
        name: c.name,
        phone: c.phone,
        isApproved: c.isApproved,
        isSuspended: c.isSuspended,
        suspensionReason: c.suspensionReason,
        isOnline: c.isOnline,
        rating: c.rating,
        ratingCount: c.ratingCount,
        licenseExpiry: c.licenseExpiry));
  }

  @override
  Future<void> courierSetOnline(bool online) async {
    _requireCourier();
    final c = _me;
    if (online && (!c.isApproved || c.isSuspended)) throw AppException('حسابك غير مفعّل حاليًا، تواصل مع الإدارة');
    final i = _couriers.indexWhere((x) => x.id == _meCourier);
    _couriers[i] = c.copyWith(isOnline: online);
    if (!online) {
      for (final id in _offersFor.keys.toList()) {
        _orders.removeWhere((o) => o.id == id);
      }
      _offersFor.clear();
    } else {
      _lastOffer = DateTime.now().subtract(const Duration(seconds: 5));
    }
    notifyListeners();
  }

  @override
  Future<void> courierUpdateLocation(double lat, double lng) async => _requireCourier();

  @override
  Future<List<CourierTask>> courierTasks({bool history = false, DateTime? day}) async {
    _requireCourier();
    bool sameDay(DateTime a) => day == null || (a.year == day.year && a.month == day.month && a.day == day.day);
    final list = _orders
        .where((o) => history
            ? o.courierId == _meCourier && o.isFinished && sameDay(o.createdAt)
            : (o.courierId == _meCourier && o.isActive) || _offersFor.containsKey(o.id))
        .map(_task)
        .toList()
      ..sort((a, b) => (b.deliveredAt ?? b.createdAt).compareTo(a.deliveredAt ?? a.createdAt));
    return _delay(list);
  }

  @override
  Future<void> courierAccept(String offerId) async {
    _requireCourier();
    final e = _offersFor.entries.where((e) => e.value.offerId == offerId).firstOrNull;
    if (e == null || e.value.expires.isBefore(DateTime.now())) throw AppException('انتهت مهلة العرض');
    if (_busy(_meCourier)) throw AppException('لديك مهمة أخرى قيد التنفيذ');
    _offersFor.remove(e.key);
    _offersAccepted++;
    final o = _orders.firstWhere((o) => o.id == e.key);
    _replace(_copy(o,
        courierId: _meCourier,
        courierName: _me.name,
        courierPhone: _me.phone,
        history: [...o.history, StatusEvent('courier_assigned', DateTime.now(), 'قبل الكابتن المهمة')]));
    notifyListeners();
    if (simulate && o.kind == 'store_order') {
      _later(12, () {
        if (_orders.firstWhere((x) => x.id == o.id).status == 'preparing') _update(o.id, 'ready');
      });
    }
  }

  @override
  Future<void> courierDecline(String offerId) async {
    _requireCourier();
    final e = _offersFor.entries.where((e) => e.value.offerId == offerId).firstOrNull;
    if (e == null) return;
    _offersFor.remove(e.key);
    _offersMissed++;
    _missedToday++;
    _orders.removeWhere((o) => o.id == e.key);
    _lastOffer = DateTime.now();
    notifyListeners();
  }

  Order _myTask(String orderId) {
    _requireCourier();
    return _orders.firstWhere((o) => o.id == orderId && o.courierId == _meCourier,
        orElse: () => throw AppException('المهمة غير موجودة'));
  }

  @override
  Future<void> courierPickup(String orderId) async {
    final o = _myTask(orderId);
    if (o.kind == 'store_order' && o.status == 'preparing') throw AppException('الطلب ما زال قيد التجهيز في المتجر');
    if (!const {'ready', 'awaiting_courier'}.contains(o.status)) throw AppException('لا يمكن تأكيد الاستلام الآن');
    _update(orderId, 'picked_up');
  }

  @override
  Future<void> courierDeliver(String orderId) async {
    final o = _myTask(orderId);
    if (o.status != 'picked_up') throw AppException('يجب تأكيد الاستلام أولاً');
    _replace(_copy(o, deliveredAt: DateTime.now(), paymentStatus: 'collected'));
    _update(orderId, 'delivered');
    _recordFinance(_orders.firstWhere((x) => x.id == orderId));
    _lastOffer = DateTime.now();
  }

  @override
  Future<void> courierReportIssue(String orderId, String message) async {
    final o = _myTask(orderId);
    if (message.trim().isEmpty) throw AppException('اكتب تفاصيل المشكلة');
    _alerts.add(AdminAlert(
        id: _nid('al'),
        type: 'courier_issue',
        message: 'بلاغ من الكابتن عن الطلب رقم ${o.number}: ${message.trim()}',
        orderId: o.id,
        orderNumber: o.number,
        createdAt: DateTime.now()));
    notifyListeners();
  }

  // offer outcomes for the acceptance rate (demo starts with a plausible history)
  int _offersAccepted = 23, _offersMissed = 2, _missedToday = 0;

  @override
  Future<CourierToday> courierToday() async {
    _requireCourier();
    final now = DateTime.now();
    final today = _orders.where((o) =>
        o.courierId == _meCourier &&
        o.status == 'delivered' &&
        o.deliveredAt != null &&
        o.deliveredAt!.year == now.year &&
        o.deliveredAt!.month == now.month &&
        o.deliveredAt!.day == now.day);
    final pct = _courierPct(_meCourier);
    final total = _offersAccepted + _offersMissed;
    return _delay(CourierToday(
      delivered: today.length,
      missed: _missedToday,
      acceptancePct: total == 0 ? null : (100 * _offersAccepted / total).round(),
      earned: _r2(today.fold(0.0, (a, o) => a + o.deliveryFee * (100 - pct) / 100)),
    ));
  }

  @override
  Future<CourierWallet> courierWallet() async {
    _requireCourier();
    final p = settlementPeriod(_settings.courierSettlementCycle);
    final mine = _ledger.where((l) => l.party == 'courier' && l.id == _meCourier).toList();
    final byDay = <DateTime, ({int n, double amount})>{};
    for (final l in mine.where((l) => l.type != 'settlement')) {
      final d = DateTime(l.at.year, l.at.month, l.at.day);
      final cur = byDay[d] ?? (n: 0, amount: 0.0);
      byDay[d] = (n: cur.n + (l.type.startsWith('delivery_fee') ? 1 : 0), amount: _r2(cur.amount + l.amount));
    }
    final days = byDay.entries.map((e) => WalletDay(e.key, e.value.n, e.value.amount)).toList()
      ..sort((a, b) => b.day.compareTo(a.day));
    final end = p.end.add(const Duration(days: 1));
    return _delay(CourierWallet(
      balance: _r2(mine.fold(0.0, (a, l) => a + l.amount)),
      periodStart: p.start,
      periodEnd: p.end,
      periodDeliveries: _orders
          .where((o) =>
              o.courierId == _meCourier &&
              o.status == 'delivered' &&
              o.deliveredAt != null &&
              !o.deliveredAt!.isBefore(p.start) &&
              o.deliveredAt!.isBefore(end))
          .length,
      days: days,
      settlements: _settlements
          .where((x) => x.party == 'courier' && x.id == _meCourier)
          .map((x) => SettlementLine(x.at, x.amount, x.method))
          .toList()
        ..sort((a, b) => b.at.compareTo(a.at)),
    ));
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
}

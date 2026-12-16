import 'dart:async';
import 'dart:math';

import 'backend.dart';
import 'models.dart';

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
  final _stores = <Store>[];
  final _sections = <ProductSection>[];
  final _products = <Product>[];
  final _offers = <Offer>[];
  final _addresses = <Address>[];
  final _orders = <Order>[];
  final _alerts = <AdminAlert>[];
  final _couriers = <Courier>[];
  final _complaints = <Complaint>[];
  final _notifications = <AppNotification>[];
  final _changeRequests = <String, ChangeRequest>{}; // order id → request
  final _ledger = <({String party, String? id, double amount, DateTime at})>[];
  final _timers = <Timer>[];
  PlatformSettings _settings = PlatformSettings();

  Future<T> _delay<T>(T v) => Future.delayed(const Duration(milliseconds: 120), () => v);

  void _requireUser() {
    if (_user == null) throw AppException('يجب تسجيل الدخول أولاً');
  }

  void _requireAdmin() {
    if (_user?.role != UserRole.admin) throw AppException('ليس لديك صلاحية لهذا الإجراء');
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

    _cats.addAll(const [
      StoreCategory(id: 'c1', slug: 'restaurants', name: 'مطاعم'),
      StoreCategory(id: 'c2', slug: 'drinks_sweets', name: 'مشروبات وحلويات'),
      StoreCategory(id: 'c3', slug: 'grocery', name: 'بقالة'),
    ]);

    Store st(String id, String name, String desc, String cat, String area, bool open,
            {bool featured = false, int prep = 20, double rating = 4.5, int rc = 30, int done = 50, int age = 100,
            bool sched = false}) =>
        Store(
          id: id,
          name: name,
          description: desc,
          categoryId: _cats.firstWhere((c) => c.slug == cat).id,
          categorySlug: cat,
          areaId: area,
          servedAreaIds: const ['east', 'west'],
          isOpen: open,
          isFeatured: featured,
          avgPrepMinutes: prep,
          rating: rating,
          ratingCount: rc,
          completedOrders: done,
          createdAt: now.subtract(Duration(days: age)),
          scheduledOrdersEnabled: sched,
          phone: '+97059000${id.substring(1).padLeft(4, '0')}',
          addressText: 'برطعة',
        );
    _stores.addAll([
      st('s1', 'مطعم البركة', 'مشاوي وبرغر ووجبات عائلية', 'restaurants', 'east', true,
          featured: true, prep: 25, rating: 4.8, rc: 120, done: 340, age: 200, sched: true),
      st('s2', 'عصائر الفواكه', 'عصائر طازجة وكوكتيلات', 'drinks_sweets', 'east', true,
          prep: 10, rating: 4.7, rc: 85, done: 210, age: 120),
      st('s3', 'سوبر ماركت المدينة', 'كل احتياجات البيت', 'grocery', 'east', true,
          prep: 15, rating: 4.9, rc: 60, done: 150, age: 90, sched: true),
      st('s4', 'حلويات السلطان', 'كنافة وحلويات عربية', 'drinks_sweets', 'east', false,
          prep: 15, rating: 4.6, rc: 40, done: 95, age: 5),
      st('s5', 'شاورما الغربية', 'شاورما وفلافل', 'restaurants', 'west', true,
          prep: 20, rating: 4.5, rc: 30, done: 70, age: 3),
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
    menu('s2', 'كوكتيلات', [('كوكتيل فواكه', 'فواكه موسمية مع قشطة', 15), ('أفوكادو بالعسل', 'مع مكسرات', 18)]);
    menu('s3', 'ألبان وأجبان', [('حليب طازج 1 لتر', null, 7), ('لبنة 500 غرام', null, 12), ('جبنة بيضاء', 'نص كيلو', 20)]);
    menu('s3', 'خبز ومعجنات', [('ربطة خبز', null, 5)]);
    menu('s3', 'مشروبات', [('مياه معدنية 6 قناني', null, 10), ('كولا 1.5 لتر', null, 7)]);
    menu('s4', 'كنافة', [('كنافة نابلسية', 'ربع كيلو', 15)]);
    menu('s4', 'حلويات شرقية', [('بقلاوة مشكلة', 'ربع كيلو', 20)]);
    menu('s5', 'شاورما', [('ساندويش شاورما دجاج', null, 12), ('وجبة شاورما عربي', 'مع بطاطا وثومية', 25)]);
    menu('s5', 'فلافل', [('ساندويش فلافل', null, 6)]);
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
      Address(id: 'ad1', areaId: 'east', label: 'البيت', details: 'قرب المسجد الكبير، الطابق الثاني', isDefault: true),
      Address(id: 'ad2', areaId: 'west', label: 'بيت أهلي', details: 'الحارة الشمالية، بجانب الدكان'),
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

    // A few past/active orders so the admin dashboard is not empty
    if (role == UserRole.admin) _seedAdminOrders(now);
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
        courierEarning: status == 'delivered' ? fee * 0.9 : null,
        platformDeliveryShare: status == 'delivered' ? fee * 0.1 : null,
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
        _ledger.add((party: 'platform', id: null, amount: o.storeCommissionAmount + fee * 0.1, at: o.deliveredAt!));
        _ledger.add((party: 'store', id: storeId, amount: -o.storeCommissionAmount, at: o.deliveredAt!));
        _ledger.add((party: 'courier', id: c!.id, amount: -fee * 0.1, at: o.deliveredAt!));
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
    _user = AppUser(
      id: role == UserRole.admin ? 'admin' : 'cust',
      name: (fullName?.trim().isNotEmpty ?? false) ? fullName!.trim() : (role == UserRole.admin ? 'مدير وصّللي' : 'أحمد'),
      phone: phone,
      role: role,
    );
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    _user = null;
    notifyListeners();
  }

  @override
  Future<void> updateMyName(String name) async {
    _requireUser();
    _user = _user!.copyWith(name: name);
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
  Future<List<StoreCategory>> categories() => _delay(List.of(_cats));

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
      .where((s) => s.isApproved && !s.isSuspended && (categorySlug == null || s.categorySlug == categorySlug))
      .toList());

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
  Future<List<Address>> myAddresses() => _delay(List.of(_addresses));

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
  }) async {
    _requireUser();
    await _delay(null);
    if (customerName.trim().isEmpty || customerPhone.trim().isEmpty) throw AppException('الاسم ورقم الهاتف مطلوبان');
    if (paymentMethod == 'card' && !_settings.cardPaymentEnabled) throw AppException('الدفع بالبطاقة غير متاح حاليًا');
    final store = _stores.firstWhere((s) => s.id == storeId);
    if (!store.isApproved || store.isSuspended) throw AppException('المتجر غير متاح');
    if (scheduledFor == null && !store.isOpen) throw AppException('المتجر مغلق حاليًا، يمكنك إكمال الطلب عند فتحه');
    if (scheduledFor != null) {
      if (!store.scheduledOrdersEnabled) throw AppException('هذا المتجر لا يقبل الطلبات المجدولة');
      if (scheduledFor.isBefore(DateTime.now().add(const Duration(minutes: 30)))) {
        throw AppException('الطلب المجدول يجب أن يكون بعد نصف ساعة على الأقل');
      }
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
      final d = _discountFor(p);
      final line = p.price * l.quantity;
      sub += line;
      disc += _r2(line * d / 100);
      items.add(OrderItem(
          productId: p.id,
          name: p.name,
          unitPrice: p.price,
          discountPct: d,
          quantity: l.quantity,
          lineTotal: _r2(line * (1 - d / 100)),
          notes: l.notes));
    }
    final pct = store.commissionPct ?? _settings.storeCommissionPct;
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
      total: _r2(sub - disc + fee),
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
    _changeRequests[e.key] = ChangeRequest(
        id: e.value.id,
        description: e.value.description,
        newTotal: e.value.newTotal,
        expiresAt: e.value.expiresAt,
        status: approve ? 'approved' : 'rejected');
    final prev = _holdPrev.remove(o.id) ?? 'preparing';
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
    if (simulate && role == UserRole.customer) {
      _later(8, () {
        final i = _complaints.indexWhere((x) => x.id == c.id);
        _complaints[i] = _complaints[i].copyWith(status: 'in_review', messages: [
          ..._complaints[i].messages,
          ComplaintMessage(
              authorName: 'إدارة وصّللي', fromAdmin: true, body: 'وصلتنا رسالتك وبنتابعها هسا، شكرًا لصبرك 🙏', at: DateTime.now()),
        ]);
        notifyListeners();
      });
    }
  }

  @override
  Future<List<Complaint>> myComplaints() =>
      _delay(_complaints.where((c) => c.submitterName == _user?.name && c.submitterRole == 'customer').toList());

  // =====================================================================
  // Simulation (demo only): the store and the captain act on their own
  // =====================================================================
  void _later(int seconds, void Function() f) => _timers.add(Timer(Duration(seconds: seconds), f));

  void _simulateStoreOrder(String id) {
    _later(5, () {
      final o = _orders.firstWhere((o) => o.id == id);
      if (o.status != 'pending_store') return;
      final prep = 1; // minutes, short for the demo
      _replace(_copy(o, prepMinutes: prep, expectedReadyAt: DateTime.now().add(Duration(minutes: prep))));
      _update(id, 'preparing', note: 'مدة التجهيز $prep دقيقة');
      if (o.fulfillment == 'pickup') {
        _later(20, () => _update(id, 'ready'));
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
        final fee = cur.deliveryFee;
        _replace(_copy(cur,
            deliveredAt: DateTime.now(),
            paymentStatus: 'collected',
            courierEarning: _r2(fee * (1 - _settings.courierPlatformPctOwn / 100)),
            platformDeliveryShare: _r2(fee * _settings.courierPlatformPctOwn / 100)));
        _update(id, 'delivered');
        if (cur.isParcel) {
          _notify('تم تسليم الطرد', 'تم تسليم طردك رقم ${cur.number} بنجاح', {'type': 'delivered', 'order_id': id});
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
        feePayer: o.feePayer,
        paymentMethod: o.paymentMethod,
        paymentStatus: paymentStatus ?? o.paymentStatus,
        storeCommissionAmount: o.storeCommissionAmount,
        courierEarning: courierEarning ?? o.courierEarning,
        platformDeliveryShare: platformDeliveryShare ?? o.platformDeliveryShare,
        notes: o.notes,
        prepMinutes: prepMinutes ?? o.prepMinutes,
        scheduledFor: o.scheduledFor,
        expectedReadyAt: expectedReadyAt ?? o.expectedReadyAt,
        createdAt: o.createdAt,
        deliveredAt: deliveredAt ?? o.deliveredAt,
        cancelReason: cancelReason ?? o.cancelReason,
        rejectReason: rejectReason ?? o.rejectReason,
        vehicleType: vehicleType ?? o.vehicleType,
        feeOverrideAt: feeOverrideAt ?? o.feeOverrideAt,
        feeOverrideReason: feeOverrideReason ?? o.feeOverrideReason,
        items: o.items,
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
            (o.storeName ?? '').contains(q) ||
            (o.customerName ?? '').contains(q))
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
    return _delay(List.of(_stores));
  }

  @override
  Future<Store> saveStore(Store store, {String? ownerName, String? ownerPhone}) async {
    _requireAdmin();
    if (store.name.trim().isEmpty) throw AppException('اسم المتجر مطلوب');
    final i = _stores.indexWhere((s) => s.id == store.id);
    final cat = _cats.where((c) => c.id == store.categoryId).firstOrNull;
    final s = store.copyWith(categorySlug: cat?.slug);
    if (i < 0) {
      _stores.add(s);
    } else {
      _stores[i] = s;
    }
    notifyListeners();
    return s;
  }

  @override
  Future<List<Product>> adminProducts({String? storeId, String? approvalStatus}) async {
    _requireAdmin();
    return _delay(_products
        .where((p) => (storeId == null || p.storeId == storeId) && (approvalStatus == null || p.approvalStatus == approvalStatus))
        .toList());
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
    _requireAdmin();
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
    _requireAdmin();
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
    _requireAdmin();
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
    bool inRange(DateTime? d) => d != null && !d.isBefore(DateTime(from.year, from.month, from.day)) && !d.isAfter(end);
    final done = _orders.where((o) => o.status == 'delivered' && inRange(o.deliveredAt));
    double bal(String party, String id) =>
        _ledger.where((l) => l.party == party && l.id == id && inRange(l.at)).fold(0.0, (a, l) => a + l.amount);
    return _delay(FinanceReport(
      commissions: done.where((o) => o.kind == 'store_order').fold(0.0, (a, o) => a + o.storeCommissionAmount),
      deliveryShare: done.fold(0.0, (a, o) => a + (o.platformDeliveryShare ?? 0)),
      stores: _stores.map((s) {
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
    _ledger.add((party: partyType, id: partyId, amount: -amount, at: DateTime.now()));
    notifyListeners();
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }
}

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'backend.dart';
import 'models.dart';

/// The real backend: Supabase (PostgreSQL + Auth + Realtime).
/// All business rules run in the database functions (see supabase/migrations);
/// this class only calls them and reads what the current user may see.
class SupabaseBackend extends Backend {
  SupabaseBackend._(this._db);

  final sb.SupabaseClient _db;
  AppUser? _user;
  sb.RealtimeChannel? _channel;
  StreamSubscription<sb.AuthState>? _authSub;
  Map<String, String> _storeNames = {};

  @override
  bool get isDemo => false;

  /// Call once at app start.
  static Future<SupabaseBackend> connect({required String url, required String anonKey}) async {
    await sb.Supabase.initialize(url: url, publishableKey: anonKey);
    final b = SupabaseBackend._(sb.Supabase.instance.client);
    await b._loadProfile();
    b._authSub = b._db.auth.onAuthStateChange.listen((_) => b._loadProfile());
    return b;
  }

  Future<T> _run<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on sb.PostgrestException catch (e) {
      throw AppException(e.message);
    } on sb.AuthException catch (e) {
      throw AppException(e.message);
    }
  }

  Future<void> _loadProfile() async {
    final u = _db.auth.currentUser;
    if (u == null) {
      _user = null;
      await _channel?.unsubscribe();
      _channel = null;
      notifyListeners();
      return;
    }
    final p = await _db.from('profiles').select().eq('id', u.id).maybeSingle();
    _user = p == null
        ? null
        : AppUser(id: u.id, name: p['full_name'] ?? '', phone: p['phone'] ?? '', role: roleFromDb(p['role']));
    _listen();
    notifyListeners();
  }

  // Live updates: any change to these tables makes the screens reload.
  void _listen() {
    if (_channel != null) return;
    final ch = _db.channel('wassilni-live');
    for (final t in ['orders', 'admin_alerts', 'notifications', 'dispatch_offers', 'order_status_history']) {
      ch.onPostgresChanges(
          event: sb.PostgresChangeEvent.all, schema: 'public', table: t, callback: (_) => notifyListeners());
    }
    _channel = ch..subscribe();
  }

  String get _uid => _user?.id ?? (throw AppException('يجب تسجيل الدخول أولاً'));

  // ---------------- auth ----------------
  @override
  AppUser? get currentUser => _user;

  String _e164(String phone) {
    var p = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('05')) p = '+970${p.substring(1)}'; // local Palestinian mobile
    if (!p.startsWith('+')) p = '+$p';
    return p;
  }

  @override
  Future<void> sendOtp(String phone) => _run(() => _db.auth.signInWithOtp(phone: _e164(phone)));

  @override
  Future<void> verifyOtp(String phone, String code, {String? fullName}) => _run(() async {
        await _db.auth.verifyOTP(phone: _e164(phone), token: code.trim(), type: sb.OtpType.sms);
        await _loadProfile();
        if (fullName != null && fullName.trim().isNotEmpty && (_user?.name.isEmpty ?? false)) {
          await updateMyName(fullName.trim());
        }
      });

  @override
  Future<void> signOut() => _db.auth.signOut();

  @override
  Future<void> updateMyName(String name) => _run(() async {
        await _db.from('profiles').update({'full_name': name}).eq('id', _uid);
        _user = _user!.copyWith(name: name);
        notifyListeners();
      });

  // ---------------- shared ----------------
  @override
  Future<List<Area>> areas({bool includeInactive = false}) => _run(() async {
        var q = _db.from('service_areas').select();
        if (!includeInactive) q = q.eq('is_active', true);
        final r = await q.order('sort_order');
        return r.map(Area.fromJson).toList();
      });

  @override
  Future<List<DeliveryFee>> deliveryFees() =>
      _run(() async => (await _db.from('delivery_fees').select()).map(DeliveryFee.fromJson).toList());

  @override
  Future<List<StoreCategory>> categories() => _run(
      () async => (await _db.from('store_categories').select().order('sort_order')).map(StoreCategory.fromJson).toList());

  @override
  Future<PlatformSettings> settings() => _run(() async {
        if (_user?.role == UserRole.admin) {
          return PlatformSettings.fromJson(await _db.from('platform_settings').select().single());
        }
        return PlatformSettings.fromJson(await _db.from('public_settings').select().single());
      });

  @override
  Future<double?> quoteFee(String fromAreaId, String toAreaId, {String vehicle = 'motorcycle'}) => _run(() async {
        final r = await _db.rpc('quote_delivery_fee', params: {'p_from': fromAreaId, 'p_to': toAreaId, 'p_vehicle': vehicle});
        return (r as num?)?.toDouble();
      });

  // ---------------- customer ----------------
  @override
  Future<List<Store>> stores({String? categorySlug}) => _run(() async {
        var q = _db.from('public_stores').select();
        if (categorySlug != null) q = q.eq('category_slug', categorySlug);
        final list = (await q).map(Store.fromJson).toList();
        _storeNames = {..._storeNames, for (final s in list) s.id: s.name};
        return list;
      });

  @override
  Future<Store> store(String id) =>
      _run(() async => Store.fromJson(await _db.from('public_stores').select().eq('id', id).single()));

  @override
  Future<List<ProductSection>> sections(String storeId) => _run(() async =>
      (await _db.from('product_categories').select().eq('store_id', storeId).order('sort_order'))
          .map(ProductSection.fromJson)
          .toList());

  @override
  Future<List<Product>> products(String storeId) => _run(() async {
        final rows = await _db
            .from('products')
            .select()
            .eq('store_id', storeId)
            .eq('approval_status', 'approved')
            .order('sort_order');
        final offers = (await _db.from('offers').select().eq('store_id', storeId).eq('status', 'approved'))
            .map(Offer.fromJson)
            .where((o) => o.isActive)
            .toList();
        double disc(String pid) => offers
            .where((o) => o.productId == null || o.productId == pid)
            .fold(0.0, (a, o) => o.discountPct > a ? o.discountPct : a);
        return rows.map((r) => Product.fromJson(r, discount: disc(r['id']))).toList();
      });

  @override
  Future<List<Offer>> activeOffers() => _run(() async {
        final rows = await _db.from('offers').select().eq('status', 'approved');
        if (_storeNames.isEmpty) await stores();
        return rows
            .map((r) => Offer.fromJson({...r, 'store_name': _storeNames[r['store_id']]}))
            .where((o) => o.isActive)
            .toList();
      });

  @override
  Future<List<Address>> myAddresses() => _run(() async =>
      (await _db.from('addresses').select().eq('customer_id', _uid).order('created_at')).map(Address.fromJson).toList());

  @override
  Future<Address> addAddress(
          {required String areaId, required String label, required String details, double? lat, double? lng}) =>
      _run(() async => Address.fromJson(await _db
          .from('addresses')
          .insert({
            'customer_id': _uid,
            'area_id': areaId,
            'label': label,
            'details': details,
            'latitude': lat,
            'longitude': lng,
          })
          .select()
          .single()));

  @override
  Future<void> deleteAddress(String id) => _run(() => _db.from('addresses').delete().eq('id', id));

  static const _orderSelect =
      '*, order_items(*), order_status_history(*), order_change_requests(*), ratings(id), '
      'courier:profiles!orders_courier_id_fkey(full_name, phone)';

  Future<Order> _fetchOrder(String id) async {
    final r = await _db.from('orders').select(_orderSelect).eq('id', id).single();
    return _withStoreName(r);
  }

  Order _withStoreName(Map<String, dynamic> r) =>
      Order.fromJson({...r, 'stores': r['stores'] ?? {'name': _storeNames[r['store_id']]}});

  Future<void> _ensureStoreNames() async {
    if (_storeNames.isNotEmpty) return;
    if (_user?.role == UserRole.admin) {
      final rows = await _db.from('stores').select('id, name');
      _storeNames = {for (final r in rows) r['id'] as String: r['name'] as String};
    } else {
      await stores();
    }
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
  }) =>
      _run(() async {
        final r = await _db.rpc('place_order', params: {
          'p_store_id': storeId,
          'p_items': [
            for (final l in lines) {'product_id': l.product.id, 'quantity': l.quantity, 'notes': l.notes}
          ],
          'p_fulfillment': fulfillment,
          'p_address_id': addressId,
          'p_customer_name': customerName,
          'p_customer_phone': customerPhone,
          'p_payment_method': paymentMethod,
          'p_notes': notes,
          'p_scheduled_for': scheduledFor?.toUtc().toIso8601String(),
        });
        return _fetchOrder((r as Map)['id']);
      });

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
  }) =>
      _run(() async {
        final r = await _db.rpc('create_parcel_order', params: {
          'p_pickup': pickup.toJson(),
          'p_dropoff': dropoff.toJson(),
          'p_recipient_name': recipientName,
          'p_recipient_phone': recipientPhone,
          'p_description': description,
          'p_size': size,
          'p_fragile': fragile,
          'p_customer_name': customerName,
          'p_customer_phone': customerPhone,
          'p_fee_payer': feePayer,
          'p_payment_method': paymentMethod,
          'p_notes': notes,
        });
        return _fetchOrder((r as Map)['id']);
      });

  @override
  Future<List<Order>> myOrders() => _run(() async {
        if (_storeNames.isEmpty) await stores();
        final rows =
            await _db.from('orders').select(_orderSelect).eq('customer_id', _uid).order('created_at', ascending: false).limit(50);
        return rows.map(_withStoreName).toList();
      });

  @override
  Future<Order> order(String id) => _run(() async {
        await _ensureStoreNames();
        return _fetchOrder(id);
      });

  @override
  Future<Map<String, dynamic>> tracking(String orderId) =>
      _run(() async => Map<String, dynamic>.from(await _db.rpc('get_order_tracking', params: {'p_order_id': orderId})));

  @override
  Future<void> cancelMyOrder(String orderId, {String? reason}) =>
      _run(() => _db.rpc('customer_cancel_order', params: {'p_order_id': orderId, 'p_reason': reason}));

  @override
  Future<void> confirmParcelPrice(String orderId) =>
      _run(() => _db.rpc('customer_confirm_parcel_price', params: {'p_order_id': orderId}));

  @override
  Future<void> respondToChange(String requestId, bool approve) =>
      _run(() => _db.rpc('respond_change_request', params: {'p_request_id': requestId, 'p_approve': approve}));

  @override
  Future<void> rateOrder(String orderId, int courierStars, {int? storeStars, String? comment}) => _run(() => _db.rpc(
      'rate_order',
      params: {'p_order_id': orderId, 'p_courier_stars': courierStars, 'p_store_stars': storeStars, 'p_comment': comment}));

  @override
  Future<void> remindWhenOpen(String storeId) =>
      _run(() => _db.from('cart_reminders').upsert({'customer_id': _uid, 'store_id': storeId}));

  @override
  Future<List<AppNotification>> notifications() => _run(() async {
        final rows = await _db.from('notifications').select().eq('user_id', _uid).order('created_at', ascending: false).limit(50);
        return rows
            .map((r) => AppNotification(
                id: r['id'],
                title: r['title'],
                body: r['body'],
                at: DateTime.parse(r['created_at']).toLocal(),
                read: r['read_at'] != null,
                data: Map<String, dynamic>.from(r['data'] ?? {})))
            .toList();
      });

  @override
  Future<void> markNotificationsRead() => _run(() => _db
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('user_id', _uid)
      .isFilter('read_at', null));

  @override
  Future<void> submitComplaint({required String subject, required String body, String category = 'other', String? orderId}) =>
      _run(() => _db.rpc('submit_complaint',
          params: {'p_subject': subject, 'p_body': body, 'p_category': category, 'p_order_id': orderId}));

  Complaint _complaint(Map<String, dynamic> r) => Complaint(
        id: r['id'],
        number: (r['complaint_number'] as num).toInt(),
        subject: r['subject'],
        category: r['category'],
        submitterRole: r['submitter_role'],
        submitterName: r['submitter']?['full_name'],
        orderId: r['order_id'],
        orderNumber: (r['orders']?['order_number'] as num?)?.toInt(),
        status: r['status'],
        createdAt: DateTime.parse(r['created_at']).toLocal(),
        messages: (((r['complaint_messages'] as List?) ?? const [])
                .map((m) => ComplaintMessage(
                    fromAdmin: m['author_id'] != r['submitted_by'],
                    authorName: m['author_id'] == r['submitted_by'] ? (r['submitter']?['full_name'] as String?) : 'الإدارة',
                    body: m['body'],
                    isInternal: m['is_internal'] ?? false,
                    at: DateTime.parse(m['created_at']).toLocal()))
                .toList())
          ..sort((a, b) => a.at.compareTo(b.at)),
      );

  @override
  Future<List<Complaint>> myComplaints() => _run(() async {
        final rows = await _db
            .from('complaints')
            .select('*, complaint_messages(*)')
            .eq('submitted_by', _uid)
            .order('created_at', ascending: false);
        return rows.map(_complaint).toList();
      });

  // ---------------- admin ----------------
  @override
  Future<DashboardStats> dashboardStats() =>
      _run(() async => DashboardStats.fromJson(Map<String, dynamic>.from(await _db.rpc('admin_dashboard_stats'))));

  static const _groups = {
    'new': ['pending_store', 'pending_review'],
    'preparing': ['preparing', 'ready', 'on_hold'],
    'delivering': ['awaiting_courier', 'picked_up'],
    'done': ['delivered'],
    'cancelled': ['cancelled', 'rejected'],
  };

  @override
  Future<List<Order>> allOrders({String? statusGroup, String? search}) => _run(() async {
        var q = _db.from('orders').select(
            '*, stores(name), courier:profiles!orders_courier_id_fkey(full_name, phone), order_items(*), order_status_history(*), order_change_requests(*)');
        final g = _groups[statusGroup];
        if (g != null) q = q.inFilter('status', g);
        final s = search?.trim() ?? '';
        if (s.isNotEmpty) {
          final n = int.tryParse(s);
          q = n != null ? q.eq('order_number', n) : q.ilike('customer_name', '%$s%');
        }
        final rows = await q.order('created_at', ascending: false).limit(200);
        return rows.map(Order.fromJson).toList();
      });

  @override
  Future<List<AdminAlert>> alerts({bool openOnly = true}) => _run(() async {
        var q = _db.from('admin_alerts').select('*, orders(order_number)');
        if (openOnly) q = q.eq('status', 'open');
        final rows = await q.order('created_at', ascending: false).limit(200);
        return rows.map(AdminAlert.fromJson).toList();
      });

  @override
  Future<void> resolveAlert(String alertId, String note) =>
      _run(() => _db.rpc('admin_resolve_alert', params: {'p_alert_id': alertId, 'p_note': note}));

  @override
  Future<void> adminCancelOrder(String orderId, String reason) =>
      _run(() => _db.rpc('admin_cancel_order', params: {'p_order_id': orderId, 'p_reason': reason}));

  @override
  Future<void> adminSetParcelPrice(String orderId, double fee, String vehicle, String reason) => _run(() => _db.rpc(
      'admin_set_parcel_price',
      params: {'p_order_id': orderId, 'p_fee': fee, 'p_vehicle': vehicle, 'p_reason': reason}));

  @override
  Future<void> adminProposeChange(String orderId, String description, double? newTotal) => _run(() => _db.rpc(
      'admin_propose_change',
      params: {'p_order_id': orderId, 'p_description': description, 'p_new_total': newTotal}));

  @override
  Future<void> adminRecordPhoneAnswer(String requestId, bool approve) => respondToChange(requestId, approve);

  @override
  Future<void> adminRedispatch(String orderId) => _run(() => _db.rpc('admin_redispatch', params: {'p_order_id': orderId}));

  @override
  Future<void> adminAssignCourier(String orderId, String courierId) =>
      _run(() => _db.rpc('admin_assign_courier', params: {'p_order_id': orderId, 'p_courier_id': courierId}));

  @override
  Future<List<Store>> adminStores() => _run(() async {
        final rows = await _db.from('stores').select('*, store_categories(slug), store_service_areas(area_id)').order('name');
        return rows
            .map((r) => Store.fromJson({
                  ...r,
                  'category_slug': r['store_categories']?['slug'],
                  'served_area_ids': [for (final a in (r['store_service_areas'] as List? ?? const [])) a['area_id']],
                }))
            .toList();
      });

  @override
  Future<Store> saveStore(Store s, {String? ownerName, String? ownerPhone}) => _run(() async {
        final data = {
          'name': s.name,
          'description': s.description,
          'category_id': s.categoryId,
          'area_id': s.areaId,
          'phone': s.phone,
          'address_text': s.addressText,
          'is_approved': s.isApproved,
          'is_open': s.isOpen,
          'is_suspended': s.isSuspended,
          'is_featured': s.isFeatured,
          'pickup_enabled': s.pickupEnabled,
          'scheduled_orders_enabled': s.scheduledOrdersEnabled,
          'avg_prep_minutes': s.avgPrepMinutes,
          'commission_pct': s.commissionPct,
        };
        final isNew = s.id.isEmpty || s.id.startsWith('new');
        final row = isNew
            ? await _db.from('stores').insert(data).select().single()
            : await _db.from('stores').update(data).eq('id', s.id).select().single();
        await _db.from('store_service_areas').delete().eq('store_id', row['id']);
        final served = {s.areaId, ...s.servedAreaIds};
        await _db.from('store_service_areas').insert([for (final a in served) {'store_id': row['id'], 'area_id': a}]);
        if (ownerPhone != null && ownerPhone.trim().isNotEmpty) {
          await _db.from('staff_invites').upsert({
            'phone': _e164(ownerPhone),
            'role': 'store_owner',
            'full_name': ownerName ?? '',
            'store_id': row['id'],
            'created_by': _uid,
          });
        }
        return Store.fromJson(row);
      });

  @override
  Future<List<Product>> adminProducts({String? storeId, String? approvalStatus}) => _run(() async {
        var q = _db.from('products').select();
        if (storeId != null) q = q.eq('store_id', storeId);
        if (approvalStatus != null) q = q.eq('approval_status', approvalStatus);
        return (await q.order('created_at')).map((r) => Product.fromJson(r)).toList();
      });

  @override
  Future<Product> saveProduct(Product p) => _run(() async {
        final data = {
          'store_id': p.storeId,
          'category_id': p.sectionId,
          'name': p.name,
          'description': p.description,
          'price': p.price,
          'is_available': p.isAvailable,
          'approval_status': p.approvalStatus,
        };
        final isNew = p.id.isEmpty || p.id.startsWith('new');
        final row = isNew
            ? await _db.from('products').insert(data).select().single()
            : await _db.from('products').update(data).eq('id', p.id).select().single();
        return Product.fromJson(row);
      });

  @override
  Future<void> reviewProduct(String productId, bool approve, {String? reason}) => _run(() =>
      _db.rpc('admin_review_product', params: {'p_product_id': productId, 'p_approve': approve, 'p_reason': reason}));

  @override
  Future<void> addSection(String storeId, String name) =>
      _run(() => _db.from('product_categories').insert({'store_id': storeId, 'name': name}));

  @override
  Future<List<Offer>> adminOffers() => _run(() async =>
      (await _db.from('offers').select('*, stores(name)').order('created_at', ascending: false)).map(Offer.fromJson).toList());

  @override
  Future<void> reviewOffer(String offerId, bool approve) =>
      _run(() => _db.rpc('admin_review_offer', params: {'p_offer_id': offerId, 'p_approve': approve}));

  @override
  Future<List<Courier>> couriers() => _run(() async {
        final rows = await _db.from('courier_profiles').select('*, profiles(full_name, phone)');
        final busyRows = await _db
            .from('orders')
            .select('courier_id')
            .inFilter('status', ['preparing', 'ready', 'awaiting_courier', 'picked_up', 'on_hold'])
            .not('courier_id', 'is', null);
        final busy = {for (final r in busyRows) r['courier_id'] as String};
        final invites = await _db.from('staff_invites').select().eq('role', 'courier').isFilter('used_by', null);
        return [
          ...rows.map((r) => Courier.fromJson(r, busy: busy.contains(r['user_id']))),
          ...invites.map((i) => Courier(
              id: 'invite:${i['phone']}',
              name: i['full_name'],
              phone: i['phone'],
              vehicleType: i['vehicle_type'] ?? 'motorcycle',
              vehicleOwner: i['vehicle_owner'] ?? 'own',
              vehiclePlate: i['vehicle_plate'],
              licenseNumber: i['license_number'],
              licenseExpiry: i['license_expiry'] == null ? null : DateTime.parse(i['license_expiry']),
              isInvite: true)),
        ];
      });

  @override
  Future<void> inviteCourier({
    required String name,
    required String phone,
    required String vehicleType,
    required String vehicleOwner,
    String? plate,
    String? licenseNumber,
    DateTime? licenseExpiry,
  }) =>
      _run(() => _db.from('staff_invites').upsert({
            'phone': _e164(phone),
            'role': 'courier',
            'full_name': name,
            'vehicle_type': vehicleType,
            'vehicle_owner': vehicleOwner,
            'vehicle_plate': plate,
            'license_number': licenseNumber,
            'license_expiry': licenseExpiry?.toIso8601String().substring(0, 10),
            'created_by': _uid,
          }));

  @override
  Future<void> updateCourier(Courier c) => _run(() async {
        if (c.isInvite) return;
        await _db.from('courier_profiles').update({
          'is_approved': c.isApproved,
          'is_suspended': c.isSuspended,
          'suspension_reason': c.suspensionReason,
          'documents_status': c.documentsStatus,
          'platform_pct': c.platformPct,
          'vehicle_owner': c.vehicleOwner,
          'vehicle_type': c.vehicleType,
          'license_expiry': c.licenseExpiry?.toIso8601String().substring(0, 10),
          if (c.isSuspended) 'is_online': false,
        }).eq('user_id', c.id);
      });

  @override
  Future<void> saveArea(Area a) => _run(() async {
        final data = {'name': a.name, 'code': a.code, 'is_active': a.isActive, 'sort_order': a.sortOrder};
        if (a.id.startsWith('new')) {
          final row = await _db.from('service_areas').insert(data).select().single();
          final all = await areas(includeInactive: true);
          final rows = <Map<String, dynamic>>[];
          for (final o in all) {
            for (final pair in {(row['id'], o.id), (o.id, row['id'])}) {
              for (final v in ['motorcycle', 'car']) {
                rows.add({'from_area_id': pair.$1, 'to_area_id': pair.$2, 'vehicle_type': v, 'fee': 0, 'is_active': false});
              }
            }
          }
          await _db.from('delivery_fees').upsert(rows, onConflict: 'from_area_id,to_area_id,vehicle_type', ignoreDuplicates: true);
        } else {
          await _db.from('service_areas').update(data).eq('id', a.id);
        }
      });

  @override
  Future<void> saveFee(DeliveryFee f) => _run(() => _db
      .from('delivery_fees')
      .update({'fee': f.fee, 'is_active': f.isActive, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', f.id));

  @override
  Future<void> saveSettings(PlatformSettings s) =>
      _run(() => _db.from('platform_settings').update(s.toJson()).eq('id', true));

  @override
  Future<List<Complaint>> allComplaints() => _run(() async {
        final rows = await _db
            .from('complaints')
            .select('*, complaint_messages(*), orders(order_number), submitter:profiles!complaints_submitted_by_fkey(full_name)')
            .order('created_at', ascending: false)
            .limit(200);
        return rows.map(_complaint).toList();
      });

  @override
  Future<void> updateComplaint(String complaintId, {String? status, String? reply, bool internal = false}) =>
      _run(() async {
        if (status != null) await _db.from('complaints').update({'status': status}).eq('id', complaintId);
        if (reply != null && reply.trim().isNotEmpty) {
          await _db
              .from('complaint_messages')
              .insert({'complaint_id': complaintId, 'author_id': _uid, 'body': reply.trim(), 'is_internal': internal});
        }
      });

  String _date(DateTime d) => d.toIso8601String().substring(0, 10);

  @override
  Future<FinanceReport> financeReport(DateTime from, DateTime to) => _run(() async => FinanceReport.fromJson(
      Map<String, dynamic>.from(await _db.rpc('admin_finance_report', params: {'p_from': _date(from), 'p_to': _date(to)}))));

  @override
  Future<void> recordSettlement(
          {required String partyType, required String partyId, required DateTime from, required DateTime to,
          required double amount, required String method, String? notes}) =>
      _run(() => _db.rpc('admin_record_settlement', params: {
            'p_party_type': partyType,
            'p_party_id': partyId,
            'p_from': _date(from),
            'p_to': _date(to),
            'p_amount': amount,
            'p_method': method,
            'p_notes': notes,
          }));

  @override
  void dispose() {
    _authSub?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }
}

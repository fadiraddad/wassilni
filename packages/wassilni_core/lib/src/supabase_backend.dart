import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'backend.dart';
import 'models.dart';
import 'phone.dart';

/// The real backend: Supabase (PostgreSQL + Auth + Realtime).
/// All business rules run in the database functions (see supabase/migrations);
/// this class only calls them and reads what the current user may see.
class SupabaseBackend extends Backend with WidgetsBindingObserver {
  SupabaseBackend._(this._db);

  final sb.SupabaseClient _db;
  AppUser? _user;
  sb.RealtimeChannel? _channel;
  StreamSubscription<sb.AuthState>? _authSub;
  Timer? _poll;
  bool _foreground = true;
  Map<String, String> _storeNames = {};
  bool _quiet = false; // background job: no live updates

  @override
  bool get isDemo => false;

  /// Call once at app start.
  static Future<SupabaseBackend> connect({required String url, required String anonKey}) async {
    await sb.Supabase.initialize(url: url, publishableKey: anonKey);
    final b = SupabaseBackend._(sb.Supabase.instance.client);
    await b._loadProfile();
    b._authSub = b._db.auth.onAuthStateChange.listen((_) => b._loadProfile());
    WidgetsBinding.instance.addObserver(b);
    // Safety net when the live connection drops silently (weak signal, phone
    // asleep): screens also reload every 15 seconds while the app is open.
    b._poll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (b._foreground && b._user != null) b.notifyListeners();
    });
    return b;
  }

  /// For a short job while the app is closed (a push woke it up): the saved
  /// sign-in, no live updates or timers.
  static Future<SupabaseBackend> connectForBackground({required String url, required String anonKey}) async {
    try {
      await sb.Supabase.initialize(url: url, publishableKey: anonKey);
    } catch (_) {} // already set up in this isolate
    final b = SupabaseBackend._(sb.Supabase.instance.client).._quiet = true;
    await b._loadProfile();
    return b;
  }

  /// Back from the background: reconnect the live updates and reload, so
  /// screens never show an old order status.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && _user != null) {
      final old = _channel;
      _channel = null;
      if (old != null) _db.removeChannel(old);
      _listen();
      notifyListeners();
    }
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

  /// A change made by this user: run it, then tell the screens to reload.
  Future<T> _act<T>(Future<T> Function() f) async {
    final r = await _run(f);
    notifyListeners();
    return r;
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
        : AppUser(
            id: u.id,
            name: p['full_name'] ?? '',
            phone: p['phone'] ?? '',
            role: roleFromDb(p['role']),
            permissions: ((p['permissions'] as List?) ?? const []).cast<String>(),
            avatarUrl: p['avatar_url'],
            email: p['email'],
            notifyOffers: p['notify_offers'] ?? true);
    _listen();
    notifyListeners();
  }

  // Live updates: any change to these tables makes the screens reload.
  void _listen() {
    if (_channel != null || _quiet) return;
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

  String _e164(String phone) => normalizePhone(phone);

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

  String? _pushToken;

  @override
  Future<void> saveDeviceToken(String token, {String platform = 'android'}) async {
    await _db.rpc('register_device_token', params: {'p_token': token, 'p_platform': platform});
    _pushToken = token;
  }

  @override
  Future<void> signOut() async {
    // stop this phone getting the account's alerts once signed out
    final t = _pushToken;
    if (t != null) {
      try {
        await _db.rpc('unregister_device_token', params: {'p_token': t});
      } catch (_) {}
      _pushToken = null;
    }
    await _db.auth.signOut();
  }

  @override
  Future<void> updateMyProfile({String? name, String? email, bool? notifyOffers}) => _run(() async {
        final e = email?.trim();
        await _db.from('profiles').update({
          if (name != null) 'full_name': name.trim(),
          if (e != null) 'email': e.isEmpty ? null : e,
          if (notifyOffers != null) 'notify_offers': notifyOffers,
        }).eq('id', _uid);
        _user = _user!.copyWith(
            name: name?.trim(), email: (e?.isEmpty ?? true) ? null : e, clearEmail: e != null && e.isEmpty, notifyOffers: notifyOffers);
        notifyListeners();
      });

  @override
  Future<void> startPhoneChange(String phone) =>
      _run(() => _db.auth.updateUser(sb.UserAttributes(phone: _e164(phone))));

  @override
  Future<void> confirmPhoneChange(String phone, String code) => _run(() async {
        await _db.auth.verifyOTP(phone: _e164(phone), token: code.trim(), type: sb.OtpType.phoneChange);
        final p = await _db.rpc('sync_my_phone') as String;
        _user = _user!.copyWith(phone: p);
        notifyListeners();
      });

  @override
  Future<void> deleteMyAccount() => _run(() async {
        await _db.rpc('delete_my_account');
        await signOut();
      });

  @override
  Future<void> updateMyName(String name) => _run(() async {
        await _db.from('profiles').update({'full_name': name}).eq('id', _uid);
        _user = _user!.copyWith(name: name);
        notifyListeners();
      });

  @override
  Future<String> uploadMyPhoto(Uint8List bytes, {String contentType = 'image/jpeg'}) => _run(() async {
        final ext = switch (contentType) { 'image/png' => 'png', 'image/webp' => 'webp', _ => 'jpg' };
        final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}.$ext';
        final bucket = _db.storage.from('avatars');
        await bucket.uploadBinary(path, bytes, fileOptions: sb.FileOptions(contentType: contentType, upsert: true));
        return bucket.getPublicUrl(path);
      });

  @override
  Future<void> setMyAvatar(String? url) => _run(() async {
        await _db.from('profiles').update({'avatar_url': url}).eq('id', _uid);
        _user = _user!.copyWith(avatarUrl: url, clearAvatar: url == null);
        notifyListeners();
      });

  @override
  Future<void> storeSetLogo(String storeId, String? url) =>
      _act(() => _db.rpc('store_set_logo', params: {'p_store_id': storeId, 'p_url': url}));

  @override
  Future<void> storeSetCover(String storeId, String? url) =>
      _act(() => _db.rpc('store_set_cover', params: {'p_store_id': storeId, 'p_url': url}));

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
        if (_user?.isAdminTeam ?? false) {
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
        if (categorySlug != null) {
          final c = await _db.from('store_categories').select('id').eq('slug', categorySlug).maybeSingle();
          if (c == null) return <Store>[];
          q = q.contains('category_ids', [c['id']]);
        }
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
            .select('*, product_sizes(*), product_addons(addon_id)')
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
  Future<List<Address>> myAddresses() => _run(() async => _user == null
      ? <Address>[] // guest browsing
      : (await _db.from('addresses').select().eq('customer_id', _uid).order('created_at')).map(Address.fromJson).toList());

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
    String? couponCode,
  }) =>
      _run(() async {
        final r = await _db.rpc('place_order', params: {
          'p_store_id': storeId,
          'p_items': [
            for (final l in lines)
              {
                'product_id': l.product.id,
                'quantity': l.quantity,
                'notes': l.notes,
                if (l.size != null) 'size': l.size!.code,
                if (l.addons.isNotEmpty) 'addon_ids': [for (final a in l.addons) a.id],
              }
          ],
          'p_fulfillment': fulfillment,
          'p_address_id': addressId,
          'p_customer_name': customerName,
          'p_customer_phone': customerPhone,
          'p_payment_method': paymentMethod,
          'p_notes': notes,
          'p_scheduled_for': scheduledFor?.toUtc().toIso8601String(),
          if (couponCode != null && couponCode.trim().isNotEmpty) 'p_coupon_code': couponCode.trim(),
        });
        return _fetchOrder((r as Map)['id']);
      });

  @override
  Future<CouponQuote> checkCoupon(
          {required String code, required String storeId, required double products, required double fee}) =>
      _run(() async => CouponQuote.fromJson(Map<String, dynamic>.from(await _db.rpc('check_coupon',
          params: {'p_code': code.trim(), 'p_store_id': storeId, 'p_products': products, 'p_fee': fee}) as Map)));

  @override
  Future<void> setMyLanguage(String lang) => _run(() async {
        await _db.rpc('set_my_language', params: {'p_lang': lang});
      });

  @override
  Future<List<DateTime>> scheduledSlots(String storeId, String fulfillment) => _run(() async =>
      [for (final t in await _db.rpc('scheduled_slots', params: {'p_store': storeId, 'p_fulfillment': fulfillment}) as List)
        DateTime.parse(t is Map ? t.values.first as String : t as String).toLocal()]);

  @override
  Future<List<StoreDeliveryOffer>> deliveryOffers() => _run(() async =>
      (await _db.from('store_delivery_offers').select()).map(StoreDeliveryOffer.fromJson).toList());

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
          if (n != null) {
            q = q.eq('order_number', n);
          } else {
            // name or phone of the customer or recipient; drop characters that break the filter
            final t = s.replaceAll(RegExp(r'[,()*%\\]'), ' ').trim();
            q = q.or(['customer_name', 'customer_phone', 'recipient_name', 'recipient_phone']
                .map((c) => '$c.ilike.*$t*')
                .join(','));
          }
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
      _act(() => _db.rpc('admin_resolve_alert', params: {'p_alert_id': alertId, 'p_note': note}));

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
        final rows = await _db
            .from('stores')
            .select('*, store_categories!stores_category_id_fkey(slug), store_service_areas(area_id), store_category_links(category_id)')
            .eq('is_archived', false)
            .order('name');
        return rows
            .map((r) => Store.fromJson({
                  ...r,
                  'category_slug': r['store_categories']?['slug'],
                  'served_area_ids': [for (final a in (r['store_service_areas'] as List? ?? const [])) a['area_id']],
                  'category_ids': [for (final c in (r['store_category_links'] as List? ?? const [])) c['category_id']],
                }))
            .toList();
      });

  @override
  Future<Store> saveStore(Store s, {String? ownerName, String? ownerPhone}) => _act(() async {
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
          'is_coming_soon': s.isComingSoon,
        };
        final isNew = s.id.isEmpty || s.id.startsWith('new');
        final row = isNew
            ? await _db.from('stores').insert(data).select().single()
            : await _db.from('stores').update(data).eq('id', s.id).select().single();
        await _db.from('store_service_areas').delete().eq('store_id', row['id']);
        final served = {s.areaId, ...s.servedAreaIds};
        await _db.from('store_service_areas').insert([for (final a in served) {'store_id': row['id'], 'area_id': a}]);
        await _db.rpc('admin_set_store_categories',
            params: {'p_store_id': row['id'], 'p_category_ids': s.extraCategoryIds});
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
  Future<StoreCategory> saveCategory(StoreCategory c) => _act(() async {
        final row = c.id.isEmpty
            ? await _db.from('store_categories').insert(c.toJson()).select().single()
            : await _db.from('store_categories').update(c.toJson()..remove('slug')).eq('id', c.id).select().single();
        return StoreCategory.fromJson(row);
      });

  @override
  Future<void> deleteCategory(String categoryId) =>
      _act(() => _db.rpc('admin_delete_category', params: {'p_category_id': categoryId}));

  @override
  Future<void> reorderCategories(List<String> idsInOrder) => _act(() async {
        for (var i = 0; i < idsInOrder.length; i++) {
          await _db.from('store_categories').update({'sort_order': (i + 1) * 10}).eq('id', idsInOrder[i]);
        }
      });

  @override
  Future<List<Product>> adminProducts({String? storeId, String? approvalStatus}) => _run(() async {
        var q = _db.from('products').select('*, product_sizes(*), product_addons(addon_id)');
        if (storeId != null) q = q.eq('store_id', storeId);
        if (approvalStatus != null) q = q.eq('approval_status', approvalStatus);
        return (await q.order('created_at')).map((r) => Product.fromJson(r)).toList();
      });

  @override
  Future<Product> saveProduct(Product p) => _act(() async {
        final data = {
          'store_id': p.storeId,
          'category_id': p.sectionId,
          'name': p.name,
          'description': p.description,
          'price': p.price,
          'is_available': p.isAvailable,
          'approval_status': p.approvalStatus,
          'image_url': p.imageUrl,
        };
        final isNew = p.id.isEmpty || p.id.startsWith('new');
        final row = isNew
            ? await _db.from('products').insert(data).select().single()
            : await _db.from('products').update(data).eq('id', p.id).select().single();
        return Product.fromJson(row);
      });

  @override
  Future<void> deleteProduct(String productId) => _act(() async {
        final gone = await _db.from('products').delete().eq('id', productId).select('id');
        if (gone.isEmpty) throw AppException('ما قدرنا نحذف المنتج');
      });

  @override
  Future<String> uploadProductImage(String storeId, Uint8List bytes, {String contentType = 'image/jpeg'}) => _run(() async {
        final ext = switch (contentType) { 'image/png' => 'png', 'image/webp' => 'webp', _ => 'jpg' };
        final path = '$storeId/${DateTime.now().millisecondsSinceEpoch}.$ext';
        final bucket = _db.storage.from('product-images');
        await bucket.uploadBinary(path, bytes, fileOptions: sb.FileOptions(contentType: contentType, upsert: true));
        return bucket.getPublicUrl(path);
      });

  @override
  Future<List<HomeBanner>> homeBanners() => _run(() async =>
      (await _db.from('home_banners').select().order('sort_order').order('created_at')).map(HomeBanner.fromJson).toList());

  @override
  Future<HomeBanner> saveBanner(HomeBanner b) => _act(() async {
        final row = b.id.isEmpty
            ? await _db.from('home_banners').insert(b.toJson()).select().single()
            : await _db.from('home_banners').update(b.toJson()).eq('id', b.id).select().single();
        return HomeBanner.fromJson(row);
      });

  @override
  Future<void> deleteBanner(String id) => _act(() => _db.from('home_banners').delete().eq('id', id));

  @override
  Future<String> uploadHomeImage(String folder, Uint8List bytes, {String contentType = 'image/jpeg'}) => _run(() async {
        final ext = switch (contentType) { 'image/png' => 'png', 'image/webp' => 'webp', _ => 'jpg' };
        final path = '$folder/${DateTime.now().millisecondsSinceEpoch}.$ext';
        final bucket = _db.storage.from('home-images');
        await bucket.uploadBinary(path, bytes, fileOptions: sb.FileOptions(contentType: contentType, upsert: true));
        return bucket.getPublicUrl(path);
      });

  @override
  Future<List<StoreAddon>> storeAddons(String storeId) => _run(() async =>
      (await _db.from('store_addons').select().eq('store_id', storeId).order('sort_order').order('created_at'))
          .map(StoreAddon.fromJson)
          .toList());

  @override
  Future<void> saveProductOptions(String productId, List<ProductSize> sizes, List<String> addonIds) =>
      _act(() => _db.rpc('admin_save_product_options', params: {
            'p_product_id': productId,
            'p_sizes': [for (final z in sizes) z.toJson()],
            'p_addon_ids': addonIds,
          }));

  @override
  Future<StoreAddon> saveAddon(StoreAddon a) => _act(() async {
        final data = {'store_id': a.storeId, 'name': a.name.trim(), 'price': a.price, 'is_available': a.isAvailable, 'sort_order': a.sortOrder};
        final row = a.id.isEmpty
            ? await _db.from('store_addons').insert(data).select().single()
            : await _db.from('store_addons').update(data).eq('id', a.id).select().single();
        return StoreAddon.fromJson(row);
      });

  @override
  Future<void> deleteAddon(String addonId) => _act(() => _db.from('store_addons').delete().eq('id', addonId));

  @override
  Future<List<StoreSize>> storeSizes(String storeId) => _run(() async =>
      (await _db.from('store_sizes').select().eq('store_id', storeId).order('sort_order').order('created_at'))
          .map(StoreSize.fromJson)
          .toList());

  @override
  Future<void> saveStoreSizes(String storeId, List<StoreSize> sizes) => _act(() async {
        final names = sizes.map((z) => z.name.trim()).toList();
        if (names.any((n) => n.isEmpty)) throw AppException('اكتب اسم كل حجم');
        if (names.toSet().length != names.length) throw AppException('في حجم مكرر');
        final old = (await _db.from('store_sizes').select('id').eq('store_id', storeId)).map((r) => r['id'] as String);
        final keep = sizes.where((z) => z.id.isNotEmpty).map((z) => z.id).toSet();
        for (final id in old.where((id) => !keep.contains(id))) {
          await _db.from('store_sizes').delete().eq('id', id);
        }
        for (var i = 0; i < sizes.length; i++) {
          final z = sizes[i];
          final data = {'store_id': storeId, 'name': z.name.trim(), 'sort_order': i + 1};
          if (z.id.isEmpty) {
            await _db.from('store_sizes').insert(data);
          } else {
            await _db.from('store_sizes').update(data).eq('id', z.id);
          }
        }
      });

  @override
  Future<void> reviewProduct(String productId, bool approve, {String? reason}) => _act(() =>
      _db.rpc('admin_review_product', params: {'p_product_id': productId, 'p_approve': approve, 'p_reason': reason}));

  @override
  Future<void> addSection(String storeId, String name) =>
      _act(() => _db.from('product_categories').insert({'store_id': storeId, 'name': name}));

  @override
  Future<void> renameSection(String sectionId, String name) =>
      _act(() => _db.from('product_categories').update({'name': name.trim()}).eq('id', sectionId));

  @override
  Future<void> deleteSection(String sectionId) => _act(() async {
        final used = await _db.from('products').select('id').eq('category_id', sectionId).limit(1);
        if ((used as List).isNotEmpty) throw AppException('القسم فيه منتجات. انقلها لقسم تاني أو احذفها أول');
        await _db.from('product_categories').delete().eq('id', sectionId);
      });

  @override
  Future<List<Offer>> adminOffers() => _run(() async =>
      (await _db.from('offers').select('*, stores(name)').order('created_at', ascending: false)).map(Offer.fromJson).toList());

  @override
  Future<void> reviewOffer(String offerId, bool approve) =>
      _act(() => _db.rpc('admin_review_offer', params: {'p_offer_id': offerId, 'p_approve': approve}));

  @override
  Future<List<Coupon>> adminCoupons() => _run(() async =>
      (await _db.from('coupons').select('*, orders(count)').isFilter('owner_id', null).order('created_at', ascending: false))
          .map(Coupon.fromJson)
          .toList());

  @override
  Future<void> saveCoupon(Coupon c) => _act(() => c.id.isEmpty
      ? _db.from('coupons').insert(c.toJson())
      : _db.from('coupons').update(c.toJson()).eq('id', c.id));

  @override
  Future<void> deleteCoupon(String id) => _act(() => _db.from('coupons').delete().eq('id', id));

  @override
  Future<ReferralProgram> referralProgram() =>
      _run(() async => ReferralProgram.fromJson(await _db.from('referral_program').select().single()));

  @override
  Future<void> saveReferralProgram(ReferralProgram p) =>
      _act(() => _db.from('referral_program').update(p.toJson()).eq('id', true));

  @override
  Future<({int invited, int rewarded})> referralStats() => _run(() async {
        final rows = await _db.from('referrals').select('rewarded_at');
        return (invited: rows.length, rewarded: rows.where((r) => r['rewarded_at'] != null).length);
      });

  @override
  Future<MyReferral> myReferral() =>
      _run(() async => MyReferral.fromJson(Map<String, dynamic>.from(await _db.rpc('my_referral') as Map)));

  @override
  Future<String> redeemReferral(String code) => _act(() async {
        final r = await _db.rpc('redeem_referral', params: {'p_code': code.trim()});
        return (r as Map)['code'] as String;
      });

  @override
  Future<void> saveDeliveryOffer(String storeId, StoreDeliveryOffer? offer) => _act(() => offer == null
      ? _db.from('store_delivery_offers').delete().eq('store_id', storeId)
      : _db.from('store_delivery_offers').upsert({...offer.toJson(), 'store_id': storeId}));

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
  Future<void> updateCourier(Courier c) => _act(() async {
        if (c.isInvite) return;
        await _db.from('courier_profiles').update({
          'is_approved': c.isApproved,
          'is_suspended': c.isSuspended,
          'suspension_reason': c.suspensionReason,
          'documents_status': c.documentsStatus,
          'platform_pct': c.platformPct,
          'daily_wage': c.dailyWage,
          'vehicle_owner': c.vehicleOwner,
          'vehicle_type': c.vehicleType,
          'license_expiry': c.licenseExpiry?.toIso8601String().substring(0, 10),
          if (c.isSuspended) 'is_online': false,
        }).eq('user_id', c.id);
      });

  @override
  Future<void> saveArea(Area a) => _act(() async {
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
  Future<void> saveFee(DeliveryFee f) => _act(() => _db
      .from('delivery_fees')
      .update({'fee': f.fee, 'is_active': f.isActive, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', f.id));

  @override
  Future<void> saveSettings(PlatformSettings s) =>
      _act(() => _db.from('platform_settings').update(s.toJson()).eq('id', true));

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
      _act(() async {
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
      _act(() => _db.rpc('admin_record_settlement', params: {
            'p_party_type': partyType,
            'p_party_id': partyId,
            'p_from': _date(from),
            'p_to': _date(to),
            'p_amount': amount,
            'p_method': method,
            'p_notes': notes,
          }));

  @override
  Future<List<CourierCash>> courierCash(DateTime day) => _run(() async {
        final rows = await _db.rpc('admin_courier_cash', params: {'p_day': _date(day)}) as List;
        return rows.map((r) => CourierCash.fromJson(Map<String, dynamic>.from(r))).toList();
      });

  @override
  Future<void> giveCourierFloat(String courierId, double amount, {String? notes}) => _act(() => _db.rpc('admin_give_float',
      params: {'p_courier': courierId, 'p_amount': amount, 'p_notes': notes}));

  @override
  Future<void> receiveCourierCash(String courierId, DateTime day, double amount, {String method = 'cash', String? notes}) =>
      _act(() => _db.rpc('admin_receive_courier_cash', params: {
            'p_courier': courierId,
            'p_day': _date(day),
            'p_amount': amount,
            'p_method': method,
            'p_notes': notes,
          }));


  // ---------------- admin: phase 2 ----------------
  @override
  Future<List<StaffMember>> staff() => _run(() async {
        final rows = await _db.from('profiles').select('id, full_name, phone, permissions').eq('role', 'staff');
        final invites = await _db.from('staff_invites').select().eq('role', 'staff').isFilter('used_by', null);
        return [
          for (final r in rows)
            StaffMember(
                id: r['id'],
                name: r['full_name'] ?? '',
                phone: r['phone'] ?? '',
                permissions: ((r['permissions'] as List?) ?? const []).cast<String>()),
          for (final r in invites)
            StaffMember(
                id: r['phone'],
                name: r['full_name'] ?? '',
                phone: r['phone'],
                permissions: ((r['permissions'] as List?) ?? const []).cast<String>(),
                isInvite: true),
        ];
      });

  @override
  Future<void> setStaff({required String phone, required String name, required List<String> permissions}) =>
      _act(() => _db.rpc('admin_set_staff', params: {'p_phone': phone, 'p_full_name': name, 'p_permissions': permissions}));

  @override
  Future<void> removeStaff(String userId) => _act(() async {
        if (userId.startsWith('+')) {
          await _db.from('staff_invites').delete().eq('phone', userId);
        } else {
          await _db.rpc('admin_remove_staff', params: {'p_user_id': userId});
        }
      });

  @override
  Future<String> deleteStore(String storeId) =>
      _act(() async => (await _db.rpc('admin_delete_store', params: {'p_store_id': storeId})) as String);

  @override
  Future<PartyStatement> partyStatement(String partyType, String partyId, DateTime from, DateTime to) =>
      _run(() async => PartyStatement.fromJson(Map<String, dynamic>.from(await _db.rpc('admin_party_statement', params: {
            'p_party_type': partyType,
            'p_party_id': partyId,
            'p_from': _date(from),
            'p_to': _date(to),
          }))));

  @override
  Future<int> creditDailyWages(DateTime day) =>
      _act(() async => ((await _db.rpc('credit_daily_wages', params: {'p_day': _date(day)})) as num).toInt());

  // ---------------- store app ----------------
  static const _storeActive = ['pending_store', 'preparing', 'ready', 'awaiting_courier', 'on_hold'];

  Future<List<Order>> _withItems(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return [];
    final items = await _db.from('order_items').select().inFilter('order_id', [for (final r in rows) r['id']]);
    return [
      for (final r in rows)
        Order.fromJson({
          ...r,
          'total': r['products_total'] ?? r['total'],
          'order_items': items.where((i) => i['order_id'] == r['id']).toList(),
        })
    ];
  }

  @override
  Future<List<MyStore>> myStores() =>
      _run(() async => (await _db.from('my_stores').select().order('name')).map(MyStore.fromJson).toList());

  @override
  Future<List<Order>> storeOrders(String storeId, {bool history = false}) => _run(() async {
        var q = _db.from('store_orders').select().eq('store_id', storeId);
        q = history ? q.not('status', 'in', '(${_storeActive.join(',')})') : q.inFilter('status', _storeActive);
        final rows = await q.order('created_at', ascending: false).limit(history ? 100 : 50);
        return _withItems(rows);
      });

  @override
  Future<Order> storeOrder(String orderId) => _run(() async {
        final rows = await _db.from('store_orders').select().eq('id', orderId);
        if (rows.isEmpty) throw AppException('الطلب غير موجود');
        return (await _withItems(rows)).first;
      });

  @override
  Future<void> storeAccept(String orderId, int prepMinutes) =>
      _act(() => _db.rpc('store_accept_order', params: {'p_order_id': orderId, 'p_prep_minutes': prepMinutes}));

  @override
  Future<void> storeReject(String orderId, String reason) =>
      _act(() => _db.rpc('store_reject_order', params: {'p_order_id': orderId, 'p_reason': reason}));

  @override
  Future<void> storeMarkUnavailable(String orderId, List<String> itemIds,
          {List<({String itemId, String name})> addons = const []}) =>
      _act(() => _db.rpc('store_mark_unavailable', params: {
            'p_order_id': orderId,
            'p_item_ids': itemIds,
            if (addons.isNotEmpty) 'p_addons': [for (final a in addons) {'item_id': a.itemId, 'name': a.name}],
          }));

  @override
  Future<void> storeUpdatePrep(String orderId, int minutesFromNow) => _act(
      () => _db.rpc('store_update_prep_time', params: {'p_order_id': orderId, 'p_minutes_from_now': minutesFromNow}));

  @override
  Future<void> storeMarkReady(String orderId) => _act(() => _db.rpc('store_mark_ready', params: {'p_order_id': orderId}));

  @override
  Future<void> storeMarkCollected(String orderId) =>
      _act(() => _db.rpc('store_mark_collected', params: {'p_order_id': orderId}));

  @override
  Future<void> storeSetOpen(String storeId, bool open) =>
      _act(() => _db.rpc('store_set_open', params: {'p_store_id': storeId, 'p_open': open}));

  @override
  Future<DateTime?> storeSetStatus(String storeId, String status, {int? minutes}) => _act(() async {
        final r = await _db.rpc('store_set_status', params: {'p_store_id': storeId, 'p_status': status, 'p_minutes': minutes});
        final until = (r as Map?)?['until'] as String?;
        return until == null ? null : DateTime.parse(until).toLocal();
      });

  @override
  Future<List<StoreHours>> storeHours(String storeId) => _run(() async =>
      (await _db.from('store_hours').select().eq('store_id', storeId).order('weekday')).map(StoreHours.fromJson).toList());

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<DateTime>> storeHolidays(String storeId) => _run(() async => [
        for (final r in await _db.from('store_holidays').select('day').eq('store_id', storeId).order('day'))
          DateTime.parse(r['day'] as String),
      ]);

  @override
  Future<void> saveStoreHolidays(String storeId, List<DateTime> days) => _act(() =>
      _db.rpc('store_save_holidays', params: {'p_store_id': storeId, 'p_days': [for (final d in days) _day(d)]}));

  @override
  Future<SalesReport> storeSalesReport(String storeId, DateTime from, DateTime to) => _run(() async => SalesReport.fromJson(
      Map<String, dynamic>.from(await _db.rpc('store_sales_report',
          params: {'p_store_id': storeId, 'p_from': _day(from), 'p_to': _day(to)}) as Map)));

  @override
  Future<void> saveStoreHours(String storeId, bool enabled, List<StoreHours> hours) => _act(() => _db.rpc('store_save_hours',
      params: {'p_store_id': storeId, 'p_enabled': enabled, 'p_hours': [for (final h in hours) h.toJson()]}));

  @override
  Future<List<Product>> storeMenu(String storeId) => _run(() async => (await _db
          .from('products')
          .select('*, product_sizes(*), product_addons(addon_id)')
          .eq('store_id', storeId)
          .eq('approval_status', 'approved')
          .order('sort_order'))
      .map(Product.fromJson)
      .toList());

  @override
  Future<void> storeSetProductAvailable(String productId, bool available) => _act(() =>
      _db.rpc('store_set_product_available', params: {'p_product_id': productId, 'p_available': available}));

  @override
  Future<void> storeSetSizeAvailable(String sizeId, bool available) =>
      _act(() => _db.rpc('store_set_size_available', params: {'p_size_id': sizeId, 'p_available': available}));

  @override
  Future<void> storeSetAddonAvailable(String addonId, bool available) =>
      _act(() => _db.rpc('store_set_addon_available', params: {'p_addon_id': addonId, 'p_available': available}));

  @override
  Future<void> storeRequestCourier({
    required String storeId,
    required Place dropoff,
    required String recipientName,
    required String recipientPhone,
    required String description,
    required String feePayer,
    String? notes,
  }) =>
      _act(() => _db.rpc('create_store_courier_request', params: {
            'p_store_id': storeId,
            'p_dropoff': dropoff.toJson(),
            'p_recipient_name': recipientName,
            'p_recipient_phone': _e164(recipientPhone),
            'p_description': description,
            'p_fee_payer': feePayer,
            'p_notes': notes,
          }));

  @override
  Future<StoreAccount> storeAccount(String storeId) => _run(() async =>
      StoreAccount.fromJson(Map<String, dynamic>.from(await _db.rpc('store_account', params: {'p_store_id': storeId}))));

  // ---------------- captain app ----------------
  @override
  Future<CourierMe> courierMe() => _run(() async => CourierMe.fromJson(await _db.from('my_courier').select().single()));

  @override
  Future<void> courierSetOnline(bool online) => _act(() => _db.rpc('courier_set_online', params: {'p_online': online}));

  @override
  Future<void> courierUpdateLocation(double lat, double lng) =>
      _run(() => _db.rpc('courier_update_location', params: {'p_lat': lat, 'p_lng': lng}));

  @override
  Future<List<CourierTask>> courierTasks({bool history = false, DateTime? day}) => _run(() async {
        var q = _db.from('courier_tasks').select();
        q = history
            ? q.eq('assigned', true).inFilter('status', ['delivered', 'cancelled'])
            : q.not('status', 'in', '(delivered,cancelled,rejected)');
        if (history && day != null) {
          final from = DateTime(day.year, day.month, day.day);
          q = q
              .gte('created_at', from.toUtc().toIso8601String())
              .lt('created_at', from.add(const Duration(days: 1)).toUtc().toIso8601String());
        }
        final rows = await q.order('created_at', ascending: false).limit(history ? 100 : 20);
        final mine = [for (final r in rows) if (r['assigned'] == true) r['id']];
        final items = mine.isEmpty ? const <Map<String, dynamic>>[] : await _db.from('order_items').select().inFilter('order_id', mine);
        return [
          for (final r in rows)
            CourierTask.fromJson({...r, 'order_items': items.where((i) => i['order_id'] == r['id']).toList()})
        ];
      });

  @override
  Future<void> courierAccept(String offerId) => _act(() => _db.rpc('courier_accept_offer', params: {'p_offer_id': offerId}));

  @override
  Future<void> courierDecline(String offerId) =>
      _act(() => _db.rpc('courier_decline_offer', params: {'p_offer_id': offerId}));

  @override
  Future<void> courierPickup(String orderId) =>
      _act(() => _db.rpc('courier_confirm_pickup', params: {'p_order_id': orderId}));

  @override
  Future<void> courierDeliver(String orderId) =>
      _act(() => _db.rpc('courier_confirm_delivery', params: {'p_order_id': orderId}));

  @override
  Future<void> courierReportIssue(String orderId, String message) =>
      _run(() => _db.rpc('courier_report_issue', params: {'p_order_id': orderId, 'p_message': message}));

  @override
  Future<CourierToday> courierToday() =>
      _run(() async => CourierToday.fromJson(Map<String, dynamic>.from(await _db.rpc('courier_today'))));

  @override
  Future<CourierWallet> courierWallet() =>
      _run(() async => CourierWallet.fromJson(Map<String, dynamic>.from(await _db.rpc('courier_wallet'))));

  @override
  Future<CourierCash> courierMyCash() =>
      _run(() async => CourierCash.fromJson(Map<String, dynamic>.from(await _db.rpc('courier_my_cash'))));

  @override
  Future<CourierDocuments?> myCourierDocuments() => _run(() async {
        final r = await _db
            .from('courier_documents')
            .select()
            .eq('courier_id', _uid)
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        return r == null ? null : CourierDocuments.fromJson(r);
      });

  @override
  Future<String> uploadCourierDocument(String kind, Uint8List bytes, {String contentType = 'image/jpeg'}) =>
      _run(() async {
        final ext = switch (contentType) { 'image/png' => 'png', 'image/webp' => 'webp', _ => 'jpg' };
        final path = '$_uid/${DateTime.now().millisecondsSinceEpoch}-$kind.$ext';
        await _db.storage
            .from('courier-docs')
            .uploadBinary(path, bytes, fileOptions: sb.FileOptions(contentType: contentType, upsert: true));
        return path;
      });

  @override
  Future<void> submitCourierDocuments(
          {required String licenseFront,
          String? licenseBack,
          required String idCard,
          String? licenseNumber,
          required DateTime licenseExpiry,
          String? nationalId}) =>
      _act(() => _db.rpc('courier_submit_documents', params: {
            'p_license_front': licenseFront,
            'p_license_back': licenseBack,
            'p_id_card': idCard,
            'p_license_number': licenseNumber,
            'p_license_expiry': _day(licenseExpiry),
            'p_national_id': nationalId,
          }));

  @override
  Future<List<CourierDocuments>> courierDocumentRequests({bool pendingOnly = true}) => _run(() async {
        var q = _db.from('courier_documents').select();
        if (pendingOnly) q = q.eq('status', 'pending');
        final rows = await q.order('created_at', ascending: !pendingOnly).limit(200);
        final ids = {for (final r in rows) r['courier_id'] as String}.toList();
        final people = ids.isEmpty
            ? const <Map<String, dynamic>>[]
            : await _db.from('profiles').select('id, full_name, phone').inFilter('id', ids);
        final byId = {for (final p in people) p['id'] as String: p};
        return [
          for (final r in rows)
            CourierDocuments.fromJson(r,
                name: byId[r['courier_id']]?['full_name'] ?? '', phone: byId[r['courier_id']]?['phone'] ?? '')
        ];
      });

  @override
  Future<String> courierDocumentUrl(String path) =>
      _run(() => _db.storage.from('courier-docs').createSignedUrl(path, 3600));

  @override
  Future<void> reviewCourierDocuments(String id, {required bool approve, String? reason}) => _act(() =>
      _db.rpc('admin_review_courier_documents', params: {'p_id': id, 'p_approve': approve, 'p_reason': reason}));

  @override
  Future<int> deleteCourierDocuments(String courierId) => _run(() async {
        // the function checks the permission and that the captain is not active, so it goes first
        final n = await _db.rpc('admin_delete_courier_documents', params: {'p_courier': courierId}) as int;
        final bucket = _db.storage.from('courier-docs');
        for (var round = 0; round < 50; round++) {
          final files = await bucket.list(path: courierId);
          final paths = [for (final f in files) if (f.id != null) '$courierId/${f.name}'];
          if (paths.isEmpty) break;
          await bucket.remove(paths);
        }
        notifyListeners();
        return n;
      });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _authSub?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }
}

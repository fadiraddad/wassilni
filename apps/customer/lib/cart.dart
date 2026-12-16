import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// One cart per store, saved on the phone so it survives closing the app.
class Carts extends ChangeNotifier {
  Carts._(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'wassilni_carts_v1';

  /// storeId → lines
  final Map<String, List<CartLine>> _carts = {};
  final Map<String, String> _storeNames = {};

  static Future<Carts> load() async {
    final c = Carts._(await SharedPreferences.getInstance());
    c._restore();
    return c;
  }

  void _restore() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      for (final e in data.entries) {
        final m = e.value as Map<String, dynamic>;
        _storeNames[e.key] = m['store_name'] ?? '';
        _carts[e.key] = [
          for (final l in (m['lines'] as List))
            CartLine(
              Product(
                id: l['id'],
                storeId: e.key,
                name: l['name'],
                price: (l['price'] as num).toDouble(),
                discountPct: (l['discount'] as num?)?.toDouble() ?? 0,
              ),
              l['qty'],
              notes: l['notes'],
            ),
        ];
      }
    } catch (_) {
      _prefs.remove(_key);
    }
  }

  void _save() {
    _prefs.setString(
      _key,
      jsonEncode({
        for (final e in _carts.entries)
          e.key: {
            'store_name': _storeNames[e.key],
            'lines': [
              for (final l in e.value)
                {
                  'id': l.product.id,
                  'name': l.product.name,
                  'price': l.product.price,
                  'discount': l.product.discountPct,
                  'qty': l.quantity,
                  'notes': l.notes,
                }
            ],
          }
      }),
    );
    notifyListeners();
  }

  List<String> get storeIds => _carts.keys.where((k) => _carts[k]!.isNotEmpty).toList();
  String storeName(String storeId) => _storeNames[storeId] ?? '';
  List<CartLine> lines(String storeId) => _carts[storeId] ?? const [];
  int count(String storeId) => lines(storeId).fold(0, (a, l) => a + l.quantity);
  int get totalCount => storeIds.fold(0, (a, s) => a + count(s));
  int qtyOf(String storeId, String productId) =>
      lines(storeId).where((l) => l.product.id == productId).fold(0, (a, l) => a + l.quantity);

  double subtotal(String storeId) => lines(storeId).fold(0.0, (a, l) => a + l.product.price * l.quantity);
  double discount(String storeId) =>
      lines(storeId).fold(0.0, (a, l) => a + l.product.price * l.quantity * l.product.discountPct / 100);

  void add(Store store, Product p) {
    _storeNames[store.id] = store.name;
    final list = _carts.putIfAbsent(store.id, () => []);
    final i = list.indexWhere((l) => l.product.id == p.id);
    if (i >= 0) {
      list[i].quantity++;
    } else {
      list.add(CartLine(p, 1));
    }
    _save();
  }

  void setQty(String storeId, String productId, int qty) {
    final list = _carts[storeId];
    if (list == null) return;
    if (qty <= 0) {
      list.removeWhere((l) => l.product.id == productId);
    } else {
      for (final l in list) {
        if (l.product.id == productId) l.quantity = qty;
      }
    }
    _save();
  }

  void setNotes(String storeId, String productId, String? notes) {
    for (final l in lines(storeId)) {
      if (l.product.id == productId) l.notes = notes;
    }
    _save();
  }

  void clear(String storeId) {
    _carts.remove(storeId);
    _save();
  }

  /// Compares the saved cart with the store's current menu. Returns messages
  /// for the customer (price changed / not available) and updates the cart.
  List<String> refresh(String storeId, List<Product> current) {
    final msgs = <String>[];
    final list = _carts[storeId];
    if (list == null) return msgs;
    for (final l in List.of(list)) {
      final p = current.where((x) => x.id == l.product.id).firstOrNull;
      if (p == null) {
        msgs.add('«${l.product.name}» لم يعد موجودًا وتم حذفه من السلة');
        list.remove(l);
      } else if (!p.isAvailable) {
        msgs.add('«${p.name}» غير متوفر حاليًا');
      } else if (p.finalPrice != l.product.finalPrice) {
        msgs.add('تغيّر سعر «${p.name}» من ${L.money(l.product.finalPrice)} إلى ${L.money(p.finalPrice)}');
      }
      if (p != null) {
        final i = list.indexOf(l);
        if (i >= 0) list[i] = CartLine(p, l.quantity, notes: l.notes);
      }
    }
    _save();
    return msgs;
  }
}

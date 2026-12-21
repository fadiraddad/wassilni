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
              size: l['size'] == null
                  ? null
                  : ProductSize(id: l['size_id'] ?? '', code: l['size'], price: (l['size_price'] as num).toDouble()),
              addons: [
                for (final a in (l['addons'] as List? ?? const []))
                  StoreAddon(id: a['id'], storeId: e.key, name: a['name'], price: (a['price'] as num).toDouble())
              ],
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
                  if (l.size != null) ...{'size': l.size!.code, 'size_id': l.size!.id, 'size_price': l.size!.price},
                  'addons': [
                    for (final a in l.addons) {'id': a.id, 'name': a.name, 'price': a.price}
                  ],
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

  double subtotal(String storeId) => lines(storeId).fold(0.0, (a, l) => a + l.unitPrice * l.quantity);
  double discount(String storeId) => lines(storeId).fold(0.0, (a, l) => a + l.discountPerUnit * l.quantity);

  /// Adds [qty] of a product with its chosen size and add-ons. The same
  /// choice again just raises the quantity of that line.
  void add(Store store, Product p, {ProductSize? size, List<StoreAddon> addons = const [], int qty = 1}) {
    _storeNames[store.id] = store.name;
    final list = _carts.putIfAbsent(store.id, () => []);
    final line = CartLine(p, qty, size: size, addons: addons);
    final i = list.indexWhere((l) => l.key == line.key);
    if (i >= 0) {
      list[i].quantity += qty;
    } else {
      list.add(line);
    }
    _save();
  }

  /// [key] is a [CartLine.key] (or a product id for products without options).
  void setQty(String storeId, String key, int qty) {
    final list = _carts[storeId];
    if (list == null) return;
    if (qty <= 0) {
      list.removeWhere((l) => l.key == key || l.key == '$key|');
    } else {
      for (final l in list) {
        if (l.key == key || l.key == '$key|') l.quantity = qty;
      }
    }
    _save();
  }

  void setNotes(String storeId, String key, String? notes) {
    for (final l in lines(storeId)) {
      if (l.key == key) l.notes = notes;
    }
    _save();
  }

  void clear(String storeId) {
    _carts.remove(storeId);
    _save();
  }

  /// Compares the saved cart with the store's current menu. Returns messages
  /// for the customer (price changed / not available) and updates the cart.
  List<String> refresh(String storeId, List<Product> current, [List<StoreAddon> addons = const []]) {
    final msgs = <String>[];
    final list = _carts[storeId];
    if (list == null) return msgs;
    for (final l in List.of(list)) {
      final p = current.where((x) => x.id == l.product.id).firstOrNull;
      if (p == null) {
        msgs.add(tr('«{0}» لم يعد موجودًا وتم حذفه من السلة', [l.product.name]));
        list.remove(l);
        continue;
      }
      if (!p.isAvailable) msgs.add(tr('«{0}» غير متوفر حاليًا', [p.name]));
      ProductSize? size;
      if (p.hasSizes) {
        size = p.sizes.where((z) => z.code == l.size?.code).firstOrNull;
        if (size == null) {
          msgs.add(tr('اختر حجم «{0}» من جديد', [p.name]));
          list.remove(l);
          continue;
        }
        if (!size.isAvailable) msgs.add(tr('حجم {0} من «{1}» غير متوفر حاليًا', [L.sizeLabel(size.code), p.name]));
      }
      final kept = <StoreAddon>[];
      for (final a in l.addons) {
        final cur = addons.where((x) => x.id == a.id && p.addonIds.contains(x.id)).firstOrNull;
        if (cur == null || !cur.isAvailable) {
          msgs.add(tr('الإضافة «{0}» غير متوفرة حاليًا وانشالت من «{1}»', [a.name, p.name]));
        } else {
          kept.add(cur);
        }
      }
      final fresh = CartLine(p, l.quantity, notes: l.notes, size: size, addons: addons.isEmpty ? l.addons : kept);
      if (fresh.unitFinal != l.unitFinal) {
        msgs.add(tr('تغيّر سعر «{0}» من {1} إلى {2}', [fresh.title, L.money(l.unitFinal), L.money(fresh.unitFinal)]));
      }
      final i = list.indexOf(l);
      if (i >= 0) list[i] = fresh;
    }
    _save();
    return msgs;
  }
}

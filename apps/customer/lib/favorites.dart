import 'package:flutter/foundation.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Favourite stores, kept on this phone.
class Favorites extends ChangeNotifier {
  Favorites._(this._ids);
  final Set<String> _ids;
  static const _key = 'favorite_stores';

  static Future<Favorites> load() async => Favorites._({...await DeviceLists.get(_key)});

  bool has(String storeId) => _ids.contains(storeId);
  Set<String> get ids => Set.unmodifiable(_ids);

  void toggle(String storeId) {
    _ids.contains(storeId) ? _ids.remove(storeId) : _ids.add(storeId);
    DeviceLists.set(_key, _ids.toList());
    notifyListeners();
  }
}

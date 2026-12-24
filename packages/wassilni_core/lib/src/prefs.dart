import 'package:shared_preferences/shared_preferences.dart';

/// Small on-device switches (sound muted, hide earnings, ...).
class DevicePrefs {
  static Future<bool> getBool(String key, {bool fallback = false}) async {
    try {
      return (await SharedPreferences.getInstance()).getBool(key) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  static Future<void> setBool(String key, bool value) async {
    try {
      await (await SharedPreferences.getInstance()).setBool(key, value);
    } catch (_) {}
  }
}

/// Small lists kept on the device (favourite stores, ...).
class DeviceLists {
  /// [fresh]: read what another part of the app (like a background print) saved meanwhile.
  static Future<List<String>> get(String key, {bool fresh = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (fresh) await p.reload();
      return p.getStringList(key) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> set(String key, List<String> value) async {
    try {
      await (await SharedPreferences.getInstance()).setStringList(key, value);
    } catch (_) {}
  }
}

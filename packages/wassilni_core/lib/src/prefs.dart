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
  static Future<List<String>> get(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(key) ?? const [];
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

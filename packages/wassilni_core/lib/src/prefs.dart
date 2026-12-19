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

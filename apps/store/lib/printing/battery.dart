import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android's battery saver for this app (see MainActivity.kt).
class BatterySaver {
  static const _ch = MethodChannel('wassilni/battery');
  static bool get applies => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// true when the phone lets the app wake up in the background.
  static Future<bool> unrestricted() async {
    if (!applies) return true;
    try {
      return await _ch.invokeMethod<bool>('isUnrestricted') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openSettings() async {
    if (!applies) return;
    try {
      await _ch.invokeMethod('openSettings');
    } catch (_) {}
  }
}

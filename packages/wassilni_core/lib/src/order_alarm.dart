import 'dart:async';

import 'order_alarm_native.dart' if (dart.library.js_interop) 'order_alarm_web.dart' as impl;
import 'theme.dart';

/// The store's new-order alarm: a chime + the spoken phrase
/// «هناك طلبية من وصّللي», repeated until the order is handled.
///
/// Phones and browsers block sound until the user touches the screen once,
/// so the app calls [unlock] from a tap (the "تفعيل صوت التنبيه" banner).
class OrderAlarm {
  OrderAlarm._();
  static final instance = OrderAlarm._();

  static String get phrase => 'هناك طلبية من ${Brand.name}';

  bool _unlocked = false;
  bool get unlocked => _unlocked;
  Timer? _loop;
  bool get ringing => _loop != null;

  /// Must be called from a user tap.
  Future<void> unlock() async {
    await impl.unlock();
    _unlocked = true;
  }

  /// Plays the alert once (used by the "test sound" button too).
  Future<void> playOnce() => impl.play(phrase);

  /// Repeats every few seconds until [stop].
  void start() {
    if (_loop != null) return;
    playOnce();
    _loop = Timer.periodic(const Duration(seconds: 7), (_) => playOnce());
  }

  void stop() {
    _loop?.cancel();
    _loop = null;
    impl.stop();
  }
}

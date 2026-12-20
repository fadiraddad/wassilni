import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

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

  static String get phrase => 'هناك طلب من ${Brand.name} قيد الانتظار';

  /// Volume of the new-order alarm, 0..1 (kept on the device).
  double volume = 1;
  Future<void> loadVolume() async {
    try {
      volume = (await SharedPreferences.getInstance()).getDouble('order_alarm_volume') ?? 1;
    } catch (_) {}
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0, 1);
    try {
      await (await SharedPreferences.getInstance()).setDouble('order_alarm_volume', volume);
    } catch (_) {}
  }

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
  Future<void> playOnce() => impl.play(phrase, volume, recorded: true);

  /// Plays the chime + another phrase once.
  Future<void> playPhrase(String text) => impl.play(text, volume);

  /// The captain's new-task sound: bell + the recorded «في مهمة توصيل جديدة».
  static const captainPhrase = 'في مهمة توصيل جديدة';
  Future<void> playCaptainOffer() => impl.play(captainPhrase, volume, recorded: true, file: 'dispatch.mp3');

  /// Repeats every few seconds until [stop].
  void start() {
    if (_loop != null) return;
    playOnce();
    _loop = Timer.periodic(const Duration(seconds: 5), (_) => playOnce());
  }

  void stop() {
    _loop?.cancel();
    _loop = null;
    impl.stop();
  }
}

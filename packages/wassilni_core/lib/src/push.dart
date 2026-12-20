import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'backend.dart';

/// Firebase settings, passed when building (see the «Connect real backend»
/// workflow and config/firebase.json). Empty values = push notifications off.
class PushConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static bool get enabled => apiKey.isNotEmpty && projectId.isNotEmpty && senderId.isNotEmpty && appId.isNotEmpty;
}

/// Push notifications: after sign-in the phone's push address is saved on the
/// server, so alerts (like the store's new-order sound) arrive even when the app
/// is closed. Android only for now; the iPhone needs an Apple key first.
class Push {
  static bool _started = false;

  static Future<void> start(Backend backend) async {
    if (_started || kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (!PushConfig.enabled || backend.isDemo) return;
    _started = true;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: PushConfig.apiKey,
          appId: PushConfig.appId,
          messagingSenderId: PushConfig.senderId,
          projectId: PushConfig.projectId,
        ),
      );
    } catch (e) {
      debugPrint('push off: $e');
      return;
    }
    final fm = FirebaseMessaging.instance;
    String? savedFor;
    Future<void> sync() async {
      final user = backend.currentUser;
      if (user == null) {
        savedFor = null;
        return;
      }
      if (user.id == savedFor) return;
      savedFor = user.id;
      try {
        await fm.requestPermission();
        final token = await fm.getToken();
        if (token != null) await backend.saveDeviceToken(token);
      } catch (e) {
        savedFor = null;
        debugPrint('push token not saved: $e');
      }
    }

    backend.addListener(sync);
    unawaited(sync());
    fm.onTokenRefresh.listen((t) {
      if (backend.currentUser != null) unawaited(backend.saveDeviceToken(t));
    });
  }
}

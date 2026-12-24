import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../config.dart';
import 'printer.dart';

/// A push arrived while the store app is closed or in the background (Android).
/// A new order → read it with the saved sign-in and print it, once.
/// Runs in its own short-lived part of the app, so nothing here touches the screens.
@pragma('vm:entry-point')
Future<void> storeBackgroundMessage(RemoteMessage m) async {
  if (m.data['type'] != 'new_order' || isDemoMode) return;
  final orderId = m.data['order_id'];
  if (orderId is! String || orderId.isEmpty) return;
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final s = await PrinterSettings.load(fresh: true);
    if (!s.printsInBackground) return;
    if (Firebase.apps.isEmpty && PushConfig.enabled) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: PushConfig.apiKey,
          appId: PushConfig.appId,
          messagingSenderId: PushConfig.senderId,
          projectId: PushConfig.projectId,
        ),
      );
    }
    final b = await SupabaseBackend.connectForBackground(url: supabaseUrl, anonKey: supabaseAnonKey);
    if (b.currentUser?.role != UserRole.storeOwner) return;
    final o = await b.storeOrder(orderId);
    if (o.status != 'pending_store' || o.items.isEmpty) return;
    if (!await PrintedOrders.claim(o.id)) return;
    try {
      await printReceipt(o, s);
    } catch (e) {
      await PrintedOrders.release(o.id); // the app prints it when it opens
      debugPrint('background print failed: $e');
    }
  } catch (e) {
    debugPrint('background print skipped: $e');
  }
}

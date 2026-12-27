import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'config.dart';
import 'printing/background_print.dart';
import 'screens/store_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppTheme.load();
  await OrderAlarm.instance.loadVolume();
  // a new order's push prints the receipt even while the app is closed (Android)
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android && !isDemoMode && PushConfig.enabled) {
    FirebaseMessaging.onBackgroundMessage(storeBackgroundMessage);
  }
  final Backend backend = isDemoMode
      ? DemoBackend(role: UserRole.storeOwner)
      : await SupabaseBackend.connect(url: supabaseUrl, anonKey: supabaseAnonKey);
  unawaited(Push.start(backend));
  runApp(StoreApp(backend: backend));
}

class StoreApp extends StatelessWidget {
  const StoreApp({super.key, required this.backend});
  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return BackendScope(
      backend: backend,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: AppTheme.mode,
        builder: (context, mode, _) => MaterialApp(
        scaffoldMessengerKey: Push.messenger,
        title: '${Brand.name} — المتاجر',
        debugShowCheckedModeBanner: false,
        theme: wassilniTheme(),
        darkTheme: wassilniDarkTheme(),
        themeMode: mode,
        locale: wassilniLocale,
        supportedLocales: const [wassilniLocale],
        localizationsDelegates: wassilniLocalizations,
        // «حدّث التطبيق», above every page, but never while an order needs the store
        builder: (context, page) =>
            phoneFrame(context, UpdateGate(app: UpdateApp.store, busy: _hasOpenOrders, child: page!)),
        home: const _Gate(),
        ),
      ),
    );
  }
}

/// Orders the store still has to handle. A scheduled order whose time hasn't come doesn't count.
Future<bool> _hasOpenOrders(Backend b) async {
  if (b.currentUser?.role != UserRole.storeOwner) return false;
  for (final s in await b.myStores()) {
    final orders = await b.storeOrders(s.id);
    if (orders.any((o) => !o.waitsForSchedule)) return true;
  }
  return false;
}

class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final user = BackendScope.of(context).currentUser;
    final Widget page;
    if (user == null) {
      page = const PhoneLoginScreen(
          title: '${Brand.name} للمتاجر', subtitle: 'استقبل طلباتك وجهّزها', icon: Icons.storefront, demoPhone: '0590000011');
    } else if (user.role != UserRole.storeOwner) {
      page = const WrongAccountScreen(message: 'هذا التطبيق لأصحاب المتاجر. رقمك غير مرتبط بمتجر، تواصل مع الإدارة.');
    } else {
      page = const StoreHome();
    }
    return DemoBanner(child: page);
  }
}

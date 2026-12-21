import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'config.dart';
import 'screens/store_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await OrderAlarm.instance.loadVolume();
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
      child: MaterialApp(
        scaffoldMessengerKey: Push.messenger,
        title: '${Brand.name} — المتاجر',
        debugShowCheckedModeBanner: false,
        theme: wassilniTheme(),
        locale: wassilniLocale,
        supportedLocales: const [wassilniLocale],
        localizationsDelegates: wassilniLocalizations,
        builder: phoneFrame,
        home: const _Gate(),
      ),
    );
  }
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

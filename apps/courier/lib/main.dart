import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'config.dart';
import 'screens/courier_home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppTheme.load();
  final Backend backend = isDemoMode
      ? DemoBackend(role: UserRole.courier)
      : await SupabaseBackend.connect(url: supabaseUrl, anonKey: supabaseAnonKey);
  unawaited(Push.start(backend));
  runApp(CourierApp(backend: backend));
}

class CourierApp extends StatelessWidget {
  const CourierApp({super.key, required this.backend});
  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return BackendScope(
      backend: backend,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: AppTheme.mode,
        builder: (context, mode, _) => MaterialApp(
        scaffoldMessengerKey: Push.messenger,
        title: '${Brand.name} — الكباتن',
        debugShowCheckedModeBanner: false,
        theme: wassilniTheme(),
        darkTheme: wassilniDarkTheme(),
        themeMode: mode,
        locale: wassilniLocale,
        supportedLocales: const [wassilniLocale],
        localizationsDelegates: wassilniLocalizations,
        // «حدّث التطبيق», above every page, but never during an offer or a delivery
        builder: (context, page) =>
            phoneFrame(context, UpdateGate(app: UpdateApp.courier, busy: _hasTasks, child: page!)),
        home: const _Gate(),
        ),
      ),
    );
  }
}

Future<bool> _hasTasks(Backend b) async =>
    b.currentUser?.role == UserRole.courier && (await b.courierTasks()).isNotEmpty;

class _Gate extends StatelessWidget {
  const _Gate();
  @override
  Widget build(BuildContext context) {
    final user = BackendScope.of(context).currentUser;
    final Widget page;
    if (user == null) {
      page = const PhoneLoginScreen(
          title: 'كابتن ${Brand.name}', subtitle: 'وصّل الطلبات واربح', icon: Icons.delivery_dining, demoPhone: '0590000021');
    } else if (user.role != UserRole.courier) {
      page = const WrongAccountScreen(message: 'هذا التطبيق للكباتن. رقمك غير مسجل ككابتن، تواصل مع الإدارة.');
    } else {
      page = const CourierHome();
    }
    return DemoBanner(child: page);
  }
}

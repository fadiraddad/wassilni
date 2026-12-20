import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'cart.dart';
import 'favorites.dart';
import 'config.dart';
import 'screens/home_shell.dart';
import 'screens/welcome_screen.dart';

late Carts carts;
late Favorites favorites;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  carts = await Carts.load();
  favorites = await Favorites.load();
  final Backend backend = isDemoMode
      ? DemoBackend(role: UserRole.customer)
      : await SupabaseBackend.connect(url: supabaseUrl, anonKey: supabaseAnonKey);
  unawaited(Push.start(backend));
  runApp(CustomerApp(backend: backend));
}

class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key, required this.backend});
  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return BackendScope(
      backend: backend,
      child: MaterialApp(
        title: Brand.name,
        debugShowCheckedModeBanner: false,
        theme: wassilniTheme(),
        locale: wassilniLocale,
        supportedLocales: const [wassilniLocale],
        localizationsDelegates: wassilniLocalizations,
        builder: (context, child) {
          // On wide screens (web preview) keep the phone layout centred.
          final w = MediaQuery.sizeOf(context).width;
          if (w <= 520) return child!;
          return ColoredBox(
            color: Brand.black,
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: SizedBox(
                  width: 420,
                  child: MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(420, MediaQuery.sizeOf(context).height)), child: child!),
                ),
              ),
            ),
          );
        },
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
    return DemoBanner(child: user == null ? const WelcomeScreen() : const HomeShell());
  }
}

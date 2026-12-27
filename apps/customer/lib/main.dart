import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'cart.dart';
import 'favorites.dart';
import 'config.dart';
import 'screens/home_shell.dart';
import 'screens/onboarding.dart';
import 'screens/splash.dart';

late Carts carts;
late Favorites favorites;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  carts = await Carts.load();
  favorites = await Favorites.load();
  await Onboarding.load();
  await AppLang.load();
  await AppTheme.load();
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
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder: (context, mode, _) => ValueListenableBuilder<String>(
      valueListenable: AppLang.current,
      builder: (context, lang, _) => BackendScope(
        key: ValueKey(lang),
        backend: backend,
        child: MaterialApp(
          scaffoldMessengerKey: Push.messenger,
          title: Brand.name,
          debugShowCheckedModeBanner: false,
          theme: wassilniTheme(),
          darkTheme: wassilniDarkTheme(),
          themeMode: mode,
          locale: AppLang.locale,
          supportedLocales: const [Locale('ar'), Locale('he'), Locale('en')],
          localizationsDelegates: wassilniLocalizations,
          builder: (context, page) {
            // «حدّث التطبيق», above every page
            final child = UpdateGate(app: UpdateApp.customer, child: page!);
            // On wide screens (web preview) keep the phone layout centred.
            final w = MediaQuery.sizeOf(context).width;
            if (w <= 520) return child;
            return ColoredBox(
              color: Brand.black,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: SizedBox(
                    width: 420,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: Size(420, MediaQuery.sizeOf(context).height)),
                      child: child,
                    ),
                  ),
                ),
              ),
            );
          },
          home: const SplashIntro(child: _Gate()),
        ),
      ),
      ),
    );
  }
}

class _Gate extends StatefulWidget {
  const _Gate();
  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  @override
  void initState() {
    super.initState();
    final b = BackendScope.read(context);
    // Demo link with ?auto=1 skips the first-launch screens and signs in.
    if (b.isDemo && Uri.base.queryParameters['auto'] == '1') {
      Onboarding.seenIntro.value = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => b.verifyOtp('0590000002', DemoBackend.demoOtp, fullName: tr('أحمد')),
      );
    }
  }

  String? _languageSent; // «user|lang» last saved on the account

  /// Notifications are written in the language saved on the account.
  void _syncLanguage(Backend b, String? userId) {
    if (userId == null || b.isDemo) return;
    final key = '$userId|${AppLang.current.value}';
    if (key == _languageSent) return;
    _languageSent = key;
    unawaited(b.setMyLanguage(AppLang.current.value).catchError((_) => _languageSent = null));
  }

  @override
  Widget build(BuildContext context) {
    final user = BackendScope.of(context).currentUser;
    _syncLanguage(BackendScope.read(context), user?.id);
    return DemoBanner(
      child: ListenableBuilder(
        listenable: Listenable.merge([Onboarding.seenIntro, Onboarding.guest]),
        builder: (context, _) {
          if (user != null || (Onboarding.seenIntro.value && Onboarding.guest.value)) return const HomeShell();
          if (!Onboarding.seenIntro.value) return const OnboardingFlow();
          return const LoginFlow();
        },
      ),
    );
  }
}

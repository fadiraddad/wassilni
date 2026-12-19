import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'config.dart';
import 'login_page.dart';
import 'shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Backend backend = isDemoMode
      // demo: add ?staff=1 to the address to try the dashboard as an employee
      ? DemoBackend(role: Uri.base.queryParameters['staff'] == '1' ? UserRole.staff : UserRole.admin)
      : await SupabaseBackend.connect(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(AdminApp(backend: backend));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.backend});
  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return BackendScope(
      backend: backend,
      child: MaterialApp(
        title: '${Brand.name} — لوحة الإدارة',
        debugShowCheckedModeBanner: false,
        theme: wassilniTheme(),
        locale: wassilniLocale,
        supportedLocales: const [wassilniLocale],
        localizationsDelegates: wassilniLocalizations,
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
    if (user == null) return const LoginPage();
    if (!user.isAdminTeam) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('هذا الحساب ليس حساب إدارة', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => context.backend.signOut(), child: const Text('تسجيل الخروج')),
          ]),
        ),
      );
    }
    return const DemoBanner(child: AdminShell());
  }
}

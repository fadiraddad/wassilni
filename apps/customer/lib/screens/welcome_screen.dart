import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _login = false;

  @override
  void initState() {
    super.initState();
    final b = BackendScope.read(context);
    if (b.isDemo && Uri.base.queryParameters['auto'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => b.verifyOtp('0590000002', DemoBackend.demoOtp, fullName: 'أحمد'));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_login) return LoginScreen(onBack: () => setState(() => _login = false));
    return Scaffold(
      backgroundColor: Brand.orange,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(flex: 2),
            Container(
              width: 110,
              height: 110,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32)),
              child: const Icon(Icons.delivery_dining, size: 72, color: Brand.orange),
            ),
            const SizedBox(height: 24),
            const Text(Brand.name,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 46, fontWeight: FontWeight.w900, color: Colors.white)),
            const Text(Brand.slogan,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.w600)),
            const Spacer(flex: 3),
            const Text('مطاعم · مشروبات وحلويات · بقالة · طرود',
                textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.black, minimumSize: const Size.fromHeight(54)),
              onPressed: () => setState(() => _login = true),
              child: const Text('ابدأ الآن', style: TextStyle(fontSize: 17)),
            ),
          ]),
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onBack});
  final VoidCallback onBack;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    final b = context.backend;
    await runAction(context, () async {
      if (!_sent) {
        await b.sendOtp(_phone.text);
        setState(() => _sent = true);
      } else {
        await b.verifyOtp(_phone.text, _code.text, fullName: _name.text);
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final demo = BackendScope.of(context).isDemo;
    return Scaffold(
      appBar: AppBar(leading: BackButton(onPressed: widget.onBack)),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        const Text('أهلًا فيك 👋', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const Text('سجّل دخولك برقم هاتفك، وبنبعتلك رمز تحقق برسالة', style: TextStyle(color: Brand.grey)),
        const SizedBox(height: 24),
        TextField(controller: _name, enabled: !_sent, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          enabled: !_sent,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رقم الهاتف', hintText: '05X XXX XXXX'),
        ),
        if (_sent) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رمز التحقق'),
            onSubmitted: (_) => _go(),
          ),
          TextButton(onPressed: () => setState(() => _sent = false), child: const Text('تغيير الرقم')),
        ],
        const SizedBox(height: 20),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : _go,
          child: Text(_sent ? 'تأكيد' : 'أرسل الرمز'),
        ),
        if (demo) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(12)),
            child: const Text('نسخة تجريبية: اكتب أي رقم، والرمز هو 123456'),
          ),
        ],
      ]),
    );
  }
}

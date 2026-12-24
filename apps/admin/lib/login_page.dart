import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final b = BackendScope.read(context);
    if (b.isDemo) {
      _phone.text = '0590000001';
      // ?auto=1 skips the login screen in the demo (used for previews)
      if (Uri.base.queryParameters['auto'] == '1') {
        WidgetsBinding.instance.addPostFrameCallback((_) => b.verifyOtp(_phone.text, DemoBackend.demoOtp));
      }
    }
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    final b = context.backend;
    await runAction(context, () async {
      if (!_sent) {
        await b.sendOtp(_phone.text);
        setState(() => _sent = true);
      } else {
        await b.verifyOtp(_phone.text, _code.text);
      }
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final demo = BackendScope.of(context).isDemo;
    return Scaffold(
      backgroundColor: Brand.black,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: Image(image: AssetImage('assets/logo.png'), width: 220, color: Brand.orange, semanticLabel: Brand.name)),
                  const SizedBox(height: 12),
                  const Text('لوحة تحكم الإدارة', textAlign: TextAlign.center, style: TextStyle(color: Brand.grey)),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _phone,
                    enabled: !_sent,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف', prefixIcon: Icon(Icons.phone_outlined)),
                  ),
                  if (_sent) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _code,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(labelText: 'رمز التحقق', prefixIcon: Icon(Icons.lock_outline)),
                      onSubmitted: (_) => _go(),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _go,
                    child: Text(_sent ? 'دخول' : 'أرسل رمز التحقق'),
                  ),
                  if (demo) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(12)),
                      child: const Text('نسخة تجريبية: اضغط «أرسل رمز التحقق» ثم اكتب الرمز 123456',
                          style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

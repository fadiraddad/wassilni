import 'dart:async';

import 'package:flutter/material.dart';
import 'i18n.dart';
import 'package:url_launcher/url_launcher.dart';

import 'demo_backend.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Shared building blocks for the store and captain apps.

/// Keeps a phone-sized layout centred on wide screens (web preview).
Widget phoneFrame(BuildContext context, Widget? child) {
  final w = MediaQuery.sizeOf(context).width;
  if (w <= 520) return child!;
  return ColoredBox(
    color: Brand.black,
    child: Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          width: 420,
          child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: Size(420, MediaQuery.sizeOf(context).height)), child: child!),
        ),
      ),
    ),
  );
}

/// Phone + SMS code login, used by the store and captain apps.
class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen(
      {super.key, required this.title, required this.subtitle, required this.icon, required this.demoPhone});
  final String title;
  final String subtitle;
  final IconData icon;
  final String demoPhone;
  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final b = BackendScope.read(context);
    if (b.isDemo) _phone.text = widget.demoPhone;
    if (b.isDemo && Uri.base.queryParameters['auto'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => b.verifyOtp(widget.demoPhone, DemoBackend.demoOtp));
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
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(28), children: [
          const SizedBox(height: 40),
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(28)),
              child: Icon(widget.icon, size: 56, color: Colors.white),
            ),
          ),
          const SizedBox(height: 18),
          Text(widget.title,
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
          Text(widget.subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 36),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('سجّل دخولك برقم الهاتف المسجّل لدى الإدارة'), style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: _phone,
                  enabled: !_sent,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: tr('رقم الهاتف'), hintText: '05X XXX XXXX'),
                ),
                if (_sent) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _code,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: tr('رمز التحقق')),
                    onSubmitted: (_) => _go(),
                  ),
                  TextButton(onPressed: () => setState(() => _sent = false), child: Text(tr('تغيير الرقم'))),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _busy ? null : _go,
                  child: Text(_sent ? tr('دخول') : tr('أرسل الرمز')),
                ),
                if (demo) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(10)),
                    child: Text(tr('نسخة تجريبية: الرمز هو 123456')),
                  ),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Shown when someone signs in with an account of another type.
class WrongAccountScreen extends StatelessWidget {
  const WrongAccountScreen({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_outline, size: 48, color: Brand.grey),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: () => context.backend.signOut(), child: Text(tr('تسجيل الخروج'))),
            ]),
          ),
        ),
      );
}

/// Rebuilds every second (countdowns, "since X seconds").
class Ticking extends StatefulWidget {
  const Ticking({super.key, required this.builder, this.every = const Duration(seconds: 1)});
  final WidgetBuilder builder;
  final Duration every;
  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> {
  late final Timer _t = Timer.periodic(widget.every, (_) => setState(() {}));
  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

// ---------------- outside links (open in the phone's apps) ----------------
String _digits(String phone) => phone.replaceAll(RegExp(r'[^\d]'), '');

Future<void> callPhone(String phone) => launchUrl(Uri.parse('tel:$phone'));
Future<void> openWhatsApp(String phone, [String text = '']) => launchUrl(
    Uri.parse('https://wa.me/${_digits(phone)}${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}'),
    mode: LaunchMode.externalApplication);
Future<void> openDirections(double lat, double lng) => launchUrl(
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'),
    mode: LaunchMode.externalApplication);

/// Call + WhatsApp buttons for a phone number.
class ContactButtons extends StatelessWidget {
  const ContactButtons({super.key, required this.phone, this.whatsappText = ''});
  final String phone;
  final String whatsappText;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton.filledTonal(tooltip: tr('اتصال'), icon: const Icon(Icons.call), onPressed: () => callPhone(phone)),
        const SizedBox(width: 6),
        IconButton.filledTonal(
          tooltip: tr('واتساب'),
          style: IconButton.styleFrom(
              backgroundColor: context.tint(const Color(0xFFDDF7E5)),
              foregroundColor: context.isDark ? const Color(0xFF6FD69A) : const Color(0xFF128C3E)),
          icon: const Icon(Icons.chat),
          onPressed: () => openWhatsApp(phone, whatsappText),
        ),
      ]);
}

/// "Support" card: WhatsApp the admin, or send a complaint inside the app.
class SupportCard extends StatelessWidget {
  const SupportCard({super.key});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(children: [
        ListTile(
          leading: const Icon(Icons.chat, color: Color(0xFF128C3E)),
          title: Text(tr('مراسلة إدارة {0} على واتساب', [Brand.name])),
          onTap: () async {
            final s = await context.backend.settings();
            await openWhatsApp(s.supportWhatsapp);
          },
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.report_outlined, color: Brand.orange),
          title: Text(tr('إرسال شكوى أو ملاحظة للإدارة')),
          onTap: () async {
            final text = await askText(context, title: tr('شكوى أو ملاحظة'), hint: tr('اكتب التفاصيل'), ok: tr('إرسال'), lines: 4);
            if (text == null || !context.mounted) return;
            await runAction(context, () => context.backend.submitComplaint(subject: tr('ملاحظة'), body: text),
                success: tr('وصلت رسالتك للإدارة، وبيتم الرد عليك'));
          },
        ),
      ]),
    );
  }
}

/// A simple visual of the route (store → customer) until Google Maps is connected.
class RouteSketch extends StatelessWidget {
  const RouteSketch({super.key, required this.from, required this.to, this.fromLat, this.fromLng, this.toLat, this.toLng});
  final String from;
  final String to;
  final double? fromLat, fromLng, toLat, toLng;
  @override
  Widget build(BuildContext context) {
    Widget pin(IconData i, Color c, String label, double? lat, double? lng) => Expanded(
          child: InkWell(
            onTap: lat == null || lng == null ? null : () => openDirections(lat, lng),
            child: Column(children: [
              CircleAvatar(backgroundColor: c, child: Icon(i, color: Colors.white)),
              const SizedBox(height: 4),
              Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              if (lat != null)
                Text(tr('افتح الخريطة'), style: TextStyle(fontSize: 11, color: Brand.info, decoration: TextDecoration.underline)),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.tint(const Color(0xFFEFF4EA)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.isDark ? BrandDark.line : const Color(0xFFDCE6D3)),
      ),
      child: Row(children: [
        pin(Icons.storefront, Brand.black, from, fromLat, fromLng),
        const Expanded(
          child: Row(children: [
            Expanded(child: Divider(thickness: 2, color: Brand.orange)),
            Icon(Icons.delivery_dining, color: Brand.orange),
            Expanded(child: Divider(thickness: 2, color: Brand.orange)),
          ]),
        ),
        pin(Icons.location_on, Brand.orange, to, toLat, toLng),
      ]),
    );
  }
}

/// Signs out after confirming.
Future<void> confirmSignOut(BuildContext context) async {
  if (await confirm(context, tr('تسجيل الخروج؟'))) {
    if (context.mounted) await context.backend.signOut();
  }
}

extension UserRoleX on AppUser {
  String get roleLabel => switch (role) {
        UserRole.admin => tr('المدير'),
        UserRole.staff => tr('موظف'),
        UserRole.storeOwner => tr('صاحب متجر'),
        UserRole.courier => tr('كابتن'),
        UserRole.customer => tr('زبون'),
      };
}



/// «المظهر»: follow the phone, always light, or night (dark).
class ThemeModeTile extends StatelessWidget {
  const ThemeModeTile({super.key});

  static String label(ThemeMode m) => switch (m) {
        ThemeMode.light => tr('فاتح'),
        ThemeMode.dark => tr('ليلي (غامق)'),
        _ => tr('حسب التلفون'),
      };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder: (context, mode, _) => ListTile(
        leading: Icon(context.isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined),
        title: Text(tr('المظهر')),
        subtitle: Text(label(mode)),
        onTap: () => pick(context),
      ),
    );
  }

  static Future<void> pick(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: RadioGroup<ThemeMode>(
            groupValue: AppTheme.mode.value,
            onChanged: (m) {
              if (m != null) AppTheme.set(m);
              Navigator.pop(ctx);
            },
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(tr('المظهر'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              for (final m in [ThemeMode.system, ThemeMode.light, ThemeMode.dark])
                RadioListTile<ThemeMode>(value: m, title: Text(label(m))),
              const SizedBox(height: 12),
            ]),
          ),
        ),
      );
}

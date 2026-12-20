import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'home_screen.dart';
import 'onboarding.dart';
import 'saved_cards_screen.dart';

/// «الإعدادات»: phone number, name and email, language, notifications, delete account.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    BackendScope.of(context);
    Widget item(IconData icon, String label, VoidCallback onTap, {Color? color}) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          leading: Icon(icon, color: color ?? Brand.black, size: 28),
          title: Text(label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color)),
          trailing: color == null ? const Icon(Icons.chevron_left) : null,
          onTap: onTap,
        );
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('الإعدادات')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 24), children: [
        item(Icons.smartphone, 'تغيير رقم الهاتف',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePhoneScreen()))),
        item(Icons.account_circle_outlined, 'تغيير الاسم / البريد الإلكتروني', () => editNameAndEmail(context)),
        if (savedCardsEnabled(context))
          item(Icons.credit_card, 'بطاقاتي',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedCardsScreen()))),
        item(Icons.translate, 'تغيير لغة التطبيق', () => _language(context)),
        item(Icons.notifications_none, 'الإشعارات',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationSettingsScreen()))),
        item(Icons.delete_outline, 'حذف الحساب', () => _delete(context), color: Brand.danger),
      ]),
    );
  }

  void _language(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('لغة التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ),
            RadioGroup<String>(
              groupValue: 'ar',
              onChanged: (_) {},
              child: const Column(children: [
                RadioListTile(value: 'ar', title: Text('العربية')),
                RadioListTile(value: 'he', enabled: false, title: Text('עברית'), subtitle: Text('قريبًا')),
                RadioListTile(value: 'en', enabled: false, title: Text('English'), subtitle: Text('قريبًا')),
              ]),
            ),
            const SizedBox(height: 12),
          ]),
        ),
      );

  Future<void> _delete(BuildContext context) async {
    final sure = await confirm(context, 'حذف حسابك؟',
        body: 'بننحذف اسمك ورقمك وعناوينك، وما بتقدر ترجعهم. طلباتك القديمة بتضل بدون اسمك عشان حسابات المتاجر. '
            'إذا رجعت بتقدر تسجل من جديد بنفس الرقم.',
        ok: 'احذف حسابي',
        danger: true);
    if (!sure || !context.mounted) return;
    final nav = Navigator.of(context);
    final b = context.backend;
    final ok = await runAction(context, b.deleteMyAccount, success: 'انحذف حسابك');
    if (ok) {
      selectedAddress.value = null;
      Onboarding.setGuest(false);
      nav.popUntil((r) => r.isFirst);
    }
  }
}

/// Name and email in a bottom sheet (also from «تعديل الملف الشخصي»).
Future<void> editNameAndEmail(BuildContext context) async {
  final b = context.backend;
  final u = b.currentUser;
  final name = TextEditingController(text: u?.name ?? '');
  final email = TextEditingController(text: u?.email ?? '');
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('تعديل الملف الشخصي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        const SizedBox(height: 16),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم')),
        const SizedBox(height: 12),
        TextField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'البريد الإلكتروني (اختياري)'),
        ),
        const SizedBox(height: 12),
        TextField(
          enabled: false,
          controller: TextEditingController(text: u?.phone ?? ''),
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(labelText: 'رقم الهاتف', helperText: 'لتغييره: الإعدادات ← تغيير رقم الهاتف'),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ]),
    ),
  );
  if (saved != true || !context.mounted) return;
  final n = name.text.trim();
  await runAction(
      context, () => b.updateMyProfile(name: n.isEmpty ? null : n, email: email.text.trim()),
      success: 'تم الحفظ');
}

/// New number → SMS code → saved.
class ChangePhoneScreen extends StatefulWidget {
  const ChangePhoneScreen({super.key});
  @override
  State<ChangePhoneScreen> createState() => _ChangePhoneScreenState();
}

class _ChangePhoneScreenState extends State<ChangePhoneScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo;
  bool _busy = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    final to = normalizePhone(_phone.text);
    if (!isValidMobile(to)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب رقم جوال صحيح، مثل 059XXXXXXX')));
      return;
    }
    setState(() => _busy = true);
    final b = context.backend;
    final ok = await runAction(context, () => b.startPhoneChange(to));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _sentTo = to;
    });
    if (ok) {
      _timer?.cancel();
      setState(() => _wait = 60);
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted || _wait <= 1) {
          t.cancel();
          if (mounted) setState(() => _wait = 0);
          return;
        }
        setState(() => _wait--);
      });
    }
  }

  Future<void> _confirm() async {
    if (_sentTo == null || _code.text.trim().length < 6) return;
    setState(() => _busy = true);
    final b = context.backend;
    final nav = Navigator.of(context);
    final ok = await runAction(context, () => b.confirmPhoneChange(_sentTo!, _code.text), success: 'تغيّر رقمك');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final b = BackendScope.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('تغيير رقم الهاتف')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Text('رقمك الحالي: ', style: const TextStyle(color: Brand.grey)),
        Text(b.currentUser?.phone ?? '', textDirection: TextDirection.ltr, textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        const SizedBox(height: 20),
        if (_sentTo == null) ...[
          TextField(
            controller: _phone,
            autofocus: true,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'الرقم الجديد', hintText: '05X XXX XXXX'),
            onSubmitted: (_) => _send(),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
            onPressed: _busy ? null : _send,
            child: const Text('أرسل رمز للرقم الجديد'),
          ),
        ] else ...[
          Text('بعتنا رمز من 6 أرقام للرقم $_sentTo', style: const TextStyle(color: Brand.grey)),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: const InputDecoration(labelText: 'رمز التحقق'),
            onChanged: (v) {
              if (v.trim().length == 6) _confirm();
            },
          ),
          Row(children: [
            TextButton(onPressed: () => setState(() => _sentTo = null), child: const Text('تغيير الرقم')),
            const Spacer(),
            _wait > 0
                ? Text('إعادة الإرسال بعد $_wait ث', style: const TextStyle(color: Brand.grey))
                : TextButton(onPressed: _busy ? null : _send, child: const Text('ابعت الرمز مرة ثانية')),
          ]),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
            onPressed: _busy ? null : _confirm,
            child: const Text('تأكيد'),
          ),
        ],
        if (b.isDemo) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(12)),
            child: const Text('نسخة تجريبية: الرمز هو 123456'),
          ),
        ],
      ]),
    );
  }
}

/// Which notifications to get. Order updates always arrive; offers can be switched off.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final b = BackendScope.of(context);
    final u = b.currentUser;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('الإشعارات')),
      body: ListView(padding: const EdgeInsets.symmetric(vertical: 16), children: [
        const SwitchListTile(
          value: true,
          onChanged: null,
          title: Text('تحديثات طلباتي', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('قبول الطلب، طلوع الكابتن، والوصول. دايمًا شغالة عشان ما يفوتك إشي.'),
        ),
        SwitchListTile(
          value: u?.notifyOffers ?? true,
          onChanged: u == null
              ? null
              : (v) => runAction(context, () => context.backend.updateMyProfile(notifyOffers: v),
                  success: v ? 'رح توصلك العروض' : 'ما رح توصلك العروض'),
          title: const Text('العروض والخصومات', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('عروض جديدة من المطاعم والمتاجر'),
        ),
      ]),
    );
  }
}

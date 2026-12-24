import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'menu_drawer.dart';

/// First-launch state kept on the phone.
class Onboarding {
  static final seenIntro = ValueNotifier(false); // permissions + terms done
  static final guest = ValueNotifier(false); // chose «أكمل لاحقًا»

  static Future<void> load() async {
    seenIntro.value = await DevicePrefs.getBool('onboarding_done');
    guest.value = await DevicePrefs.getBool('guest_mode');
  }

  static void finishIntro({required bool marketing}) {
    seenIntro.value = true;
    DevicePrefs.setBool('onboarding_done', true);
    DevicePrefs.setBool('terms_accepted', true);
    DevicePrefs.setBool('marketing_ok', marketing);
  }

  static void setGuest(bool v) {
    guest.value = v;
    DevicePrefs.setBool('guest_mode', v);
  }
}

/// Makes sure someone is signed in before an action that needs it (checkout, orders, ...).
/// Shows the phone and code screens when needed. Returns true when signed in.
Future<bool> requireLogin(BuildContext context) async {
  if (context.backend.currentUser != null) return true;
  final ok = await Navigator.of(context, rootNavigator: true)
      .push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LoginFlow(asSheet: true)));
  return ok == true && context.mounted && context.backend.currentUser != null;
}

/// Opens [page] after making sure the person is signed in.
Future<void> pushSignedIn(BuildContext context, Widget page) async {
  if (await requireLogin(context) && context.mounted) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }
}

// ───────────────────────── intro: location, notifications, terms ─────────────────────────

class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});
  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  // Apple refuses a page before the system's location question that can be skipped or
  // that says «allow» itself, so on the iPhone it only has «متابعة».
  static final _iPhone = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  int _step = 0;
  void _next() => setState(() {
        _step++;
        // no notifications page on an iPhone while push is off there
        if (_step == 1 && _iPhone && !Push.supported) _step++;
      });

  Future<void> _askLocation() async {
    try {
      if (await Geolocator.isLocationServiceEnabled()) {
        final p = await Geolocator.checkPermission();
        if (p == LocationPermission.denied) await Geolocator.requestPermission();
      }
    } catch (_) {
      // web preview or no GPS: nothing to ask
    }
    _next();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: switch (_step) {
        0 => _PermissionPage(
            key: const ValueKey(0),
            icon: Icons.location_on,
            title: tr('خلّينا نعرف وين أنت'),
            body: tr('منستعمل موقعك لنعرض المتاجر القريبة منك، ونوصّل طلبك لباب البيت بالضبط.'),
            allow: _iPhone ? tr('متابعة') : tr('اسمح بالوصول للموقع'),
            onAllow: _askLocation,
            onSkip: _iPhone ? null : _next,
          ),
        1 => _PermissionPage(
            key: const ValueKey(1),
            icon: Icons.notifications_active,
            title: tr('خلّيك على اطلاع بطلبك'),
            body: tr('بنبعتلك إشعار لما المتجر يقبل طلبك، ولما الكابتن يطلع، ولما يوصل لعندك. وكمان العروض الجديدة.'),
            allow: _iPhone ? tr('متابعة') : tr('فعّل الإشعارات'),
            onAllow: _next, // the phone asks once you sign in
            onSkip: _iPhone ? null : _next,
          ),
        _ => const _ConsentPage(key: ValueKey(2)),
      },
    );
  }
}

class _PermissionPage extends StatelessWidget {
  const _PermissionPage({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.allow,
    required this.onAllow,
    this.onSkip,
  });
  final IconData icon;
  final String title, body, allow;
  final VoidCallback onAllow;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.card,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: onSkip == null
                  ? const SizedBox(height: 48)
                  : TextButton(onPressed: onSkip, child: Text(tr('مش هلأ'), style: TextStyle(color: Brand.grey))),
            ),
            const Spacer(),
            Center(
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle),
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                    width: 118,
                    height: 118,
                    decoration: BoxDecoration(
                      color: Brand.orange,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Brand.orange.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 10))],
                    ),
                    child: Icon(icon, size: 62, color: Colors.white),
                  ),
                  const Positioned(top: 22, right: 30, child: Icon(Icons.auto_awesome, color: Color(0xFFFFB74D), size: 24)),
                ]),
              ),
            ),
            const SizedBox(height: 36),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Text(body, textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey, fontSize: 15.5, height: 1.6)),
            const Spacer(flex: 2),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: const StadiumBorder()),
              onPressed: onAllow,
              child: Text(allow, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ConsentPage extends StatefulWidget {
  const _ConsentPage({super.key});
  @override
  State<_ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends State<_ConsentPage> {
  bool _marketing = true;
  bool _terms = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.orange,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            Center(
              child: Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
                child: const Icon(Icons.delivery_dining, size: 68, color: Brand.orange),
              ),
            ),
            const SizedBox(height: 18),
            const Text(Brand.name,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: Colors.white)),
            const Text(Brand.slogan,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: Colors.white, fontWeight: FontWeight.w600)),
            const Spacer(flex: 2),
            Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _check(
                  value: _marketing,
                  onChanged: (v) => setState(() => _marketing = v),
                  child: Text(tr('بدي توصلني العروض والخصومات الجديدة')),
                ),
                _check(
                  value: _terms,
                  onChanged: (v) => setState(() => _terms = v),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: tr('قرأت ووافقت على ')),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalScreen())),
                        child: Text(tr('الشروط والأحكام وسياسة الخصوصية'),
                            style: TextStyle(
                                color: Brand.orange, fontWeight: FontWeight.w800, decoration: TextDecoration.underline)),
                      ),
                    ),
                    const TextSpan(text: ' *'),
                  ])),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: const StadiumBorder(),
                      backgroundColor: Brand.black,
                    ),
                    onPressed: _terms ? () => Onboarding.finishIntro(marketing: _marketing) : null,
                    child: Text(tr('لنبدأ'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _check({required bool value, required ValueChanged<bool> onChanged, required Widget child}) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Checkbox(value: value, onChanged: (v) => onChanged(v ?? false), activeColor: Brand.orange),
            Expanded(child: child),
          ]),
        ),
      );
}

// ───────────────────────── phone and code ─────────────────────────

/// Phone number, then the SMS code. [asSheet]: opened from an action (pops true when signed in);
/// otherwise it is the start screen and offers «أكمل لاحقًا».
class LoginFlow extends StatefulWidget {
  const LoginFlow({super.key, this.asSheet = false});
  final bool asSheet;
  @override
  State<LoginFlow> createState() => _LoginFlowState();
}

class _LoginFlowState extends State<LoginFlow> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String _cc = '972'; // follows the number: 059/056 → 970
  bool _manualCc = false;
  String? _sentTo; // full number the code went to
  bool _busy = false;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0'), '');
  String get _full => '+$_cc$_digits';
  bool get _valid => isValidMobile(_full);

  void _onPhone(String _) {
    if (!_manualCc) {
      final d = _digits;
      if (d.startsWith('59') || d.startsWith('56')) {
        _cc = '970';
      } else if (d.startsWith('5')) {
        _cc = '972';
      }
    }
    setState(() {});
  }

  void _startTimer() {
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

  Future<void> _send() async {
    if (!_valid || _busy) return;
    setState(() => _busy = true);
    final b = context.backend;
    final to = _full;
    final ok = await runAction(context, () => b.sendOtp(to));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _sentTo = to;
        _code.clear();
      }
    });
    if (ok) _startTimer();
  }

  Future<void> _verify() async {
    if (_code.text.length < 6 || _busy || _sentTo == null) return;
    setState(() => _busy = true);
    final b = context.backend;
    final nav = Navigator.of(context);
    final ok = await runAction(context, () => b.verifyOtp(_sentTo!, _code.text));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Onboarding.setGuest(false);
      if (widget.asSheet) nav.pop(true);
    } else {
      _code.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = BackendScope.of(context).isDemo;
    return PopScope(
      canPop: _sentTo == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _sentTo = null);
      },
      child: Scaffold(
        backgroundColor: context.card,
        appBar: AppBar(
          backgroundColor: context.card,
          leading: _sentTo != null
              ? BackButton(onPressed: () => setState(() => _sentTo = null))
              : widget.asSheet
                  ? const CloseButton()
                  : null,
          actions: [
            if (!widget.asSheet && _sentTo == null)
              TextButton(
                onPressed: () => Onboarding.setGuest(true),
                child: Text(tr('أكمل لاحقًا'), style: TextStyle(fontWeight: FontWeight.w800)),
              ),
          ],
        ),
        body: _sentTo == null ? _phonePage(demo) : _codePage(demo),
      ),
    );
  }

  Widget _phonePage(bool demo) => ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
        Text(tr('شو رقم تلفونك؟'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text(widget.asSheet ? tr('سجّل دخولك لتكمل، وبنبعتلك رمز برسالة SMS') : tr('بنبعتلك رمز تحقق برسالة SMS'),
            style: const TextStyle(color: Brand.grey, fontSize: 15)),
        const SizedBox(height: 28),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(children: [
            PopupMenuButton<String>(
              initialValue: _cc,
              onSelected: (v) => setState(() {
                _cc = v;
                _manualCc = true;
              }),
              itemBuilder: (_) => [
                PopupMenuItem(value: '970', child: Text(tr('🇵🇸  +970  (جوال / أوريدو)'))),
                PopupMenuItem(value: '972', child: Text(tr('+972  (سلكوم، بارتنر، …)'))),
              ],
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: context.page, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Text('+$_cc', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const Icon(Icons.arrow_drop_down),
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _phone,
                autofocus: true,
                keyboardType: TextInputType.phone,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1),
                decoration: const InputDecoration(hintText: '05X XXX XXXX'),
                onChanged: _onPhone,
                onSubmitted: (_) => _send(),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 28),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: const StadiumBorder()),
          onPressed: _valid && !_busy ? _send : null,
          child: Text(tr('أرسل الرمز'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        if (!widget.asSheet) ...[
          const SizedBox(height: 14),
          Text(tr('بتقدر تتصفح المتاجر بدون تسجيل، ومنطلب رقمك بس لما تطلب.'),
              textAlign: TextAlign.center, style: TextStyle(color: Brand.grey, fontSize: 13)),
        ],
        if (demo) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(12)),
            child: Text(tr('نسخة تجريبية: اكتب أي رقم، والرمز هو 123456')),
          ),
        ],
      ]);

  Widget _codePage(bool demo) => ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
        Text(tr('اكتب رمز التحقق'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(tr('بعتنا رمز من 6 أرقام للرقم '), style: TextStyle(color: Brand.grey, fontSize: 15)),
          Text(_sentTo!, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800)),
          TextButton(onPressed: () => setState(() => _sentTo = null), child: Text(tr('تغيير'))),
        ]),
        const SizedBox(height: 24),
        _CodeBoxes(controller: _code, onChanged: (v) {
          setState(() {});
          if (v.length == 6) _verify();
        }),
        const SizedBox(height: 22),
        Center(
          child: _wait > 0
              ? Text(tr('بتقدر تطلب رمز جديد بعد 00:{0}', [_wait.toString().padLeft(2, '0')]),
                  style: const TextStyle(color: Brand.grey))
              : TextButton.icon(
                  icon: const Icon(Icons.refresh),
                  onPressed: _busy ? null : _send,
                  label: Text(tr('ما وصلني؟ ابعت الرمز مرة ثانية'), style: TextStyle(fontWeight: FontWeight.w700)),
                ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), shape: const StadiumBorder()),
          onPressed: _code.text.length == 6 && !_busy ? _verify : null,
          child: Text(tr('تأكيد'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
        if (demo) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(12)),
            child: Text(tr('نسخة تجريبية: الرمز هو 123456')),
          ),
        ],
      ]);
}

/// Six boxes over one hidden field (paste and SMS autofill still work).
class _CodeBoxes extends StatefulWidget {
  const _CodeBoxes({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  @override
  State<_CodeBoxes> createState() => _CodeBoxesState();
}

class _CodeBoxesState extends State<_CodeBoxes> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.controller.text;
    return GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(children: [
          Opacity(
            opacity: 0,
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              autofocus: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: 6,
              onChanged: (s) {
                final d = s.replaceAll(RegExp(r'\D'), '');
                if (d != s) widget.controller.text = d;
                widget.onChanged(widget.controller.text);
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var i = 0; i < 6; i++)
              Container(
                width: 46,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.page,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: i == v.length ? Brand.orange : context.line, width: i == v.length ? 2 : 1),
                ),
                child: Text(i < v.length ? v[i] : '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// Asks for the name once, right after the first sign-in.
Future<void> askNameIfMissing(BuildContext context) async {
  final b = context.backend;
  if (b.currentUser == null || b.currentUser!.name.trim().isNotEmpty) return;
  final name = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.viewInsetsOf(ctx).bottom + 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('أهلًا فيك 👋 شو اسمك؟'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(tr('عشان الكابتن والمتجر يعرفوا لمين الطلب'), style: TextStyle(color: Brand.grey)),
        const SizedBox(height: 16),
        TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: tr('الاسم الكامل')),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr('يلا')),
        ),
      ]),
    ),
  );
  final n = name.text.trim();
  if (ok == true && n.isNotEmpty && context.mounted) await runAction(context, () => b.updateMyName(n));
}

/// Shown in place of a page that needs an account (orders, my page) while browsing as a guest.
class GuestPrompt extends StatelessWidget {
  const GuestPrompt({super.key, required this.title, required this.hint, this.icon = Icons.person_outline});
  final String title, hint;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle),
            child: Icon(icon, size: 70, color: Brand.orange),
          ),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 6),
          Text(hint, textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey)),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
                shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14)),
            onPressed: () => requireLogin(context),
            child: Text(tr('سجّل دخول'), style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    );
  }
}

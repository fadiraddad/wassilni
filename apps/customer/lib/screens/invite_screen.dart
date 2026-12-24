import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Shows [child] only while the admin has «ادعُ صاحبك» on.
class InviteGate extends StatefulWidget {
  const InviteGate({super.key, required this.child});
  final Widget child;
  @override
  State<InviteGate> createState() => _InviteGateState();
}

class _InviteGateState extends State<InviteGate> {
  late final Future<ReferralProgram> _p = context.backend.referralProgram();
  @override
  Widget build(BuildContext context) => FutureBuilder<ReferralProgram>(
        future: _p,
        builder: (context, s) => s.data?.enabled == true ? widget.child : const SizedBox.shrink(),
      );
}

/// What a reward gives, e.g. «خصم 10 ₪» / «خصم 15% (حتى 20 ₪)» / «توصيل مجاني».
String rewardText(Coupon r) {
  final base = r.describe;
  return r.minOrder > 0 ? tr('{0} على طلب من {1} وأكثر', [base, L.money(r.minOrder)]) : base;
}

/// «ادعُ صاحبك»: my code to share, a friend's code to enter, and my gifts.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  final _friendCode = TextEditingController();
  int _reload = 0;

  void _copy(String text, String done) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
  }

  Future<void> _share(ReferralProgram p, String code) async {
    final msg = tr('جرّب {0} للتوصيل! استعمل كودي {1} وبتاخد {2} على أول طلب.', [Brand.name, code, rewardText(p.friend)]);
    final ok = await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(msg)}'),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) _copy(msg, tr('انسخنا الرسالة، الصقها لصاحبك'));
  }

  Future<void> _redeem() async {
    final code = _friendCode.text.trim();
    if (code.isEmpty) return;
    String? gift;
    final ok = await runAction(context, () async => gift = await context.backend.redeemReferral(code));
    if (!ok || !mounted) return;
    _friendCode.clear();
    setState(() => _reload++);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('وصلتك هدية! 🎁')),
        content: Text(tr('استعمل الكود {0} بصفحة الدفع على أول طلب.', [gift ?? ''])),
        actions: [
          TextButton(onPressed: () => _copy(gift ?? '', tr('تم نسخ الكود')), child: Text(tr('نسخ الكود'))),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('تمام'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('ادعُ صاحبك'))),
      body: Live<(ReferralProgram, MyReferral)>(
        key: ValueKey(_reload),
        load: (b) async => (await b.referralProgram(), await b.myReferral()),
        builder: (context, d) {
          final (p, me) = d;
          if (!p.enabled) {
            return Center(child: Text(tr('دعوة الأصحاب مش متاحة هلأ'), style: const TextStyle(color: Brand.grey)));
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFFFF9A3C), Brand.orange]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(children: [
                const Icon(Icons.card_giftcard, color: Colors.white, size: 48),
                const SizedBox(height: 8),
                Text(tr('ادعُ صاحبك وخذوا هدايا'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text(
                  tr('صاحبك بياخد {0} على أول طلب، وإنت بتاخد {1} لما يوصله طلبه.',
                      [rewardText(p.friend), rewardText(p.inviter)]),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Text(tr('كودك'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _copy(me.code, tr('تم نسخ الكود')),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                decoration: BoxDecoration(
                  color: Brand.orangeSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Brand.orange, width: 1.5),
                ),
                child: Row(children: [
                  Expanded(
                    child: Text(me.code,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 4)),
                  ),
                  const Icon(Icons.copy, color: Brand.orange),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: const Color(0xFF25D366)),
              icon: const Icon(Icons.share),
              label: Text(tr('ابعته لصاحبك على واتساب')),
              onPressed: () => _share(p, me.code),
            ),
            const SizedBox(height: 8),
            Text(
              me.invited == 0
                  ? tr('لسا ما حدا سجّل بكودك')
                  : tr('سجّل بكودك {0}، و{1} منهم عملوا أول طلب', [me.invited, me.rewarded]),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Brand.grey),
            ),
            if (me.canRedeem) ...[
              const Divider(height: 32),
              Text(tr('عندك كود من صاحبك؟'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _friendCode,
                    textCapitalization: TextCapitalization.characters,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(hintText: tr('اكتب الكود')),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _redeem, child: Text(tr('استعمله'))),
              ]),
              const SizedBox(height: 4),
              Text(tr('للزبائن الجدد قبل أول طلب، ومرة وحدة بس.'), style: const TextStyle(color: Brand.grey, fontSize: 12)),
            ],
            if (me.coupons.isNotEmpty) ...[
              const Divider(height: 32),
              Text(tr('هداياك'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final g in me.coupons)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.redeem, color: g.usable ? Brand.orange : Brand.grey),
                    title: Text(rewardText(g.shape), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      g.used
                          ? tr('استعملتها')
                          : g.expired
                              ? tr('انتهت')
                              : tr('الكود {0} · لحد {1}', [g.code, L.date(g.endsAt!)]),
                    ),
                    trailing: g.usable
                        ? IconButton(
                            tooltip: tr('نسخ الكود'),
                            icon: const Icon(Icons.copy),
                            onPressed: () => _copy(g.code, tr('تم نسخ الكود، الصقه بصفحة الدفع')),
                          )
                        : null,
                  ),
                ),
              Text(tr('الصق الكود بخانة «عندك كود خصم؟» بصفحة الدفع.'), style: const TextStyle(color: Brand.grey, fontSize: 12)),
            ],
          ]);
        },
      ),
    );
  }
}

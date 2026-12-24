import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «ادعُ صاحبك» on the offers page: on/off, the two gifts, and how many joined.
class ReferralSection extends StatelessWidget {
  const ReferralSection({super.key});

  static String _reward(Coupon r) => r.minOrder > 0 ? '${r.describe} على طلب من ${L.money(r.minOrder)}' : r.describe;

  @override
  Widget build(BuildContext context) {
    return Live<(ReferralProgram, ({int invited, int rewarded}))>(
      load: (b) async => (await b.referralProgram(), await b.referralStats()),
      builder: (context, d) {
        final (p, stats) = d;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('ادعُ صاحبك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          const Text('كل زبون إله كود. صاحبه الجديد بيكتبه قبل أول طلب وبياخد هدية، ولما يوصله أول طلب صاحب الكود بياخد هديته. '
              'الهدايا على حساب المنصة، وبتوصل ككود خصم خاص بالزبون.',
              style: TextStyle(color: Brand.grey)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              SwitchListTile(
                value: p.enabled,
                onChanged: (v) => runAction(context, () => context.backend.saveReferralProgram(p.copyWith(enabled: v))),
                title: Text(p.enabled ? 'شغّال' : 'مطفي', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('سجّل بأكواد أصحابهم ${stats.invited} زبون، و${stats.rewarded} منهم عملوا أول طلب'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.person_add_alt, color: Brand.orange)),
                title: const Text('هدية الصاحب الجديد', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${_reward(p.friend)} · على أول طلب'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _edit(context, p, friend: true),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.card_giftcard, color: Brand.orange)),
                title: const Text('هدية اللي دعاه', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${_reward(p.inviter)} · بعد ما يوصل أول طلب لصاحبه'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _edit(context, p, friend: false),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.event_outlined, color: Brand.orange)),
                title: const Text('مدة الهدية', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${p.validDays} يوم من يوم ما توصل'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editDays(context, p),
              ),
            ]),
          ),
        ]);
      },
    );
  }

  Future<void> _editDays(BuildContext context, ReferralProgram p) async {
    final days = TextEditingController(text: '${p.validDays}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مدة الهدية'),
        content: TextField(
          controller: days,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'عدد الأيام (1 إلى 365)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final n = int.tryParse(days.text.trim());
    if (n == null || n < 1 || n > 365) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب عدد أيام من 1 إلى 365')));
      return;
    }
    await runAction(context, () => context.backend.saveReferralProgram(p.copyWith(validDays: n)), success: 'تم الحفظ');
  }

  Future<void> _edit(BuildContext context, ReferralProgram p, {required bool friend}) async {
    final r = friend ? p.friend : p.inviter;
    var kind = r.kind;
    String fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
    final value = TextEditingController(text: r.kind == 'free_delivery' ? '' : fmt(r.value));
    final maxDisc = TextEditingController(text: r.maxDiscount == null ? '' : fmt(r.maxDiscount!));
    final minOrder = TextEditingController(text: r.minOrder > 0 ? fmt(r.minOrder) : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(friend ? 'هدية الصاحب الجديد' : 'هدية اللي دعاه'),
          content: SizedBox(
            width: 440,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'amount', label: Text('مبلغ ₪')),
                  ButtonSegment(value: 'percent', label: Text('نسبة %')),
                  ButtonSegment(value: 'free_delivery', label: Text('توصيل مجاني')),
                ],
                selected: {kind},
                onSelectionChanged: (v) => set(() => kind = v.first),
              ),
              if (kind != 'free_delivery') ...[
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: value,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: kind == 'percent' ? 'النسبة %' : 'المبلغ ₪'),
                    ),
                  ),
                  if (kind == 'percent') ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: maxDisc,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'أعلى خصم ₪ (اختياري)'),
                      ),
                    ),
                  ],
                ]),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: minOrder,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'أقل قيمة للطلب ₪ (اختياري)'),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    double? n(TextEditingController c) => double.tryParse(c.text.trim());
    final v = kind == 'free_delivery' ? 0.0 : (n(value) ?? 0);
    if (kind != 'free_delivery' && v <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اكتب قيمة الهدية')));
      return;
    }
    if (kind == 'percent' && v > 100) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('النسبة لازم تكون 100% أو أقل')));
      return;
    }
    final m = n(maxDisc);
    final reward = Coupon(
      code: '',
      kind: kind,
      value: v,
      maxDiscount: kind == 'percent' && m != null && m > 0 ? m : null,
      minOrder: n(minOrder) ?? 0,
    );
    await runAction(
        context, () => context.backend.saveReferralProgram(friend ? p.copyWith(friend: reward) : p.copyWith(inviter: reward)),
        success: 'تم الحفظ');
  }
}

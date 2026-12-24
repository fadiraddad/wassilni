import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../export/report_export.dart';

/// «عهدة الكباتن وكاش اليوم»: the float each captain got in the morning, what he
/// collected and paid in cash, and what he should hand over at the end of the day.
class CourierCashSection extends StatefulWidget {
  const CourierCashSection({super.key});
  @override
  State<CourierCashSection> createState() => _CourierCashSectionState();
}

class _CourierCashSectionState extends State<CourierCashSection> {
  DateTime _day = _today();

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _isToday => _day == _today();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            const Text('عهدة الكباتن وكاش اليوم', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ActionChip(
              avatar: const Icon(Icons.event, size: 18),
              label: Text(_isToday ? 'اليوم' : L.date(_day)),
              onPressed: () async {
                final d = await showDatePicker(
                    context: context,
                    firstDate: _today().subtract(const Duration(days: 60)),
                    lastDate: _today(),
                    initialDate: _day);
                if (d != null) setState(() => _day = DateTime(d.year, d.month, d.day));
              },
            ),
            if (_isToday)
              FilledButton.tonalIcon(
                icon: const Icon(Icons.add_card),
                label: const Text('تسجيل عهدة'),
                onPressed: () => _giveFloat(context, null),
              ),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
              'معه الآن = العهدة + اللي قبضه من الزبائن − اللي دفعه للمتاجر. بيسلّم كل اشي إلا حصته من التوصيل.',
              style: TextStyle(color: Brand.grey, fontSize: 12.5)),
        ),
        Live<List<CourierCash>>(
          load: (b) => b.courierCash(_day),
          builder: (context, rows) => rows.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('ما في عهدة ولا حركة كاش لهاليوم', textAlign: TextAlign.center))
              : Column(children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ExportMenu(report: () => _doc(rows)),
                    ),
                  ),
                  for (final r in rows) _row(context, r),
                ]),
        ),
      ]),
    );
  }

  ReportDoc _doc(List<CourierCash> rows) => ReportDoc(
        title: 'عهدة الكباتن وكاش اليوم',
        subtitle: L.date(_day),
        fileName: 'كاش الكباتن ${fileDate(_day)}',
        sheets: [
          ReportSheet(
            name: 'الكباتن',
            counts: const {1},
            headers: const ['الكابتن', 'توصيلات', 'العهدة', 'قبض من الزبائن', 'دفع للمتاجر', 'معه الآن', 'حصته من التوصيل', 'بيسلّم', 'استلمنا منه'],
            rows: [
              for (final r in rows)
                [r.name, r.deliveries, r.floatAmount, r.collected, r.paidToStores, r.inHand, r.courierShare, r.toHandOver, r.receivedAmount ?? '']
            ],
          ),
        ],
      );

  Widget _row(BuildContext context, CourierCash r) {
    Widget fig(String label, double v, {Color? color, bool bold = false}) => SizedBox(
          width: 118,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: Brand.grey, fontSize: 12)),
            Text(L.money(v), style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w700, color: color)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Row(children: [
          const Icon(Icons.two_wheeler, color: Brand.orange),
          const SizedBox(width: 8),
          Expanded(
              child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
          Text('${r.deliveries} توصيلة', style: const TextStyle(color: Brand.grey)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          fig('العهدة', r.floatAmount),
          fig('قبض من الزبائن', r.collected, color: Brand.success),
          fig('دفع للمتاجر', r.paidToStores, color: Brand.danger),
          fig('معه الآن', r.inHand, bold: true),
          fig('حصته من التوصيل', r.courierShare),
          fig('بيسلّم', r.toHandOver, bold: true, color: Brand.orange),
        ]),
      ),
      if (r.openOrders > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
          child: Text('معه ${r.openOrders} طلب استلمه وما سلّمه لسا، فالأرقام بتتغير.',
              style: const TextStyle(color: Brand.danger, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        child: r.received
            ? ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle, color: Brand.success),
                title: Text('استلمت منه ${L.money(r.receivedAmount ?? 0)} الساعة ${L.time(r.receivedAt!)}'),
              )
            : Row(children: [
                if (_isToday)
                  TextButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(r.floatAmount > 0 ? 'تعديل العهدة' : 'تسجيل عهدة'),
                      onPressed: () => _giveFloat(context, r)),
                TextButton.icon(
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('استلام آخر اليوم'),
                    onPressed: () => _receive(context, r)),
              ]),
      ),
    ]);
  }

  Future<void> _giveFloat(BuildContext context, CourierCash? row) async {
    final b = context.backend;
    String? courierId = row?.courierId;
    List<Courier> couriers = const [];
    if (row == null) {
      couriers = (await b.couriers()).where((c) => c.isApproved && !c.isSuspended && !c.isInvite).toList();
      if (!context.mounted) return;
      if (couriers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ما في كباتن معتمدين')));
        return;
      }
      courierId = couriers.first.id;
    }
    final amount = TextEditingController(text: row != null && row.floatAmount > 0 ? _num(row.floatAmount) : '');
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(row == null ? 'تسجيل عهدة اليوم' : 'عهدة ${row.name} اليوم'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (row == null)
              DropdownButtonFormField<String>(
                initialValue: courierId,
                decoration: const InputDecoration(labelText: 'الكابتن'),
                items: [for (final c in couriers) DropdownMenuItem(value: c.id, child: Text(c.name))],
                onChanged: (v) => set(() => courierId = v),
              ),
            TextField(
              controller: amount,
              autofocus: row != null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ', suffixText: '₪'),
            ),
            TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
            const SizedBox(height: 8),
            const Text('بيوصل الكابتن إشعار بالمبلغ.', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    final v = double.tryParse(amount.text.trim());
    if (ok != true || courierId == null || v == null || !context.mounted) return;
    await runAction(context, () => b.giveCourierFloat(courierId!, v, notes: notes.text), success: 'تم تسجيل العهدة');
  }

  Future<void> _receive(BuildContext context, CourierCash r) async {
    final amount = TextEditingController(text: _num(r.toHandOver < 0 ? 0 : r.toHandOver));
    final notes = TextEditingController();
    var method = 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('استلام من ${r.name}'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('المفروض يسلّم ${L.money(r.toHandOver)} (العهدة ${L.money(r.floatAmount)} + حصة المنصة).'),
            const SizedBox(height: 8),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'المبلغ اللي استلمته', suffixText: '₪'),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: 'cash', label: Text('نقدًا')), ButtonSegment(value: 'transfer', label: Text('تحويل'))],
              selected: {method},
              onSelectionChanged: (v) => set(() => method = v.first),
            ),
            TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)')),
            const SizedBox(height: 8),
            const Text('اللي فوق العهدة بينحسب من رصيده، وإذا سلّم أقل من العهدة الفرق بيصير عليه.',
                style: TextStyle(color: Brand.grey, fontSize: 12.5)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل الاستلام')),
          ],
        ),
      ),
    );
    final v = double.tryParse(amount.text.trim());
    if (ok != true || v == null || !context.mounted) return;
    await runAction(context, () => context.backend.receiveCourierCash(r.courierId, _day, v, method: method, notes: notes.text),
        success: 'تم تسجيل الاستلام');
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

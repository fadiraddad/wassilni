import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';
import 'home_page.dart';

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  String _period = 'month';

  (DateTime, DateTime) get _range {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    return switch (_period) {
      'day' => (today, today),
      'week' => (today.subtract(Duration(days: (today.weekday % 7))), today),
      'year' => (DateTime(n.year, 1, 1), today),
      _ => (DateTime(n.year, n.month, 1), today),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (from, to) = _range;
    return PageFrame(
      title: 'الميزانيات والتقارير',
      subtitle: 'ميزانية المنصة والمتاجر والكباتن منفصلة. الرصيد السالب = مبلغ مستحق للمنصة.',
      actions: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'day', label: Text('اليوم')),
            ButtonSegment(value: 'week', label: Text('الأسبوع')),
            ButtonSegment(value: 'month', label: Text('الشهر')),
            ButtonSegment(value: 'year', label: Text('السنة')),
          ],
          selected: {_period},
          onSelectionChanged: (v) => setState(() => _period = v.first),
        ),
      ],
      child: Live<FinanceReport>(
        load: (b) => b.financeReport(from, to),
        builder: (context, r) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('من ${L.date(from)} إلى ${L.date(to)}', style: const TextStyle(color: Brand.grey)),
          const SizedBox(height: 10),
          Wrap(spacing: 14, runSpacing: 14, children: [
            StatCard('إيراد المنصة', L.money(r.platformTotal), Icons.account_balance, dark: true),
            StatCard('عمولات المتاجر', L.money(r.commissions), Icons.storefront_outlined),
            StatCard('حصة التوصيل', L.money(r.deliveryShare), Icons.two_wheeler),
            StatCard('الإعلانات', L.money(r.ads), Icons.campaign_outlined),
          ]),
          const SizedBox(height: 24),
          _PartyTable(
            title: 'كشف المتاجر',
            partyType: 'store',
            countLabel: 'طلبات',
            amountLabel: 'المبيعات',
            rows: r.stores,
            from: from,
            to: to,
          ),
          const SizedBox(height: 16),
          _PartyTable(
            title: 'كشف الكباتن',
            partyType: 'courier',
            countLabel: 'توصيلات',
            amountLabel: 'أرباح الكابتن',
            rows: r.couriers,
            from: from,
            to: to,
          ),
        ]),
      ),
    );
  }
}

class _PartyTable extends StatelessWidget {
  const _PartyTable(
      {required this.title,
      required this.partyType,
      required this.countLabel,
      required this.amountLabel,
      required this.rows,
      required this.from,
      required this.to});
  final String title;
  final String partyType;
  final String countLabel;
  final String amountLabel;
  final List<PartyBalance> rows;
  final DateTime from;
  final DateTime to;

  String _tsv() => [
        ['الاسم', countLabel, amountLabel, 'الرصيد'].join('\t'),
        for (final r in rows) [r.name, r.count, r.amount.toStringAsFixed(2), r.balance.toStringAsFixed(2)].join('\t'),
      ].join('\n');

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const Spacer(),
            TextButton.icon(
              icon: const Icon(Icons.copy_all_outlined),
              label: const Text('نسخ للصق في Excel'),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _tsv()));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم النسخ، الصقه في Excel')));
              },
            ),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: [
              const DataColumn(label: Text('الاسم')),
              DataColumn(label: Text(countLabel), numeric: true),
              DataColumn(label: Text(amountLabel), numeric: true),
              const DataColumn(label: Text('الرصيد'), numeric: true),
              const DataColumn(label: Text('')),
            ],
            rows: [
              for (final r in rows)
                DataRow(cells: [
                  DataCell(Text(r.name)),
                  DataCell(Text('${r.count}')),
                  DataCell(Text(L.money(r.amount))),
                  DataCell(Text(L.money(r.balance),
                      style: TextStyle(
                          fontWeight: FontWeight.w800, color: r.balance < 0 ? Brand.danger : r.balance > 0 ? Brand.success : null))),
                  DataCell(r.balance == 0
                      ? const SizedBox()
                      : TextButton(onPressed: () => _settle(context, r), child: const Text('تسجيل تسوية'))),
                ]),
            ],
          ),
        ),
      ]),
    );
  }

  Future<void> _settle(BuildContext context, PartyBalance r) async {
    var method = 'cash';
    final notes = TextEditingController();
    // balance < 0 → they pay us (amount negative); balance > 0 → we pay them
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('تسوية ${r.name}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(r.balance < 0
                ? 'استلام ${L.money(-r.balance)} من ${r.name}'
                : 'دفع ${L.money(r.balance)} إلى ${r.name}'),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [ButtonSegment(value: 'cash', label: Text('نقدًا')), ButtonSegment(value: 'transfer', label: Text('تحويل'))],
              selected: {method},
              onSelectionChanged: (v) => set(() => method = v.first),
            ),
            const SizedBox(height: 8),
            TextField(controller: notes, decoration: const InputDecoration(labelText: 'ملاحظات')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تسجيل')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await runAction(
        context,
        () => context.backend.recordSettlement(
            partyType: partyType, partyId: r.id, from: from, to: to, amount: r.balance, method: method, notes: notes.text),
        success: 'تم تسجيل التسوية');
  }
}

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../export/report_export.dart';
import '../shell.dart';
import 'courier_cash_section.dart';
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
      'week' => (settlementPeriod('weekly', today).start, today),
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
        OutlinedButton.icon(
          icon: const Icon(Icons.payments_outlined),
          label: const Text('احتساب الأجور اليومية'),
          onPressed: () => _wages(context),
        ),
        SegmentedButton<String>(
          showSelectedIcon: false,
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
          Row(children: [
            Expanded(child: Text('من ${L.date(from)} إلى ${L.date(to)}', style: const TextStyle(color: Brand.grey))),
            ExportMenu(label: 'تصدير التقرير', report: () => _financeDoc(r, from, to)),
          ]),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 600;
            final w = compact ? (c.maxWidth - 10) / 2 : 230.0;
            return Wrap(spacing: compact ? 10 : 14, runSpacing: compact ? 10 : 14, children: [
              StatCard('إيراد المنصة', L.money(r.platformTotal), Icons.account_balance,
                  dark: true, compact: compact, width: compact ? c.maxWidth : w),
              StatCard('عمولات المتاجر', L.money(r.commissions), Icons.storefront_outlined, compact: compact, width: w),
              StatCard('حصة التوصيل', L.money(r.deliveryShare), Icons.two_wheeler, compact: compact, width: w),
              StatCard('الإعلانات', L.money(r.ads), Icons.campaign_outlined, compact: compact, width: compact ? c.maxWidth : w),
            ]);
          }),
          const SizedBox(height: 24),
          const CourierCashSection(),
          const SizedBox(height: 16),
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

List<List<Object?>> _partyRows(List<PartyBalance> rows) => [
      for (final r in rows)
        [r.name, r.count, r.amount, r.balance, r.balance < 0 ? 'عليه للمنصة' : r.balance > 0 ? 'له عند المنصة' : 'مسوّى']
    ];

ReportDoc _financeDoc(FinanceReport r, DateTime from, DateTime to) => ReportDoc(
      title: 'تقرير الميزانيات',
      subtitle: 'من ${L.date(from)} إلى ${L.date(to)}',
      fileName: 'تقرير الميزانيات ${fileDate(from)} - ${fileDate(to)}',
      sheets: [
        ReportSheet(name: 'الملخص', headers: const [], rows: const [], summary: [
          ('إيراد المنصة', L.money(r.platformTotal)),
          ('عمولات المتاجر', L.money(r.commissions)),
          ('حصة التوصيل', L.money(r.deliveryShare)),
          ('الإعلانات', L.money(r.ads)),
        ]),
        ReportSheet(
            name: 'المتاجر',
            headers: const ['المتجر', 'طلبات', 'المبيعات', 'الرصيد', 'الحالة'],
            rows: _partyRows(r.stores), counts: const {1}),
        ReportSheet(
            name: 'الكباتن',
            headers: const ['الكابتن', 'توصيلات', 'أرباح الكابتن', 'الرصيد', 'الحالة'],
            rows: _partyRows(r.couriers), counts: const {1}),
      ],
    );

/// Company-vehicle captains in "daily wage" mode: credit yesterday's (or a chosen day's) wage.
/// Runs automatically every night on the server; this button is for re-running a day.
Future<void> _wages(BuildContext context) async {
  final b = context.backend;
  final s = await b.settings();
  if (!context.mounted) return;
  if (s.companyCourierPayMode != 'daily_wage') {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('طريقة حساب كباتن مركبة الإدارة حاليًا «نسبة». غيّرها من إعدادات المنصة لاستخدام الأجرة اليومية.')));
    return;
  }
  final now = DateTime.now();
  final day = await showDatePicker(
      context: context,
      helpText: 'اختر اليوم',
      firstDate: now.subtract(const Duration(days: 60)),
      lastDate: now,
      initialDate: now.subtract(const Duration(days: 1)));
  if (day == null || !context.mounted) return;
  var n = 0;
  final ok = await runAction(context, () async => n = await b.creditDailyWages(day));
  if (ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n == 0 ? 'لا يوجد أجور جديدة لهذا اليوم (أو تم احتسابها سابقًا)' : 'تم احتساب أجرة $n كابتن')));
  }
}

const _entryLabels = {
  'store_sale': 'قيمة مبيعات بالبطاقة',
  'store_commission': 'عمولات',
  'delivery_fee_courier': 'أجور توصيل (بطاقة)',
  'delivery_fee_platform': 'حصة المنصة من التوصيل',
  'daily_wage': 'أجور يومية',
  'settlement_paid': 'تسويات دفعتها المنصة',
  'settlement_received': 'تسويات استلمتها المنصة',
  'adjustment': 'تعديلات',
  'ad_revenue': 'إعلانات',
};

class _StatementDialog extends StatelessWidget {
  const _StatementDialog({required this.partyType, required this.party, required this.from, required this.to});
  final String partyType;
  final PartyBalance party;
  final DateTime from;
  final DateTime to;

  // a statement to send to the store or captain
  ReportDoc _doc(PartyStatement st) => ReportDoc(
        title: 'كشف حساب ${party.name}',
        subtitle: 'الفترة: ${L.period(from, to)}',
        fileName: 'كشف حساب ${party.name} ${fileDate(from)} - ${fileDate(to)}',
        sheets: [
          ReportSheet(
            name: 'الكشف',
            headers: const ['البند', 'المبلغ'],
            rows: [
              ['الرصيد في بداية الفترة', st.opening],
              for (final e in st.byType.entries) [_entryLabels[e.key] ?? e.key, e.value],
              ['الرصيد في نهاية الفترة', st.closing],
            ],
            summary: [
              (
                'الخلاصة',
                st.closing < 0
                    ? '${party.name} عليه ${L.money(-st.closing)} للمنصة'
                    : st.closing > 0
                        ? 'المنصة عليها ${L.money(st.closing)} لـ ${party.name}'
                        : 'الحساب مسوّى'
              ),
            ],
          ),
          if (st.settlements.isNotEmpty)
            ReportSheet(name: 'التسويات المسجلة', headers: const ['التاريخ', 'الطريقة', 'المبلغ'], rows: [
              for (final x in st.settlements) [L.date(x.at), x.method == 'cash' ? 'نقدًا' : 'تحويل', x.amount],
            ]),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('كشف حساب ${party.name}'),
      content: SizedBox(
        width: 440,
        child: Live<PartyStatement>(
          load: (b) => b.partyStatement(partyType, party.id, from, to),
          builder: (context, st) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('الفترة: ${L.period(from, to)}', style: const TextStyle(color: Brand.grey)),
            const SizedBox(height: 8),
            KeyValue('الرصيد في بداية الفترة', L.money(st.opening)),
            for (final e in st.byType.entries) KeyValue(_entryLabels[e.key] ?? e.key, L.money(e.value)),
            const Divider(),
            KeyValue('الرصيد في نهاية الفترة', L.money(st.closing), bold: true),
            const SizedBox(height: 6),
            Text(
                st.closing < 0
                    ? '${party.name} عليه ${L.money(-st.closing)} للمنصة'
                    : st.closing > 0
                        ? 'المنصة عليها ${L.money(st.closing)} لـ ${party.name}'
                        : 'الحساب مسوّى',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: st.closing < 0 ? Brand.danger : st.closing > 0 ? Brand.success : Brand.grey)),
            if (st.settlements.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('التسويات المسجلة', style: TextStyle(fontWeight: FontWeight.w700)),
              for (final x in st.settlements)
                KeyValue('${L.date(x.at)} · ${x.method == 'cash' ? 'نقدًا' : 'تحويل'}', L.money(x.amount)),
            ],
            const SizedBox(height: 8),
            Align(alignment: AlignmentDirectional.centerEnd, child: ExportMenu(label: 'تنزيل الكشف', report: () => _doc(st))),
          ]),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق'))],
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

  ReportDoc _doc() => ReportDoc(
        title: title,
        subtitle: 'من ${L.date(from)} إلى ${L.date(to)}',
        fileName: '$title ${fileDate(from)} - ${fileDate(to)}',
        sheets: [
          ReportSheet(name: title, headers: ['الاسم', countLabel, amountLabel, 'الرصيد', 'الحالة'], rows: _partyRows(rows), counts: const {1}),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const Spacer(),
            ExportMenu(report: _doc),
          ]),
        ),
        // Phones: one line per party (balance always visible, tap the name for the statement).
        if (MediaQuery.sizeOf(context).width < 700)
          Column(children: [
            for (final r in rows) ...[
              const Divider(height: 1),
              ListTile(
                onTap: () => _statement(context, r),
                title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('$countLabel: ${r.count} · $amountLabel: ${L.money(r.amount)}'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(L.money(r.balance.abs()),
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: r.balance < 0 ? Brand.danger : r.balance > 0 ? Brand.success : null)),
                  Text(r.balance < 0 ? 'عليه للمنصة' : r.balance > 0 ? 'له عند المنصة' : 'مسوّى',
                      style: const TextStyle(fontSize: 11.5, color: Brand.grey)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                child: Row(children: [
                  TextButton.icon(
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      onPressed: () => _statement(context, r),
                      label: const Text('كشف حساب')),
                  if (r.balance != 0)
                    TextButton.icon(
                        icon: const Icon(Icons.handshake_outlined, size: 18),
                        onPressed: () => _settle(context, r),
                        label: const Text('تسجيل تسوية')),
                ]),
              ),
            ],
          ])
        else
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
                  DataCell(Text(r.name), onTap: () => _statement(context, r)),
                  DataCell(Text('${r.count}')),
                  DataCell(Text(L.money(r.amount))),
                  DataCell(Text(L.money(r.balance),
                      style: TextStyle(
                          fontWeight: FontWeight.w800, color: r.balance < 0 ? Brand.danger : r.balance > 0 ? Brand.success : null))),
                  DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                    TextButton(onPressed: () => _statement(context, r), child: const Text('كشف حساب')),
                    if (r.balance != 0) TextButton(onPressed: () => _settle(context, r), child: const Text('تسجيل تسوية')),
                  ])),
                ]),
            ],
          ),
        ),
      ]),
    );
  }

  void _statement(BuildContext context, PartyBalance r) => showDialog(
      context: context, builder: (_) => _StatementDialog(partyType: partyType, party: r, from: from, to: to));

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
              showSelectedIcon: false,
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

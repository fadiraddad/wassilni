import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';
import 'order_details_page.dart';

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key});
  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  bool _openOnly = true;

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'التنبيهات',
      subtitle: 'كل مشكلة تبقى ظاهرة حتى تسجّل الإجراء الذي اتخذته',
      actions: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('مفتوحة')),
            ButtonSegment(value: false, label: Text('الكل')),
          ],
          selected: {_openOnly},
          onSelectionChanged: (v) => setState(() => _openOnly = v.first),
        ),
      ],
      child: Live<List<AdminAlert>>(
        load: (b) => b.alerts(openOnly: _openOnly),
        builder: (context, list) => list.isEmpty
            ? const Card(child: Padding(padding: EdgeInsets.all(40), child: Text('لا يوجد تنبيهات 👌', textAlign: TextAlign.center)))
            : Card(child: Column(children: [for (final a in list) AlertTile(alert: a)])),
      ),
    );
  }
}

class AlertTile extends StatelessWidget {
  const AlertTile({super.key, required this.alert});
  final AdminAlert alert;

  Future<void> _resolve(BuildContext context) async {
    final note = await askText(context,
        title: 'تسجيل الإجراء', hint: 'مثال: اتصلت بالمتجر وقبل الطلب', ok: 'إغلاق التنبيه', lines: 2);
    if (note == null || !context.mounted) return;
    await runAction(context, () => context.backend.resolveAlert(alert.id, note), success: 'تم إغلاق التنبيه');
  }

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final color = a.isOpen ? Brand.danger : Brand.success;
    return Column(children: [
      ListTile(
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: .1), child: Icon(L.alertIcon(a.type), color: color)),
        title: Row(children: [
          Flexible(child: Text(L.alertType(a.type), style: const TextStyle(fontWeight: FontWeight.w800))),
          if (a.orderNumber != null) ...[const SizedBox(width: 8), Pill('#${a.orderNumber}', color: Brand.black)],
          const SizedBox(width: 8),
          Text(L.ago(a.createdAt), style: const TextStyle(color: Brand.grey, fontSize: 12)),
        ]),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.message),
          if (!a.isOpen && a.resolutionNote != null)
            Text('✓ ${a.resolutionNote}', style: const TextStyle(color: Brand.success, fontWeight: FontWeight.w600)),
        ]),
        trailing: Wrap(spacing: 4, children: [
          if (a.orderId != null)
            IconButton(
              tooltip: 'فتح الطلب',
              icon: const Icon(Icons.open_in_new),
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailsPage(orderId: a.orderId!))),
            ),
          if (a.isOpen) FilledButton.tonal(onPressed: () => _resolve(context), child: const Text('تمت المعالجة')),
        ]),
        isThreeLine: true,
      ),
      const Divider(),
    ]);
  }
}

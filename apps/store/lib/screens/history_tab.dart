import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'order_sheet.dart';

/// Past orders. By design: no customer name, captain, acceptance or prep time.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key, required this.storeId});
  final String storeId;
  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Live<List<Order>>(
      load: (b) => b.storeOrders(widget.storeId, history: true),
      builder: (context, all) {
        if (all.isEmpty) return const Center(child: Text('لا يوجد طلبات سابقة', style: TextStyle(color: Brand.grey)));
        final list = all.where((o) => matchesSearch(_q, orderSearchFields(o))).toList();
        final done = all.where((o) => o.status == 'handed_over' || o.status == 'delivered').length;
        final rejected = all.where((o) => o.status == 'rejected').length;
        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            child: Row(children: [
              Expanded(child: _Summary('تم تجهيز', done, const Color(0xFFDDF7E6), Brand.success)),
              const SizedBox(width: 10),
              Expanded(child: _Summary('مرفوضة أو ملغية', all.length - done, const Color(0xFFFFE3E0), Brand.danger, sub: rejected)),
            ]),
          ),
          SearchBox(
            hint: 'ابحث برقم الطلب أو اسم منتج',
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
            onChanged: (v) => setState(() => _q = v),
          ),
          Expanded(
            child: list.isEmpty
                ? NoSearchResults(_q)
                : ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final o = list[i];
                return Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => showOrderSheet(context, o.id),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text.rich(TextSpan(children: [
                              TextSpan(
                                  text: o.kind == 'store_courier_request' ? 'طلب كابتن ' : 'رقم الطلب: ',
                                  style: const TextStyle(color: Brand.grey)),
                              TextSpan(text: '#${o.number}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                            ])),
                            const SizedBox(height: 2),
                            Text('${L.dateTime(o.createdAt)} · ${o.items.length} منتج',
                                style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
                          const SizedBox(height: 6),
                          Text(L.money(o.subtotal - o.discountTotal),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: Brand.orange)),
                        ]),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        ]);
      },
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.label, this.count, this.bg, this.fg, {this.sub});
  final String label;
  final int count;
  final Color bg, fg;
  final int? sub;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: context.tint(bg), borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
          Text('$count', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
        ]),
      );
}

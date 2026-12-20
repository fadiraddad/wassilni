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
        return Column(children: [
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
                  child: ListTile(
                    onTap: () => showOrderSheet(context, o.id),
                    leading: CircleAvatar(
                      backgroundColor: L.statusColor(o.status).withValues(alpha: .12),
                      child: Icon(o.status == 'handed_over' ? Icons.check : Icons.close, color: L.statusColor(o.status)),
                    ),
                    title: Text('${o.kind == 'store_courier_request' ? 'طلب كابتن' : 'طلب'} #${o.number}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${L.dateTime(o.createdAt)} · ${o.items.length} منتج'),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(L.money(o.subtotal - o.discountTotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                      StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
                    ]),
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

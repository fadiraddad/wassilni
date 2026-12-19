import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'order_sheet.dart';

/// Active orders: new (accept / reject), preparing, ready.
class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key, required this.storeId});
  final String storeId;

  @override
  Widget build(BuildContext context) {
    return Live<List<Order>>(
      load: (b) => b.storeOrders(storeId),
      builder: (context, list) {
        final fresh = list.where((o) => o.status == 'pending_store').toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final prep = list.where((o) => o.status == 'preparing').toList();
        final ready = list.where((o) => o.status != 'pending_store' && o.status != 'preparing').toList();
        if (list.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.inbox_outlined, size: 64, color: Brand.grey),
                SizedBox(height: 8),
                Text('ما في طلبات حاليًا', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text('أول ما يوصل طلب جديد بتسمع تنبيه', style: TextStyle(color: Brand.grey)),
              ]),
            ),
          );
        }
        return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 90), children: [
          if (fresh.isNotEmpty) ...[
            _Header('طلبات جديدة', fresh.length, Brand.orange),
            for (final o in fresh) _NewOrderCard(order: o),
          ],
          if (prep.isNotEmpty) ...[
            _Header('قيد التجهيز', prep.length, const Color(0xFFB26A00)),
            for (final o in prep) _ActiveCard(order: o),
          ],
          if (ready.isNotEmpty) ...[
            _Header('جاهزة', ready.length, Brand.success),
            for (final o in ready) _ActiveCard(order: o),
          ],
        ]);
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text, this.count, this.color);
  final String text;
  final int count;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Row(children: [
          Container(width: 6, height: 20, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          CircleAvatar(radius: 11, backgroundColor: color, child: Text('$count', style: const TextStyle(fontSize: 11, color: Colors.white))),
        ]),
      );
}

String _itemsLine(Order o) => o.items.map((i) => '${i.quantity}× ${i.fullText}').join('  ·  ');

class _NewOrderCard extends StatelessWidget {
  const _NewOrderCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Brand.orange, width: 2)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text('طلب #${o.number}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(width: 8),
            if (o.fulfillment == 'pickup') const Pill('استلام من المتجر', color: Brand.info),
            if (o.scheduledFor != null) Pill('مجدول ${L.dateTime(o.scheduledFor!)}', color: Brand.info),
            const Spacer(),
            Ticking(builder: (_) {
              final s = DateTime.now().difference(o.createdAt).inSeconds;
              return Text(s < 60 ? 'منذ $s ثانية' : L.ago(o.createdAt),
                  style: TextStyle(color: s >= 20 ? Brand.danger : Brand.grey, fontWeight: FontWeight.w700));
            }),
          ]),
          const SizedBox(height: 4),
          Text('الزبون: ${o.customerName ?? ''}', style: const TextStyle(color: Brand.grey)),
          const SizedBox(height: 8),
          for (final i in o.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Text('${i.quantity}×', style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.orange)),
                const SizedBox(width: 8),
                Expanded(child: Text(i.fullText + (i.notes == null ? '' : ' (${i.notes})'))),
                Text(L.money(i.lineTotal)),
              ]),
            ),
          if (o.notes != null)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFFFF8D6), borderRadius: BorderRadius.circular(8)),
              child: Text('ملاحظة: ${o.notes}'),
            ),
          const Divider(height: 20),
          KeyValue('فاتورة المنتجات', L.money(o.subtotal - o.discountTotal), bold: true),
          Ticking(builder: (_) {
            if (DateTime.now().difference(o.createdAt).inSeconds < 20) return const SizedBox();
            return const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('تأخر الرد، تم إبلاغ الإدارة', style: TextStyle(color: Brand.danger, fontSize: 12.5)),
            );
          }),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Brand.danger, minimumSize: const Size.fromHeight(48)),
                onPressed: () => rejectOrder(context, o),
                child: const Text('رفض'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.check),
                label: const Text('قبول وتحديد وقت التجهيز'),
                onPressed: () => acceptOrder(context, o),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final own = o.kind == 'store_courier_request';
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showOrderSheet(context, o.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('${own ? 'طلب كابتن' : 'طلب'} #${o.number}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const Spacer(),
              StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
            ]),
            const SizedBox(height: 4),
            if (own)
              Text('إلى ${o.recipientName ?? ''} · ${o.dropoffText ?? ''}', style: const TextStyle(color: Brand.grey))
            else
              Text(_itemsLine(o), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.grey)),
            if (o.status == 'preparing' && o.expectedReadyAt != null)
              Ticking(builder: (_) {
                final left = o.expectedReadyAt!.difference(DateTime.now()).inMinutes;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    left >= 0 ? 'جاهز الساعة ${L.time(o.expectedReadyAt!)} (بعد $left دقيقة)' : 'تأخر ${-left} دقيقة عن الموعد',
                    style: TextStyle(fontWeight: FontWeight.w700, color: left >= 0 ? Brand.black : Brand.danger),
                  ),
                );
              }),
            if (o.courierName != null) ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.delivery_dining, color: Brand.info),
                const SizedBox(width: 6),
                Expanded(child: Text('الكابتن: ${o.courierName}', style: const TextStyle(fontWeight: FontWeight.w700))),
                if (o.courierPhone != null) ContactButtons(phone: o.courierPhone!),
              ]),
            ] else if (o.fulfillment == 'delivery' && o.status != 'pending_store')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('جاري تعيين كابتن...', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              ),
            const SizedBox(height: 10),
            if (o.status == 'preparing')
              Row(children: [
                OutlinedButton(onPressed: () => delayOrder(context, o), child: const Text('تأخير')),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Brand.success),
                    icon: const Icon(Icons.done_all),
                    label: const Text('الطلب جاهز'),
                    onPressed: () => runAction(context, () => context.backend.storeMarkReady(o.id),
                        success: o.fulfillment == 'pickup' ? 'تم إبلاغ الزبون أن طلبه جاهز' : 'تم، الكابتن بيستلمه'),
                  ),
                ),
              ])
            else if (o.status == 'ready' && o.fulfillment == 'pickup')
              FilledButton.icon(
                icon: const Icon(Icons.how_to_reg),
                label: const Text('استلمه الزبون'),
                onPressed: () => runAction(context, () => context.backend.storeMarkCollected(o.id)),
              )
            else if (o.status == 'ready')
              const Text('بانتظار وصول الكابتن لاستلام الطلب', style: TextStyle(color: Brand.success, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

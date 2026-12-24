import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../printing/printer_screen.dart';
import 'order_sheet.dart';

/// Active orders: three counters on top (new, preparing, ready) that filter the list.
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key, required this.storeId});
  final String storeId;
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  String? _filter; // null = all, or new | prep | ready

  @override
  Widget build(BuildContext context) {
    final storeId = widget.storeId;
    return Live<List<Order>>(
      load: (b) => b.storeOrders(storeId),
      builder: (context, list) {
        final fresh = list.where((o) => o.status == 'pending_store').toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final prep = list.where((o) => o.status == 'preparing' && !o.waitsForSchedule).toList();
        final sched = list.where((o) => o.waitsForSchedule).toList()..sort((a, b) => a.prepStartsAt!.compareTo(b.prepStartsAt!));
        final held = list.where((o) => o.status == 'on_hold').toList();
        final ready = list.where((o) => o.status != 'pending_store' && o.status != 'preparing' && o.status != 'on_hold').toList();
        void tap(String f) => setState(() => _filter = _filter == f ? null : f);
        final counters = Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
          child: Row(children: [
            Expanded(
                child: _Counter('جديد', fresh.length, const Color(0xFFFFF4CC), const Color(0xFFB26A00),
                    selected: _filter == 'new', onTap: () => tap('new'))),
            const SizedBox(width: 10),
            Expanded(
                child: _Counter('قيد التحضير', prep.length, const Color(0xFFDDF7E6), Brand.success,
                    selected: _filter == 'prep', onTap: () => tap('prep'))),
            const SizedBox(width: 8),
            Expanded(
                child: _Counter('جاهز', ready.length, const Color(0xFFDDEFFF), Brand.info,
                    selected: _filter == 'ready', onTap: () => tap('ready'))),
            const SizedBox(width: 8),
            Expanded(
                child: _Counter('مجدولة', sched.length, const Color(0xFFEDE7FF), _schedColor,
                    selected: _filter == 'sched', onTap: () => tap('sched'))),
          ]),
        );
        final shown = switch (_filter) {
          'new' => fresh.length,
          'prep' => prep.length,
          'ready' => ready.length,
          'sched' => sched.length,
          _ => list.length
        };
        if (shown == 0) {
          return ListView(children: [
            counters,
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
              child: Column(children: [
                Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(color: context.soft, shape: BoxShape.circle),
                  child: const Icon(Icons.inbox_outlined, size: 64, color: Brand.orange),
                ),
                const SizedBox(height: 14),
                Text(_filter == null ? 'ما في طلبات... لحد هلأ' : 'ما في طلبات هون',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text('أول ما يوصل طلب جديد بتسمع تنبيه', style: TextStyle(color: Brand.grey)),
              ]),
            ),
          ]);
        }
        return ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          counters,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (fresh.isNotEmpty && (_filter == null || _filter == 'new')) ...[
                _Header('طلبات جديدة', fresh.length, Brand.orange),
                for (final o in fresh) _NewOrderCard(order: o),
              ],
              if (held.isNotEmpty && _filter == null) ...[
                _Header('بانتظار رد الزبون', held.length, Brand.orange),
                for (final o in held) _ActiveCard(order: o),
              ],
              if (prep.isNotEmpty && (_filter == null || _filter == 'prep')) ...[
                _Header('قيد التجهيز', prep.length, const Color(0xFFB26A00)),
                for (final o in prep) _ActiveCard(order: o),
              ],
              if (ready.isNotEmpty && (_filter == null || _filter == 'ready')) ...[
                _Header('جاهزة', ready.length, Brand.success),
                for (final o in ready) _ActiveCard(order: o),
              ],
              if (sched.isNotEmpty && (_filter == null || _filter == 'sched')) ...[
                _Header('مجدولة لبعدين', sched.length, _schedColor),
                for (final o in sched) _ScheduledCard(order: o),
              ],
            ]),
          ),
        ]);
      },
    );
  }
}

class _Counter extends StatelessWidget {
  const _Counter(this.label, this.count, this.bg, this.fg, {required this.selected, required this.onTap});
  final String label;
  final int count;
  final Color bg, fg;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: context.tint(bg),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12), side: BorderSide(color: selected ? fg : Colors.transparent, width: 2)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                // one line in every box, so the four boxes keep the same height
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, style: TextStyle(color: fg, fontWeight: FontWeight.w700))),
              ),
              Text('$count', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            ]),
          ),
        ),
      );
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

const _schedColor = Color(0xFF6A4DC4);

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
            const Spacer(),
            Ticking(builder: (_) {
              final s = DateTime.now().difference(o.createdAt).inSeconds;
              return Text(s < 60 ? 'منذ $s ثانية' : L.ago(o.createdAt),
                  style: TextStyle(color: s >= 20 ? Brand.danger : Brand.grey, fontWeight: FontWeight.w700));
            }),
          ]),
          if (o.scheduledFor != null)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: context.tint(const Color(0xFFEDE7FF)), borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                const Icon(Icons.event, color: _schedColor, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      'طلب مجدول: ${o.fulfillment == 'pickup' ? 'الزبون بيستلمه' : 'لازم يوصل للزبون'} ${L.dateTime(o.scheduledFor!)}',
                      style: const TextStyle(color: _schedColor, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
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
              decoration: BoxDecoration(color: context.tint(const Color(0xFFFFF8D6)), borderRadius: BorderRadius.circular(8)),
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
          if (o.items.length > 1 || o.items.any((i) => i.addons.isNotEmpty))
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.remove_shopping_cart_outlined),
                label: const Text('صنف مش متوفر'),
                onPressed: () => markUnavailable(context, o),
              ),
            ),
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
                label: Text(o.scheduledFor == null ? 'قبول وتحديد وقت التجهيز' : 'تأكيد الطلب المجدول'),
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
                    style: TextStyle(fontWeight: FontWeight.w700, color: left >= 0 ? context.ink : Brand.danger),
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
            ] else if (o.fulfillment == 'delivery' && o.status != 'pending_store' && o.status != 'on_hold')
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('جاري تعيين كابتن...', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              ),
            const SizedBox(height: 10),
            if (o.status == 'on_hold')
              const Text('بانتظار رد الزبون على تعديل الطلب، لا تكمّل التجهيز هلأ',
                  style: TextStyle(color: Brand.orange, fontWeight: FontWeight.w700)),
            if (!own && o.items.isNotEmpty && o.status != 'on_hold')
              Wrap(spacing: 4, children: [
                if (o.status == 'preparing' && (o.items.length > 1 || o.items.any((i) => i.addons.isNotEmpty)))
                  TextButton.icon(
                    icon: const Icon(Icons.remove_shopping_cart_outlined),
                    label: const Text('صنف مش متوفر'),
                    onPressed: () => markUnavailable(context, o),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('طباعة'),
                  onPressed: () => printNow(context, o),
                ),
              ]),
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

/// Confirmed scheduled order, not yet time to prepare it.
class _ScheduledCard extends StatelessWidget {
  const _ScheduledCard({required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => showOrderSheet(context, o.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text('طلب #${o.number}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              if (o.fulfillment == 'pickup') const Pill('استلام من المتجر', color: Brand.info),
              const Spacer(),
              const Pill('مجدول', color: _schedColor),
            ]),
            const SizedBox(height: 4),
            Text(_itemsLine(o), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.grey)),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.alarm, color: _schedColor, size: 20),
              const SizedBox(width: 6),
              Expanded(
                // two pieces that wrap as whole pieces, so a lone «م» never drops to its own line
                child: Wrap(spacing: 6, children: [
                  Text('ابدأ التجهيز ${L.dateTime(o.prepStartsAt!)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('· جاهز ${L.time(o.expectedReadyAt!)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
            const SizedBox(height: 2),
            Text(
                o.fulfillment == 'pickup'
                    ? 'الزبون بيستلمه ${L.dateTime(o.scheduledFor!)}'
                    : 'بيوصل للزبون ${L.dateTime(o.scheduledFor!)}، والكابتن بيجي قبلها',
                style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
            const SizedBox(height: 4),
            const Text('بنبعتلك تذكير لما يجي وقت التجهيز', style: TextStyle(color: _schedColor, fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }
}

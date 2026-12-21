import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Full page for one order: info, customer, store, items, delivery, payment,
/// timeline and admin actions.
class OrderDetailsPage extends StatelessWidget {
  const OrderDetailsPage({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    return Live<(Order, List<Area>, List<Courier>)>(
      load: (b) async {
        return (await b.order(orderId), await b.areas(includeInactive: true), await b.couriers());
      },
      builder: (context, d) {
        final (o, areas, couriers) = d;
        String area(String? id) => areas.where((a) => a.id == id).firstOrNull?.name ?? '-';
        return Scaffold(
          appBar: AppBar(
            title: Row(children: [
              Text('طلب #${o.number}'),
              const SizedBox(width: 12),
              StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
            ]),
          ),
          body: ListView(padding: const EdgeInsets.all(20), children: [
            _Actions(order: o, couriers: couriers),
            const SizedBox(height: 16),
            Wrap(spacing: 16, runSpacing: 16, children: [
              _Box('معلومات الطلب', [
                KeyValue('رقم الطلب', '#${o.number}'),
                KeyValue('النوع', L.kind(o.kind)),
                KeyValue('طريقة الاستلام', o.isParcel ? 'توصيل طرد' : L.fulfillment(o.fulfillment)),
                KeyValue('التاريخ والوقت', L.dateTime(o.createdAt)),
                if (o.scheduledFor != null) KeyValue('مجدول لـ', L.dateTime(o.scheduledFor!)),
                if (o.prepMinutes != null) KeyValue('مدة التجهيز', '${o.prepMinutes} دقيقة'),
                if (o.expectedReadyAt != null) KeyValue('الجاهزية المتوقعة', L.time(o.expectedReadyAt!)),
                if (o.notes != null) KeyValue('ملاحظات', o.notes!),
                if (o.rejectReason != null) KeyValue('سبب الرفض', o.rejectReason!, color: Brand.danger),
                if (o.cancelReason != null) KeyValue('سبب الإلغاء', o.cancelReason!, color: Brand.danger),
              ]),
              _Box(o.isParcel ? 'المرسل والمستلم' : 'معلومات الزبون', [
                KeyValue('الاسم', o.customerName ?? '-'),
                KeyValue('الهاتف', o.customerPhone ?? '-'),
                if (o.recipientName != null) KeyValue('المستلم', '${o.recipientName} · ${o.recipientPhone}'),
                if (o.isParcel) KeyValue('الاستلام من', '${area(o.pickupAreaId)} — ${o.pickupText ?? ''}'),
                if (o.fulfillment == 'delivery') KeyValue('التسليم إلى', '${area(o.dropoffAreaId)} — ${o.dropoffText ?? ''}'),
              ]),
              if (o.storeName != null)
                _Box('المتجر', [
                  KeyValue('الاسم', o.storeName!),
                  KeyValue('المنطقة', area(o.pickupAreaId)),
                ]),
              if (o.isParcel)
                _Box('الطرد', [
                  KeyValue('المحتويات', o.parcelDescription ?? '-'),
                  KeyValue('الحجم', L.parcelSize(o.parcelSize)),
                  KeyValue('قابل للكسر', o.parcelFragile ? 'نعم ⚠️' : 'لا'),
                  KeyValue('المركبة', L.vehicle(o.vehicleType)),
                  if (o.feeOverrideReason != null) KeyValue('سبب تعديل السعر', o.feeOverrideReason!),
                ]),
              if (o.items.isNotEmpty)
                _Box('المنتجات', [
                  for (final i in o.items)
                    KeyValue(
                        '${i.quantity} × ${i.fullText}${i.discountPct > 0 ? '  (خصم ${i.discountPct.toStringAsFixed(0)}%)' : ''}${i.notes != null ? '\n   ${i.notes}' : ''}',
                        L.money(i.lineTotal)),
                  const Divider(),
                  KeyValue('مجموع المنتجات', L.money(o.subtotal)),
                  if (o.discountTotal > 0) KeyValue('الخصم', '- ${L.money(o.discountTotal)}', color: Brand.success),
                  if (o.couponDiscount > 0)
                    KeyValue('كوبون ${o.couponCode ?? ''}', '- ${L.money(o.couponDiscount)}', color: Brand.success),
                ]),
              _Box('التوصيل', [
                KeyValue('الكابتن', o.courierName ?? (o.fulfillment == 'pickup' ? 'لا يحتاج (استلام)' : 'لم يُعيّن بعد')),
                if (o.courierPhone != null) KeyValue('هاتف الكابتن', o.courierPhone!),
                KeyValue('رسوم التوصيل', L.money(o.deliveryFee)),
                if (o.deliveryDiscount > 0) KeyValue('خصم التوصيل للزبون', '- ${L.money(o.deliveryDiscount)}', color: Brand.success),
                if (o.isParcel || o.kind == 'store_courier_request') KeyValue('يدفع الرسوم', L.feePayer(o.feePayer)),
                if (o.courierEarning != null) KeyValue('حصة الكابتن', L.money(o.courierEarning!)),
                if (o.platformDeliveryShare != null) KeyValue('حصة المنصة', L.money(o.platformDeliveryShare!)),
              ]),
              _Box('الدفع', [
                KeyValue('الطريقة', L.payment(o.paymentMethod)),
                KeyValue('حالة التحصيل', o.paymentStatus == 'collected' ? 'تم التحصيل' : 'لم يُحصّل بعد'),
                if (o.kind == 'store_order') KeyValue('عمولة المنصة', L.money(o.storeCommissionAmount)),
                const Divider(),
                KeyValue('الإجمالي', L.money(o.total), bold: true),
              ]),
              _Box('سجل الطلب', [
                for (final h in o.history.reversed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.circle, size: 10, color: L.statusColor(h.status)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(L.orderStatus(h.status, fulfillment: o.fulfillment), style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (h.note != null && h.note!.isNotEmpty) Text(h.note!, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                        ]),
                      ),
                      Text(L.time(h.at), style: const TextStyle(color: Brand.grey, fontSize: 12)),
                    ]),
                  ),
              ]),
            ]),
          ]),
        );
      },
    );
  }
}

class _Box extends StatelessWidget {
  const _Box(this.title, this.children);
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 380,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: Brand.orange)),
              const SizedBox(height: 8),
              ...children,
            ]),
          ),
        ),
      );
}

class _Actions extends StatelessWidget {
  const _Actions({required this.order, required this.couriers});
  final Order order;
  final List<Courier> couriers;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final b = context.backend;
    final change = o.pendingChange;
    final buttons = <Widget>[
      if (o.kind == 'personal_parcel' && o.status == 'pending_review')
        FilledButton.icon(
          icon: const Icon(Icons.price_change_outlined),
          label: Text(o.feeOverrideAt == null ? 'تحديد سعر الطرد' : 'تعديل السعر'),
          onPressed: () => _setPrice(context),
        ),
      if (!o.isFinished && o.status != 'on_hold' && o.kind == 'store_order')
        OutlinedButton.icon(
          icon: const Icon(Icons.edit_note),
          label: const Text('اقتراح تعديل على الطلب'),
          onPressed: () => _proposeChange(context),
        ),
      if (o.status == 'rejected')
        OutlinedButton.icon(
          icon: const Icon(Icons.swap_horiz),
          label: const Text('اقتراح بديل للزبون'),
          onPressed: () => _proposeChange(context),
        ),
      if (!o.isFinished && o.status != 'picked_up' && o.fulfillment == 'delivery' && o.status != 'pending_store' && o.status != 'pending_review') ...[
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة توزيع على الكباتن'),
          onPressed: () => runAction(context, () => b.adminRedispatch(o.id), success: 'تمت إعادة التوزيع'),
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.person_pin_circle_outlined),
          label: const Text('تعيين كابتن يدويًا'),
          onPressed: () => _assign(context),
        ),
      ],
      if (!o.isFinished)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: Brand.danger),
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('إلغاء الطلب'),
          onPressed: () async {
            final r = await askText(context, title: 'سبب الإلغاء', hint: 'يُسجّل في سجل الطلب ويصل للزبون', ok: 'إلغاء الطلب');
            if (r != null && context.mounted) await runAction(context, () => b.adminCancelOrder(o.id, r), success: 'تم إلغاء الطلب');
          },
        ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (change != null)
        Card(
          color: Brand.orangeSoft,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('تعديل بانتظار موافقة الزبون', style: TextStyle(fontWeight: FontWeight.w800)),
              Text(change.description),
              if (change.newTotal != null) Text('الإجمالي الجديد: ${L.money(change.newTotal!)}'),
              Text('إذا لم يرد حتى ${L.time(change.expiresAt)} يُطبّق الإجراء المحدد في إعدادات المنصة',
                  style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                FilledButton(
                    onPressed: () => runAction(context, () => b.adminRecordPhoneAnswer(change.id, true), success: 'تم تسجيل الموافقة'),
                    child: const Text('وافق هاتفيًا')),
                OutlinedButton(
                    onPressed: () => runAction(context, () => b.adminRecordPhoneAnswer(change.id, false), success: 'تم تسجيل الرفض'),
                    child: const Text('رفض هاتفيًا')),
              ]),
            ]),
          ),
        ),
      if (buttons.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: buttons),
    ]);
  }

  Future<void> _setPrice(BuildContext context) async {
    final fee = TextEditingController(text: order.deliveryFee > 0 ? order.deliveryFee.toStringAsFixed(0) : '');
    final reason = TextEditingController();
    var vehicle = 'car';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('سعر توصيل الطرد'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('بعد الاتفاق مع الزبون هاتفيًا. السعر يظهر له ليؤكد الطلب.'),
            const SizedBox(height: 12),
            TextField(controller: fee, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'السعر (₪)')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: vehicle,
              decoration: const InputDecoration(labelText: 'وسيلة النقل'),
              items: const [
                DropdownMenuItem(value: 'car', child: Text('سيارة')),
                DropdownMenuItem(value: 'motorcycle', child: Text('ماتور')),
              ],
              onChanged: (v) => set(() => vehicle = v!),
            ),
            const SizedBox(height: 8),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'سبب التعديل')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final v = double.tryParse(fee.text);
    if (v == null) return;
    await runAction(context, () => context.backend.adminSetParcelPrice(order.id, v, vehicle, reason.text),
        success: 'تم إرسال السعر للزبون');
  }

  Future<void> _proposeChange(BuildContext context) async {
    final desc = TextEditingController();
    final total = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اقتراح تعديل'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('لا يتغير أي شيء قبل موافقة الزبون. يصله إشعار ويوافق من التطبيق، أو سجّل رده الهاتفي.'),
          const SizedBox(height: 12),
          TextField(
              controller: desc,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'التعديل', hintText: 'مثال: استبدال عصير المانجا بعصير برتقال')),
          const SizedBox(height: 8),
          TextField(
              controller: total,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'الإجمالي الجديد (اختياري)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال للزبون')),
        ],
      ),
    );
    if (ok != true || desc.text.trim().isEmpty || !context.mounted) return;
    await runAction(context, () => context.backend.adminProposeChange(order.id, desc.text.trim(), double.tryParse(total.text)),
        success: 'تم إرسال التعديل للزبون');
  }

  Future<void> _assign(BuildContext context) async {
    final free = couriers.where((c) => c.isApproved && !c.isSuspended && !c.isBusy && !c.isInvite).toList();
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('اختر كابتن'),
        children: [
          if (free.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('لا يوجد كابتن متاح حاليًا')),
          for (final c in free)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, c.id),
              child: ListTile(
                leading: Icon(Icons.circle, size: 12, color: c.isOnline ? Brand.success : Brand.grey),
                title: Text(c.name),
                subtitle: Text('${L.vehicle(c.vehicleType)} · ${c.isOnline ? 'متصل' : 'غير متصل'}'),
              ),
            ),
        ],
      ),
    );
    if (id != null && context.mounted) {
      await runAction(context, () => context.backend.adminAssignCourier(order.id, id), success: 'تم تعيين الكابتن');
    }
  }
}

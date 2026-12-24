import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../printing/printer_screen.dart';

/// Accept: choose the preparation time.
Future<void> acceptOrder(BuildContext context, Order o) async {
  final mins = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(o.scheduledFor == null ? 'قبول الطلب #${o.number}' : 'تأكيد الطلب المجدول #${o.number}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(
              o.scheduledFor == null
                  ? 'كم دقيقة بيحتاج الطلب ليجهز؟ الكابتن بيوصل على الموعد.'
                  : 'الزبون بدّه ياه ${L.dateTime(o.scheduledFor!)}. كم دقيقة بيحتاج تجهيزه؟ بنذكّرك إيمتى تبلّش.',
              style: const TextStyle(color: Brand.grey)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final m in [5, 10, 15, 20, 30, 45, 60])
              ActionChip(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                label: Text('$m دقيقة', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                onPressed: () => Navigator.pop(ctx, m),
              ),
          ]),
        ]),
      ),
    ),
  );
  if (mins == null || !context.mounted) return;
  final backend = context.backend;
  final ok = await runAction(context, () => backend.storeAccept(o.id, mins),
      success: o.scheduledFor == null ? 'تم قبول الطلب، مدة التجهيز $mins دقيقة' : 'تم تأكيد الطلب المجدول، بنذكّرك وقت التجهيز');
  if (!ok || !context.mounted) return;
  // the receipt, with the prep time, when this device prints automatically
  try {
    final fresh = await backend.storeOrder(o.id);
    if (context.mounted) await autoPrintReceipt(context, fresh);
  } catch (_) {}
}

/// Reject: a reason is required (it goes to the admin).
Future<void> rejectOrder(BuildContext context, Order o) async {
  const reasons = ['نفدت الكمية', 'ضغط طلبات كبير', 'المتجر على وشك الإغلاق', 'منتج غير متوفر'];
  final reason = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('سبب رفض الطلب #${o.number}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const Text('السبب بيوصل للإدارة لتتواصل مع الزبون', style: TextStyle(color: Brand.grey)),
        const SizedBox(height: 8),
        for (final r in reasons) ListTile(leading: const Icon(Icons.chevron_left), title: Text(r), onTap: () => Navigator.pop(ctx, r)),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('سبب آخر...'),
          onTap: () async {
            final t = await askText(ctx, title: 'سبب الرفض', ok: 'رفض الطلب');
            if (ctx.mounted) Navigator.pop(ctx, t);
          },
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (reason == null || reason.isEmpty || !context.mounted) return;
  await runAction(context, () => context.backend.storeReject(o.id, reason), success: 'تم رفض الطلب وإبلاغ الإدارة');
}

/// Some items (or some add-ons of an item) are missing: the customer approves the order without
/// them, or it is cancelled.
Future<void> markUnavailable(BuildContext context, Order o) async {
  String idOf(int k) => o.items[k].id ?? '#$k';
  final picked = await showModalBottomSheet<(List<String>, List<({String itemId, String name})>)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final chosen = <String>{};
      final addons = <({String itemId, String name})>{};
      return StatefulBuilder(builder: (ctx, setState) {
        double cutOf(int k) => o.items[k].addons
            .where((a) => addons.contains((itemId: idOf(k), name: a.name)))
            .fold<double>(0, (s, a) => s + a.price);
        final keptIdx = [for (var k = 0; k < o.items.length; k++) if (!chosen.contains(idOf(k))) k];
        final products = keptIdx.fold<double>(0, (a, k) => a + o.items[k].lineTotal - cutOf(k) * o.items[k].quantity);
        // add-ons of an item that is itself missing don't count
        final liveAddons = [for (final a in addons) if (!chosen.contains(a.itemId)) a];
        final anything = chosen.isNotEmpty || liveAddons.isNotEmpty;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
              child: ListView(shrinkWrap: true, children: [
                Text('شو الناقص بالطلب #${o.number}؟', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Text('علّم على الصنف إذا كله مش موجود، أو على الإضافة لحالها إذا بس هي خالصة. '
                    'الزبون بيوافق على الطلب بدونها أو بينلغى الطلب.',
                    style: TextStyle(color: Brand.grey)),
                const SizedBox(height: 6),
                for (var k = 0; k < o.items.length; k++) ...[
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: chosen.contains(idOf(k)),
                    onChanged: (v) => setState(() => v == true ? chosen.add(idOf(k)) : chosen.remove(idOf(k))),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text('${o.items[k].quantity}× ${o.items[k].fullText}'),
                    subtitle: Text(L.money(o.items[k].lineTotal)),
                  ),
                  if (!chosen.contains(idOf(k)))
                    for (final ad in o.items[k].addons)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 32),
                        child: CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: addons.contains((itemId: idOf(k), name: ad.name)),
                          onChanged: (v) => setState(() => v == true
                              ? addons.add((itemId: idOf(k), name: ad.name))
                              : addons.remove((itemId: idOf(k), name: ad.name))),
                          title: Text('ما في ${ad.name}، الصنف موجود'),
                          subtitle: Text('- ${L.money(ad.price * o.items[k].quantity)}'),
                        ),
                      ),
                ],
                const Divider(),
                if (anything && keptIdx.isNotEmpty) KeyValue('فاتورة المنتجات الجديدة', L.money(products), bold: true),
                if (keptIdx.isEmpty)
                  const Text('كل الأصناف ناقصة؟ ارفض الطلب بدل هيك.', style: TextStyle(color: Brand.danger)),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  onPressed: !anything || keptIdx.isEmpty ? null : () => Navigator.pop(ctx, (chosen.toList(), liveAddons)),
                  child: const Text('ابعت للزبون يوافق'),
                ),
              ]),
            ),
          ),
        );
      });
    },
  );
  if (picked == null || !context.mounted) return;
  await runAction(context, () => context.backend.storeMarkUnavailable(o.id, picked.$1, addons: picked.$2),
      success: 'بعتنا للزبون، بنخبرك أول ما يرد');
}

/// A big delay: push the ready time.
Future<void> delayOrder(BuildContext context, Order o) async {
  final mins = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('الطلب بيجهز بعد كم دقيقة من الآن؟', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Wrap(spacing: 10, children: [
            for (final m in [5, 10, 15, 20, 30]) ActionChip(label: Text('$m دقيقة'), onPressed: () => Navigator.pop(ctx, m)),
          ]),
        ]),
      ),
    ),
  );
  if (mins == null || !context.mounted) return;
  await runAction(context, () => context.backend.storeUpdatePrep(o.id, mins), success: 'تم تحديث موعد الجاهزية');
}

/// Order details (the products invoice).
Future<void> showOrderSheet(BuildContext context, String orderId) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (ctx, scroll) => Live<Order>(
          load: (b) => b.storeOrder(orderId),
          builder: (ctx, o) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            Row(children: [
              Text('${o.kind == 'store_courier_request' ? 'طلب كابتن' : 'طلب'} #${o.number}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const Spacer(),
              StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
            ]),
            Row(children: [
              Expanded(child: Text(L.dateTime(o.createdAt), style: const TextStyle(color: Brand.grey))),
              if (o.items.isNotEmpty)
                TextButton.icon(icon: const Icon(Icons.print_outlined), label: const Text('طباعة'), onPressed: () => printNow(ctx, o)),
            ]),
            const SizedBox(height: 12),
            if (o.customerName != null) KeyValue('الزبون', o.customerName!),
            if (o.kind == 'store_courier_request') ...[
              KeyValue('المستلم', o.recipientName ?? ''),
              if (o.recipientPhone != null) KeyValue('هاتف المستلم', o.recipientPhone!),
              KeyValue('العنوان', o.dropoffText ?? ''),
              KeyValue('أجرة التوصيل', L.money(o.deliveryFee)),
              KeyValue('يدفعها', o.feePayer == 'store' ? 'المتجر' : 'المستلم'),
            ],
            if (o.scheduledFor != null) KeyValue('مجدول لـ', L.dateTime(o.scheduledFor!)),
            if (o.waitsForSchedule) KeyValue('ابدأ التجهيز', L.dateTime(o.prepStartsAt!)),
            if (o.prepMinutes != null) KeyValue('مدة التجهيز', '${o.prepMinutes} دقيقة'),
            if (o.courierName != null) KeyValue('الكابتن', o.courierName!),
            if (o.courierPhone != null) KeyValue('هاتف الكابتن', o.courierPhone!),
            if (o.rejectReason != null) KeyValue('سبب الرفض', o.rejectReason!, color: Brand.danger),
            if (o.items.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('فاتورة المنتجات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 6),
              for (final i in o.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Text('${i.quantity}×  ', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Expanded(child: Text(i.fullText + (i.notes == null ? '' : ' (${i.notes})'))),
                    Text(L.money(i.lineTotal)),
                  ]),
                ),
              const Divider(),
              if (o.discountTotal > 0) KeyValue('الخصم', L.money(-o.discountTotal)),
              KeyValue('المجموع', L.money(o.subtotal - o.discountTotal), bold: true),
              KeyValue('طريقة الدفع', L.payment(o.paymentMethod)),
            ],
            if (o.notes != null) ...[const SizedBox(height: 8), KeyValue('ملاحظات', o.notes!)],
          ]),
        ),
      ),
    );

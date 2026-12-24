import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

String _kindLabel(CourierTask t) => switch (t.kind) {
      'store_order' => 'طلب متجر',
      'store_courier_request' => 'توصيل لمتجر',
      _ => 'طرد',
    };

/// An offer: 20 seconds to accept, then it moves to the next captain.
class OfferCard extends StatelessWidget {
  const OfferCard({super.key, required this.task});
  final CourierTask task;

  @override
  Widget build(BuildContext context) {
    final t = task;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Brand.orange, width: 2)),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Text('طلب جديد!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Brand.orange)),
              const Spacer(),
              Ticking(
                every: const Duration(milliseconds: 250),
                builder: (_) {
                  final total = 20.0;
                  final left = t.offerExpiresAt == null
                      ? 0.0
                      : (t.offerExpiresAt!.difference(DateTime.now()).inMilliseconds / 1000).clamp(0, 99).toDouble();
                  return SizedBox(
                    width: 58,
                    height: 58,
                    child: Stack(alignment: Alignment.center, children: [
                      CircularProgressIndicator(
                        value: (left / total).clamp(0, 1),
                        strokeWidth: 6,
                        color: left <= 5 ? Brand.danger : Brand.orange,
                        backgroundColor: context.soft,
                      ),
                      Text('${left.ceil()}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    ]),
                  );
                },
              ),
            ]),
            Text(_kindLabel(t), style: const TextStyle(color: Brand.grey)),
            const SizedBox(height: 14),
            RouteSketch(
              from: t.storeName ?? t.pickupText ?? t.pickupArea ?? '',
              to: t.dropoffArea ?? '',
            ),
            const SizedBox(height: 14),
            if (t.offerDistanceM != null)
              KeyValue('المسافة لمكان الاستلام', t.offerDistanceM! < 1000
                  ? '${t.offerDistanceM!.round()} م'
                  : '${(t.offerDistanceM! / 1000).toStringAsFixed(1)} كم'),
            KeyValue('من', '${t.pickupArea ?? ''}${t.storeName != null ? ' · ${t.storeName}' : ''}'),
            KeyValue('إلى', t.dropoffArea ?? ''),
            if (t.expectedReadyAt != null) KeyValue('جاهز تقريبًا', L.time(t.expectedReadyAt!)),
            if (t.isParcel && t.parcelDescription != null) KeyValue('الغرض', t.parcelDescription!),
            KeyValue('أجرة التوصيل', L.money(t.deliveryFee), bold: true),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                  onPressed: () => runAction(context, () => context.backend.courierDecline(t.offerId!)),
                  child: const Text('رفض'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: Brand.success),
                  onPressed: () => runAction(context, () => context.backend.courierAccept(t.offerId!), success: 'تم قبول المهمة'),
                  child: const Text('قبول', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
              ),
            ]),
          ]),
        ),
      ),
      const Padding(
        padding: EdgeInsets.all(8),
        child: Text('رقم الزبون والعنوان الكامل بيظهروا بعد القبول.', textAlign: TextAlign.center, style: TextStyle(color: Brand.grey)),
      ),
    ]);
  }
}

/// The task in progress: go to the store → pick up → deliver.
class TaskView extends StatelessWidget {
  const TaskView({super.key, required this.task});
  final CourierTask task;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final pickedUp = t.status == 'picked_up';
    final waitingStore = t.kind == 'store_order' && t.status == 'preparing';
    return ListView(padding: const EdgeInsets.all(14), children: [
      Row(children: [
        Text('${_kindLabel(t)} #${t.number}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const Spacer(),
        Pill(pickedUp ? 'في الطريق للزبون' : 'في الطريق للاستلام', color: pickedUp ? Brand.info : Brand.orange),
      ]),
      const SizedBox(height: 10),
      RouteSketch(
        from: t.storeName ?? t.pickupText ?? '',
        to: t.dropoffArea ?? '',
        fromLat: t.pickupLat,
        fromLng: t.pickupLng,
        toLat: t.dropoffLat,
        toLng: t.dropoffLng,
      ),
      const SizedBox(height: 12),
      _Step(
        n: 1,
        done: pickedUp,
        title: t.storeName != null ? 'استلم من ${t.storeName}' : 'استلم الطرد',
        children: [
          if (t.pickupText != null && t.pickupText != t.storeName) Text(t.pickupText!),
          if (t.storePhone != null)
            Row(children: [
              Expanded(child: Text(t.storePhone!, textDirection: TextDirection.ltr, textAlign: TextAlign.start)),
              ContactButtons(phone: t.storePhone!),
            ]),
          if (t.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final i in t.items) Text('• ${i.quantity}× ${i.fullText}'),
          ],
          if (t.isParcel) ...[
            if (t.parcelDescription != null) Text('الغرض: ${t.parcelDescription}'),
            if (t.parcelFragile) const Text('⚠️ قابل للكسر', style: TextStyle(color: Brand.danger, fontWeight: FontWeight.w700)),
          ],
          if (!pickedUp && (t.payStoreAmount ?? 0) > 0)
            _Money('ادفع للمتجر', t.payStoreAmount!, context.ink),
          if (!pickedUp) ...[
            const SizedBox(height: 8),
            if (waitingStore)
              Text(
                  t.expectedReadyAt == null
                      ? 'الطلب قيد التجهيز في المتجر'
                      : 'الطلب قيد التجهيز، جاهز تقريبًا الساعة ${L.time(t.expectedReadyAt!)}',
                  style: const TextStyle(color: Color(0xFFB26A00), fontWeight: FontWeight.w700)),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('استلمت الطلب'),
              onPressed: waitingStore ? null : () => runAction(context, () => context.backend.courierPickup(t.id)),
            ),
          ],
        ],
      ),
      _Step(
        n: 2,
        done: false,
        active: pickedUp,
        title: 'سلّم إلى ${t.dropoffName ?? 'الزبون'}',
        children: [
          if (t.dropoffText != null) Text(t.dropoffText!),
          if (t.dropoffArea != null) Text(t.dropoffArea!, style: const TextStyle(color: Brand.grey)),
          if (t.dropoffPhone != null)
            Row(children: [
              Expanded(child: Text(t.dropoffPhone!, textDirection: TextDirection.ltr, textAlign: TextAlign.start)),
              ContactButtons(phone: t.dropoffPhone!, whatsappText: 'مرحبا، معك كابتن ${Brand.name} بخصوص طلبك رقم ${t.number}'),
            ]),
          if (t.notes != null)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: context.tint(const Color(0xFFFFF8D6)), borderRadius: BorderRadius.circular(8)),
              child: Text('ملاحظة: ${t.notes}'),
            ),
          if (t.collectFromCustomer > 0) _Money('اجمع من الزبون', t.collectFromCustomer, Brand.success),
          if (t.paymentMethod == 'card') const Text('الدفع بالبطاقة عبر جهاز الدفع', style: TextStyle(fontWeight: FontWeight.w700)),
          if (pickedUp) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: Brand.success),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('تم التسليم'),
              onPressed: () async {
                final ok = await confirm(context, 'تأكيد التسليم؟',
                    body: t.collectFromCustomer > 0 ? 'تأكد إنك استلمت ${L.money(t.collectFromCustomer)} من الزبون.' : null,
                    ok: 'تم التسليم');
                if (ok && context.mounted) {
                  await runAction(context, () => context.backend.courierDeliver(t.id), success: 'يعطيك العافية! تم التسليم');
                }
              },
            ),
          ],
        ],
      ),
      const SizedBox(height: 8),
      TextButton.icon(
        icon: const Icon(Icons.report_problem_outlined, color: Brand.danger),
        label: const Text('في مشكلة؟ بلّغ الإدارة', style: TextStyle(color: Brand.danger)),
        onPressed: () async {
          final msg = await askText(context, title: 'بلاغ للإدارة', hint: 'مثال: الزبون ما بيرد، العنوان غلط...', ok: 'إرسال', lines: 3);
          if (msg != null && context.mounted) {
            await runAction(context, () => context.backend.courierReportIssue(t.id, msg), success: 'وصل البلاغ للإدارة');
          }
        },
      ),
    ]);
  }
}

class _Money extends StatelessWidget {
  const _Money(this.label, this.amount, this.color);
  final String label;
  final double amount;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(Icons.payments_outlined, color: color),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(L.money(amount), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: color)),
        ]),
      );
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.children, this.done = false, this.active = true});
  final int n;
  final String title;
  final List<Widget> children;
  final bool done;
  final bool active;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: active || done ? 1 : .55,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: done ? Brand.success : Brand.orange,
                child: done ? const Icon(Icons.check, size: 16, color: Colors.white) : Text('$n', style: const TextStyle(color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  if (!done) ...children,
                ]),
              ),
            ]),
          ),
        ),
      );
}

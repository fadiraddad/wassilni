import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'schedule_sheet.dart';
import 'support_screen.dart';

/// «تتبع الطلب». Refreshes every 5 seconds while open, so the captain moves on
/// the map and the status never lags behind.
class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId, this.justPlaced = false});
  final String orderId;
  final bool justPlaced;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _TrackingBody(orderId: widget.orderId, justPlaced: widget.justPlaced);
}

class _TrackingBody extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  _TrackingBody({required this.orderId, this.justPlaced = false}); // not const: a new instance reloads
  final String orderId;
  final bool justPlaced;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('تتبع الطلب'))),
      body: Live<(Order, Map<String, dynamic>)>(
        load: (b) async => (await b.order(orderId), await b.tracking(orderId)),
        builder: (context, d) {
          final (o, t) = d;
          final courier = t['courier'] as Map?;
          final steps = _steps(o);
          final current = steps.lastIndexWhere((s) => s.done);
          final b = context.backend;
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (justPlaced && o.status == 'pending_store')
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: context.tint(const Color(0xFFE8F6EE)), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Icon(Icons.check_circle, color: Brand.success),
                  SizedBox(width: 8),
                  Expanded(child: Text(tr('تم إرسال طلبك! بنستنى المتجر يأكّده.'), style: TextStyle(fontWeight: FontWeight.w700))),
                ]),
              ),
            Row(children: [
              Expanded(
                child: Text(o.isParcel ? tr('طرد إلى {0}', [o.recipientName]) : (o.storeName ?? ''),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ),
              StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
            ]),
            Text(tr('طلب رقم #{0} · {1}', [o.number, L.dateTime(o.createdAt)]), style: const TextStyle(color: Brand.grey)),
            const SizedBox(height: 12),
            if (o.scheduledFor != null && !o.isFinished)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: context.tint(const Color(0xFFE8F1FF)), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Icon(Icons.event_available, color: Brand.info),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        o.fulfillment == 'pickup' ? tr('طلب مجدول، جاهز للاستلام {0}', [scheduleLabel(o.scheduledFor!)]) : tr('طلب مجدول، بيوصلك {0}', [scheduleLabel(o.scheduledFor!)]),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ]),
              ),

            // Live map: captain, pickup and delivery place
            if (!o.isFinished && o.fulfillment != 'pickup' &&
                (LiveMap.point(courier) != null || LiveMap.point(t['dropoff']) != null)) ...[
              LiveMap(
                captain: LiveMap.point(courier),
                pickup: LiveMap.point(t['pickup']),
                dropoff: LiveMap.point(t['dropoff']),
              ),
              if (courier != null && LiveMap.point(courier) == null)
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(tr('موقع الكابتن بيظهر على الخريطة أول ما يشغّل الموقع على تلفونه'),
                      style: TextStyle(color: Brand.grey, fontSize: 12)),
                ),
              const SizedBox(height: 12),
            ],

            // Admin proposed a change → customer decides
            if (o.pendingChange != null)
              Card(
                color: context.soft,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(tr(o.pendingChange!.fromStore ? 'المتجر ما عنده كل الأصناف' : 'تعديل مقترح على طلبك'),
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 4),
                    if (o.pendingChange!.fromStore) ...[
                      Text(tr('هدول مش متوفرين وبينشالوا من طلبك:')),
                      for (final i in o.items.indexed)
                        if (o.pendingChange!.removedItemIds.contains(i.$2.id ?? '#${i.$1}'))
                          Text('• ${i.$2.quantity}× ${i.$2.fullText}', style: const TextStyle(fontWeight: FontWeight.w700))
                        else
                          for (final a in o.pendingChange!.removedAddons)
                            if (a.itemId == (i.$2.id ?? '#${i.$1}'))
                              Text('• ${tr('{0} (من {1})', [a.name, '${i.$2.quantity}× ${i.$2.title}'])}',
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                    ] else
                      Text(o.pendingChange!.description),
                    if (o.pendingChange!.newTotal != null)
                      Text(tr('الإجمالي الجديد: {0}', [L.money(o.pendingChange!.newTotal!)]), style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => runAction(context, () => b.respondToChange(o.pendingChange!.id, true), success: tr('تمت الموافقة')),
                          child: Text(tr(o.pendingChange!.fromStore ? 'موافق، كمّل بدونهم' : 'موافق')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            if (o.pendingChange!.fromStore &&
                                !await confirm(context, tr('إلغاء الطلب؟'),
                                    body: tr('المتجر ما بيقدر يجهّزه كامل، فبينلغى الطلب كله.'), ok: tr('ألغِ الطلب'), danger: true)) {
                              return;
                            }
                            if (context.mounted) await runAction(context, () => b.respondToChange(o.pendingChange!.id, false));
                          },
                          child: Text(tr(o.pendingChange!.fromStore ? 'لا، ألغِ الطلب' : 'لا، خليه زي ما هو')),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),

            // Oversized parcel priced by admin → confirm
            if (o.awaitingPriceConfirmation)
              Card(
                color: context.soft,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(tr('تم تحديد سعر التوصيل'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    Text(tr('بعد الاتفاق معك، سعر توصيل الطرد بـ{0} هو {1}', [L.vehicle(o.vehicleType), L.money(o.deliveryFee)])),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () => runAction(context, () => b.confirmParcelPrice(o.id), success: tr('تم تأكيد الطلب')),
                      child: Text(tr('تأكيد الطلب بهذا السعر')),
                    ),
                  ]),
                ),
              ),

            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  for (var i = 0; i < steps.length; i++)
                    _StepRow(step: steps[i], isCurrent: i == current && !o.isFinished, isLast: i == steps.length - 1),
                ]),
              ),
            ),
            if (o.status == 'cancelled' || o.status == 'rejected')
              Card(
                color: context.tint(const Color(0xFFFFEDEB)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                      o.status == 'rejected'
                          ? tr('اعتذر المتجر عن الطلب ({0}). فريق {1} بيتواصل معك.', [o.rejectReason ?? '', Brand.name])
                          : tr('تم إلغاء الطلب{0}', [o.cancelReason != null ? ': ${o.cancelReason}' : '']),
                      style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w700)),
                ),
              ),
            if (courier != null) ...[
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const CircleAvatar(backgroundColor: Brand.orange, child: Icon(Icons.delivery_dining, color: Colors.white)),
                  title: Text(tr('الكابتن {0}', [courier['name']]), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${L.vehicle(courier['vehicle_type'] ?? 'motorcycle')} · ⭐ ${courier['rating'] ?? ''}'),
                ),
              ),
              if (o.status == 'picked_up')
                Container(
                  height: 140,
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(color: context.tint(const Color(0xFFEFF4F9)), borderRadius: BorderRadius.circular(16)),
                  child: Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.map_outlined, size: 36, color: Brand.info),
                      Text(tr('خريطة التتبع المباشر'), style: TextStyle(fontWeight: FontWeight.w700)),
                      Text(tr('تظهر عند ربط خرائط Google'), style: TextStyle(color: Brand.grey, fontSize: 12)),
                    ]),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  for (final i in o.items) KeyValue('${i.quantity} × ${i.fullText}', L.money(i.lineTotal)),
                  if (o.isParcel) ...[
                    KeyValue(tr('المحتويات'), o.parcelDescription ?? ''),
                    KeyValue(tr('الحجم'), L.parcelSize(o.parcelSize)),
                    KeyValue(tr('من'), o.pickupText ?? ''),
                    KeyValue(tr('إلى'), o.dropoffText ?? ''),
                    KeyValue(tr('يدفع التوصيل'), L.feePayer(o.feePayer)),
                  ],
                  if (o.items.isNotEmpty) const Divider(height: 20),
                  if (o.discountTotal > 0) KeyValue(tr('الخصم'), '- ${L.money(o.discountTotal)}', color: Brand.success),
                  if (o.couponDiscount > 0)
                    KeyValue(tr('كوبون {0}', [o.couponCode ?? '']), '- ${L.money(o.couponDiscount)}', color: Brand.success),
                  if (o.fulfillment == 'delivery') KeyValue(tr('رسوم التوصيل'), L.money(o.deliveryFee)),
                  if (o.deliveryDiscount > 0) KeyValue(tr('خصم التوصيل'), '- ${L.money(o.deliveryDiscount)}', color: Brand.success),
                  KeyValue(tr('طريقة الدفع'), L.payment(o.paymentMethod)),
                  KeyValue(tr('الإجمالي'), L.money(o.total), bold: true),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            if (o.status == 'delivered' && !o.rated && o.courierId != null)
              FilledButton.icon(
                icon: const Icon(Icons.star_outline),
                label: Text(tr('قيّم الكابتن (اختياري)')),
                onPressed: () => _rate(context, o),
              ),
            if (o.canCustomerCancel)
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Brand.danger),
                onPressed: () async {
                  if (await confirm(context, tr('إلغاء الطلب؟'),
                      body: tr('بتقدر تلغي الطلب قبل ما يقبله المتجر فقط.'), ok: tr('إلغاء الطلب'), danger: true)) {
                    if (context.mounted) await runAction(context, () => b.cancelMyOrder(o.id), success: tr('تم إلغاء الطلب'));
                  }
                },
                child: Text(tr('إلغاء الطلب')),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.support_agent),
              label: Text(tr('عندك مشكلة بالطلب؟ تواصل معنا')),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComplaintForm(order: o))),
            ),
          ]);
        },
      ),
    );
  }

  Future<void> _rate(BuildContext context, Order o) async {
    var stars = 5;
    final comment = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('كيف كانت التوصيلة؟')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  icon: Icon(i <= stars ? Icons.star : Icons.star_border, color: Brand.orange, size: 34),
                  onPressed: () => set(() => stars = i),
                ),
            ]),
            TextField(controller: comment, decoration: InputDecoration(hintText: tr('ملاحظة (اختياري)'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('لاحقًا'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('إرسال'))),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await runAction(context, () => context.backend.rateOrder(o.id, stars, comment: comment.text), success: tr('شكرًا لتقييمك!'));
    }
  }

  List<_Step> _steps(Order o) {
    const order = [
      'pending_review',
      'pending_store',
      'preparing',
      'ready',
      'awaiting_courier',
      'picked_up',
      'delivered',
    ];
    final s = o.status == 'on_hold' ? 'preparing' : o.status;
    final idx = order.indexOf(s);
    bool reached(String st) => idx >= order.indexOf(st) && idx >= 0;
    final hasCourier = o.courierId != null;
    if (o.isParcel) {
      return [
        _Step(tr('تم إرسال الطلب'), tr('وصل طلبك للإدارة'), true),
        if (o.parcelSize == 'oversized') _Step(tr('مراجعة الإدارة'), tr('تحديد السعر ووسيلة النقل'), reached('awaiting_courier')),
        _Step(tr('تم تعيين الكابتن'), tr('بنبحث عن أقرب كابتن متاح'), hasCourier || reached('picked_up'), tr('الكابتن في الطريق للاستلام')),
        _Step(tr('الكابتن استلم الطرد'), tr('الطرد في الطريق للمستلم'), reached('picked_up')),
        _Step(tr('تم التسليم'), tr('وصل الطرد للمستلم'), reached('delivered')),
      ];
    }
    if (o.fulfillment == 'pickup') {
      return [
        _Step(tr('تم إرسال الطلب'), tr('وصل الطلب للمتجر'), true),
        _Step(tr('المتجر أكد الطلب'), tr('بانتظار قبول المتجر وتحديد وقت التجهيز'), reached('preparing'), tr('المتجر قبل طلبك')),
        _Step(o.waitsForSchedule ? tr('طلبك مجدول') : tr('جارٍ تجهيز الطلب'), _prepText(o), reached('preparing')),
        _Step(tr('جاهز للاستلام'), tr('تفضل استلمه من المتجر'), reached('ready')),
        _Step(tr('تم الاستلام'), '', reached('delivered')),
      ];
    }
    return [
      _Step(tr('تم إرسال الطلب'), tr('وصل الطلب للمتجر والإدارة'), true),
      _Step(tr('المتجر أكد الطلب'), tr('بانتظار قبول المتجر وتحديد وقت التجهيز'), reached('preparing'), tr('المتجر قبل طلبك')),
      _Step(o.waitsForSchedule ? tr('طلبك مجدول') : tr('جارٍ تجهيز الطلب'), _prepText(o), reached('preparing')),
      _Step(tr('الطلب جاهز'), tr('أصبح جاهزًا للاستلام'), reached('ready')),
      _Step(tr('تم تعيين الكابتن'), tr('يظهر اسمه بعد قبول المهمة'), hasCourier, tr('قبل الكابتن المهمة')),
      _Step(tr('الطلب في الطريق إليك'), tr('الكابتن استلم طلبك'), reached('picked_up')),
      _Step(tr('تم تسليم الطلب'), tr('بالهنا والعافية!'), reached('delivered')),
    ];
  }
}

class _Step {
  final String title;
  final String _pending;
  final bool done;
  final String? _done;
  _Step(this.title, this._pending, this.done, [this._done]);
  String get subtitle => done ? (_done ?? _pending) : _pending;
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.isCurrent, required this.isLast});
  final _Step step;
  final bool isCurrent;
  final bool isLast;
  @override
  Widget build(BuildContext context) {
    final c = step.done ? Brand.orange : (context.isDark ? const Color(0xFF555555) : const Color(0xFFDDDDDD));
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(width: 16),
        Column(children: [
          const SizedBox(height: 10),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: step.done ? c : context.card, shape: BoxShape.circle, border: Border.all(color: c, width: 2)),
            child: step.done ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
          ),
          if (!isLast) Expanded(child: Container(width: 2, color: c)),
        ]),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(step.title,
                  style: TextStyle(
                      fontWeight: isCurrent ? FontWeight.w900 : FontWeight.w700,
                      color: step.done ? context.ink : Brand.grey,
                      fontSize: isCurrent ? 16 : 14)),
              if (step.subtitle.isNotEmpty && (step.done || isCurrent))
                Text(step.subtitle, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
            ]),
          ),
        ),
      ]),
    );
  }
}

String _prepText(Order o) {
  if (o.waitsForSchedule) return tr('المتجر بيبلّش يجهّزه {0}', [scheduleLabel(o.prepStartsAt!)]);
  return o.expectedReadyAt != null ? tr('جاهز تقريبًا الساعة {0}', [L.time(o.expectedReadyAt!)]) : tr('المتجر يحضّر طلبك');
}

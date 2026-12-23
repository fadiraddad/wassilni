import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'address_screens.dart';
import 'home_screen.dart';
import 'order_tracking_screen.dart';
import 'saved_cards_screen.dart';
import 'schedule_sheet.dart';
import 'store_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.storeId});
  final String storeId;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  String _fulfillment = 'delivery';
  String _payment = 'cash';
  DateTime? _scheduled;
  bool _busy = false;
  bool _checked = false;
  List<String> _warnings = [];
  final _couponCtl = TextEditingController();
  CouponQuote? _coupon; // applied coupon
  String? _couponBasis; // the cart it was checked on
  String? _couponError;
  bool _couponBusy = false;
  bool _hasGift = false; // a personal gift code works even when general coupons are off

  Future<void> _applyCoupon(String storeId, double products, double fee, String basis) async {
    final code = _couponCtl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _couponBusy = true;
      _couponError = null;
    });
    try {
      final q = await context.backend.checkCoupon(code: code, storeId: storeId, products: products, fee: fee);
      if (!mounted) return;
      setState(() {
        _coupon = q.ok ? q : null;
        _couponBasis = q.ok ? basis : null;
        _couponError = q.ok ? null : tr(q.message);
      });
    } catch (e) {
      if (mounted) setState(() => _couponError = e is AppException ? tr(e.message) : '$e');
    } finally {
      if (mounted) setState(() => _couponBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final u = BackendScope.read(context).currentUser;
    _name.text = u?.name ?? '';
    _phone.text = u?.phone ?? '';
    if (u != null) {
      BackendScope.read(context).myReferral().then((r) {
        if (mounted && r.coupons.any((g) => g.usable)) setState(() => _hasGift = true);
      }).catchError((_) {});
    }
  }

  Future<void> _checkCart(Backend b) async {
    if (_checked) return;
    _checked = true;
    final current = await b.products(widget.storeId);
    final addons = await b.storeAddons(widget.storeId);
    final msgs = carts.refresh(widget.storeId, current, addons);
    if (mounted && msgs.isNotEmpty) setState(() => _warnings = msgs);
  }

  Future<void> _place(Store store, double? fee) async {
    final addr = selectedAddress.value;
    if (_fulfillment == 'delivery' && addr == null) {
      await pickAddress(context);
      return;
    }
    setState(() => _busy = true);
    final b = context.backend;
    final nav = Navigator.of(context);
    Order? order;
    await runAction(context, () async {
      order = await b.placeOrder(
        storeId: store.id,
        lines: carts.lines(store.id),
        fulfillment: _fulfillment,
        addressId: addr?.id,
        customerName: _name.text,
        customerPhone: _phone.text,
        paymentMethod: _payment,
        notes: _notes.text,
        scheduledFor: _scheduled,
        couponCode: _coupon?.code,
      );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (order != null) {
      carts.clear(store.id);
      nav.pushReplacement(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: order!.id, justPlaced: true)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('سلة مشترياتك'))),
      body: ValueListenableBuilder<Address?>(
        valueListenable: selectedAddress,
        builder: (context, addr, _) => Live<(Store, PlatformSettings, double?, List<Area>, StoreDeliveryOffer?)>(
          load: (b) async {
            await _checkCart(b);
            final store = await b.store(widget.storeId);
            final fee = addr == null ? null : await b.quoteFee(store.areaId, addr.areaId);
            final settings = await b.settings();
            final offer = settings.freeDeliveryEnabled
                ? (await b.deliveryOffers()).where((o) => o.storeId == store.id).firstOrNull
                : null;
            return (store, settings, fee, await b.areas(), offer);
          },
          builder: (context, d) {
            final (store, settings, fee, areas, deliveryOffer) = d;
            return ListenableBuilder(
              listenable: carts,
              builder: (context, _) {
                final lines = carts.lines(store.id);
                if (lines.isEmpty) return Center(child: Text(tr('السلة فارغة')));
                final sub = carts.subtotal(store.id);
                final disc = carts.discount(store.id);
                final serves = addr == null || store.serves(addr.areaId);
                final deliveryFee = _fulfillment == 'delivery' ? (fee ?? 0) : 0.0;
                final storeDeliveryOff = deliveryOffer?.discountFor(sub - disc, deliveryFee) ?? 0.0;
                // a coupon counts only on the cart it was checked on
                final basis = '${sub - disc}|${deliveryFee - storeDeliveryOff}|$_fulfillment';
                final coupon = _coupon != null && _couponBasis == basis ? _coupon : null;
                final couponOff = coupon != null && !coupon.isDelivery ? coupon.discount : 0.0;
                final deliveryOff = storeDeliveryOff + (coupon != null && coupon.isDelivery ? coupon.discount : 0.0);
                final total = sub - disc - couponOff + deliveryFee - deliveryOff;
                final blocked = !store.isOpen && _scheduled == null;
                return ListView(padding: const EdgeInsets.all(16), children: [
                  if (_warnings.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(color: const Color(0xFFFFF8D6), borderRadius: BorderRadius.circular(12)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('انتبه، صار تغيير على سلتك:'), style: TextStyle(fontWeight: FontWeight.w800)),
                        for (final w in _warnings) Text('• $w'),
                      ]),
                    ),
                  Text(store.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(children: [
                      for (final l in lines)
                        ListTile(
                          title: Text(l.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([
                            if (l.addonsText != null) l.addonsText!,
                            tr('السعر: {0}', [L.money(l.unitFinal)]),
                          ].join('\n')),
                          isThreeLine: l.addonsText != null,
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            QtyStepper(qty: l.quantity, onChanged: (v) => carts.setQty(store.id, l.key, v)),
                          ]),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 'delivery', label: Text(tr('توصيل')), icon: Icon(Icons.delivery_dining)),
                      if (store.pickupEnabled)
                        ButtonSegment(value: 'pickup', label: Text(tr('استلام من المتجر')), icon: Icon(Icons.storefront)),
                    ],
                    selected: {_fulfillment},
                    onSelectionChanged: (v) => setState(() => _fulfillment = v.first),
                  ),
                  const SizedBox(height: 12),
                  if (_fulfillment == 'delivery')
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.location_on, color: Brand.orange),
                        title: Text(addr == null ? tr('اختر عنوان التوصيل') : addr.label),
                        subtitle: addr == null
                            ? null
                            : Text('${areas.where((a) => a.id == addr.areaId).firstOrNull?.name ?? ''} · ${addr.details}'),
                        trailing: Text(tr('تغيير'), style: TextStyle(color: Brand.orange, fontWeight: FontWeight.w700)),
                        onTap: () => pickAddress(context),
                      ),
                    ),
                  if (!serves)
                    Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(tr('هذا المتجر لا يوصّل إلى هذه المنطقة'), style: TextStyle(color: Brand.danger)),
                    ),
                  const SizedBox(height: 12),
                  TextField(controller: _name, decoration: InputDecoration(labelText: tr('الاسم الكامل'))),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                        labelText: tr('رقم الهاتف'), helperText: tr('يظهر للإدارة والكابتن فقط، المتجر يرى اسمك فقط')),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: _notes, maxLines: 2, decoration: InputDecoration(labelText: tr('ملاحظات للمتجر (اختياري)'))),
                  if (store.scheduledOrdersEnabled) ...[
                    const SizedBox(height: 16),
                    Text(_fulfillment == 'pickup' ? tr('وقت الاستلام') : tr('وقت التوصيل'),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                        child: _WhenOption(
                          icon: Icons.bolt,
                          title: tr('بأسرع وقت'),
                          subtitle: store.isOpen ? tr('خلال {0} دقيقة تقريبًا', [store.avgPrepMinutes + 15]) : tr('المتجر مسكّر هلأ'),
                          selected: _scheduled == null,
                          enabled: store.isOpen,
                          onTap: () => setState(() => _scheduled = null),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _WhenOption(
                          icon: Icons.event_outlined,
                          title: tr('حدّد وقت'),
                          subtitle: _scheduled == null ? tr('اليوم أو لبعدين') : scheduleLabel(_scheduled!),
                          selected: _scheduled != null,
                          onTap: () async {
                            final t = await pickScheduleTime(context, store, _fulfillment, _scheduled);
                            if (t != null && mounted) setState(() => _scheduled = t);
                          },
                        ),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 16),
                  Text(tr('طريقة الدفع'), style: TextStyle(fontWeight: FontWeight.w800)),
                  RadioGroup<String>(
                    groupValue: _payment,
                    onChanged: (v) => setState(() => _payment = v!),
                    child: Column(children: [
                      RadioListTile(value: 'cash', title: Text(tr('نقدًا عند الاستلام')), secondary: Icon(Icons.payments_outlined)),
                      if (settings.cardPaymentEnabled)
                        RadioListTile(
                            value: 'card', title: Text(tr('بطاقة (Visa) عند الاستلام')), secondary: Icon(Icons.credit_card)),
                    ]),
                  ),
                  if (settings.savedCardsEnabled)
                    ListTile(
                      enabled: false,
                      leading: const Icon(Icons.credit_score_outlined),
                      title: Text(defaultCardId.value == null
                          ? tr('الدفع أونلاين ببطاقة محفوظة')
                          : tr('الدفع أونلاين بالبطاقة •••• {0}', [savedCards.value.firstWhere((c) => c.id == defaultCardId.value).last4])),
                      subtitle: Text(tr('قريبًا')),
                    ),
                  if (settings.couponsEnabled || _hasGift) ...[
                    const SizedBox(height: 12),
                    Text(tr('عندك كود خصم؟'), style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _couponCtl,
                          textCapitalization: TextCapitalization.characters,
                          textDirection: TextDirection.ltr,
                          enabled: coupon == null,
                          decoration: InputDecoration(
                            hintText: tr('مثلًا WELCOME10'),
                            prefixIcon: const Icon(Icons.confirmation_number_outlined),
                            errorText: _couponError ??
                                (_coupon != null && coupon == null ? tr('تغيّرت السلة، اضغط «تطبيق» مرة تانية') : null),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      coupon == null
                          ? FilledButton(
                              onPressed: _couponBusy
                                  ? null
                                  : () => _applyCoupon(store.id, sub - disc, deliveryFee - storeDeliveryOff, basis),
                              child: Text(_couponBusy ? '...' : tr('تطبيق')),
                            )
                          : TextButton(
                              onPressed: () => setState(() {
                                _coupon = null;
                                _couponCtl.clear();
                              }),
                              child: Text(tr('إزالة')),
                            ),
                    ]),
                    if (coupon != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                            coupon.isDelivery
                                ? tr('✓ الكود {0}: توصيل مجاني', [coupon.code])
                                : tr('✓ الكود {0}: خصم {1}', [coupon.code, L.money(coupon.discount)]),
                            style: const TextStyle(color: Brand.success, fontWeight: FontWeight.w700)),
                      ),
                  ],
                  if (deliveryOffer != null && _fulfillment == 'delivery' && storeDeliveryOff == 0 && deliveryOffer.minOrder > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(tr('🛵 ضيف {0} كمان وبتاخد {1}', [L.money(deliveryOffer.minOrder - (sub - disc)), deliveryOffer.label]),
                          style: const TextStyle(color: Brand.orange, fontWeight: FontWeight.w700)),
                    ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(tr('ملخص الفاتورة'), style: TextStyle(fontWeight: FontWeight.w800))),
                        const SizedBox(height: 6),
                        KeyValue(tr('مجموع المنتجات'), L.money(sub)),
                        if (disc > 0) KeyValue(tr('الخصم'), '- ${L.money(disc)}', color: Brand.success),
                        if (_fulfillment == 'delivery')
                          KeyValue(tr('رسوم التوصيل'), fee == null ? (addr == null ? tr('اختر العنوان') : tr('غير متاح')) : L.money(fee)),
                        if (deliveryOff > 0)
                          KeyValue(deliveryOff >= deliveryFee ? tr('توصيل مجاني 🛵') : tr('خصم التوصيل'), '- ${L.money(deliveryOff)}',
                              color: Brand.success),
                        if (couponOff > 0) KeyValue(tr('كوبون {0}', [coupon!.code]), '- ${L.money(couponOff)}', color: Brand.success),
                        const Divider(height: 20),
                        KeyValue(tr('الإجمالي'), L.money(total), bold: true),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (blocked)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                          store.scheduledOrdersEnabled
                              ? tr('المتجر مغلق حاليًا. اختار «حدّد وقت» وجدول طلبك لوقت بيكون فيه فاتح.')
                              : tr('المتجر مغلق حاليًا، ما بتقدر تأكد الطلب قبل ما يفتح. سلتك محفوظة وبنذكّرك.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600)),
                    ),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    onPressed: _busy || blocked || !serves || (_fulfillment == 'delivery' && addr != null && fee == null)
                        ? null
                        : () => _place(store, fee),
                    child: Text(_busy ? tr('جارٍ الإرسال...') : '${_scheduled == null ? tr('تأكيد الطلب') : tr('جدولة الطلب')} · ${L.money(total)}'),
                  ),
                ]);
              },
            );
          },
        ),
      ),
    );
  }
}

class _WhenOption extends StatelessWidget {
  const _WhenOption(
      {required this.icon, required this.title, required this.subtitle, required this.selected, required this.onTap, this.enabled = true});
  final IconData icon;
  final String title, subtitle;
  final bool selected, enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .5,
        child: Material(
          color: selected ? Brand.orangeSoft : Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: selected ? Brand.orange : const Color(0xFFE5E5E5), width: selected ? 2 : 1)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: selected ? Brand.orange : Brand.grey),
                const SizedBox(height: 4),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
              ]),
            ),
          ),
        ),
      );
}

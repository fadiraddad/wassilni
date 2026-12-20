import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'address_screens.dart';
import 'home_screen.dart';
import 'order_tracking_screen.dart';
import 'saved_cards_screen.dart';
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

  @override
  void initState() {
    super.initState();
    final u = BackendScope.read(context).currentUser;
    _name.text = u?.name ?? '';
    _phone.text = u?.phone ?? '';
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
      appBar: AppBar(title: const Text('سلة مشترياتك')),
      body: ValueListenableBuilder<Address?>(
        valueListenable: selectedAddress,
        builder: (context, addr, _) => Live<(Store, PlatformSettings, double?, List<Area>)>(
          load: (b) async {
            await _checkCart(b);
            final store = await b.store(widget.storeId);
            final fee = addr == null ? null : await b.quoteFee(store.areaId, addr.areaId);
            return (store, await b.settings(), fee, await b.areas());
          },
          builder: (context, d) {
            final (store, settings, fee, areas) = d;
            return ListenableBuilder(
              listenable: carts,
              builder: (context, _) {
                final lines = carts.lines(store.id);
                if (lines.isEmpty) return const Center(child: Text('السلة فارغة'));
                final sub = carts.subtotal(store.id);
                final disc = carts.discount(store.id);
                final serves = addr == null || store.serves(addr.areaId);
                final deliveryFee = _fulfillment == 'delivery' ? (fee ?? 0) : 0.0;
                final total = sub - disc + deliveryFee;
                final blocked = !store.isOpen && _scheduled == null;
                return ListView(padding: const EdgeInsets.all(16), children: [
                  if (_warnings.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(color: const Color(0xFFFFF8D6), borderRadius: BorderRadius.circular(12)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('انتبه، صار تغيير على سلتك:', style: TextStyle(fontWeight: FontWeight.w800)),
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
                            'السعر: ${L.money(l.unitFinal)}',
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
                      const ButtonSegment(value: 'delivery', label: Text('توصيل'), icon: Icon(Icons.delivery_dining)),
                      if (store.pickupEnabled)
                        const ButtonSegment(value: 'pickup', label: Text('استلام من المتجر'), icon: Icon(Icons.storefront)),
                    ],
                    selected: {_fulfillment},
                    onSelectionChanged: (v) => setState(() => _fulfillment = v.first),
                  ),
                  const SizedBox(height: 12),
                  if (_fulfillment == 'delivery')
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.location_on, color: Brand.orange),
                        title: Text(addr == null ? 'اختر عنوان التوصيل' : addr.label),
                        subtitle: addr == null
                            ? null
                            : Text('${areas.where((a) => a.id == addr.areaId).firstOrNull?.name ?? ''} · ${addr.details}'),
                        trailing: const Text('تغيير', style: TextStyle(color: Brand.orange, fontWeight: FontWeight.w700)),
                        onTap: () => pickAddress(context),
                      ),
                    ),
                  if (!serves)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text('هذا المتجر لا يوصّل إلى هذه المنطقة', style: TextStyle(color: Brand.danger)),
                    ),
                  const SizedBox(height: 12),
                  TextField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                        labelText: 'رقم الهاتف', helperText: 'يظهر للإدارة والكابتن فقط، المتجر يرى اسمك فقط'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: _notes, maxLines: 2, decoration: const InputDecoration(labelText: 'ملاحظات للمتجر (اختياري)')),
                  if (store.scheduledOrdersEnabled) ...[
                    const SizedBox(height: 10),
                    Card(
                      child: SwitchListTile(
                        title: const Text('جدولة الطلب لوقت لاحق'),
                        subtitle: _scheduled == null ? null : Text(L.dateTime(_scheduled!)),
                        value: _scheduled != null,
                        onChanged: (v) async {
                          if (!v) return setState(() => _scheduled = null);
                          final now = DateTime.now();
                          final date = await showDatePicker(
                              context: context, firstDate: now, lastDate: now.add(const Duration(days: 7)), initialDate: now);
                          if (date == null || !context.mounted) return;
                          final t = await showTimePicker(
                              context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
                          if (t == null) return;
                          setState(() => _scheduled = DateTime(date.year, date.month, date.day, t.hour, t.minute));
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('طريقة الدفع', style: TextStyle(fontWeight: FontWeight.w800)),
                  RadioGroup<String>(
                    groupValue: _payment,
                    onChanged: (v) => setState(() => _payment = v!),
                    child: Column(children: [
                      const RadioListTile(value: 'cash', title: Text('نقدًا عند الاستلام'), secondary: Icon(Icons.payments_outlined)),
                      if (settings.cardPaymentEnabled)
                        const RadioListTile(
                            value: 'card', title: Text('بطاقة (Visa) عند الاستلام'), secondary: Icon(Icons.credit_card)),
                    ]),
                  ),
                  if (savedCardsEnabled(context))
                    ListTile(
                      enabled: false,
                      leading: const Icon(Icons.credit_score_outlined),
                      title: Text(defaultCardId.value == null
                          ? 'الدفع أونلاين ببطاقة محفوظة'
                          : 'الدفع أونلاين بالبطاقة •••• ${savedCards.value.firstWhere((c) => c.id == defaultCardId.value).last4}'),
                      subtitle: const Text('قريبًا'),
                    ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        const Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text('ملخص الفاتورة', style: TextStyle(fontWeight: FontWeight.w800))),
                        const SizedBox(height: 6),
                        KeyValue('مجموع المنتجات', L.money(sub)),
                        if (disc > 0) KeyValue('الخصم', '- ${L.money(disc)}', color: Brand.success),
                        if (_fulfillment == 'delivery')
                          KeyValue('رسوم التوصيل', fee == null ? (addr == null ? 'اختر العنوان' : 'غير متاح') : L.money(fee)),
                        const Divider(height: 20),
                        KeyValue('الإجمالي', L.money(total), bold: true),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (blocked)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('المتجر مغلق حاليًا، ما بتقدر تأكد الطلب قبل ما يفتح. سلتك محفوظة وبنذكّرك.',
                          textAlign: TextAlign.center, style: TextStyle(color: Brand.danger, fontWeight: FontWeight.w600)),
                    ),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                    onPressed: _busy || blocked || !serves || (_fulfillment == 'delivery' && addr != null && fee == null)
                        ? null
                        : () => _place(store, fee),
                    child: Text(_busy ? 'جارٍ الإرسال...' : 'تأكيد الطلب · ${L.money(total)}'),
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

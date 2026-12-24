import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'order_tracking_screen.dart';

/// «اطلب كابتن» — send a personal parcel.
class ParcelScreen extends StatefulWidget {
  const ParcelScreen({super.key});
  @override
  State<ParcelScreen> createState() => _ParcelScreenState();
}

class _ParcelScreenState extends State<ParcelScreen> {
  final _pickupText = TextEditingController();
  final _dropoffText = TextEditingController();
  final _recipient = TextEditingController();
  final _recipientPhone = TextEditingController();
  final _description = TextEditingController();
  final _notes = TextEditingController();
  String? _from;
  String? _to;
  String _size = 'small';
  bool _fragile = false;
  String _payer = 'customer';
  bool _busy = false;

  Future<void> _submit() async {
    final b = context.backend;
    final u = b.currentUser!;
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    Order? o;
    await runAction(context, () async {
      if (_from == null || _to == null) throw AppException(tr('اختر منطقة الاستلام والتسليم'));
      o = await b.createParcel(
        pickup: Place(areaId: _from!, text: _pickupText.text.trim()),
        dropoff: Place(areaId: _to!, text: _dropoffText.text.trim()),
        recipientName: _recipient.text,
        recipientPhone: _recipientPhone.text,
        description: _description.text,
        size: _size,
        fragile: _fragile,
        customerName: u.name,
        customerPhone: u.phone,
        feePayer: _payer,
        paymentMethod: 'cash',
        notes: _notes.text,
      );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (o != null) nav.pushReplacement(MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: o!.id)));
  }

  Widget _areaPicker(String label, List<Area> areas, String? value, ValueChanged<String> onChanged, TextEditingController text) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              for (final a in areas)
                ChoiceChip(
                  label: Text(a.name),
                  selected: value == a.id,
                  selectedColor: Brand.orange,
                  labelStyle: TextStyle(color: value == a.id ? Colors.white : null),
                  onSelected: (_) => onChanged(a.id),
                ),
            ]),
            const SizedBox(height: 8),
            TextField(controller: text, decoration: InputDecoration(hintText: tr('وصف المكان بالتفصيل'))),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('إرسال طرد'))),
      body: Live<(List<Area>, PlatformSettings, double?)>(
        load: (b) async =>
            (await b.areas(), await b.settings(), (_from != null && _to != null) ? await b.quoteFee(_from!, _to!) : null),
        builder: (context, d) {
          final (areas, settings, fee) = d;
          if (!settings.personalParcelEnabled) {
            return Center(child: Text(tr('خدمة إرسال الطرود متوقفة حاليًا')));
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(tr('الكابتن بيستلم الغرض منك وبيوصله لأي حدا داخل مناطق التوصيل.'), style: TextStyle(color: Brand.grey)),
            const SizedBox(height: 12),
            _areaPicker(tr('من وين نستلم؟'), areas, _from, (v) => setState(() => _from = v), _pickupText),
            const SizedBox(height: 8),
            _areaPicker(tr('لوين نوصّل؟'), areas, _to, (v) => setState(() => _to = v), _dropoffText),
            const SizedBox(height: 12),
            TextField(controller: _recipient, decoration: InputDecoration(labelText: tr('اسم المستلم'))),
            const SizedBox(height: 8),
            TextField(
                controller: _recipientPhone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('رقم هاتف المستلم'))),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              decoration: InputDecoration(labelText: tr('شو محتويات الطرد؟ (إلزامي)'), hintText: tr('مثال: أوراق، ملابس، علبة حلو')),
            ),
            const SizedBox(height: 12),
            Text(tr('حجم الطرد'), style: TextStyle(fontWeight: FontWeight.w800)),
            RadioGroup<String>(
              groupValue: _size,
              onChanged: (v) => setState(() => _size = v!),
              child: Column(children: [
                for (final s in ['small', 'medium', 'large', 'oversized'])
                  RadioListTile(value: s, title: Text(L.parcelSize(s)), dense: true),
              ]),
            ),
            if (_size == 'oversized')
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: context.tint(const Color(0xFFFFF8D6)), borderRadius: BorderRadius.circular(12)),
                child: Text(tr('الطرود الكبيرة جدًا بتحتاج سيارة. بعد ما تبعت الطلب، الإدارة بتتواصل معك لتتفقوا على السعر، وبيظهرلك السعر لتأكده.')),
              ),
            SwitchListTile(title: Text(tr('قابل للكسر')), value: _fragile, onChanged: (v) => setState(() => _fragile = v)),
            Text(tr('مين بيدفع أجرة التوصيل؟'), style: TextStyle(fontWeight: FontWeight.w800)),
            RadioGroup<String>(
              groupValue: _payer,
              onChanged: (v) => setState(() => _payer = v!),
              child: Column(children: [
                RadioListTile(value: 'customer', title: Text(tr('أنا (نقدًا للكابتن عند الاستلام)')), dense: true),
                RadioListTile(value: 'recipient', title: Text(tr('المستلم (نقدًا عند التسليم)')), dense: true),
              ]),
            ),
            TextField(controller: _notes, decoration: InputDecoration(labelText: tr('ملاحظات إضافية'))),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: KeyValue(
                  tr('أجرة التوصيل'),
                  _size == 'oversized'
                      ? tr('تُحدد بالاتفاق')
                      : fee == null
                          ? (_from == null || _to == null ? tr('اختر المناطق') : tr('غير متاح'))
                          : L.money(fee),
                  bold: true,
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: _busy ? null : _submit,
              child: Text(tr('اطلب كابتن')),
            ),
          ]);
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «اطلب كابتن»: the store sends an outside order with a platform captain.
class RequestCourierScreen extends StatefulWidget {
  const RequestCourierScreen({super.key, required this.storeId, required this.storeName, this.storeAreaId});
  final String storeId;
  final String storeName;
  final String? storeAreaId;
  @override
  State<RequestCourierScreen> createState() => _RequestCourierScreenState();
}

class _RequestCourierScreenState extends State<RequestCourierScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _desc = TextEditingController();
  final _notes = TextEditingController();
  String? _area;
  String _payer = 'recipient';
  double? _fee;
  bool _busy = false;

  Future<void> _quote(List<Area> areas, String? storeArea) async {
    if (_area == null) return;
    final from = storeArea ?? areas.first.id;
    final f = await context.backend.quoteFee(from, _area!);
    if (mounted) setState(() => _fee = f);
  }

  Future<void> _send() async {
    if (_area == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اختر منطقة التوصيل')));
      return;
    }
    setState(() => _busy = true);
    final ok = await runAction(
        context,
        () => context.backend.storeRequestCourier(
              storeId: widget.storeId,
              dropoff: Place(areaId: _area!, text: _address.text.trim()),
              recipientName: _name.text.trim(),
              recipientPhone: _phone.text.trim(),
              description: _desc.text.trim(),
              feePayer: _payer,
              notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
            ),
        success: 'تم إرسال الطلب، بنبحث عن أقرب كابتن');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('اطلب كابتن')),
      body: Live<List<Area>>(
        load: (b) => b.areas(),
        builder: (context, areas) => ListView(padding: const EdgeInsets.all(18), children: [
          const Text('لطلب جاء من خارج التطبيق (هاتف أو واتساب). كابتن المنصة بيستلمه من عندك ويوصله.',
              style: TextStyle(color: Brand.grey)),
          const SizedBox(height: 16),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المستلم')),
          const SizedBox(height: 10),
          TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'رقم هاتف المستلم')),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _area,
            decoration: const InputDecoration(labelText: 'منطقة التوصيل'),
            items: [for (final a in areas) DropdownMenuItem(value: a.id, child: Text(a.name))],
            onChanged: (v) {
              setState(() => _area = v);
              _quote(areas, widget.storeAreaId);
            },
          ),
          const SizedBox(height: 10),
          TextField(controller: _address, decoration: const InputDecoration(labelText: 'العنوان بالتفصيل', hintText: 'الحارة، أقرب معلم')),
          const SizedBox(height: 10),
          TextField(controller: _desc, decoration: const InputDecoration(labelText: 'شو الطلب؟', hintText: 'مثال: كيس فيه 3 وجبات')),
          const SizedBox(height: 14),
          const Text('مين بيدفع أجرة التوصيل؟', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'recipient', label: Text('المستلم')),
              ButtonSegment(value: 'store', label: Text('المتجر')),
            ],
            selected: {_payer},
            onSelectionChanged: (v) => setState(() => _payer = v.first),
          ),
          const SizedBox(height: 10),
          TextField(controller: _notes, decoration: const InputDecoration(labelText: 'ملاحظات للكابتن (اختياري)')),
          const SizedBox(height: 16),
          if (_fee != null)
            Card(color: Brand.orangeSoft, child: Padding(padding: const EdgeInsets.all(12), child: KeyValue('أجرة التوصيل', L.money(_fee!), bold: true))),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.delivery_dining),
            label: const Text('اطلب الكابتن'),
            onPressed: _busy ? null : _send,
          ),
        ]),
      ),
    );
  }
}

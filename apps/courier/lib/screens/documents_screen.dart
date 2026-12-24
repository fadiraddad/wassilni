import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «الرخصة والهوية»: the captain photographs his licence and ID and sends them to the admin team.
class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الرخصة والهوية')),
      // a list, because Live waits while its data is null (null = never sent)
      body: Live<List<CourierDocuments>>(
        load: (b) async => [?await b.myCourierDocuments()],
        builder: (context, l) => ListView(padding: const EdgeInsets.all(14), children: [
          _Status(last: l.firstOrNull),
          const SizedBox(height: 12),
          _SendForm(last: l.firstOrNull),
        ]),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.last});
  final CourierDocuments? last;

  @override
  Widget build(BuildContext context) {
    final d = last;
    final (Color bg, Color fg, IconData icon, String title, String body) = switch (d?.status) {
      null => (context.page, Brand.grey, Icons.badge_outlined, 'ما بعتت صور الرخصة والهوية لسا',
          'صوّرهم وابعتهم، والإدارة بتراجعهم.'),
      'pending' => (context.soft, Brand.orange, Icons.hourglass_top, 'وصلت الصور للإدارة',
          'بعتتها ${L.ago(d!.createdAt)}. بيوصلك إشعار لما يراجعوها.'),
      'approved' => (context.tint(const Color(0xFFE8F5E9)), Brand.success, Icons.verified, 'أوراقك معتمدة',
          'الرخصة سارية لـ ${L.date(d!.licenseExpiry)}. لما تجددها ابعت صورها الجديدة من هون.'),
      _ => (context.tint(const Color(0xFFFFEBEE)), Brand.danger, Icons.error_outline, 'الصور بحاجة لتعديل',
          d!.rejectReason == null ? 'صوّرهم من جديد وابعتهم.' : 'السبب: ${d.rejectReason}'),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: fg, size: 30),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: fg)),
            const SizedBox(height: 2),
            Text(body),
          ]),
        ),
      ]),
    );
  }
}

class _Photo {
  _Photo(this.bytes, this.type);
  final Uint8List bytes;
  final String type;
}

class _SendForm extends StatefulWidget {
  const _SendForm({required this.last});
  final CourierDocuments? last;
  @override
  State<_SendForm> createState() => _SendFormState();
}

class _SendFormState extends State<_SendForm> {
  final _photos = <String, _Photo>{};
  late final _number = TextEditingController(text: widget.last?.licenseNumber ?? '');
  late final _nationalId = TextEditingController(text: widget.last?.nationalId ?? '');
  DateTime? _expiry;
  bool _sending = false;

  static const _slots = [
    ('license_front', 'الرخصة: الوجه', true),
    ('license_back', 'الرخصة: الظهر', false),
    ('id_card', 'الهوية', true),
  ];

  @override
  void dispose() {
    _number.dispose();
    _nationalId.dispose();
    super.dispose();
  }

  Future<void> _pick(String kind) async {
    final camera = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('صوّر بالكاميرا'),
              onTap: () => Navigator.pop(context, true)),
          ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختار من الصور'),
              onTap: () => Navigator.pop(context, false)),
        ]),
      ),
    );
    if (camera == null) return;
    try {
      final p = await pickPhoto(camera: camera);
      if (p != null && mounted) setState(() => _photos[kind] = _Photo(p.bytes, p.type));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ما قدرنا نفتح الكاميرا أو الصور')));
      }
    }
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      helpText: 'تاريخ انتهاء الرخصة',
      firstDate: now.add(const Duration(days: 1)),
      lastDate: DateTime(now.year + 15),
      initialDate: _expiry ?? now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _expiry = d);
  }

  Future<void> _send() async {
    if (!_photos.containsKey('license_front') || !_photos.containsKey('id_card')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('صوّر وجه الرخصة والهوية')));
      return;
    }
    if (_expiry == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اختار تاريخ انتهاء الرخصة')));
      return;
    }
    final b = context.backend;
    setState(() => _sending = true);
    final ok = await runAction(context, () async {
      final paths = <String, String>{};
      for (final e in _photos.entries) {
        paths[e.key] = await b.uploadCourierDocument(e.key, e.value.bytes, contentType: e.value.type);
      }
      await b.submitCourierDocuments(
        licenseFront: paths['license_front']!,
        licenseBack: paths['license_back'],
        idCard: paths['id_card']!,
        licenseNumber: _number.text.trim(),
        licenseExpiry: _expiry!,
        nationalId: _nationalId.text.trim(),
      );
    }, success: 'انبعتت الصور للإدارة');
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (ok) _photos.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final again = widget.last != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(again ? 'ابعت صور جديدة' : 'صوّر أوراقك',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 2),
          const Text('صوّر كل ورقة لحالها، على سطح فاتح، وتأكد إن الكتابة واضحة.',
              style: TextStyle(color: Brand.grey, fontSize: 12.5)),
          const SizedBox(height: 12),
          Row(children: [
            for (final (kind, label, required) in _slots) ...[
              Expanded(child: _slot(kind, label, required)),
              if (kind != 'id_card') const SizedBox(width: 8),
            ],
          ]),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.event),
            label: Text(_expiry == null ? 'تاريخ انتهاء الرخصة' : 'الرخصة تنتهي ${L.date(_expiry!)}'),
            onPressed: _pickExpiry,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _number,
            decoration: const InputDecoration(labelText: 'رقم الرخصة (اختياري)', prefixIcon: Icon(Icons.badge_outlined)),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _nationalId,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'رقم الهوية (اختياري)', prefixIcon: Icon(Icons.perm_identity)),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
            label: const Text('ابعت للإدارة'),
            onPressed: _sending ? null : _send,
          ),
        ]),
      ),
    );
  }

  Widget _slot(String kind, String label, bool required) {
    final p = _photos[kind];
    return InkWell(
      onTap: _sending ? null : () => _pick(kind),
      borderRadius: BorderRadius.circular(12),
      child: Column(children: [
        AspectRatio(
          aspectRatio: 1.4,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.page,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p != null ? Brand.success : context.line, width: p != null ? 2 : 1),
            ),
            child: p != null
                ? Image.memory(p.bytes, fit: BoxFit.cover)
                : const Icon(Icons.add_a_photo_outlined, color: Brand.grey, size: 28),
          ),
        ),
        const SizedBox(height: 4),
        Text(required ? label : '$label (اختياري)',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

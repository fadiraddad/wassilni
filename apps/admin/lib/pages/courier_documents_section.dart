import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «أوراق بانتظار المراجعة»: licence and ID photos captains sent from the app.
class CourierDocumentsSection extends StatelessWidget {
  const CourierDocumentsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<List<CourierDocuments>>(
      load: (b) => b.courierDocumentRequests(),
      builder: (context, list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.badge_outlined, color: Brand.orange),
              const SizedBox(width: 6),
              Text('أوراق بانتظار المراجعة (${list.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 14, runSpacing: 14, children: [for (final d in list) _DocsCard(docs: d)]),
          ]),
        );
      },
    );
  }
}

class _DocsCard extends StatelessWidget {
  const _DocsCard({required this.docs});
  final CourierDocuments docs;

  @override
  Widget build(BuildContext context) {
    final d = docs;
    final b = context.backend;
    return SizedBox(
      width: 420,
      child: Card(
        color: Brand.orangeSoft,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.courierName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('${d.courierPhone} · بعتها ${L.ago(d.createdAt)}', style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _Thumb(path: d.licenseFront, label: 'الرخصة: الوجه')),
              const SizedBox(width: 8),
              Expanded(child: d.licenseBack == null ? const SizedBox() : _Thumb(path: d.licenseBack!, label: 'الرخصة: الظهر')),
              const SizedBox(width: 8),
              Expanded(child: _Thumb(path: d.idCard, label: 'الهوية')),
            ]),
            const SizedBox(height: 10),
            KeyValue('تنتهي الرخصة', L.date(d.licenseExpiry)),
            KeyValue('رقم الرخصة', d.licenseNumber ?? '-'),
            KeyValue('رقم الهوية', d.nationalId ?? '-'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.verified_outlined),
                  label: const Text('اعتماد'),
                  onPressed: () => runAction(context, () => b.reviewCourierDocuments(d.id, approve: true),
                      success: 'تم اعتماد أوراق ${d.courierName}'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.undo),
                  label: const Text('رفض مع السبب'),
                  onPressed: () async {
                    final r = await askText(context, title: 'شو لازم يصلّح الكابتن؟', ok: 'رفض');
                    if (r != null && context.mounted) {
                      await runAction(context, () => b.reviewCourierDocuments(d.id, approve: false, reason: r),
                          success: 'انبعت السبب للكابتن');
                    }
                  },
                ),
              ),
            ]),
            const SizedBox(height: 4),
            const Text('الاعتماد بيحفظ تاريخ الرخصة الجديد، وبيرجّع الكابتن إذا كان موقوف بسبب انتهاء الرخصة.',
                style: TextStyle(color: Brand.grey, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }
}

/// A document photo (private link fetched on demand); tap to see it big.
class _Thumb extends StatefulWidget {
  const _Thumb({required this.path, required this.label});
  final String path;
  final String label;
  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  late final Future<String> _url = context.backend.courierDocumentUrl(widget.path);

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    return FutureBuilder<String>(
      future: _url,
      builder: (context, snap) {
        final url = snap.data;
        return InkWell(
          onTap: url == null
              ? null
              : () => showDialog<void>(
                    context: context,
                    builder: (_) => Dialog(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                        Flexible(child: InteractiveViewer(maxScale: 5, child: Image.network(url, fit: BoxFit.contain))),
                        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
                      ]),
                    ),
                  ),
          child: Column(children: [
            AspectRatio(
              aspectRatio: 1.4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: url == null
                    ? Container(color: Colors.white, child: const Center(child: CircularProgressIndicator(strokeWidth: 2)))
                    : Image.network(url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(color: Colors.white, child: const Icon(Icons.broken_image))),
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11.5)),
          ]),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Round support button over every tab: WhatsApp the admin, or send them a note.
class StoreSupportButton extends StatelessWidget {
  const StoreSupportButton({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.small(
      heroTag: 'store-support',
      backgroundColor: Brand.orange,
      foregroundColor: Colors.white,
      tooltip: 'الدعم',
      shape: const CircleBorder(),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('بدك مساعدة؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            ),
            ListTile(
              leading: CircleAvatar(
                  backgroundColor: context.tint(const Color(0xFFE3F6EA)), child: const Icon(Icons.chat, color: Color(0xFF128C3E))),
              title: const Text('واتساب الإدارة', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('رد سريع من فريق الدعم'),
              onTap: () async {
                Navigator.pop(ctx);
                final s = await context.backend.settings();
                await openWhatsApp(s.supportWhatsapp);
              },
            ),
            ListTile(
              leading: CircleAvatar(backgroundColor: context.soft, child: const Icon(Icons.edit_note, color: Brand.orange)),
              title: const Text('إرسال ملاحظة للإدارة', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('بتوصل للوحة الإدارة بقسم الشكاوى والدعم'),
              onTap: () async {
                Navigator.pop(ctx);
                final text = await askText(context, title: 'ملاحظة للإدارة', hint: 'اكتب التفاصيل', ok: 'إرسال', lines: 4);
                if (text == null || !context.mounted) return;
                await runAction(context, () => context.backend.submitComplaint(subject: 'ملاحظة من متجر', body: text),
                    success: 'وصلت ملاحظتك للإدارة');
              },
            ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
      child: const Icon(Icons.support_agent),
    );
  }
}

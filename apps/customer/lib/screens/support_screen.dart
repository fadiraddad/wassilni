import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «المساعدة والدعم»: messages and WhatsApp only (no phone calls).
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('المساعدة والدعم'))),
      body: Live<(PlatformSettings, List<Complaint>)>(
        load: (b) async => (await b.settings(), await b.myComplaints()),
        builder: (context, d) {
          final (s, complaints) = d;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(s.supportMessage, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: CircleAvatar(backgroundColor: context.soft, child: const Icon(Icons.mail_outline, color: Brand.orange)),
                title: Text(tr('مراسلة إدارة {0}', [Brand.name]), style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(tr('أرسل رسالة أو شكوى مباشرة للإدارة')),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComplaintForm())),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: CircleAvatar(backgroundColor: context.tint(const Color(0xFFE7F8EE)), child: const Icon(Icons.chat, color: Color(0xFF25D366))),
                title: Text(tr('دردشة واتساب'), style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(s.supportWhatsapp, textDirection: TextDirection.ltr, textAlign: TextAlign.end),
                onTap: () {
                  final n = s.supportWhatsapp.replaceAll(RegExp(r'\D'), '');
                  launchUrl(Uri.parse('https://wa.me/$n'), mode: LaunchMode.externalApplication);
                },
              ),
            ),
            if (complaints.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(tr('رسائلي'), style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final c in complaints)
                Card(
                  child: ExpansionTile(
                    title: Text('#${c.number} ${c.subject}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(L.complaintStatus(c.status)),
                    children: [
                      for (final m in c.messages.where((m) => !m.isInternal))
                        ListTile(
                          dense: true,
                          leading: Icon(m.fromAdmin ? Icons.support_agent : Icons.person, color: m.fromAdmin ? Brand.orange : Brand.grey),
                          title: Text(m.body),
                          subtitle: Text(L.ago(m.at)),
                        ),
                    ],
                  ),
                ),
            ],
          ]);
        },
      ),
    );
  }
}

class ComplaintForm extends StatefulWidget {
  const ComplaintForm({super.key, this.order});
  final Order? order;
  @override
  State<ComplaintForm> createState() => _ComplaintFormState();
}

class _ComplaintFormState extends State<ComplaintForm> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _category = 'other';

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(title: Text(tr('مراسلة الإدارة'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (o != null) Text(tr('بخصوص الطلب #{0}', [o.number]), style: const TextStyle(color: Brand.grey)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in ['late_order', 'missing_items', 'bad_behavior', 'payment', 'app_problem', 'other'])
            ChoiceChip(label: Text(L.complaintCategory(c)), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _subject, decoration: InputDecoration(labelText: tr('العنوان'))),
        const SizedBox(height: 8),
        TextField(controller: _body, maxLines: 5, decoration: InputDecoration(labelText: tr('اكتب رسالتك'))),
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () async {
            final nav = Navigator.of(context);
            final ok = await runAction(
              context,
              () => context.backend.submitComplaint(
                  subject: _subject.text.isEmpty ? L.complaintCategory(_category) : _subject.text,
                  body: _body.text,
                  category: _category,
                  orderId: o?.id),
              success: tr('وصلت رسالتك للإدارة، بنرد عليك بأقرب وقت'),
            );
            if (ok) nav.pop();
          },
          child: Text(tr('إرسال')),
        ),
      ]),
    );
  }
}

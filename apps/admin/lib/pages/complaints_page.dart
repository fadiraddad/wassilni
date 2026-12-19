import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';

class ComplaintsPage extends StatelessWidget {
  const ComplaintsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'الشكاوى والدعم',
      subtitle: 'شكاوى الزبائن والمتاجر والكباتن. كل شكوى لها رقم وسجل كامل.',
      child: Live<List<Complaint>>(
        load: (b) => b.allComplaints(),
        builder: (context, list) => list.isEmpty
            ? const Card(child: Padding(padding: EdgeInsets.all(40), child: Text('لا يوجد شكاوى', textAlign: TextAlign.center)))
            : Card(
                child: Column(children: [
                  for (final c in list)
                    ListTile(
                      leading: CircleAvatar(backgroundColor: Brand.orangeSoft, child: Text('${c.number}', style: const TextStyle(fontSize: 11))),
                      title: Text(c.subject, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          '${L.role(c.submitterRole)}: ${c.submitterName ?? ''} · ${L.complaintCategory(c.category)}${c.orderNumber != null ? ' · طلب #${c.orderNumber}' : ''} · ${L.ago(c.createdAt)}'),
                      trailing: Pill(L.complaintStatus(c.status),
                          color: c.status == 'new' ? Brand.danger : (c.status == 'resolved' || c.status == 'closed') ? Brand.success : Brand.orange),
                      onTap: () => showDialog(context: context, builder: (_) => _ComplaintDialog(complaintId: c.id)),
                    ),
                ]),
              ),
      ),
    );
  }
}

class _ComplaintDialog extends StatefulWidget {
  const _ComplaintDialog({required this.complaintId});
  final String complaintId;
  @override
  State<_ComplaintDialog> createState() => _ComplaintDialogState();
}

class _ComplaintDialogState extends State<_ComplaintDialog> {
  final _reply = TextEditingController();
  bool _internal = false;

  @override
  Widget build(BuildContext context) {
    return Live<Complaint>(
      load: (b) async => (await b.allComplaints()).firstWhere((c) => c.id == widget.complaintId),
      builder: (context, c) => AlertDialog(
        title: Text('شكوى #${c.number}: ${c.subject}'),
        content: SizedBox(
          width: 520,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 6, children: [
              for (final s in ['new', 'in_review', 'awaiting_reply', 'resolved', 'closed'])
                ChoiceChip(
                  label: Text(L.complaintStatus(s)),
                  selected: c.status == s,
                  // final closing is for the manager only
                  onSelected: s == 'closed' && !(context.backend.currentUser?.isManager ?? false)
                      ? null
                      : (_) => runAction(context, () => context.backend.updateComplaint(c.id, status: s)),
                ),
            ]),
            if (!(context.backend.currentUser?.isManager ?? false))
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('الإغلاق النهائي للشكوى من صلاحية المدير. بعد المعالجة اختر «تمت المعالجة».',
                    style: TextStyle(fontSize: 12, color: Brand.grey)),
              ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 300),
              child: ListView(shrinkWrap: true, children: [
                for (final m in c.messages)
                  Align(
                    alignment: m.fromAdmin ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(10),
                      constraints: const BoxConstraints(maxWidth: 380),
                      decoration: BoxDecoration(
                        color: m.isInternal ? const Color(0xFFFFF8D6) : m.fromAdmin ? Brand.orangeSoft : Brand.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${m.authorName ?? ''}${m.isInternal ? ' (ملاحظة داخلية)' : ''} · ${L.ago(m.at)}',
                            style: const TextStyle(fontSize: 11, color: Brand.grey)),
                        Text(m.body),
                      ]),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            TextField(controller: _reply, maxLines: 2, decoration: const InputDecoration(hintText: 'اكتب ردًا أو الإجراء المتخذ')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _internal,
              onChanged: (v) => setState(() => _internal = v!),
              title: const Text('ملاحظة داخلية (لا يراها صاحب الشكوى)'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
          FilledButton(
            onPressed: () async {
              final ok = await runAction(context, () => context.backend.updateComplaint(c.id, reply: _reply.text, internal: _internal));
              if (ok) _reply.clear();
            },
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
  }
}

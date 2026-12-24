import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «رحلاتي»: past deliveries (filter by day) and review requests to the admin.
/// The current delivery lives on the home tab.
class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text('رحلاتي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
        ),
        const TabBar(tabs: [Tab(text: 'السابقة'), Tab(text: 'طلبات المراجعة')]),
        const Expanded(child: TabBarView(children: [_Past(), _Reviews()])),
      ]),
    );
  }
}

class _Past extends StatefulWidget {
  const _Past();
  @override
  State<_Past> createState() => _PastState();
}

class _PastState extends State<_Past> with AutomaticKeepAliveClientMixin {
  DateTime? _day;
  String _q = '';

  @override
  bool get wantKeepAlive => true;

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
      helpText: 'اختر اليوم',
    );
    if (d != null) setState(() => _day = d);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
        child: Row(children: [
          ActionChip(
            avatar: const Icon(Icons.calendar_month, size: 18),
            label: Text(_day == null ? 'كل الأيام' : L.date(_day!)),
            onPressed: _pick,
          ),
          if (_day != null) ...[
            const SizedBox(width: 6),
            ActionChip(label: const Text('إلغاء الفلتر'), onPressed: () => setState(() => _day = null)),
          ],
        ]),
      ),
      SearchBox(
        hint: 'ابحث برقم الطلب أو المتجر أو الزبون',
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
        onChanged: (v) => setState(() => _q = v),
      ),
      Expanded(
        child: Live<List<CourierTask>>(
          key: ValueKey(_day),
          load: (b) => b.courierTasks(history: true, day: _day),
          builder: (context, all) {
            final list = all
                .where((t) => matchesSearch(_q, [
                      '${t.number}',
                      t.storeName,
                      t.dropoffName,
                      t.dropoffPhone,
                      t.pickupText,
                      t.dropoffText,
                      t.pickupArea,
                      t.dropoffArea,
                      t.parcelDescription,
                    ]))
                .toList();
            if (all.isNotEmpty && list.isEmpty) return Center(child: NoSearchResults(_q));
            if (list.isEmpty) {
              return Center(
                  child: Text(_day == null ? 'لا يوجد توصيلات سابقة' : 'لا يوجد رحلات في هذا اليوم',
                      style: const TextStyle(color: Brand.grey)));
            }
            final delivered = list.where((t) => t.status == 'delivered');
            final collected = delivered.fold(0.0, (a, t) => a + t.collectFromCustomer);
            return ListView(padding: const EdgeInsets.all(14), children: [
              if (_day != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('${delivered.length} توصيلة · حصّلت ${L.money(collected)} من الزبائن',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              for (final t in list) _TripCard(task: t),
            ]);
          },
        ),
      ),
    ]);
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.task});
  final CourierTask task;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final ok = t.status == 'delivered';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('#${t.number}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(width: 8),
            Text(L.dateTime(t.deliveredAt ?? t.createdAt), style: const TextStyle(color: Brand.grey, fontSize: 13)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                  color: context.tint(ok ? const Color(0xFFE3F5EA) : const Color(0xFFFFE3E0)), borderRadius: BorderRadius.circular(8)),
              child: Text(ok ? 'تم التسليم' : 'ملغي',
                  style: TextStyle(color: ok ? Brand.success : Brand.danger, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 8),
          _Place(label: 'من', text: t.storeName ?? t.pickupArea ?? '—'),
          _Place(label: 'إلى', text: t.dropoffArea ?? '—'),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: context.page, borderRadius: BorderRadius.circular(10)),
                child: Text(
                  t.paymentMethod == 'card'
                      ? 'مدفوع بالبطاقة'
                      : ok
                          ? 'حصّلت من الزبون ${L.money(t.collectFromCustomer)}'
                          : 'ما في تحصيل',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (ok)
              TextButton.icon(
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ReviewRequestSheet(task: t),
                ),
                icon: const Icon(Icons.rate_review_outlined, size: 18),
                label: const Text('طلب مراجعة'),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({required this.label, required this.text});
  final String label;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 30, child: Text(label, style: const TextStyle(color: Brand.grey))),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

/// Ask the admin to review a finished delivery (wrong amount, problem with
/// the store or the customer...). Uses the complaints flow, so the admin
/// answers from «الشكاوى» and the reply shows up in «طلبات المراجعة».
class ReviewRequestSheet extends StatefulWidget {
  const ReviewRequestSheet({super.key, required this.task});
  final CourierTask task;
  @override
  State<ReviewRequestSheet> createState() => _ReviewRequestSheetState();
}

class _ReviewRequestSheetState extends State<ReviewRequestSheet> {
  static const _reasons = {
    'payment': 'المبلغ أو الحساب غلط',
    'order_problem': 'مشكلة مع المتجر أو الطلب',
    'bad_behavior': 'مشكلة مع الزبون',
    'wrong_address': 'العنوان كان غلط',
    'other': 'إشي تاني',
  };
  String _category = 'payment';
  final _body = TextEditingController();

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('طلب مراجعة للطلب #${widget.task.number}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in _reasons.entries)
            ChoiceChip(label: Text(e.value), selected: _category == e.key, onSelected: (_) => setState(() => _category = e.key)),
        ]),
        const SizedBox(height: 10),
        TextField(controller: _body, maxLines: 4, decoration: const InputDecoration(labelText: 'اشرح للإدارة شو صار')),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () async {
            final nav = Navigator.of(context);
            final ok = await runAction(
              context,
              () => context.backend.submitComplaint(
                subject: 'مراجعة الطلب #${widget.task.number}: ${_reasons[_category]}',
                body: _body.text,
                category: _category,
                orderId: widget.task.id,
              ),
              success: 'وصل طلبك للإدارة، الرد بيظهر في «طلبات المراجعة»',
            );
            if (ok) nav.pop();
          },
          child: const Text('إرسال للإدارة'),
        ),
      ]),
    );
  }
}

class _Reviews extends StatelessWidget {
  const _Reviews();

  @override
  Widget build(BuildContext context) {
    return Live<List<Complaint>>(
      load: (b) => b.myComplaints(),
      builder: (context, list) => list.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('ما في طلبات مراجعة.\nإذا في مشكلة بطلب قديم، افتحه من «السابقة» واضغط «طلب مراجعة».',
                    textAlign: TextAlign.center, style: TextStyle(color: Brand.grey)),
              ),
            )
          : ListView(padding: const EdgeInsets.all(14), children: [
              for (final c in list)
                Card(
                  child: ExpansionTile(
                    initiallyExpanded: c.messages.any((m) => m.fromAdmin && !m.isInternal),
                    title: Text(c.subject, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${L.complaintStatus(c.status)} · ${L.ago(c.createdAt)}'),
                    children: [
                      for (final m in c.messages.where((m) => !m.isInternal))
                        ListTile(
                          dense: true,
                          leading: Icon(m.fromAdmin ? Icons.support_agent : Icons.person,
                              color: m.fromAdmin ? Brand.orange : Brand.grey),
                          title: Text(m.body),
                          subtitle: Text(m.fromAdmin ? 'رد الإدارة · ${L.ago(m.at)}' : L.ago(m.at)),
                        ),
                      if (!c.messages.any((m) => m.fromAdmin && !m.isInternal))
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Text('لا يوجد رد حتى الآن', style: TextStyle(color: Brand.grey)),
                        ),
                    ],
                  ),
                ),
            ]),
    );
  }
}

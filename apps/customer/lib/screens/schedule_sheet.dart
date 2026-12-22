import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Pick when the order should arrive: day chips on top, half-hour times below.
/// Only times the store works are offered (the server gives the list).
Future<DateTime?> pickScheduleTime(BuildContext context, Store store, String fulfillment, DateTime? current) =>
    showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ScheduleSheet(store: store, fulfillment: fulfillment, current: current),
    );

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
  if (diff == 0) return tr('اليوم');
  if (diff == 1) return tr('بكرة');
  final names = [tr('الإثنين'), tr('الثلاثاء'), tr('الأربعاء'), tr('الخميس'), tr('الجمعة'), tr('السبت'), tr('الأحد')];
  return '${names[d.weekday - 1]} ${d.day}/${d.month}';
}

/// «اليوم 19:30» / «بكرة 13:00» / «الخميس 24/12 20:00».
String scheduleLabel(DateTime t) => '${dayLabel(t)} ${L.time(t)}';

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet({required this.store, required this.fulfillment, this.current});
  final Store store;
  final String fulfillment;
  final DateTime? current;
  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  late final Future<List<DateTime>> _slots = context.backend.scheduledSlots(widget.store.id, widget.fulfillment);
  DateTime? _day;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .7,
        child: FutureBuilder<List<DateTime>>(
          future: _slots,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('${snap.error}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final slots = snap.data!;
            if (slots.isEmpty) {
              return Padding(
                padding: EdgeInsets.all(24),
                child: Text(tr('ما في أوقات متاحة للجدولة بهالمتجر خلال الأسبوع الجاي'), textAlign: TextAlign.center),
              );
            }
            final days = <DateTime>[];
            for (final s in slots) {
              final d = DateTime(s.year, s.month, s.day);
              if (!days.contains(d)) days.add(d);
            }
            final cur = widget.current;
            final day = _day ??
                (cur != null && days.contains(DateTime(cur.year, cur.month, cur.day))
                    ? DateTime(cur.year, cur.month, cur.day)
                    : days.first);
            final times = slots.where((s) => s.year == day.year && s.month == day.month && s.day == day.day).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(widget.fulfillment == 'pickup' ? tr('إيمتى بدك تستلم طلبك؟') : tr('إيمتى بدك يوصلك الطلب؟'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(tr('المتجر بيجهّز طلبك على الموعد، وبتوصلك إشعارات متل أي طلب'), style: TextStyle(color: Brand.grey)),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (final d in days)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(dayLabel(d)),
                        selected: d == day,
                        onSelected: (_) => setState(() => _day = d),
                      ),
                    ),
                ]),
              ),
              const Divider(height: 20),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 4,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2,
                  children: [
                    for (final t in times)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: t == cur ? Brand.orange : null,
                          foregroundColor: t == cur ? Colors.white : null,
                        ),
                        onPressed: () => Navigator.pop(context, t),
                        child: Text(L.time(t)),
                      ),
                  ],
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

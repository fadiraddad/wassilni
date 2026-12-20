import 'package:flutter/material.dart';
import 'labels.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// The store's weekly hours: the store opens and closes by itself on them.
class StoreHoursScreen extends StatefulWidget {
  const StoreHoursScreen({super.key, required this.storeId, required this.hoursEnabled, this.storeName});
  final String storeId;
  final bool hoursEnabled;
  final String? storeName; // shown in the title (admin)
  @override
  State<StoreHoursScreen> createState() => _StoreHoursScreenState();
}

class _StoreHoursScreenState extends State<StoreHoursScreen> {
  // Saturday first, as the week is read here. weekday: 0 = Sunday.
  static const _days = [(6, 'السبت'), (0, 'الأحد'), (1, 'الإثنين'), (2, 'الثلاثاء'), (3, 'الأربعاء'), (4, 'الخميس'), (5, 'الجمعة')];
  final _on = <int, bool>{};
  final _opens = <int, TimeOfDay>{};
  final _closes = <int, TimeOfDay>{};
  late bool _enabled = widget.hoursEnabled;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    for (final (d, _) in _days) {
      _on[d] = true;
      _opens[d] = const TimeOfDay(hour: 9, minute: 0);
      _closes[d] = const TimeOfDay(hour: 23, minute: 0);
    }
    context.backend.storeHours(widget.storeId).then((list) {
      if (!mounted) return;
      setState(() {
        if (list.isNotEmpty) {
          for (final (d, _) in _days) {
            final h = list.where((h) => h.weekday == d).firstOrNull;
            _on[d] = h != null;
            if (h != null) {
              _opens[d] = _parse(h.opens);
              _closes[d] = _parse(h.closes);
            }
          }
        }
        _loading = false;
      });
    }, onError: (_) => mounted ? setState(() => _loading = false) : null);
  }

  static TimeOfDay _parse(String s) {
    final p = s.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  static String _hm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String _show(TimeOfDay t) => L.time(DateTime(2000, 1, 1, t.hour, t.minute));

  Future<void> _pick(int day, bool opening) async {
    final t = await showTimePicker(
      context: context,
      initialTime: opening ? _opens[day]! : _closes[day]!,
      helpText: opening ? 'وقت الفتح' : 'وقت الإغلاق',
    );
    if (t != null) setState(() => (opening ? _opens : _closes)[day] = t);
  }

  void _copyToAll(int from) => setState(() {
        for (final (d, _) in _days) {
          if (_on[d]!) {
            _opens[d] = _opens[from]!;
            _closes[d] = _closes[from]!;
          }
        }
      });

  Future<void> _save() async {
    final hours = [
      for (final (d, _) in _days)
        if (_on[d]!) StoreHours(d, _hm(_opens[d]!), _hm(_closes[d]!))
    ];
    final ok = await runAction(context, () => context.backend.saveStoreHours(widget.storeId, _enabled, hours),
        success: _enabled ? 'تم الحفظ. المتجر رح يفتح ويسكر لحاله حسب المواعيد' : 'تم حفظ المواعيد');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.storeName == null ? 'مواعيد الدوام' : 'مواعيد الدوام · ${widget.storeName}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                child: SwitchListTile(
                  title: const Text('افتح وسكّر لحاله حسب المواعيد', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: const Text('بتقدر دايمًا تسكّر أو تحط «مشغول» بإيدك. إذا سكّرت، المتجر بيرجع يفتح لحاله على موعد الفتح الجاي.'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
              const SizedBox(height: 8),
              for (final (d, name) in _days)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(children: [
                      SizedBox(
                        width: 92,
                        child: Row(children: [
                          Checkbox(value: _on[d], onChanged: (v) => setState(() => _on[d] = v ?? false)),
                          Flexible(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700))),
                        ]),
                      ),
                      if (!_on[d]!)
                        const Expanded(child: Text('عطلة', style: TextStyle(color: Brand.grey)))
                      else ...[
                        Expanded(
                          child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            OutlinedButton(onPressed: () => _pick(d, true), child: Text('من ${_show(_opens[d]!)}')),
                            OutlinedButton(onPressed: () => _pick(d, false), child: Text('لـ ${_show(_closes[d]!)}')),
                          ]),
                        ),
                        IconButton(
                          tooltip: 'نفس الوقت لكل الأيام',
                          icon: const Icon(Icons.copy_all_outlined),
                          onPressed: () => _copyToAll(d),
                        ),
                      ],
                    ]),
                  ),
                ),
              const SizedBox(height: 6),
              const Text('إذا وقت الإغلاق قبل وقت الفتح (مثلًا من 6 م لـ 2 ص) يعني الدوام بيكمل بعد نص الليل.',
                  style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              const SizedBox(height: 16),
              FilledButton(onPressed: _save, child: const Text('حفظ المواعيد')),
            ]),
    );
  }
}

/// مفتوح / مشغول لمدة / مغلق (بيرجع يفتح لحاله على موعد الفتح الجاي إذا في مواعيد).
Future<void> changeStoreStatus(BuildContext context,
  {required String storeId, required String status, required bool hoursEnabled, String? storeName}) async {
  final choice = await showModalBottomSheet<(String, int?)>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(storeName == null ? 'حالة المتجر' : 'حالة $storeName', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        ),
        ListTile(
          leading: const Icon(Icons.storefront, color: Brand.success),
          title: const Text('مفتوح', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('بيستقبل طلبات'),
          selected: status == 'open',
          onTap: () => Navigator.pop(ctx, ('open', null)),
        ),
        const Divider(height: 1),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Row(children: [
            Icon(Icons.hourglass_top, color: Brand.orange),
            SizedBox(width: 12),
            Text('مشغول (ضغط شغل)', style: TextStyle(fontWeight: FontWeight.w800)),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Text('ما بتوصلك طلبات جديدة، وبعد المدة بيرجع يفتح لحاله.', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (m, label) in [(30, 'نص ساعة'), (60, 'ساعة'), (120, 'ساعتين'), (180, '3 ساعات')])
              ActionChip(label: Text(label), onPressed: () => Navigator.pop(ctx, ('busy', m))),
          ]),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.lock_clock, color: Brand.danger),
          title: const Text('مغلق', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(hoursEnabled
              ? 'بيرجع يفتح لحاله على موعد الفتح الجاي'
              : 'بيضل مسكّر لحد ما تفتحه. حدد مواعيد الدوام عشان يفتح لحاله.'),
          selected: status == 'closed',
          onTap: () => Navigator.pop(ctx, ('closed', null)),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.schedule),
          title: const Text('مواعيد الدوام'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () {
            Navigator.pop(ctx);
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => StoreHoursScreen(storeId: storeId, hoursEnabled: hoursEnabled, storeName: storeName)));
          },
        ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  final (next, minutes) = choice;
  final b = context.backend;
  DateTime? until;
  final ok = await runAction(context, () async => until = await b.storeSetStatus(storeId, next, minutes: minutes));
  if (!ok || !context.mounted) return;
  final msg = switch (next) {
    'open' => 'المتجر مفتوح ويستقبل الطلبات',
    'busy' => 'مشغول لحد ${L.time(until!)}، وبعدها بيرجع يفتح لحاله',
    _ => until == null ? 'تم إغلاق المتجر' : 'تم الإغلاق. بيرجع يفتح لحاله ${storeWhenText(until!)}',
  };
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

/// «اليوم/بكرا/date الساعة 9:00 ص»
String storeWhenText(DateTime t) {
  final now = DateTime.now();
  final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  final day = switch (days) { 0 => 'اليوم', 1 => 'بكرا', _ => L.date(t) };
  return '$day الساعة ${L.time(t)}';
}


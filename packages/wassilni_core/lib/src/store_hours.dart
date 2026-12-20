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
  Widget option(BuildContext ctx, {required Color dot, required String title, required String sub, required bool selected,
          VoidCallback? onTap, Widget? extra}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Material(
          color: selected ? Colors.white : Brand.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: selected ? Brand.black : Colors.transparent, width: 1.4)),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                        color: dot, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [BoxShadow(color: dot.withValues(alpha: .4), blurRadius: 4)]),
                  ),
                  const SizedBox(width: 10),
                  Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                ]),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 22, top: 2),
                  child: Text(sub, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                ),
                ?extra,
              ]),
            ),
          ),
        ),
      );

  final choice = await showModalBottomSheet<(String, int?)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(storeName == null ? 'حدد حالة العمل' : 'حالة $storeName',
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(hoursEnabled ? 'مواعيد الدوام مفعّلة: المتجر بيفتح ويسكّر لحاله' : 'مواعيد الدوام مش مفعّلة',
                style: const TextStyle(color: Brand.grey)),
          ),
          option(ctx,
              dot: Brand.success,
              title: 'مفتوح',
              sub: 'بيستقبل طلبات',
              selected: status == 'open',
              onTap: () => Navigator.pop(ctx, ('open', null))),
          option(ctx,
              dot: const Color(0xFF8E8CF0),
              title: 'مشغول',
              sub: 'ما بتوصلك طلبات جديدة لفترة، وبعدها بيرجع يفتح لحاله. اختار المدة:',
              selected: status == 'busy',
              extra: Padding(
                padding: const EdgeInsetsDirectional.only(start: 18, top: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (m, label) in [(30, 'نص ساعة'), (60, 'ساعة'), (120, 'ساعتين'), (180, '3 ساعات')])
                    ActionChip(label: Text(label), onPressed: () => Navigator.pop(ctx, ('busy', m))),
                ]),
              )),
          option(ctx,
              dot: Brand.danger,
              title: 'مغلق',
              sub: hoursEnabled
                  ? 'ما بتوصلك طلبات، وبيرجع يفتح لحاله على موعد الفتح الجاي'
                  : 'ما بتوصلك طلبات لحد ما تفتحه. حدد مواعيد الدوام عشان يفتح لحاله.',
              selected: status == 'closed',
              onTap: () => Navigator.pop(ctx, ('closed', null))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.schedule),
                  label: const Text('مواعيد الدوام'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => StoreHoursScreen(storeId: storeId, hoursEnabled: hoursEnabled, storeName: storeName)));
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event_busy),
                  label: const Text('أيام العطلة'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => HolidaysScreen(storeId: storeId, hoursEnabled: hoursEnabled, storeName: storeName)));
                  },
                ),
              ),
            ]),
          ),
        ]),
      ),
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

/// Days off: the store stays closed all day, then opens on its hours.
class HolidaysScreen extends StatefulWidget {
  const HolidaysScreen({super.key, required this.storeId, required this.hoursEnabled, this.storeName});
  final String storeId;
  final bool hoursEnabled;
  final String? storeName;
  @override
  State<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends State<HolidaysScreen> {
  List<DateTime>? _days;

  @override
  void initState() {
    super.initState();
    BackendScope.read(context).storeHolidays(widget.storeId).then((d) {
      if (mounted) setState(() => _days = d);
    }, onError: (_) {
      if (mounted) setState(() => _days = []);
    });
  }

  Future<void> _add() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'اختار يوم العطلة أو من يوم لِيوم',
      saveText: 'تم',
    );
    if (r == null) return;
    final set = {...?_days};
    for (var d = r.start; !d.isAfter(r.end); d = d.add(const Duration(days: 1))) {
      set.add(DateTime(d.year, d.month, d.day));
    }
    await _save(set.toList()..sort());
  }

  Future<void> _save(List<DateTime> days) async {
    final b = context.backend;
    if (await runAction(context, () => b.saveStoreHolidays(widget.storeId, days), success: 'تم حفظ أيام العطلة') && mounted) {
      setState(() => _days = days);
    }
  }

  static const _weekdays = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return Scaffold(
      appBar: AppBar(title: Text(widget.storeName == null ? 'أيام العطلة' : 'أيام العطلة · ${widget.storeName}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: days == null ? null : _add,
        icon: const Icon(Icons.add),
        label: const Text('إضافة عطلة'),
      ),
      body: days == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
              Card(
                color: widget.hoursEnabled ? Brand.orangeSoft : const Color(0xFFFFEDEB),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(widget.hoursEnabled
                      ? 'بيوم العطلة المتجر بيضل مسكّر طول اليوم، والزبائن بيشوفوا متى بيرجع يفتح.'
                      : 'أيام العطلة بتشتغل مع «مواعيد الدوام». فعّل المواعيد أول عشان المتجر يسكّر ويفتح لحاله.'),
                ),
              ),
              const SizedBox(height: 8),
              if (days.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Column(children: [
                    Icon(Icons.event_available, size: 56, color: Brand.grey),
                    SizedBox(height: 8),
                    Text('ما في أيام عطلة جاية', style: TextStyle(color: Brand.grey)),
                  ]),
                )
              else
                Card(
                  child: Column(children: [
                    for (final d in days)
                      ListTile(
                        leading: const CircleAvatar(
                            backgroundColor: Color(0xFFFFEDEB), child: Icon(Icons.event_busy, color: Brand.danger)),
                        title: Text('${_weekdays[d.weekday - 1]} ${L.date(d)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        trailing: IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.close),
                          onPressed: () => _save([...days]..remove(d)),
                        ),
                      ),
                  ]),
                ),
            ]),
    );
  }
}

/// «اليوم/بكرا/date الساعة 9:00 ص»
String storeWhenText(DateTime t) {
  final now = DateTime.now();
  final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  final day = switch (days) { 0 => 'اليوم', 1 => 'بكرا', _ => L.date(t) };
  return '$day الساعة ${L.time(t)}';
}


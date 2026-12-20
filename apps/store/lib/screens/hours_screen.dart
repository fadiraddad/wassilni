import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// The store's weekly hours: the store opens and closes by itself on them.
class HoursScreen extends StatefulWidget {
  const HoursScreen({super.key, required this.store});
  final MyStore store;
  @override
  State<HoursScreen> createState() => _HoursScreenState();
}

class _HoursScreenState extends State<HoursScreen> {
  // Saturday first, as the week is read here. weekday: 0 = Sunday.
  static const _days = [(6, 'السبت'), (0, 'الأحد'), (1, 'الإثنين'), (2, 'الثلاثاء'), (3, 'الأربعاء'), (4, 'الخميس'), (5, 'الجمعة')];
  final _on = <int, bool>{};
  final _opens = <int, TimeOfDay>{};
  final _closes = <int, TimeOfDay>{};
  late bool _enabled = widget.store.hoursEnabled;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    for (final (d, _) in _days) {
      _on[d] = true;
      _opens[d] = const TimeOfDay(hour: 9, minute: 0);
      _closes[d] = const TimeOfDay(hour: 23, minute: 0);
    }
    context.backend.storeHours(widget.store.id).then((list) {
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
    final ok = await runAction(context, () => context.backend.saveStoreHours(widget.store.id, _enabled, hours),
        success: _enabled ? 'تم الحفظ. المتجر رح يفتح ويسكر لحاله حسب المواعيد' : 'تم حفظ المواعيد');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مواعيد الدوام')),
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

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «اليوم»: today's earnings (can be hidden), deliveries, missed offers and
/// the acceptance rate. Totals only, never per-order earnings.
class TodayCard extends StatefulWidget {
  const TodayCard({super.key});
  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> {
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    DevicePrefs.getBool('courier_hide_earnings').then((v) {
      if (mounted) setState(() => _hidden = v);
    });
  }

  void _toggle() {
    setState(() => _hidden = !_hidden);
    DevicePrefs.setBool('courier_hide_earnings', _hidden);
  }

  @override
  Widget build(BuildContext context) {
    return Live<CourierToday>(
      load: (b) => b.courierToday(),
      builder: (context, t) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text('اليوم', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
          decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('أرباح اليوم', style: TextStyle(color: Colors.white70)),
                Text(_hidden ? '••••' : L.money(t.earned),
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              ]),
            ),
            IconButton(
              tooltip: _hidden ? 'إظهار المبلغ' : 'إخفاء المبلغ',
              onPressed: _toggle,
              icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off, color: Colors.white),
            ),
          ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          _Stat(icon: Icons.check_circle, color: Brand.success, value: '${t.delivered}', label: 'توصيلات مكتملة'),
          const SizedBox(width: 8),
          _Stat(icon: Icons.cancel, color: Brand.danger, value: '${t.missed}', label: 'طلبات فاتتك'),
          const SizedBox(width: 8),
          _Stat(
              icon: Icons.star,
              color: const Color(0xFFF5B301),
              value: t.acceptancePct == null ? '—' : '${t.acceptancePct}%',
              label: 'نسبة القبول'),
        ]),
        const SizedBox(height: 8),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.value, required this.label});
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey, fontSize: 12)),
          ]),
        ),
      );
}

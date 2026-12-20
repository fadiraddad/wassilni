import 'package:flutter/material.dart';

import 'labels.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// «المبيعات»: a store's delivered orders by day, month or year, split cash / card.
/// Used by the store app and by the admin (store card → المبيعات).
class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key, required this.storeId, this.storeName});
  final String storeId;
  final String? storeName;
  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  String _range = 'day'; // day | month | year
  DateTime _at = DateTime.now();
  SalesReport? _r;
  Object? _error;
  int _ask = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  (DateTime, DateTime) get _period => switch (_range) {
        'day' => (DateTime(_at.year, _at.month, _at.day), DateTime(_at.year, _at.month, _at.day)),
        'month' => (DateTime(_at.year, _at.month, 1), DateTime(_at.year, _at.month + 1, 0)),
        _ => (DateTime(_at.year, 1, 1), DateTime(_at.year, 12, 31)),
      };

  Future<void> _load() async {
    final ask = ++_ask;
    setState(() {
      _r = null;
      _error = null;
    });
    final (from, to) = _period;
    try {
      final r = await BackendScope.read(context).storeSalesReport(widget.storeId, from, to);
      if (mounted && ask == _ask) setState(() => _r = r);
    } catch (e) {
      if (mounted && ask == _ask) setState(() => _error = e);
    }
  }

  void _shift(int step) {
    setState(() {
      _at = switch (_range) {
        'day' => _at.add(Duration(days: step)),
        'month' => DateTime(_at.year, _at.month + step, 1),
        _ => DateTime(_at.year + step, 1, 1),
      };
    });
    _load();
  }

  static const _months = ['كانون الثاني', 'شباط', 'آذار', 'نيسان', 'أيار', 'حزيران', 'تموز', 'آب', 'أيلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'];

  String get _label {
    final now = DateTime.now();
    return switch (_range) {
      'day' => DateUtils.isSameDay(_at, now) ? 'اليوم ${L.date(_at)}' : L.date(_at),
      'month' => '${_months[_at.month - 1]} ${_at.year}',
      _ => '${_at.year}',
    };
  }

  bool get _isCurrent {
    final now = DateTime.now();
    return switch (_range) {
      'day' => DateUtils.isSameDay(_at, now),
      'month' => _at.year == now.year && _at.month == now.month,
      _ => _at.year == now.year,
    };
  }

  String _bucketLabel(String unit, String k) => switch (unit) {
        'hour' => '$k:00',
        'day' => k.substring(8), // day of month
        _ => _months[int.parse(k.substring(5)) - 1],
      };

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      appBar: AppBar(title: Text(widget.storeName == null ? 'المبيعات' : 'المبيعات · ${widget.storeName}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'day', label: Text('يومي')),
            ButtonSegment(value: 'month', label: Text('شهري')),
            ButtonSegment(value: 'year', label: Text('سنوي')),
          ],
          selected: {_range},
          onSelectionChanged: (v) {
            setState(() {
              _range = v.first;
              _at = DateTime.now();
            });
            _load();
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 18),
            child: Column(children: [
              Row(children: [
                IconButton(tooltip: 'قبل', icon: const Icon(Icons.chevron_right), onPressed: () => _shift(-1)),
                Expanded(
                  child: Text(_label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                IconButton(tooltip: 'بعد', icon: const Icon(Icons.chevron_left), onPressed: _isCurrent ? null : () => _shift(1)),
              ]),
              const Divider(),
              const SizedBox(height: 6),
              const Text('إجمالي المبيعات', style: TextStyle(color: Brand.grey)),
              const SizedBox(height: 4),
              if (r == null && _error == null)
                const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Text('$_error', textAlign: TextAlign.center, style: const TextStyle(color: Brand.danger)),
                    TextButton(onPressed: _load, child: const Text('حاول مرة ثانية')),
                  ]),
                )
              else ...[
                Text(L.money(r!.total), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900)),
                Text('${r.orders} طلب مكتمل${r.rejected > 0 ? ' · ${r.rejected} مرفوض' : ''}',
                    style: const TextStyle(color: Brand.grey)),
              ],
            ]),
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _Tile(icon: Icons.payments_outlined, color: Brand.success, label: 'نقدي', value: L.money(r.cash))),
            const SizedBox(width: 10),
            Expanded(child: _Tile(icon: Icons.credit_card, color: Brand.info, label: 'بطاقة', value: L.money(r.card))),
          ]),
          const SizedBox(height: 12),
          if (r.orders == 0)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Column(children: [
                Icon(Icons.receipt_long_outlined, size: 60, color: Brand.grey),
                SizedBox(height: 8),
                Text('ما في طلبات بهالفترة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(switch (r.unit) { 'hour' => 'حسب الساعة', 'day' => 'حسب اليوم', _ => 'حسب الشهر' },
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  for (final b in r.buckets)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(width: 74, child: Text(_bucketLabel(r.unit, b.key), style: const TextStyle(color: Brand.grey))),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: r.total == 0 ? 0 : b.total / r.buckets.map((x) => x.total).reduce((a, c) => a > c ? a : c),
                              minHeight: 12,
                              color: Brand.orange,
                              backgroundColor: Brand.orangeSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 96,
                          child: Text('${L.money(b.total)} · ${b.orders}',
                              textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.color, required this.label, required this.value});
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(color: Brand.grey)),
                Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              ]),
            ),
          ]),
        ),
      );
}

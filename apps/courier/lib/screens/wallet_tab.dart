import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// «محفظتي»: balance and daily totals. No order numbers or percentages.
class WalletTab extends StatelessWidget {
  const WalletTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<CourierWallet>(
      load: (b) => b.courierWallet(),
      builder: (context, w) {
        final owes = w.balance < 0;
        return ListView(padding: const EdgeInsets.all(14), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Text('محفظتي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Brand.black, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('الرصيد', style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 4),
              Text(L.money(w.balance.abs()),
                  style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900)),
              Text(
                  owes
                      ? 'عليك للمنصة (حصة المنصة من أجور التوصيل)'
                      : w.balance > 0
                          ? 'لك عند المنصة'
                          : 'الحساب مسوّى',
                  style: TextStyle(color: owes ? const Color(0xFFFFB199) : const Color(0xFF7DDC9C), fontWeight: FontWeight.w700)),
              const Divider(color: Colors.white24, height: 28),
              Row(children: [
                const Icon(Icons.date_range, color: Brand.orange, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('الفترة الحالية ${L.period(w.periodStart, w.periodEnd)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ),
                Text('${w.periodDeliveries} توصيلة', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ]),
            ]),
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.all(6),
            child: Text('التسوية مع الإدارة في نهاية كل فترة: تدفع ما عليك أو تستلم ما لك.',
                style: TextStyle(color: Brand.grey, fontSize: 12.5)),
          ),
          const SizedBox(height: 6),
          const Text('الحركات اليومية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          Card(
            child: Column(children: [
              if (w.days.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('لا يوجد حركات بعد')),
              for (final d in w.days)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.today, color: Brand.orange),
                  title: Text(L.date(d.day), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(d.deliveries > 0 ? '${d.deliveries} توصيلة' : 'أجرة يومية'),
                  trailing: Text(L.money(d.amount),
                      style: TextStyle(fontWeight: FontWeight.w800, color: d.amount < 0 ? Brand.danger : Brand.success)),
                ),
            ]),
          ),
          if (w.settlements.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('التسويات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 6),
            Card(
              child: Column(children: [
                for (final s in w.settlements)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.handshake_outlined),
                    title: Text(s.amount < 0 ? 'دفعت للمنصة' : 'استلمت من المنصة'),
                    subtitle: Text('${L.date(s.at)} · ${s.method == 'cash' ? 'نقدًا' : 'تحويل'}'),
                    trailing: Text(L.money(s.amount.abs()), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ]),
            ),
          ],
        ]);
      },
    );
  }
}

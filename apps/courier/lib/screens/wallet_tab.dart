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
        final daily = w.periodStart == w.periodEnd;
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
                  child: Text(daily ? 'اليوم ${L.date(w.periodStart)}' : 'الفترة الحالية ${L.period(w.periodStart, w.periodEnd)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ),
                Text('${w.periodDeliveries} توصيلة', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          const _TodayCash(),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Text('التسوية مع الإدارة في نهاية كل ${daily ? 'يوم' : 'فترة'}: تدفع ما عليك أو تستلم ما لك.',
                style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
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

/// «كاش اليوم»: the float from the admin, cash collected and paid, and what to hand over.
class _TodayCash extends StatelessWidget {
  const _TodayCash();

  @override
  Widget build(BuildContext context) {
    return Live<CourierCash>(
      load: (b) => b.courierMyCash(),
      builder: (context, c) {
        if (c.floatAmount == 0 && c.collected == 0 && c.paidToStores == 0) return const SizedBox.shrink();
        Widget line(String label, double v, {Color? color, bool bold = false}) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
                Text(L.money(v), style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w700, color: color)),
              ]),
            );
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Row(children: [
                Icon(Icons.account_balance_wallet_outlined, color: Brand.orange),
                SizedBox(width: 8),
                Text('كاش اليوم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ]),
              const SizedBox(height: 8),
              line('العهدة من الإدارة', c.floatAmount),
              line('قبضت من الزبائن', c.collected, color: Brand.success),
              line('دفعت للمتاجر', c.paidToStores, color: Brand.danger),
              const Divider(),
              line('المفروض معك الآن', c.inHand, bold: true),
              line('حصتك من التوصيل', c.courierShare),
              line(c.received ? 'سلّمت للإدارة' : 'بتسلّم للإدارة آخر اليوم', c.received ? (c.receivedAmount ?? 0) : c.toHandOver,
                  bold: true, color: Brand.orange),
              if (c.openOrders > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('معك ${c.openOrders} طلب لسا ما سلّمته.',
                      style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                ),
            ]),
          ),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../shell.dart';
import 'alerts_page.dart';
import 'order_details_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<(DashboardStats, List<AdminAlert>, List<Order>)>(
      load: (b) async => (await b.dashboardStats(), await b.alerts(), await b.allOrders()),
      builder: (context, d) {
        final (s, alerts, orders) = d;
        final nav = Nav.of(context);
        return PageFrame(
          title: 'لوحة التحكم',
          subtitle: 'ملخص العمل اليومي',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // A tidy grid: 2 per row on a phone, 3 on a tablet, 6 on a wide screen. The sales card spans a full row on a phone.
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth < 600 ? 2 : (c.maxWidth < 1100 ? 3 : 6);
              final gap = cols == 2 ? 10.0 : 14.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              final compact = cols == 2;
              StatCard card(String l, String v, IconData i, Section to, {String? hint, bool dark = false, bool wide = false}) =>
                  StatCard(l, v, i,
                      hint: hint,
                      dark: dark,
                      compact: compact,
                      width: wide && compact ? c.maxWidth : w,
                      onTap: () => nav.go(to));
              return Wrap(spacing: gap, runSpacing: gap, children: [
                card('المبيعات اليوم', L.money(s.todaySales), Icons.payments_outlined, Section.finance,
                    hint: '${s.todayDelivered} طلب مكتمل من ${s.todayOrders}', dark: true, wide: true),
                card('الطلبات الجديدة', '${s.newOrders}', Icons.fiber_new_outlined, Section.orders),
                card('قيد التنفيذ', '${s.activeOrders}', Icons.timelapse, Section.orders),
                card('المتاجر المفتوحة', '${s.openStores}', Icons.storefront_outlined, Section.stores),
                card('الكباتن المتاحون', '${s.freeCouriers} / ${s.onlineCouriers}', Icons.two_wheeler, Section.couriers,
                    hint: 'متاح / متصل'),
                card('إيراد المنصة اليوم', L.money(s.todayPlatformRevenue), Icons.trending_up, Section.finance,
                    hint: 'عمولات + حصة التوصيل', wide: true),
              ]);
            }),
            const SizedBox(height: 24),
            LayoutBuilder(builder: (context, c) {
              final alertsCard = _Panel(
                title: 'تنبيهات تحتاج متابعة',
                count: alerts.length,
                countColor: alerts.isEmpty ? Brand.success : Brand.danger,
                action: TextButton(onPressed: () => nav.go(Section.alerts), child: const Text('عرض الكل')),
                child: alerts.isEmpty
                    ? const Padding(padding: EdgeInsets.all(24), child: Text('لا يوجد تنبيهات مفتوحة 👌', textAlign: TextAlign.center))
                    : Column(children: [for (final a in alerts.take(5)) AlertTile(alert: a)]),
              );
              final todo = _Panel(
                title: 'بانتظار موافقتك',
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.fastfood_outlined),
                    title: const Text('منتجات جديدة'),
                    trailing: Pill('${s.pendingProducts}', color: s.pendingProducts > 0 ? Brand.orange : Brand.grey),
                    onTap: () => nav.go(Section.stores),
                  ),
                  ListTile(
                    leading: const Icon(Icons.local_offer_outlined),
                    title: const Text('عروض وخصومات'),
                    trailing: Pill('${s.pendingOffers}', color: s.pendingOffers > 0 ? Brand.orange : Brand.grey),
                    onTap: () => nav.go(Section.offers),
                  ),
                  ListTile(
                    leading: const Icon(Icons.support_agent),
                    title: const Text('شكاوى مفتوحة'),
                    trailing: Pill('${s.openComplaints}', color: s.openComplaints > 0 ? Brand.orange : Brand.grey),
                    onTap: () => nav.go(Section.complaints),
                  ),
                ]),
              );
              if (c.maxWidth < 800) return Column(children: [alertsCard, const SizedBox(height: 16), todo]);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: alertsCard),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: todo),
              ]);
            }),
            const SizedBox(height: 16),
            _Panel(
              title: 'آخر الطلبات',
              action: TextButton(onPressed: () => nav.go(Section.orders), child: const Text('كل الطلبات')),
              child: Column(children: [
                for (final o in orders.take(6))
                  ListTile(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailsPage(orderId: o.id))),
                    leading: CircleAvatar(
                        backgroundColor: Brand.orangeSoft,
                        child: Icon(o.isParcel ? Icons.inventory_2_outlined : Icons.receipt_long, color: Brand.orange, size: 20)),
                    title: Text('#${o.number}  ${o.storeName ?? L.kind(o.kind)}'),
                    subtitle: Text('${o.customerName ?? o.recipientName ?? ''} · ${L.ago(o.createdAt)}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(L.money(o.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
                    ]),
                  ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard(this.label, this.value, this.icon,
      {super.key, this.hint, this.dark = false, this.onTap, this.width = 230, this.compact = false});
  final double width;
  final bool compact;
  final String label;
  final String value;
  final IconData icon;
  final String? hint;
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : Brand.black;
    return SizedBox(
      width: width,
      child: Material(
        color: dark ? Brand.black : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.all(compact ? 14 : 18),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16), border: Border.all(color: dark ? Brand.black : const Color(0xFFEDEDED))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(label, style: TextStyle(color: dark ? Colors.white70 : Brand.grey))),
                Icon(icon, color: Brand.orange),
              ]),
              const SizedBox(height: 8),
              Text(value, style: TextStyle(fontSize: compact ? 24 : 28, fontWeight: FontWeight.w800, color: fg)),
              // Every card keeps the hint line so cards in one row line up.
              if (hint != null || compact)
                Text(hint ?? ' ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: dark ? Colors.white54 : Brand.grey)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.child, this.action, this.count, this.countColor});
  final String title;
  final Widget child;
  final Widget? action;
  final int? count;
  final Color? countColor;
  @override
  Widget build(BuildContext context) => Card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              if (count != null) ...[const SizedBox(width: 8), Pill('$count', color: countColor ?? Brand.grey)],
              const Spacer(),
              if (action != null) action!,
            ]),
          ),
          child,
          const SizedBox(height: 8),
        ]),
      );
}

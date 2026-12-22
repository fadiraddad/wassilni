import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'home_shell.dart';
import 'home_widgets.dart';
import 'onboarding.dart';
import 'order_tracking_screen.dart';
import 'schedule_sheet.dart';

/// «طلباتي» with two tabs: current orders and order history.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (BackendScope.of(context).currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('طلباتي'))),
        body: GuestPrompt(
            icon: Icons.receipt_long_outlined, title: tr('سجّل دخولك لتشوف طلباتك'), hint: tr('وتتابع طلبك لحد ما يوصل لعندك')),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('طلباتي')),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(56),
            child: Container(
              height: 44,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(24)),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(20)),
                labelColor: Colors.white,
                unselectedLabelColor: Brand.black,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback),
                tabs: [Tab(text: tr('طلباتي الحالية')), Tab(text: tr('سجل الطلبات'))],
              ),
            ),
          ),
        ),
        body: Live<List<Order>>(
          load: (b) => b.myOrders(),
          builder: (context, orders) {
            Widget list(List<Order> l, String empty, String hint) => l.isEmpty
                ? EmptyIllustration(
                    icon: Icons.receipt_long_outlined,
                    title: empty,
                    hint: hint,
                    action: tr('اطلب هلأ'),
                    onAction: () => HomeShell.goTo(context, HomeShell.food),
                  )
                : ListView(padding: const EdgeInsets.all(16), children: [
                    for (final o in l) Padding(padding: const EdgeInsets.only(bottom: 8), child: _OrderTile(o)),
                  ]);
            return TabBarView(children: [
              list(orders.where((o) => o.isActive).toList(), tr('ما عندك طلبات حالية'), tr('أي طلب بتعمله بتتابعه من هون')),
              list(orders.where((o) => o.isFinished).toList(), tr('لسا ما في طلبات قديمة'), tr('طلباتك اللي خلصت بتنحفظ هون')),
            ]);
          },
        ),
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile(this.o);
  final Order o;
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: o.id))),
          leading: CircleAvatar(
            backgroundColor: Brand.orangeSoft,
            child: Icon(o.isParcel ? Icons.inventory_2_outlined : Icons.storefront, color: Brand.orange),
          ),
          title: Text(o.isParcel ? tr('طرد إلى {0}', [o.recipientName]) : (o.storeName ?? ''),
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('#${o.number} · ${o.scheduledFor != null && !o.isFinished ? tr('مجدول {0}', [scheduleLabel(o.scheduledFor!)]) : L.dateTime(o.createdAt)} · ${L.money(o.total)}'),
          trailing: StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
        ),
      );
}

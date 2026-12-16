import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'order_tracking_screen.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طلباتي')),
      body: Live<List<Order>>(
        load: (b) => b.myOrders(),
        builder: (context, orders) {
          if (orders.isEmpty) {
            return const Center(child: Text('ما عندك طلبات لسا'));
          }
          final active = orders.where((o) => o.isActive).toList();
          final past = orders.where((o) => o.isFinished).toList();
          Widget tile(Order o) => Card(
                child: ListTile(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: o.id))),
                  leading: CircleAvatar(
                    backgroundColor: Brand.orangeSoft,
                    child: Icon(o.isParcel ? Icons.inventory_2_outlined : Icons.storefront, color: Brand.orange),
                  ),
                  title: Text(o.isParcel ? 'طرد إلى ${o.recipientName}' : (o.storeName ?? ''),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('#${o.number} · ${L.dateTime(o.createdAt)} · ${L.money(o.total)}'),
                  trailing: StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
                ),
              );
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (active.isNotEmpty) ...[
              const Text('طلبات جارية', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final o in active) Padding(padding: const EdgeInsets.only(bottom: 8), child: tile(o)),
              const SizedBox(height: 12),
            ],
            if (past.isNotEmpty) ...[
              const Text('طلبات سابقة', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final o in past) Padding(padding: const EdgeInsets.only(bottom: 8), child: tile(o)),
            ],
          ]);
        },
      ),
    );
  }
}

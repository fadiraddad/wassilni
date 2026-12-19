import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Finished deliveries.
class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<List<CourierTask>>(
      load: (b) => b.courierTasks(history: true),
      builder: (context, list) => list.isEmpty
          ? const Center(child: Text('لا يوجد توصيلات سابقة', style: TextStyle(color: Brand.grey)))
          : ListView(padding: const EdgeInsets.all(14), children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 0, 4, 10),
                child: Text('توصيلاتي', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ),
              for (final t in list)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: t.status == 'delivered' ? const Color(0xFFE3F5EA) : const Color(0xFFFFE3E0),
                      child: Icon(t.status == 'delivered' ? Icons.check : Icons.close,
                          color: t.status == 'delivered' ? Brand.success : Brand.danger),
                    ),
                    title: Text('${t.storeName ?? t.pickupArea ?? ''} ← ${t.dropoffArea ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(L.dateTime(t.deliveredAt ?? t.createdAt)),
                    trailing: Text(t.status == 'delivered' ? 'تم التسليم' : 'ملغي',
                        style: TextStyle(color: t.status == 'delivered' ? Brand.success : Brand.danger)),
                  ),
                ),
            ]),
    );
  }
}

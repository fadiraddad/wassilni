import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'order_tracking_screen.dart';
import 'store_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void dispose() {
    BackendScope.read(context).markNotificationsRead();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: Live<List<AppNotification>>(
        load: (b) => b.notifications(),
        builder: (context, list) => list.isEmpty
            ? const Center(child: Text('ما في إشعارات'))
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, i) {
                  final n = list[i];
                  return ListTile(
                    tileColor: n.read ? null : Brand.orangeSoft,
                    leading: const CircleAvatar(backgroundColor: Brand.orange, child: Icon(Icons.notifications, color: Colors.white)),
                    title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${n.body}\n${L.ago(n.at)}'),
                    isThreeLine: true,
                    onTap: () {
                      final orderId = n.data['order_id'] as String?;
                      final storeId = n.data['store_id'] as String?;
                      if (orderId != null) {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => OrderTrackingScreen(orderId: orderId)));
                      } else if (storeId != null) {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: storeId)));
                      }
                    },
                  );
                },
              ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Everything sent to the captain (tasks, cancellations, the day's float…), newest first.
class CourierNotificationsScreen extends StatefulWidget {
  const CourierNotificationsScreen({super.key});
  @override
  State<CourierNotificationsScreen> createState() => _CourierNotificationsScreenState();
}

class _CourierNotificationsScreenState extends State<CourierNotificationsScreen> {
  late final Backend _b = BackendScope.read(context);

  @override
  void dispose() {
    _b.markNotificationsRead();
    super.dispose();
  }

  IconData _icon(AppNotification n) {
    final t = n.title;
    if (t.contains('إلغاء') || t.contains('سحب')) return Icons.cancel_outlined;
    if (t.contains('مهمة')) return Icons.delivery_dining;
    if (t.contains('عهدة') || t.contains('تسوية') || t.contains('أجرة')) return Icons.account_balance_wallet_outlined;
    return Icons.notifications;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: Live<List<AppNotification>>(
        load: (b) => b.notifications(),
        builder: (context, list) => list.isEmpty
            ? const Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.notifications_none, size: 64, color: Brand.grey),
                  SizedBox(height: 8),
                  Text('ما في إشعارات لسا', style: TextStyle(color: Brand.grey)),
                ]),
              )
            : ListView.separated(
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final n = list[i];
                  return ListTile(
                    tileColor: n.read ? null : Brand.orangeSoft,
                    leading: CircleAvatar(backgroundColor: Brand.orange, child: Icon(_icon(n), color: Colors.white)),
                    title: Text(n.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${n.body}\n${L.ago(n.at)}'),
                    isThreeLine: true,
                  );
                },
              ),
      ),
    );
  }
}

/// The bell in the home header, with the number of unread ones.
class NotificationsBell extends StatefulWidget {
  const NotificationsBell({super.key});
  @override
  State<NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends State<NotificationsBell> {
  Backend? _b;
  int _unread = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _b) {
      _b?.removeListener(_count);
      _b = b..addListener(_count);
      _count();
    }
  }

  @override
  void dispose() {
    _b?.removeListener(_count);
    super.dispose();
  }

  Future<void> _count() async {
    try {
      final n = (await _b!.notifications()).where((n) => !n.read).length;
      if (mounted && n != _unread) setState(() => _unread = n);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const CourierNotificationsScreen()));
        _count();
      },
      icon: Badge(
        isLabelVisible: _unread > 0,
        label: Text(_unread > 9 ? '9+' : '$_unread'),
        backgroundColor: Brand.orange,
        child: const Icon(Icons.notifications_outlined, color: Colors.white70),
      ),
    );
  }
}

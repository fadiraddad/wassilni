import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'account_tab.dart';
import 'history_tab.dart';
import 'hours_screen.dart';
import 'menu_tab.dart';
import 'orders_tab.dart';
import 'request_courier_screen.dart';

/// Main screen of the store app: the store's open/closed switch and 4 tabs.
class StoreHome extends StatelessWidget {
  const StoreHome({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<List<MyStore>>(
      load: (b) => b.myStores(),
      builder: (context, stores) => stores.isEmpty
          ? const WrongAccountScreen(message: 'لا يوجد متجر مرتبط بحسابك بعد. تواصل مع الإدارة.')
          : _StoreShell(store: stores.first),
    );
  }
}

class _StoreShell extends StatefulWidget {
  const _StoreShell({required this.store});
  final MyStore store;
  @override
  State<_StoreShell> createState() => _StoreShellState();
}

class _StoreShellState extends State<_StoreShell> {
  int _tab = 0;
  Backend? _b;
  Set<String> _known = {};
  String? _ring; // banner text while a new order waits

  MyStore get store => widget.store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _b) {
      _b?.removeListener(_watch);
      _b = b..addListener(_watch);
      _watch();
    }
  }

  @override
  void dispose() {
    _alarm.stop();
    _b?.removeListener(_watch);
    super.dispose();
  }

  final _alarm = OrderAlarm.instance;
  bool _muted = false; // silenced by the owner until the next new order

  /// New order → spoken alert «هناك طلبية من وصّللي», repeated until the
  /// order is accepted or rejected (or the owner taps «إيقاف الصوت»).
  Future<void> _watch() async {
    try {
      final list = await _b!.storeOrders(store.id);
      final pending = list.where((o) => o.status == 'pending_store').map((o) => o.id).toSet();
      final fresh = pending.difference(_known);
      if (fresh.isNotEmpty) {
        _muted = false;
        HapticFeedback.heavyImpact();
        if (mounted) setState(() => _ring = OrderAlarm.phrase);
      }
      if (pending.isNotEmpty && !_muted && _alarm.unlocked) {
        _alarm.start();
      }
      if (pending.isEmpty) {
        _alarm.stop();
        if (_ring != null && mounted) setState(() => _ring = null);
      }
      _known = pending;
    } catch (_) {}
  }

  Future<void> _enableSound() async {
    await _alarm.unlock();
    if (!mounted) return;
    setState(() {});
    if (_known.isNotEmpty) {
      _muted = false;
      _alarm.start();
    } else {
      await _alarm.playOnce(); // let the owner hear what the alert sounds like
    }
  }

  /// مفتوح / مشغول لمدة / مغلق (بيرجع يفتح لحاله على موعد الفتح الجاي إذا في مواعيد).
  Future<void> _changeStatus() async {
    final choice = await showModalBottomSheet<(String, int?)>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('حالة المتجر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ),
          ListTile(
            leading: const Icon(Icons.storefront, color: Brand.success),
            title: const Text('مفتوح', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('بيستقبل طلبات'),
            selected: store.status == 'open',
            onTap: () => Navigator.pop(ctx, ('open', null)),
          ),
          const Divider(height: 1),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Row(children: [
              Icon(Icons.hourglass_top, color: Brand.orange),
              SizedBox(width: 12),
              Text('مشغول (ضغط شغل)', style: TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text('ما بتوصلك طلبات جديدة، وبعد المدة بيرجع يفتح لحاله.', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (m, label) in [(30, 'نص ساعة'), (60, 'ساعة'), (120, 'ساعتين'), (180, '3 ساعات')])
                ActionChip(label: Text(label), onPressed: () => Navigator.pop(ctx, ('busy', m))),
            ]),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.lock_clock, color: Brand.danger),
            title: const Text('مغلق', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(store.hoursEnabled
                ? 'بيرجع يفتح لحاله على موعد الفتح الجاي'
                : 'بيضل مسكّر لحد ما تفتحه. حدد مواعيد الدوام عشان يفتح لحاله.'),
            selected: store.status == 'closed',
            onTap: () => Navigator.pop(ctx, ('closed', null)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('مواعيد الدوام'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => HoursScreen(store: store)));
            },
          ),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    final (status, minutes) = choice;
    final b = context.backend;
    DateTime? until;
    final ok = await runAction(context, () async => until = await b.storeSetStatus(store.id, status, minutes: minutes));
    if (!ok || !mounted) return;
    final msg = switch (status) {
      'open' => 'المتجر مفتوح ويستقبل الطلبات',
      'busy' => 'مشغول لحد ${L.time(until!)}، وبعدها بيرجع يفتح لحاله',
      _ => until == null ? 'تم إغلاق المتجر' : 'تم الإغلاق. بيرجع يفتح لحاله ${_when(until!)}',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  static String _when(DateTime t) {
    final now = DateTime.now();
    final days = DateTime(t.year, t.month, t.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final day = switch (days) { 0 => 'اليوم', 1 => 'بكرا', _ => L.date(t) };
    return '$day الساعة ${L.time(t)}';
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      OrdersTab(storeId: store.id),
      HistoryTab(storeId: store.id),
      MenuTab(storeId: store.id),
      AccountTab(store: store),
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Brand.black,
        foregroundColor: Colors.white,
        titleTextStyle: const TextStyle(fontFamily: Brand.font, fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white),
        title: Text(store.name),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: ActionChip(
              onPressed: _changeStatus,
              backgroundColor: switch (store.status) {
                'open' => Brand.success,
                'busy' => Brand.orange,
                _ => const Color(0xFF5A5A5A),
              },
              side: BorderSide.none,
              avatar: Icon(
                  switch (store.status) { 'open' => Icons.storefront, 'busy' => Icons.hourglass_top, _ => Icons.lock_clock },
                  color: Colors.white,
                  size: 18),
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(switch (store.status) { 'open' => 'مفتوح', 'busy' => 'مشغول', _ => 'مغلق' },
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                const Icon(Icons.arrow_drop_down, color: Colors.white, size: 18),
              ]),
            ),
          ),
        ],
      ),
      body: Column(children: [
        if (store.isBusy || (!store.isOpen && store.closedUntil != null))
          Material(
            color: store.isBusy ? Brand.orangeSoft : const Color(0xFFEDEDED),
            child: ListTile(
              dense: true,
              leading: Icon(store.isBusy ? Icons.hourglass_top : Icons.lock_clock, color: store.isBusy ? Brand.orange : Brand.grey),
              title: Text(store.isBusy
                  ? 'مشغول لحد ${L.time(store.busyUntil!)}، وبعدها بيرجع يفتح لحاله'
                  : 'مغلق. بيرجع يفتح لحاله ${_when(store.closedUntil!)}'),
              trailing: TextButton(
                onPressed: () => runAction(context, () => context.backend.storeSetStatus(store.id, 'open'),
                    success: 'المتجر مفتوح ويستقبل الطلبات'),
                child: const Text('افتح هلأ'),
              ),
            ),
          ),
        if (store.isSuspended)
          const MaterialBanner(
              content: Text('المتجر موقوف من الإدارة حاليًا. تواصل مع الإدارة.'), actions: [SizedBox()], backgroundColor: Color(0xFFFFE3E0)),
        if (!_alarm.unlocked)
          Material(
            color: Brand.black,
            child: InkWell(
              onTap: _enableSound,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  Icon(Icons.volume_up, color: Brand.orange),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('اضغط هنا لتفعيل صوت تنبيه الطلبات',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                  Icon(Icons.touch_app, color: Colors.white70),
                ]),
              ),
            ),
          ),
        if (_ring != null)
          Material(
            color: Brand.orange,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
              child: Row(children: [
                const Icon(Icons.notifications_active, color: Colors.white),
                const SizedBox(width: 10),
                Expanded(child: Text(_ring!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16))),
                if (_alarm.ringing)
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.volume_off, size: 18),
                    label: const Text('إيقاف الصوت'),
                    onPressed: () => setState(() {
                      _muted = true;
                      _alarm.stop();
                      _tab = 0;
                    }),
                  )
                else
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () => setState(() => _tab = 0),
                    child: const Text('عرض'),
                  ),
              ]),
            ),
          ),
        Expanded(child: IndexedStack(index: _tab, children: pages)),
      ]),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              backgroundColor: Brand.black,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.delivery_dining),
              label: const Text('اطلب كابتن'),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => RequestCourierScreen(storeId: store.id, storeName: store.name, storeAreaId: store.areaId))),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'الطلبات'),
          NavigationDestination(icon: Icon(Icons.history), label: 'السجل'),
          NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'المنتجات'),
          NavigationDestination(icon: Icon(Icons.store_outlined), selectedIcon: Icon(Icons.store), label: 'حسابي'),
        ],
      ),
    );
  }
}

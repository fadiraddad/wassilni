import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../printing/printer_screen.dart';
import 'account_tab.dart';
import 'history_tab.dart';
import 'menu_tab.dart';
import 'orders_tab.dart';
import 'request_courier_screen.dart';
import 'support_button.dart';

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

class _StoreShellState extends State<_StoreShell> with WidgetsBindingObserver {
  int _tab = 0;
  Backend? _b;
  Set<String> _known = {};
  String? _ring; // banner text while a new order waits

  MyStore get store => widget.store;

  bool _onScreen = true; // the app is in front (else a background print handles new orders)
  List<Order> _pendingOrders = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final was = _onScreen;
    _onScreen = state == AppLifecycleState.resumed;
    // back in front: print any waiting order the background could not
    if (_onScreen && !was && _pendingOrders.isNotEmpty) unawaited(_printArrived(_pendingOrders));
  }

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
    WidgetsBinding.instance.removeObserver(this);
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
      // the receipt printer, when this device prints new orders as they arrive
      _pendingOrders = list.where((o) => o.status == 'pending_store' && o.items.isNotEmpty).toList();
      final toPrint = _pendingOrders.where((o) => fresh.contains(o.id)).toList();
      if (toPrint.isNotEmpty && _onScreen) unawaited(_printArrived(toPrint));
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

  /// One after the other, so each order prints once.
  Future<void> _printArrived(List<Order> orders) async {
    for (final o in orders) {
      if (!mounted) return;
      await printOnArrival(context, o);
    }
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

  Future<void> _changeStatus() => changeStoreStatus(context,
      storeId: store.id, status: store.status, hoursEnabled: store.hoursEnabled);

  static String _when(DateTime t) => storeWhenText(t);

  /// «حتى 22:00» under the status chip.
  String? get _statusDetail => switch (store.status) {
        'open' => store.closesAt == null ? null : 'حتى ${L.time(store.closesAt!)}',
        'busy' => 'لحد ${L.time(store.busyUntil!)}',
        _ => store.closedUntil == null ? null : 'بيفتح ${L.time(store.closedUntil!)}',
      };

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
                Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(switch (store.status) { 'open' => 'مفتوح', 'busy' => 'مشغول', _ => 'مغلق' },
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, height: 1.1)),
                  if (_statusDetail != null)
                    Text(_statusDetail!, style: const TextStyle(color: Colors.white, fontSize: 11, height: 1.1)),
                ]),
                const Icon(Icons.arrow_drop_down, color: Colors.white, size: 18),
              ]),
            ),
          ),
        ],
      ),
      body: Column(children: [
        if (store.isBusy || (!store.isOpen && store.closedUntil != null))
          Material(
            color: store.isBusy ? context.soft : context.tint(const Color(0xFFEDEDED)),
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
          MaterialBanner(
              content: const Text('المتجر موقوف من الإدارة حاليًا. تواصل مع الإدارة.'),
              actions: const [SizedBox()],
              backgroundColor: context.tint(const Color(0xFFFFE3E0))),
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
        Expanded(
          child: Stack(children: [
            Positioned.fill(child: IndexedStack(index: _tab, children: pages)),
            const PositionedDirectional(start: 12, bottom: 20, child: StoreSupportButton()),
          ]),
        ),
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
      // labels stay on one line (smaller text) so the four icons line up
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarTheme.of(context).copyWith(
          labelTextStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
        ),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.1,
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'الطلبات الحالية'),
              NavigationDestination(icon: Icon(Icons.history), label: 'الطلبات السابقة'),
              NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'المنتجات'),
              NavigationDestination(icon: Icon(Icons.store_outlined), selectedIcon: Icon(Icons.store), label: 'صفحة المتجر'),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'account_tab.dart';
import 'history_tab.dart';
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
  bool _primed = false;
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
    _b?.removeListener(_watch);
    super.dispose();
  }

  /// New order → alert sound + banner «هناك طلب من وصّللي».
  Future<void> _watch() async {
    try {
      final list = await _b!.storeOrders(store.id);
      final pending = list.where((o) => o.status == 'pending_store').map((o) => o.id).toSet();
      final fresh = pending.difference(_known);
      if (_primed && fresh.isNotEmpty) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
        if (mounted) setState(() => _ring = 'هناك طلب من ${Brand.name}');
      }
      if (pending.isEmpty && _ring != null && mounted) setState(() => _ring = null);
      _known = pending;
      _primed = true;
    } catch (_) {}
  }

  Future<void> _toggleOpen(bool open) async {
    final ok = open ||
        await confirm(context, 'إغلاق المتجر الآن؟',
            body: 'لن تصلك طلبات جديدة حتى تفتحه مرة أخرى. الزبائن يقدرون يتصفحوا ويجهزوا سلتهم.', ok: 'إغلاق');
    if (!ok || !mounted) return;
    await runAction(context, () => context.backend.storeSetOpen(store.id, open),
        success: open ? 'المتجر مفتوح ويستقبل الطلبات' : 'تم إغلاق المتجر');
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
          Text(store.isOpen ? 'مفتوح' : 'مغلق',
              style: TextStyle(color: store.isOpen ? const Color(0xFF7DDC9C) : Colors.white60, fontWeight: FontWeight.w700)),
          Switch(value: store.isOpen, activeThumbColor: Colors.white, activeTrackColor: Brand.success, onChanged: _toggleOpen),
          const SizedBox(width: 6),
        ],
      ),
      body: Column(children: [
        if (store.isSuspended)
          const MaterialBanner(
              content: Text('المتجر موقوف من الإدارة حاليًا. تواصل مع الإدارة.'), actions: [SizedBox()], backgroundColor: Color(0xFFFFE3E0)),
        if (_ring != null)
          Material(
            color: Brand.orange,
            child: InkWell(
              onTap: () => setState(() {
                _tab = 0;
                _ring = null;
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(children: [
                  const Icon(Icons.notifications_active, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(_ring!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16))),
                  const Text('عرض', style: TextStyle(color: Colors.white, decoration: TextDecoration.underline)),
                ]),
              ),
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

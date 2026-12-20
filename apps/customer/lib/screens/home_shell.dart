import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'account_screen.dart';
import 'carts_screen.dart';
import 'home_screen.dart';
import 'menu_drawer.dart';
import 'onboarding.dart';
import 'orders_screen.dart';

/// Bottom bar: مطاعم · متاجر · سلتي · طلباتي · صفحتي.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_HomeShellState>()?.setTab(tab);
  static const food = 0, shops = 1, cart = 2, orders = 3, account = 4;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _key = GlobalKey<ScaffoldState>();
  int _tab = 0;
  void setTab(int t) => setState(() => _tab = t);
  Backend? _backend;
  bool _askingName = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = BackendScope.read(context);
    if (b != _backend) {
      _backend?.removeListener(_checkName);
      _backend = b..addListener(_checkName);
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkName());
    }
  }

  @override
  void dispose() {
    _backend?.removeListener(_checkName);
    super.dispose();
  }

  /// First sign-in: ask for the name once.
  Future<void> _checkName() async {
    final u = _backend?.currentUser;
    if (_askingName || !mounted || u == null || u.name.trim().isNotEmpty) return;
    _askingName = true;
    await askNameIfMissing(context);
    _askingName = false;
  }

  @override
  Widget build(BuildContext context) {
    void menu() => _key.currentState?.openDrawer();
    return Scaffold(
      key: _key,
      drawer: const MenuDrawer(),
      body: IndexedStack(index: _tab, children: [
        HomeScreen(group: 'food', onMenu: menu),
        HomeScreen(group: 'shops', onMenu: menu),
        const CartsScreen(),
        const OrdersScreen(),
        const AccountScreen(),
      ]),
      bottomNavigationBar: ListenableBuilder(
        listenable: carts,
        builder: (context, _) => NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: setTab,
          backgroundColor: Colors.white,
          indicatorColor: Brand.orangeSoft,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            const NavigationDestination(
                icon: Icon(Icons.restaurant), selectedIcon: Icon(Icons.restaurant, color: Brand.orange), label: 'مطاعم'),
            const NavigationDestination(
                icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront, color: Brand.orange), label: 'متاجر'),
            NavigationDestination(
              icon: Badge(
                  isLabelVisible: carts.totalCount > 0,
                  label: Text('${carts.totalCount}'),
                  backgroundColor: Brand.orange,
                  child: const Icon(Icons.shopping_basket_outlined)),
              selectedIcon: const Icon(Icons.shopping_basket, color: Brand.orange),
              label: 'سلتي',
            ),
            const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long, color: Brand.orange), label: 'طلباتي'),
            const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: Brand.orange), label: 'صفحتي'),
          ],
        ),
      ),
    );
  }
}

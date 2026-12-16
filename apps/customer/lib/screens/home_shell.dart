import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'account_screen.dart';
import 'carts_screen.dart';
import 'home_screen.dart';
import 'orders_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  static void goTo(BuildContext context, int tab) => context.findAncestorStateOfType<_HomeShellState>()?.setTab(tab);
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  void setTab(int t) => setState(() => _tab = t);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: const [HomeScreen(), OrdersScreen(), CartsScreen(), AccountScreen()]),
      bottomNavigationBar: ListenableBuilder(
        listenable: carts,
        builder: (context, _) => NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: setTab,
          backgroundColor: Colors.white,
          indicatorColor: Brand.orangeSoft,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home, color: Brand.orange), label: 'الرئيسية'),
            const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long, color: Brand.orange), label: 'طلباتي'),
            NavigationDestination(
              icon: Badge(
                  isLabelVisible: carts.totalCount > 0,
                  label: Text('${carts.totalCount}'),
                  backgroundColor: Brand.orange,
                  child: const Icon(Icons.shopping_bag_outlined)),
              selectedIcon: const Icon(Icons.shopping_bag, color: Brand.orange),
              label: 'السلة',
            ),
            const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: Brand.orange), label: 'حسابي'),
          ],
        ),
      ),
    );
  }
}

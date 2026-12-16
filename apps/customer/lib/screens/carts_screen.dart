import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'checkout_screen.dart';

class CartsScreen extends StatelessWidget {
  const CartsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('السلة')),
      body: ListenableBuilder(
        listenable: carts,
        builder: (context, _) {
          final ids = carts.storeIds;
          if (ids.isEmpty) {
            return const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.shopping_bag_outlined, size: 64, color: Brand.grey),
                SizedBox(height: 8),
                Text('سلتك فاضية'),
                Text('كل متجر إله سلة لحاله', style: TextStyle(color: Brand.grey)),
              ]),
            );
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('كل متجر إله سلة وطلب وفاتورة منفصلة', style: TextStyle(color: Brand.grey)),
            const SizedBox(height: 8),
            for (final id in ids)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.storefront, color: Brand.orange)),
                    title: Text(carts.storeName(id), style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${carts.count(id)} منتج · ${L.money(carts.subtotal(id) - carts.discount(id))}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirm(context, 'حذف السلة؟', ok: 'حذف', danger: true)) carts.clear(id);
                        },
                      ),
                      const Icon(Icons.chevron_left),
                    ]),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(storeId: id))),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

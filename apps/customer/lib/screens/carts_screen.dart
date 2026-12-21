import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'onboarding.dart';

import '../main.dart';
import 'checkout_screen.dart';
import 'home_shell.dart';
import 'home_widgets.dart';

class CartsScreen extends StatelessWidget {
  const CartsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('السلة'))),
      body: ListenableBuilder(
        listenable: carts,
        builder: (context, _) {
          final ids = carts.storeIds;
          if (ids.isEmpty) {
            return EmptyIllustration(
              icon: Icons.shopping_basket_outlined,
              title: tr('سلتك فاضية'),
              hint: tr('ضيف أكل أو أغراض من أي متجر وبتلاقيها هون'),
              action: tr('تصفّح {0}', [Brand.name]),
              onAction: () => HomeShell.goTo(context, HomeShell.food),
            );
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(tr('كل متجر إله سلة وطلب وفاتورة منفصلة'), style: TextStyle(color: Brand.grey)),
            const SizedBox(height: 8),
            for (final id in ids)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: const CircleAvatar(backgroundColor: Brand.orangeSoft, child: Icon(Icons.storefront, color: Brand.orange)),
                    title: Text(carts.storeName(id), style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(tr('{0} منتج · {1}', [carts.count(id), L.money(carts.subtotal(id) - carts.discount(id))])),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await confirm(context, tr('حذف السلة؟'), ok: tr('حذف'), danger: true)) carts.clear(id);
                        },
                      ),
                      const Icon(Icons.chevron_left),
                    ]),
                    onTap: () => pushSignedIn(context, CheckoutScreen(storeId: id)),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

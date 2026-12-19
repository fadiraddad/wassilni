import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// The menu is built by the admin; the store only marks items unavailable.
class MenuTab extends StatelessWidget {
  const MenuTab({super.key, required this.storeId});
  final String storeId;

  @override
  Widget build(BuildContext context) {
    return Live<(List<ProductSection>, List<Product>)>(
      load: (b) async => (await b.sections(storeId), await b.storeMenu(storeId)),
      builder: (context, data) {
        final (sections, products) = data;
        final groups = <String?, List<Product>>{};
        for (final p in products) {
          groups.putIfAbsent(p.sectionId, () => []).add(p);
        }
        final off = products.where((p) => !p.isAvailable).length;
        return ListView(padding: const EdgeInsets.all(14), children: [
          Card(
            color: Brand.orangeSoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                  'لما يخلص منتج، اطفيه من هون وما بيقدر الزبون يطلبه. لتعديل الأسعار أو الصور أو إضافة منتجات تواصل مع الإدارة.'
                  '${off > 0 ? '\nحاليًا $off منتج غير متوفر.' : ''}'),
            ),
          ),
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Text(sections.where((s) => s.id == entry.key).firstOrNull?.name ?? 'منتجات',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            Card(
              child: Column(children: [
                for (final p in entry.value)
                  SwitchListTile(
                    title: Text(p.name,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            decoration: p.isAvailable ? null : TextDecoration.lineThrough,
                            color: p.isAvailable ? null : Brand.grey)),
                    subtitle: Text(p.isAvailable ? L.money(p.price) : 'غير متوفر'),
                    value: p.isAvailable,
                    onChanged: (v) => runAction(context, () => context.backend.storeSetProductAvailable(p.id, v),
                        success: v ? '${p.name} متوفر' : '${p.name} غير متوفر الآن'),
                  ),
              ]),
            ),
          ],
        ]);
      },
    );
  }
}

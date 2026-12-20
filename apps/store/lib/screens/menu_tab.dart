import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// The menu is built by the admin; the store only marks items unavailable.
class MenuTab extends StatefulWidget {
  const MenuTab({super.key, required this.storeId});
  final String storeId;
  @override
  State<MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends State<MenuTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final storeId = widget.storeId;
    return Live<(List<ProductSection>, List<Product>, List<StoreAddon>)>(
      load: (b) async => (await b.sections(storeId), await b.storeMenu(storeId), await b.storeAddons(storeId)),
      builder: (context, data) {
        final (sections, allProducts, allAddons) = data;
        final sectionName = {for (final s in sections) s.id: s.name};
        final products =
            allProducts.where((p) => matchesSearch(_q, [p.name, p.description, sectionName[p.sectionId]])).toList();
        final addons = allAddons.where((a) => matchesSearch(_q, [a.name])).toList();
        final groups = <String?, List<Product>>{};
        for (final p in products) {
          groups.putIfAbsent(p.sectionId, () => []).add(p);
        }
        final off = allProducts.where((p) => !p.isAvailable).length;
        return ListView(padding: const EdgeInsets.all(14), children: [
          Card(
            color: Brand.orangeSoft,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                  'لما يخلص منتج أو حجم أو إضافة، اطفيه من هون وما بيقدر الزبون يطلبه. لتعديل الأسعار أو الصور أو إضافة منتجات تواصل مع الإدارة.'
                  '${off > 0 ? '\nحاليًا $off منتج غير متوفر.' : ''}'),
            ),
          ),
          SearchBox(
            hint: 'ابحث عن منتج أو إضافة',
            padding: const EdgeInsets.only(top: 10),
            onChanged: (v) => setState(() => _q = v),
          ),
          if (_q.trim().isNotEmpty && products.isEmpty && addons.isEmpty) NoSearchResults(_q),
          if (addons.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 14, 4, 2),
              child: Text('الإضافات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
              child: Text('الإضافة المطفية بتختفي عند الزبون من كل المنتجات', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
            ),
            Card(
              child: Column(children: [
                for (final a in addons)
                  SwitchListTile(
                    title: Text(a.name,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            decoration: a.isAvailable ? null : TextDecoration.lineThrough,
                            color: a.isAvailable ? null : Brand.grey)),
                    subtitle: Text(a.isAvailable ? '+ ${L.money(a.price)}' : 'غير متوفرة'),
                    value: a.isAvailable,
                    onChanged: (v) => runAction(context, () => context.backend.storeSetAddonAvailable(a.id, v),
                        success: v ? '${a.name} متوفرة' : '${a.name} مخفية عن الزبائن'),
                  ),
              ]),
            ),
          ],
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
              child: Text(sections.where((s) => s.id == entry.key).firstOrNull?.name ?? 'منتجات',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            Card(
              child: Column(children: [
                for (final p in entry.value) ...[
                  SwitchListTile(
                    secondary: ProductThumb(p.imageUrl, size: 44, radius: 10),
                    title: Text(p.name,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            decoration: p.isAvailable ? null : TextDecoration.lineThrough,
                            color: p.isAvailable ? null : Brand.grey)),
                    subtitle: Text(!p.isAvailable
                        ? 'غير متوفر'
                        : p.hasSizes
                            ? 'من ${L.money(p.price)} · اضغط على الحجم لتطفيه'
                            : L.money(p.price)),
                    value: p.isAvailable,
                    onChanged: (v) => runAction(context, () => context.backend.storeSetProductAvailable(p.id, v),
                        success: v ? '${p.name} متوفر' : '${p.name} غير متوفر الآن'),
                  ),
                  if (p.hasSizes && p.isAvailable)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final z in p.sizes)
                          FilterChip(
                            label: Text('${z.code} · ${L.money(z.price)}'),
                            selected: z.isAvailable,
                            onSelected: (v) => runAction(context, () => context.backend.storeSetSizeAvailable(z.id, v),
                                success: v ? 'حجم ${z.code} متوفر' : 'حجم ${z.code} غير متوفر الآن'),
                          ),
                      ]),
                    ),
                ],
              ]),
            ),
          ],
        ]);
      },
    );
  }
}

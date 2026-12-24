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
        Widget grid(List<Widget> cards) => GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 4 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: .78,
              children: cards,
            );
        return DefaultTabController(
          length: 2,
          child: Column(children: [
            Container(
              height: 46,
              margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(12)),
              child: TabBar(
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(9)),
                labelColor: Colors.white,
                unselectedLabelColor: context.ink,
                labelStyle: const TextStyle(fontFamily: Brand.font, fontWeight: FontWeight.w800),
                tabs: [Tab(text: 'المنتجات (${allProducts.length})'), Tab(text: 'الإضافات (${allAddons.length})')],
              ),
            ),
            SearchBox(
              hint: 'ابحث عن منتج أو إضافة',
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              onChanged: (v) => setState(() => _q = v),
            ),
            Expanded(
              child: TabBarView(children: [
                ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 90), children: [
                  Text(
                      'اضغط على «متوفر» لتطفي المنتج لما يخلص، وعلى المنتج لتطفي حجم معيّن. الأسعار والصور من الإدارة.'
                      '${off > 0 ? ' حاليًا $off غير متوفر.' : ''}',
                      style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                  if (_q.trim().isNotEmpty && products.isEmpty) NoSearchResults(_q),
                  for (final entry in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                      child: Text(sectionName[entry.key] ?? 'منتجات',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    ),
                    grid([
                      for (final p in entry.value)
                        _ItemCard(
                          image: p.imageUrl,
                          icon: Icons.fastfood_outlined,
                          name: p.name,
                          price: p.hasSizes ? 'من ${L.money(p.price)}' : L.money(p.price),
                          note: p.hasSizes ? '${p.sizes.where((z) => z.isAvailable).length} من ${p.sizes.length} أحجام متوفرة' : null,
                          available: p.isAvailable,
                          onTap: p.hasSizes ? () => _sizesSheet(context, p) : null,
                          onToggle: () => runAction(context, () => context.backend.storeSetProductAvailable(p.id, !p.isAvailable),
                              success: !p.isAvailable ? '${p.name} متوفر' : '${p.name} غير متوفر الآن'),
                        ),
                    ]),
                  ],
                ]),
                ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 90), children: [
                  const Text('الإضافة المطفية بتختفي عند الزبون من كل المنتجات.', style: TextStyle(color: Brand.grey, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  if (addons.isEmpty)
                    _q.trim().isNotEmpty
                        ? NoSearchResults(_q)
                        : const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: Text('ما في إضافات لهالمتجر', style: TextStyle(color: Brand.grey))))
                  else
                    grid([
                      for (final a in addons)
                        _ItemCard(
                          icon: Icons.add_circle_outline,
                          name: a.name,
                          price: '+ ${L.money(a.price)}',
                          available: a.isAvailable,
                          onToggle: () => runAction(context, () => context.backend.storeSetAddonAvailable(a.id, !a.isAvailable),
                              success: !a.isAvailable ? '${a.name} متوفرة' : '${a.name} مخفية عن الزبائن'),
                        ),
                    ]),
                ]),
              ]),
            ),
          ]),
        );
      },
    );
  }

  void _sizesSheet(BuildContext context, Product p) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Live<List<Product>>(
            load: (b) => b.storeMenu(widget.storeId),
            builder: (ctx, list) {
              final now = list.where((x) => x.id == p.id).firstOrNull ?? p;
              return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text('أحجام ${now.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text('اطفي الحجم اللي خلص، والباقي بيضل عند الزبون', style: TextStyle(color: Brand.grey)),
                ),
                for (final z in now.sizes)
                  SwitchListTile(
                    title: Text(z.code, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(L.money(z.price)),
                    value: z.isAvailable,
                    onChanged: (v) => runAction(ctx, () => ctx.backend.storeSetSizeAvailable(z.id, v),
                        success: v ? 'حجم ${z.code} متوفر' : 'حجم ${z.code} غير متوفر الآن'),
                  ),
                const SizedBox(height: 12),
              ]);
            },
          ),
        ),
      );
}

/// A product or add-on square: photo, name, price and a quick «متوفر» switch.
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    this.image,
    required this.icon,
    required this.name,
    required this.price,
    this.note,
    required this.available,
    required this.onToggle,
    this.onTap,
  });
  final String? image;
  final IconData icon;
  final String name, price;
  final String? note;
  final bool available;
  final VoidCallback onToggle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: available ? 1 : .55,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: image != null
                      ? LayoutBuilder(
                          builder: (_, c) => FittedBox(
                              fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: ProductThumb(image, size: c.maxWidth, radius: 0)))
                      : Container(color: context.soft, child: Icon(icon, color: Brand.orange, size: 40)),
                ),
              ),
              const SizedBox(height: 6),
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(note ?? price,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.grey, fontSize: 12)),
              if (note != null) Text(price, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 6),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide(color: context.isDark ? BrandDark.line : (available ? const Color(0xFFDDEEDD) : const Color(0xFFF5C6C0))),
                  backgroundColor: context.tint(available ? const Color(0xFFF3FBF5) : const Color(0xFFFFF1EF)),
                ),
                onPressed: onToggle,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.circle, size: 10, color: available ? Brand.success : Brand.danger),
                  const SizedBox(width: 6),
                  Text(available ? 'متوفر' : 'غير متوفر',
                      style: TextStyle(color: available ? Brand.success : Brand.danger, fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

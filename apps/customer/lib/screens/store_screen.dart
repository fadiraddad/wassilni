import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../main.dart';
import 'checkout_screen.dart';

class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key, required this.storeId});
  final String storeId;

  @override
  Widget build(BuildContext context) {
    return Live<(Store, List<ProductSection>, List<Product>)>(
      load: (b) async => (await b.store(storeId), await b.sections(storeId), await b.products(storeId)),
      builder: (context, d) {
        final (store, sections, products) = d;
        return DefaultTabController(
          length: sections.length,
          child: Scaffold(
            body: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 210,
                  backgroundColor: Colors.white,
                  flexibleSpace: FlexibleSpaceBar(background: _Header(store: store)),
                  bottom: sections.length > 1
                      ? TabBar(
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          labelColor: Brand.orange,
                          indicatorColor: Brand.orange,
                          labelStyle: const TextStyle(fontFamily: Brand.font, fontWeight: FontWeight.w800),
                          tabs: [for (final s in sections) Tab(text: s.name)],
                        )
                      : null,
                ),
              ],
              body: TabBarView(children: [
                for (final sec in sections)
                  ListView(padding: const EdgeInsets.only(bottom: 100), children: [
                    if (!store.isOpen)
                      Container(
                        margin: const EdgeInsets.all(12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFFFFEDEB), borderRadius: BorderRadius.circular(12)),
                        child: const Text(
                            'المتجر مغلق حاليًا. بتقدر تضيف للسلة وتجهّز طلبك، وبنذكّرك أول ما يفتح.',
                            style: TextStyle(color: Brand.danger, fontWeight: FontWeight.w600)),
                      ),
                    for (final p in products.where((p) => p.sectionId == sec.id)) _ProductTile(store: store, product: p),
                  ]),
              ]),
            ),
            bottomNavigationBar: ListenableBuilder(
              listenable: carts,
              builder: (context, _) {
                final n = carts.count(store.id);
                if (n == 0) return const SizedBox.shrink();
                return SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(storeId: store.id))),
                      child: Row(children: [
                        CircleAvatar(radius: 14, backgroundColor: Colors.white, child: Text('$n', style: const TextStyle(color: Brand.orange, fontWeight: FontWeight.w800))),
                        const SizedBox(width: 10),
                        const Text('عرض السلة'),
                        const Spacer(),
                        Text(L.money(carts.subtotal(store.id) - carts.discount(store.id))),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.store});
  final Store store;
  @override
  Widget build(BuildContext context) {
    final s = store;
    return Container(
      color: Brand.orangeSoft,
      padding: const EdgeInsets.fromLTRB(16, 70, 16, 56),
      child: Row(children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Icon(L.categoryIcon(s.categorySlug), color: Brand.orange, size: 38),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(s.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            if (s.description != null) Text(s.description!, style: const TextStyle(color: Brand.grey)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              Pill(s.isOpen ? 'مفتوح' : 'مغلق', color: s.isOpen ? Brand.success : Brand.danger),
              Pill('⭐ ${s.rating.toStringAsFixed(1)} (${s.ratingCount})', color: Brand.black),
              Pill('${s.avgPrepMinutes + 10}–${s.avgPrepMinutes + 20} دقيقة', color: Brand.black, icon: Icons.schedule),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.store, required this.product});
  final Store store;
  final Product product;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return ListenableBuilder(
      listenable: carts,
      builder: (context, _) {
        final qty = carts.qtyOf(store.id, p.id);
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.fastfood_outlined, color: Brand.grey),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: TextStyle(fontWeight: FontWeight.w800, color: p.isAvailable ? null : Brand.grey)),
                if (p.description != null) Text(p.description!, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                const SizedBox(height: 4),
                Row(children: [
                  Text(L.money(p.finalPrice), style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.orange)),
                  if (p.discountPct > 0) ...[
                    const SizedBox(width: 6),
                    Text(L.money(p.price),
                        style: const TextStyle(decoration: TextDecoration.lineThrough, color: Brand.grey, fontSize: 12)),
                    const SizedBox(width: 6),
                    Pill('-${p.discountPct.toStringAsFixed(0)}%', color: Brand.success),
                  ],
                ]),
              ]),
            ),
            if (!p.isAvailable)
              const Pill('غير متوفر', color: Brand.grey)
            else if (qty == 0)
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Brand.orange),
                icon: const Icon(Icons.add, color: Colors.white),
                onPressed: () => _add(context),
              )
            else
              QtyStepper(
                qty: qty,
                onChanged: (v) => carts.setQty(store.id, p.id, v),
              ),
          ]),
        );
      },
    );
  }

  void _add(BuildContext context) {
    carts.add(store, product);
    if (!store.isOpen) {
      context.backend.remindWhenOpen(store.id);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أضفناه للسلة. المتجر مغلق حاليًا، بنبعتلك إشعار أول ما يفتح 🔔')));
    }
  }
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.qty, required this.onChanged});
  final int qty;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add, color: Brand.orange), onPressed: () => onChanged(qty + 1)),
          Text('$qty', style: const TextStyle(fontWeight: FontWeight.w900)),
          IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(qty == 1 ? Icons.delete_outline : Icons.remove, color: Brand.orange),
              onPressed: () => onChanged(qty - 1)),
        ]),
      );
}

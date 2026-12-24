import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'onboarding.dart';

import '../main.dart';
import 'checkout_screen.dart';
import 'home_widgets.dart';

class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key, required this.storeId});
  final String storeId;

  @override
  Widget build(BuildContext context) {
    return Live<(Store, List<ProductSection>, List<Product>, List<StoreAddon>)>(
      load: (b) async =>
          (await b.store(storeId), await b.sections(storeId), await b.products(storeId), await b.storeAddons(storeId)),
      builder: (context, d) {
        final (store, sections, products, addons) = d;
        return DefaultTabController(
          length: sections.length,
          child: Scaffold(
            body: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 210,
                  backgroundColor: context.card,
                  flexibleSpace: FlexibleSpaceBar(background: _Header(store: store)),
                  actions: [
                    ListenableBuilder(
                      listenable: favorites,
                      builder: (context, _) {
                        final fav = favorites.has(store.id);
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: context.card),
                            tooltip: fav ? tr('شيل من المفضلة') : tr('ضيف للمفضلة'),
                            icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? Brand.danger : context.ink),
                            onPressed: () {
                              favorites.toggle(store.id);
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(SnackBar(
                                    content: Text(fav ? tr('انشال من المحلات المفضلة') : tr('انضاف للمحلات المفضلة ❤️'))));
                            },
                          ),
                        );
                      },
                    ),
                  ],
                  bottom: sections.length > 1
                      ? TabBar(
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          labelColor: Brand.orange,
                          indicatorColor: Brand.orange,
                          labelStyle: const TextStyle(fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback, fontWeight: FontWeight.w800),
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
                        decoration: BoxDecoration(color: context.tint(const Color(0xFFFFEDEB)), borderRadius: BorderRadius.circular(12)),
                        child: Text(
                            tr('{0} بتقدر تضيف للسلة وتجهّز طلبك، وبنذكّرك أول ما يفتح.', [store.reopenText ?? tr('المتجر مغلق حاليًا.')]),
                            style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600)),
                      ),
                    for (final p in products.where((p) => p.sectionId == sec.id)) _ProductTile(store: store, product: p, addons: addons),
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
                      onPressed: () => pushSignedIn(context, CheckoutScreen(storeId: store.id)),
                      child: Row(children: [
                        CircleAvatar(radius: 14, backgroundColor: Colors.white, child: Text('$n', style: const TextStyle(color: Brand.orange, fontWeight: FontWeight.w800))),
                        const SizedBox(width: 10),
                        Text(tr('عرض السلة')),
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
    final cover = s.coverUrl;
    final dark = cover != null;
    final info = Container(
      color: dark ? null : context.soft,
      padding: const EdgeInsets.fromLTRB(16, 70, 16, 56),
      child: Row(children: [
        ProductThumb(s.logoUrl, size: 72, radius: 20, icon: L.categoryIcon(s.categorySlug), background: context.card),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(s.name, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: dark ? Colors.white : null)),
            if (s.description != null) Text(s.description!, style: TextStyle(color: dark ? Colors.white70 : Brand.grey)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              Pill(s.statusLabel, color: s.isOpen ? Brand.success : (s.isBusy ? Brand.orange : Brand.danger)),
              Pill('⭐ ${s.rating.toStringAsFixed(1)} (${s.ratingCount})', color: dark ? Colors.white : context.ink),
              Pill(tr('{0}–{1} دقيقة', [s.avgPrepMinutes + 10, s.avgPrepMinutes + 20]),
                  color: dark ? Colors.white : context.ink, icon: Icons.schedule),
              if (storeDeliveryOffers.value[s.id] case final o?)
                Pill(o.label, color: dark ? Colors.white : Brand.success, icon: Icons.delivery_dining),
            ]),
          ]),
        ),
      ]),
    );
    if (!dark) return info;
    return Stack(fit: StackFit.expand, children: [
      LayoutBuilder(
          builder: (_, c) => FittedBox(
              fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: ProductThumb(cover, size: c.maxWidth, radius: 0))),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33000000), Color(0xCC000000)]),
        ),
      ),
      info,
    ]);
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.store, required this.product, required this.addons});
  final Store store;
  final Product product;
  final List<StoreAddon> addons;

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
          decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            GestureDetector(
              onTap: p.imageUrl == null ? null : () => _showPhoto(context),
              child: Opacity(opacity: p.isAvailable ? 1 : .5, child: ProductThumb(p.imageUrl, size: 72, radius: 14)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: TextStyle(fontWeight: FontWeight.w800, color: p.isAvailable ? null : Brand.grey)),
                if (p.description != null) Text(p.description!, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                const SizedBox(height: 4),
                if (p.hasSizes)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(tr('الأحجام: {0}', [p.sizes.map((z) => z.code).join(' · ')]),
                        style: const TextStyle(fontSize: 12, color: Brand.grey)),
                  ),
                Row(children: [
                  if (p.hasSizes) Text(tr('من '), style: TextStyle(fontSize: 12, color: Brand.grey)),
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
              Pill(tr('غير متوفر'), color: Brand.grey)
            else if (p.hasOptions)
              Badge(
                isLabelVisible: qty > 0,
                label: Text('$qty'),
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Brand.orange),
                  icon: const Icon(Icons.add, color: Colors.white),
                  onPressed: () => _choose(context),
                ),
              )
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

  void _showPhoto(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: GestureDetector(
          onTap: () => Navigator.pop(ctx),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AspectRatio(aspectRatio: 1, child: LayoutBuilder(builder: (_, c) => ProductThumb(product.imageUrl, size: c.maxWidth, radius: 0))),
            Padding(
                padding: const EdgeInsets.all(12),
                child: Text(product.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          ]),
        ),
      ),
    );
  }

  Future<void> _choose(BuildContext context) async {
    var added = false;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ProductOptionsSheet(store: store, product: product, addons: addons, onAdded: () => added = true),
    );
    if (added && context.mounted) _remindIfClosed(context);
  }

  void _add(BuildContext context) {
    carts.add(store, product);
    _remindIfClosed(context);
  }

  void _remindIfClosed(BuildContext context) {
    if (!store.isOpen) {
      context.backend.remindWhenOpen(store.id);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('أضفناه للسلة. المتجر مغلق حاليًا، بنبعتلك إشعار أول ما يفتح 🔔'))));
    }
  }
}

/// Pick a size (required when the product has sizes), add-ons and quantity.
class ProductOptionsSheet extends StatefulWidget {
  const ProductOptionsSheet({super.key, required this.store, required this.product, required this.addons, this.onAdded});
  final Store store;
  final Product product;
  final List<StoreAddon> addons;
  final VoidCallback? onAdded;
  @override
  State<ProductOptionsSheet> createState() => _ProductOptionsSheetState();
}

class _ProductOptionsSheetState extends State<ProductOptionsSheet> {
  ProductSize? _size;
  final _picked = <String>{};
  int _qty = 1;
  // lines added while the sheet stays open («أضف وكمّل»), shown at the top
  final _added = <String>[];

  Product get p => widget.product;
  // unavailable add-ons are hidden
  List<StoreAddon> get _offered =>
      widget.addons.where((a) => a.isAvailable && p.addonIds.contains(a.id)).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  void initState() {
    super.initState();
    _size = p.sizes.where((z) => z.isAvailable).firstOrNull;
  }

  void _addLine(CartLine line) {
    carts.add(widget.store, p, size: line.size, addons: line.addons, qty: _qty);
    widget.onAdded?.call();
  }

  /// Adds this one and clears the choices for the next one, keeping the sheet open.
  void _addAndAnother(CartLine line) {
    _addLine(line);
    final parts = [
      if (line.size != null) L.sizeLabel(line.size!.code),
      ...line.addons.map((a) => a.name),
    ];
    setState(() {
      _added.add('${parts.isEmpty ? p.name : parts.join(' + ')} × $_qty');
      _picked.clear();
      _qty = 1;
      _size = p.sizes.where((z) => z.isAvailable).firstOrNull;
    });
  }

  CartLine get _line => CartLine(p, _qty, size: _size, addons: _offered.where((a) => _picked.contains(a.id)).toList());

  @override
  Widget build(BuildContext context) {
    final line = _line;
    final canAdd = !p.hasSizes || _size != null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
          child: ListView(shrinkWrap: true, children: [
            if (p.imageUrl != null) ...[
              Center(child: ProductThumb(p.imageUrl, size: 180, radius: 18)),
              const SizedBox(height: 12),
            ],
            Text(p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            if (p.description != null) Text(p.description!, style: const TextStyle(color: Brand.grey)),
            if (_added.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: context.tint(const Color(0xFFE8F5E9)), borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('انضاف للسلة:'), style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.success)),
                  for (final a in _added) Text('✓ $a', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(tr('اختار التاني تحت، أو سكّر الشاشة إذا خلصت.'), style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                ]),
              ),
            if (p.hasSizes) ...[
              const SizedBox(height: 14),
              Text(tr('الحجم'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              Text(tr('اختر حجم واحد'), style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              for (final z in p.sizes)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: z.code,
                  groupValue: _size?.code,
                  onChanged: z.isAvailable ? (_) => setState(() => _size = z) : null,
                  title: Text(L.sizeLabel(z.code),
                      style: TextStyle(fontWeight: FontWeight.w700, color: z.isAvailable ? null : Brand.grey)),
                  secondary: Text(z.isAvailable ? L.money(z.price * (1 - p.discountPct / 100)) : tr('غير متوفر'),
                      style: TextStyle(fontWeight: FontWeight.w800, color: z.isAvailable ? context.ink : Brand.grey)),
                ),
            ],
            if (_offered.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(tr('الإضافات'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              Text(tr('اختياري'), style: TextStyle(color: Brand.grey, fontSize: 12.5)),
              for (final a in _offered)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _picked.contains(a.id),
                  onChanged: (v) => setState(() => v == true ? _picked.add(a.id) : _picked.remove(a.id)),
                  title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  secondary: Text('+ ${L.money(a.price)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ],
            const SizedBox(height: 12),
            Row(children: [
              QtyStepper(qty: _qty, onChanged: (v) => setState(() => _qty = v < 1 ? 1 : v)),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: canAdd
                      ? () {
                          _addLine(line);
                          Navigator.pop(context, true);
                        }
                      : null,
                  child: Text(canAdd ? tr('أضف للسلة · {0}', [L.money(line.unitFinal * _qty)]) : tr('كل الأحجام غير متوفرة')),
                ),
              ),
            ]),
            if (canAdd && (p.hasSizes || _offered.isNotEmpty))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  icon: const Icon(Icons.add_circle_outline),
                  label: Text(tr('أضف هاد واختار واحد تاني')),
                  onPressed: () => _addAndAnother(line),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.qty, required this.onChanged});
  final int qty;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(24)),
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

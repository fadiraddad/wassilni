import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'address_screens.dart';
import 'category_screen.dart';
import 'notifications_screen.dart';
import 'parcel_screen.dart';
import 'search_screen.dart';
import 'store_screen.dart';

/// The delivery address picked at the top of the home screen.
final selectedAddress = ValueNotifier<Address?>(null);

/// «مطاعم» or «متاجر», kept while the app is open.
final browseGroup = ValueNotifier<String>('food');

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<(List<Store>, List<Offer>, List<StoreCategory>, List<Address>, List<Area>, List<AppNotification>, PlatformSettings)>(
      load: (b) async => (
        await b.stores(),
        await b.activeOffers(),
        await b.categories(),
        await b.myAddresses(),
        await b.areas(),
        await b.notifications(),
        await b.settings(),
      ),
      builder: (context, d) {
        final (stores, offers, allCats, addresses, areas, notes, settings) = d;
        if (selectedAddress.value == null && addresses.isNotEmpty) {
          selectedAddress.value = addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first);
        }
        final unread = notes.where((n) => !n.read).length;
        final cats = allCats.where((c) => c.isActive).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

        return CustomScrollView(slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            backgroundColor: Colors.white,
            title: ValueListenableBuilder<Address?>(
              valueListenable: selectedAddress,
              builder: (context, a, _) => InkWell(
                onTap: () => pickAddress(context),
                child: Row(children: [
                  const Icon(Icons.location_on, color: Brand.orange),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('موقع التوصيل', style: TextStyle(fontSize: 12, color: Brand.grey)),
                      Text(
                        a == null
                            ? 'حدد عنوان التوصيل'
                            : '${a.label} · ${areas.where((x) => x.id == a.areaId).firstOrNull?.name ?? ''}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ]),
                  ),
                  const Icon(Icons.keyboard_arrow_down),
                ]),
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'بحث',
                icon: const Icon(Icons.search),
                onPressed: () => openSearch(context),
              ),
              IconButton(
                icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_none)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: ValueListenableBuilder<String>(
              valueListenable: browseGroup,
              builder: (context, group, _) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Row(children: [
                  Expanded(
                    child: _GroupSwitch(group: group, onChanged: (g) => browseGroup.value = g),
                  ),
                  const SizedBox(width: 8),
                  _ParcelButton(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ParcelScreen()))),
                ]),
              ),
            ),
          ),
          SliverToBoxAdapter(child: _SearchBar(onTap: () => openSearch(context))),
          ValueListenableBuilder2(
            listenable: Listenable.merge([browseGroup, selectedAddress]),
            builder: (context) => SliverMainAxisGroup(
              slivers: _sections(context, browseGroup.value, stores, offers, cats, settings),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ]);
      },
    );
  }

  /// The owner's order: restaurants get «شو جاي عبالك اليوم؟» and the sponsored
  /// row; both groups then get new, near you, one row per section, coming soon.
  List<Widget> _sections(BuildContext context, String group, List<Store> all, List<Offer> offers,
      List<StoreCategory> allCats, PlatformSettings settings) {
    final cats = allCats.where((c) => c.group == group).toList();
    final catGroup = {for (final c in allCats) c.id: c.group};
    final inGroup = all.where((s) => (catGroup[s.categoryId] ?? 'food') == group).toList();
    final live = inGroup.where((s) => !s.isComingSoon).toList()
      ..sort((a, b) => (b.isOpen ? 1 : 0).compareTo(a.isOpen ? 1 : 0));
    final soon = inGroup.where((s) => s.isComingSoon).toList();
    final food = group == 'food';
    final groupOffers = offers.where((o) => live.any((s) => s.id == o.storeId)).toList();

    void open(Store s) => s.isComingSoon
        ? ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${s.name} قريبًا في ${Brand.name}، بنخبرك أول ما يفتح')))
        : Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: s.id)));
    void openCat(StoreCategory c) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));

    Widget row(List<Store> list, {bool big = false, bool sponsored = false}) => SliverToBoxAdapter(
          child: SizedBox(
            height: big ? 170 : 150,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final s in list) StoreCard(store: s, big: big, sponsored: sponsored, onTap: () => open(s)),
            ]),
          ),
        );

    final featured = live.where((s) => s.isFeatured).toList();
    final fresh = live.where((s) => s.isNewWithin(settings.newStoreDays)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final near = _nearYou(live);

    return [
      SliverToBoxAdapter(child: SectionTitle(food ? 'شو جاي عبالك اليوم؟' : 'شو بدك تشتري اليوم؟')),
      SliverToBoxAdapter(
        child: SizedBox(
          height: _CategoryTile.height(context),
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final c in cats) _CategoryTile(label: c.name, icon: L.icon(c.icon), onTap: () => openCat(c)),
          ]),
        ),
      ),
      if (food && featured.isNotEmpty) ...[
        const SliverToBoxAdapter(
            child: SectionTitle('مطاعم مقترحة', trailing: Pill('ممول', color: Brand.grey, icon: Icons.campaign_outlined))),
        row(featured, big: true, sponsored: true),
      ],
      if (groupOffers.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionTitle('عروض لا تفوّت!')),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 130,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final o in groupOffers)
                _OfferCard(offer: o, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: o.storeId)))),
            ]),
          ),
        ),
      ],
      if (fresh.isNotEmpty) ...[
        SliverToBoxAdapter(child: SectionTitle('جديد في ${Brand.name}', subtitle: 'فرصتك لتجربة أماكن جديدة')),
        row(fresh),
      ],
      if (near.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SectionTitle('قريب منك')),
        row(near),
      ],
      for (final c in cats)
        if (live.any((s) => s.inCategory(c.id))) ...[
          SliverToBoxAdapter(
            child: SectionTitle(c.name, trailing: TextButton(onPressed: () => openCat(c), child: const Text('عرض الكل'))),
          ),
          row(live.where((s) => s.inCategory(c.id)).toList()),
        ],
      if (soon.isNotEmpty) ...[
        SliverToBoxAdapter(child: SectionTitle('قريبًا في ${Brand.name}', subtitle: 'متاجر بتنضم لنا قريبًا')),
        row(soon),
      ],
      if (live.isEmpty && soon.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.all(32), child: Center(child: Text('ما في متاجر هون بعد', style: TextStyle(color: Brand.grey)))),
        ),
    ];
  }

  /// Closest first to the chosen address (by GPS when both have it,
  /// otherwise stores in the same area first). Only stores that deliver there.
  List<Store> _nearYou(List<Store> stores) {
    final a = selectedAddress.value;
    if (a == null) return const [];
    final serving = stores.where((s) => s.serves(a.areaId)).toList();
    double score(Store s) {
      if (a.lat != null && a.lng != null && s.lat != null && s.lng != null) {
        return _km(a.lat!, a.lng!, s.lat!, s.lng!);
      }
      return s.areaId == a.areaId ? 1000 : 2000;
    }

    serving.sort((x, y) => score(x).compareTo(score(y)));
    return serving.take(8).toList();
  }
}

double _km(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * pi / 180, dLng = (lng2 - lng1) * pi / 180;
  final h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * pi / 180) * cos(lat2 * pi / 180) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(h));
}

/// Rebuilds its child when [listenable] changes.
class ValueListenableBuilder2 extends StatelessWidget {
  const ValueListenableBuilder2({super.key, required this.listenable, required this.builder});
  final Listenable listenable;
  final WidgetBuilder builder;
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: listenable, builder: (context, _) => builder(context));
}

class _GroupSwitch extends StatelessWidget {
  const _GroupSwitch({required this.group, required this.onChanged});
  final String group;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Brand.surface, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (final (key, label, icon) in [('food', 'مطاعم', Icons.restaurant), ('shops', 'متاجر', Icons.storefront)])
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: group == key ? Brand.orange : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, size: 20, color: group == key ? Colors.white : Brand.black),
                    const SizedBox(width: 6),
                    Text(label,
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16, color: group == key ? Colors.white : Brand.black)),
                  ]),
                ),
              ),
            ),
        ]),
      );
}

class _ParcelButton extends StatelessWidget {
  const _ParcelButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(16)),
          child: const Column(children: [
            Icon(Icons.inventory_2_outlined, color: Brand.orange, size: 20),
            Text('طرد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
          ]),
        ),
      );
}

void openSearch(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.black.withValues(alpha: 0.08))),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(Icons.search, color: Brand.grey),
                SizedBox(width: 10),
                Expanded(
                  child: Text('ابحث عن متجر أو مطعم',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Brand.grey, fontSize: 15)),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  static const _font = 12.5, _lineHeight = 1.25;

  /// Room for the icon and two lines of label at the phone's text size.
  static double height(BuildContext context) =>
      12 + 62 + 6 + MediaQuery.textScalerOf(context).scale(_font) * _lineHeight * 2 + 10;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 88,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(18)),
                child: Icon(icon, color: Brand.orange, size: 30),
              ),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: _font, fontWeight: FontWeight.w700, height: _lineHeight)),
            ]),
          ),
        ),
      );
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.onTap});
  final Offer offer;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 290,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Brand.black, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(offer.storeName ?? '', style: const TextStyle(color: Brand.orange, fontWeight: FontWeight.w700)),
                  Text(offer.title, maxLines: 2, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  Text('حتى ${L.date(offer.endsAt)}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ]),
              ),
              CircleAvatar(
                radius: 30,
                backgroundColor: Brand.orange,
                child: Text('${offer.discountPct.toStringAsFixed(0)}%',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
              ),
            ]),
          ),
        ),
      );
}

/// Store as a card (home screen). [big] = featured stores.
class StoreCard extends StatelessWidget {
  const StoreCard({super.key, required this.store, required this.onTap, this.big = false, this.sponsored = false});
  final Store store;
  final VoidCallback onTap;
  final bool big;
  final bool sponsored;
  @override
  Widget build(BuildContext context) {
    final s = store;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: big ? 260 : 150,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                height: big ? 92 : 72,
                width: double.infinity,
                color: Brand.orangeSoft,
                child: Stack(children: [
                  if (s.logoUrl != null)
                    Positioned.fill(child: LayoutBuilder(builder: (_, c) => ProductThumb(s.logoUrl, size: c.maxWidth, radius: 0)))
                  else
                    Center(child: Icon(L.categoryIcon(s.categorySlug), size: big ? 44 : 34, color: Brand.orange)),
                  if (s.isComingSoon)
                    const PositionedDirectional(top: 6, start: 6, child: Pill('قريبًا', color: Brand.orange, icon: Icons.schedule))
                  else if (!s.isOpen)
                    PositionedDirectional(
                        top: 6, start: 6, child: Pill(s.statusLabel, color: s.isBusy ? Brand.orange : Brand.danger)),
                  if (sponsored) const PositionedDirectional(top: 6, end: 6, child: Pill('ممول')),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                      s.isComingSoon
                          ? (s.description ?? 'قريبًا')
                          : '⭐ ${s.rating.toStringAsFixed(1)} · ${s.avgPrepMinutes + 10}–${s.avgPrepMinutes + 20} د',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Brand.grey)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Store as a compact row (category lists).
class StoreRow extends StatelessWidget {
  const StoreRow({super.key, required this.store, required this.areaName});
  final Store store;
  final String areaName;
  @override
  Widget build(BuildContext context) {
    final s = store;
    return ListTile(
      onTap: () => s.isComingSoon
          ? ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${s.name} قريبًا في ${Brand.name}، بنخبرك أول ما يفتح')))
          : Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: s.id))),
      leading: ProductThumb(s.logoUrl, size: 52, radius: 14, icon: L.categoryIcon(s.categorySlug)),
      title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(s.isComingSoon
          ? '${s.description ?? ''} · $areaName'
          : '⭐ ${s.rating.toStringAsFixed(1)} · ${s.avgPrepMinutes + 10}–${s.avgPrepMinutes + 20} دقيقة · $areaName'),
      trailing: s.isComingSoon
          ? const Pill('قريبًا', color: Brand.orange)
          : s.isOpen
              ? null
              : Pill(s.statusLabel, color: s.isBusy ? Brand.orange : Brand.danger),
    );
  }
}

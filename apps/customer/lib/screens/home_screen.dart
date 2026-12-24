import 'dart:math';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'onboarding.dart';

import 'address_screens.dart';
import 'category_screen.dart';
import 'home_widgets.dart';
import 'parcel_screen.dart';
import 'search_screen.dart';
import 'store_list_screen.dart';
import 'store_screen.dart';
import 'support_screen.dart';

/// The delivery address picked at the top of the home screen.
final selectedAddress = ValueNotifier<Address?>(null);

void openSearch(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));

/// «مطاعم» or «متاجر» tab of the customer app, in the owner's order:
/// sliding banners, «شو جاي عبالك اليوم؟», suggested (sponsored), new, near you,
/// one block per section, coming soon.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.group, this.onMenu});
  final String group; // food | shops
  final VoidCallback? onMenu;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();
  bool _showTop = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final show = _scroll.offset > 600;
      if (show != _showTop) setState(() => _showTop = show);
    });
  }

  Future<PlatformSettings> _settingsWithOffers(Backend b) async {
    final s = await b.settings();
    storeDeliveryOffers.value =
        s.freeDeliveryEnabled ? {for (final o in await b.deliveryOffers()) o.storeId: o} : const {};
    return s;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Live<(List<Store>, List<Offer>, List<StoreCategory>, List<Address>, List<Area>, List<HomeBanner>, PlatformSettings)>(
      load: (b) async => (
        await b.stores(),
        await b.activeOffers(),
        await b.categories(),
        await b.myAddresses(),
        await b.areas(),
        await b.homeBanners(),
        await _settingsWithOffers(b),
      ),
      builder: (context, d) {
        final (stores, offers, allCats, addresses, areas, banners, settings) = d;
        if (selectedAddress.value == null && addresses.isNotEmpty) {
          // after this frame: other widgets that listen can't rebuild while we are building
          WidgetsBinding.instance.addPostFrameCallback((_) {
            selectedAddress.value ??= addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first);
          });
        }
        final cats = allCats.where((c) => c.isActive).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        return Stack(children: [
          ValueListenableBuilder<Address?>(
            valueListenable: selectedAddress,
            builder: (context, _, __) => CustomScrollView(controller: _scroll, slivers: [
              _header(context, areas),
              ..._sections(context, stores, offers, cats, banners, settings),
              const SliverToBoxAdapter(child: SizedBox(height: 90)),
            ]),
          ),
          // support (left in Arabic) and back-to-top (right)
          PositionedDirectional(
            end: 16,
            bottom: 16,
            child: FloatingActionButton(
              heroTag: 'support-${widget.group}',
              backgroundColor: Brand.orange,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              tooltip: tr('الدعم'),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen())),
              child: const Icon(Icons.support_agent, size: 30),
            ),
          ),
          if (_showTop)
            PositionedDirectional(
              start: 16,
              bottom: 20,
              child: Material(
                color: context.card,
                shape: const CircleBorder(side: BorderSide(color: Brand.orange, width: 1.5)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _scroll.animateTo(0, duration: const Duration(milliseconds: 400), curve: Curves.easeOut),
                  child: const SizedBox(width: 48, height: 48, child: Icon(Icons.arrow_upward, color: Brand.orange)),
                ),
              ),
            ),
        ]);
      },
    );
  }

  Widget _header(BuildContext context, List<Area> areas) => SliverAppBar(
        pinned: true,
        toolbarHeight: 72,
        backgroundColor: context.card,
        surfaceTintColor: context.card,
        elevation: 1,
        shadowColor: Colors.black26,
        automaticallyImplyLeading: false,
        titleSpacing: 4,
        title: Row(children: [
          IconButton(icon: const Icon(Icons.menu, size: 28), tooltip: tr('القائمة'), onPressed: widget.onMenu),
          Expanded(
            child: Center(
              child: ValueListenableBuilder<Address?>(
                valueListenable: selectedAddress,
                builder: (context, a, _) => InkWell(
                  borderRadius: BorderRadius.circular(30),
                  onTap: () => pickAddress(context),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 260),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: Colors.black.withValues(alpha: .12)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.location_on, color: Brand.orange),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(a == null ? tr('حدد موقع التوصيل') : a.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                          if (a != null)
                            Text(areas.where((x) => x.id == a.areaId).firstOrNull?.name ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, color: Brand.grey)),
                        ]),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          IconButton(icon: const Icon(Icons.search, size: 28), tooltip: tr('بحث'), onPressed: () => openSearch(context)),
        ]),
      );

  List<Widget> _sections(BuildContext context, List<Store> all, List<Offer> offers, List<StoreCategory> allCats,
      List<HomeBanner> allBanners, PlatformSettings settings) {
    final group = widget.group;
    final food = group == 'food';
    final cats = allCats.where((c) => c.group == group).toList();
    final catGroup = {for (final c in allCats) c.id: c.group};
    final inGroup = all.where((s) => (catGroup[s.categoryId] ?? 'food') == group).toList();
    final live = inGroup.where((s) => !s.isComingSoon).toList()
      ..sort((a, b) => (b.isOpen ? 1 : 0).compareTo(a.isOpen ? 1 : 0));
    final soon = inGroup.where((s) => s.isComingSoon).toList();
    final mine = allBanners.where((b) => b.showsIn(group) && b.isLive).toList();
    // The admin picks the slider for each banner (فوق / تحت). Until a slider has
    // its own banners, it shows our built-in ones, different for top and bottom.
    final topMine = mine.where((b) => b.placement != 'bottom').toList();
    final bottomMine = mine.where((b) => b.placement == 'bottom').toList();
    // Built-in slides: each one different, and each opens a different store when we have them.
    final picks = [...live.where((x) => x.isOpen), ...live.where((x) => !x.isOpen)];
    HomeBanner builtIn(int n, String place, String text) {
      final s = n - 1 < picks.length ? picks[n - 1] : null;
      return HomeBanner(
          id: 'd$n',
          imageUrl: 'demo:${n - 1}',
          title: s == null ? text : tr('اطلب من {0} وبيوصلك لعندك', [s.name]),
          storeId: s?.id,
          group: 'all',
          placement: place);
    }

    final topBanners = topMine.isNotEmpty
        ? topMine
        : [
            builtIn(1, 'top', food ? tr('جوعان؟ اطلب من مطعمك المفضل وبتوصلك سخنة') : tr('كل أغراضك من متاجر البلد لعندك')),
            builtIn(2, 'top', tr('توصيل لباب البيت ببرطعة الشرقية والغربية')),
          ];
    final bottomBanners = bottomMine.isNotEmpty
        ? bottomMine
        : [
            builtIn(3, 'bottom', tr('ابعت طردك مع كابتن وصّللي بدقائق')),
            builtIn(4, 'bottom', tr('اطلب أكتر ووفّر أكتر مع عروض وصّللي')),
          ];
    final best = <String, double>{};
    for (final o in offers) {
      if (o.discountPct > (best[o.storeId] ?? 0)) best[o.storeId] = o.discountPct;
    }

    void open(Store s) => s.isComingSoon
        ? ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(tr('{0} قريبًا في {1}، بنخبرك أول ما يفتح', [s.name, Brand.name]))))
        : Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: s.id)));
    void openCat(StoreCategory c) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));
    void openList(String title, List<Store> list) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => StoreListScreen(title: title, stores: list, offers: best)));
    void openBanner(HomeBanner b) {
      final s = all.where((x) => x.id == b.storeId).firstOrNull;
      if (s != null) open(s);
    }

    Widget tile(Store s, {double? width}) =>
        StoreTile(store: s, width: width, discountPct: best[s.id] ?? 0, newDays: settings.newStoreDays, onTap: () => open(s));
    Widget row(List<Store> list) => StoreRowList(children: [for (final s in list) tile(s, width: 200)]);

    final featured = live.where((s) => s.isFeatured).toList();
    final fresh = live.where((s) => s.isNewWithin(settings.newStoreDays)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final near = _nearYou(live);
    final withOffers = live.where((s) => best.containsKey(s.id)).toList();

    return [
      SliverToBoxAdapter(child: BannerCarousel(banners: topBanners, onTap: openBanner)),
      SliverToBoxAdapter(
        child: HomeBand(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            HomeSectionTitle(food ? tr('شو جاي عبالك اليوم؟ 🤔') : tr('شو بدك تشتري اليوم؟ 🛍️')),
            SizedBox(
              height: CategoryTile.height(context),
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                if (withOffers.isNotEmpty)
                  CategoryTile(
                      label: tr('عروض وخصومات'), icon: Icons.percent, onTap: () => openList(tr('عروض وخصومات'), withOffers)),
                CategoryTile(
                  label: tr('توصيل طرد'),
                  icon: Icons.inventory_2_outlined,
                  onTap: () => pushSignedIn(context, const ParcelScreen()),
                ),
                for (final c in cats)
                  CategoryTile(label: c.label, imageUrl: c.imageUrl, icon: L.icon(c.icon), onTap: () => openCat(c)),
              ]),
            ),
          ]),
        ),
      ),
      if (featured.isNotEmpty)
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            padding: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: context.card,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 10)],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              HomeSectionTitle(food ? tr('مطاعم مقترحة') : tr('متاجر مقترحة'), subtitle: tr('مموّل')),
              row(featured),
            ]),
          ),
        ),
      // second sliding pictures, right under the suggested stores
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: BannerCarousel(banners: bottomBanners, onTap: openBanner),
        ),
      ),
      if (fresh.isNotEmpty)
        SliverToBoxAdapter(
          child: HomeBand(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              HomeSectionTitle(tr('جديد في {0}', [Brand.name])),
              row(fresh),
            ]),
          ),
        ),
      if (near.isNotEmpty)
        SliverToBoxAdapter(
          child: HomeBand(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              HomeSectionTitle(tr('قريب منك')),
              row(near),
            ]),
          ),
        ),
      // every section shows, even before it has stores
      for (final c in cats)
        SliverToBoxAdapter(
          child: Builder(builder: (context) {
            final list = live.where((s) => s.inCategory(c.id)).toList();
            return HomeBand(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                HomeSectionTitle(c.label, onSeeAll: list.length > 1 ? () => openCat(c) : null),
                if (list.isEmpty)
                  _EmptySection(name: c.label, icon: L.icon(c.icon))
                else if (food)
                  StoreGrid(count: list.length, itemBuilder: (i) => tile(list[i]))
                else
                  row(list),
              ]),
            );
          }),
        ),
      if (soon.isNotEmpty)
        SliverToBoxAdapter(
          child: HomeBand(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              HomeSectionTitle(tr('قريبًا في {0}', [Brand.name])),
              row(soon),
            ]),
          ),
        ),
      if (live.isEmpty && soon.isEmpty && cats.isEmpty)
        SliverToBoxAdapter(
          child: Padding(padding: EdgeInsets.all(32), child: Center(child: Text(tr('ما في متاجر هون بعد'), style: TextStyle(color: Brand.grey)))),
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
                color: context.soft,
                child: Stack(children: [
                  if (s.logoUrl != null)
                    Positioned.fill(child: LayoutBuilder(builder: (_, c) => ProductThumb(s.logoUrl, size: c.maxWidth, radius: 0)))
                  else
                    Center(child: Icon(L.categoryIcon(s.categorySlug), size: big ? 44 : 34, color: Brand.orange)),
                  if (s.isComingSoon)
                    PositionedDirectional(top: 6, start: 6, child: Pill(tr('قريبًا'), color: Brand.orange, icon: Icons.schedule))
                  else if (!s.isOpen)
                    PositionedDirectional(
                        top: 6, start: 6, child: Pill(s.statusLabel, color: s.isBusy ? Brand.orange : Brand.danger)),
                  if (sponsored) PositionedDirectional(top: 6, end: 6, child: Pill(tr('ممول'))),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                      s.isComingSoon
                          ? (s.description ?? tr('قريبًا'))
                          : tr('⭐ {0} · {1}–{2} د', [s.rating.toStringAsFixed(1), s.avgPrepMinutes + 10, s.avgPrepMinutes + 20]),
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
              SnackBar(content: Text(tr('{0} قريبًا في {1}، بنخبرك أول ما يفتح', [s.name, Brand.name]))))
          : Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: s.id))),
      leading: ProductThumb(s.logoUrl, size: 52, radius: 14, icon: L.categoryIcon(s.categorySlug)),
      title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(s.isComingSoon
          ? '${s.description ?? ''} · $areaName'
          : tr('⭐ {0} · {1}–{2} دقيقة · {3}', [s.rating.toStringAsFixed(1), s.avgPrepMinutes + 10, s.avgPrepMinutes + 20, areaName])),
      trailing: s.isComingSoon
          ? Pill(tr('قريبًا'), color: Brand.orange)
          : s.isOpen
              ? null
              : Pill(s.statusLabel, color: s.isBusy ? Brand.orange : Brand.danger),
    );
  }
}

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.name, required this.icon});
  final String name;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Icon(icon, color: Brand.orange, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(tr('قريبًا محلات {0} في {1}', [name, Brand.name]),
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ]),
      );
}

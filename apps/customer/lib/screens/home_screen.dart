import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'address_screens.dart';
import 'category_screen.dart';
import 'notifications_screen.dart';
import 'parcel_screen.dart';
import 'store_screen.dart';

/// The delivery address picked at the top of the home screen.
final selectedAddress = ValueNotifier<Address?>(null);

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<(List<Store>, List<Offer>, List<StoreCategory>, List<Address>, List<Area>, List<AppNotification>)>(
      load: (b) async => (
        await b.stores(),
        await b.activeOffers(),
        await b.categories(),
        await b.myAddresses(),
        await b.areas(),
        await b.notifications(),
      ),
      builder: (context, d) {
        final (stores, offers, cats, addresses, areas, notes) = d;
        if (selectedAddress.value == null && addresses.isNotEmpty) {
          selectedAddress.value = addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first);
        }
        final unread = notes.where((n) => !n.read).length;
        final popular = [...stores]..sort((a, b) => b.completedOrders.compareTo(a.completedOrders));
        final fresh = stores.where((s) => s.isNew).toList();
        final featured = stores.where((s) => s.isFeatured).toList();
        void openStore(Store s) => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: s.id)));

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
                icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.notifications_none)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
              ),
            ],
          ),
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Brand.orange, Color(0xFFFF9A3D)]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('جوعان؟ أو نفسك بإشي طيب؟', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                    SizedBox(height: 4),
                    Text('كل اللي بتحبه بوصلك لعندك', style: TextStyle(color: Colors.white)),
                  ]),
                ),
                const Icon(Icons.delivery_dining, color: Colors.white, size: 54),
              ]),
            ),
          ),
          const SliverToBoxAdapter(child: SectionTitle('تسوق حسب القسم')),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                for (final c in cats)
                  _CategoryTile(
                    label: c.name,
                    icon: L.categoryIcon(c.slug),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryScreen(category: c))),
                  ),
                _CategoryTile(
                  label: 'طرود',
                  icon: Icons.inventory_2_outlined,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ParcelScreen())),
                ),
              ]),
            ),
          ),
          if (offers.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SectionTitle('عروض لا تفوّت!', subtitle: 'اكتشف أحدث عروض المتاجر')),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 130,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (final o in offers)
                    _OfferCard(offer: o, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: o.storeId)))),
                ]),
              ),
            ),
          ],
          if (featured.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SectionTitle('المتاجر المميزة')),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 170,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (final s in featured) StoreCard(store: s, big: true, onTap: () => openStore(s)),
                ]),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SectionTitle('المتاجر الأكثر طلبًا', subtitle: 'متاجر يفضلها الزبائن، حسب الطلبات المكتملة')),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 150,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (final s in popular.take(6)) StoreCard(store: s, onTap: () => openStore(s)),
              ]),
            ),
          ),
          if (fresh.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SectionTitle('المتاجر الجديدة', subtitle: 'فرصتك لتجربة أماكن جديدة')),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 150,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (final s in fresh) StoreCard(store: s, onTap: () => openStore(s)),
                ]),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ]);
      },
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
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
              Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.2)),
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
  const StoreCard({super.key, required this.store, required this.onTap, this.big = false});
  final Store store;
  final VoidCallback onTap;
  final bool big;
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
                  Center(child: Icon(L.categoryIcon(s.categorySlug), size: big ? 44 : 34, color: Brand.orange)),
                  if (!s.isOpen)
                    const PositionedDirectional(top: 6, start: 6, child: Pill('مغلق', color: Brand.danger)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('⭐ ${s.rating.toStringAsFixed(1)} · ${s.avgPrepMinutes + 10}–${s.avgPrepMinutes + 20} د',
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
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: s.id))),
      leading: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(color: Brand.orangeSoft, borderRadius: BorderRadius.circular(14)),
        child: Icon(L.categoryIcon(s.categorySlug), color: Brand.orange),
      ),
      title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text('⭐ ${s.rating.toStringAsFixed(1)} · ${s.avgPrepMinutes + 10}–${s.avgPrepMinutes + 20} دقيقة · $areaName'),
      trailing: s.isOpen ? null : const Pill('مغلق', color: Brand.danger),
    );
  }
}

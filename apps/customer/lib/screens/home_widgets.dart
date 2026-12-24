import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Rating count the way delivery apps show it: (+10), (+200), (+2,000).
String ratingCountLabel(int n) {
  if (n <= 0) return '';
  const steps = [5000, 2000, 1000, 500, 200, 100, 50, 10, 1];
  final s = steps.firstWhere((x) => n >= x, orElse: () => 1);
  final t = s >= 1000 ? '${s ~/ 1000},000' : '$s';
  return '(+$t)';
}

/// Stores' free / half-price delivery offers, loaded with the home page (empty while the service is off).
final storeDeliveryOffers = ValueNotifier<Map<String, StoreDeliveryOffer>>({});

/// The home store card: round logo, name, address, rating, «مفتوح حتى 22:00».
class StoreTile extends StatelessWidget {
  const StoreTile({
    super.key,
    required this.store,
    required this.onTap,
    this.discountPct = 0,
    this.newDays = 30,
    this.width,
  });
  final Store store;
  final VoidCallback onTap;
  final double discountPct; // best active offer, 0 = none
  final int newDays;
  final double? width; // null = fill the grid cell

  @override
  Widget build(BuildContext context) {
    final s = store;
    final soon = s.isComingSoon;
    final h = s.hoursLine;
    final statusColor = switch (h.status) {
      'open' => Brand.success,
      'busy' || 'soon' => Brand.orange,
      _ => Brand.danger,
    };
    final isNew = !soon && s.ratingCount == 0 && s.isNewWithin(newDays);
    final card = Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.black.withValues(alpha: .07)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 26,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: discountPct > 0
                    ? _Badge(icon: Icons.discount, text: tr('تخفيض حتى {0}%', [discountPct.toStringAsFixed(0)]))
                    : ValueListenableBuilder(
                        valueListenable: storeDeliveryOffers,
                        builder: (context, offers, _) => offers[s.id] == null
                            ? const SizedBox.shrink()
                            : _Badge(icon: Icons.delivery_dining, text: offers[s.id]!.kind == 'free' ? tr('توصيل مجاني') : tr('توصيل بنص السعر')),
                      ),
              ),
            ),
            Center(
              child: Opacity(
                opacity: soon ? .35 : 1,
                child: ClipOval(
                  child: ProductThumb(s.logoUrl,
                      size: 92, radius: 46, icon: L.categoryIcon(s.categorySlug), background: Brand.orangeSoft),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(s.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, height: 1.25)),
            Text(s.addressText ?? s.description ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
            const Divider(height: 14),
            Row(children: [
              if (isNew) ...[
                Text(tr('جديد!'), style: TextStyle(fontWeight: FontWeight.w800)),
                const Text(' ✨'),
              ] else ...[
                const Icon(Icons.star_rounded, size: 18, color: Brand.black),
                const SizedBox(width: 2),
                if (s.ratingCount == 0)
                  Text(tr('لا يوجد تقييم'), style: TextStyle(fontSize: 13))
                else ...[
                  Text(s.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(width: 4),
                  Text(ratingCountLabel(s.ratingCount), style: const TextStyle(color: Brand.grey, fontSize: 12.5)),
                ],
              ],
            ]),
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: h.label, style: TextStyle(color: statusColor, fontWeight: FontWeight.w800)),
                if (h.detail != null) TextSpan(text: ' ${h.detail}', style: const TextStyle(color: Brand.grey)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ]),
        ),
      ),
    );
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Brand.orange, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ]),
      );
}

/// A square photo tile with the name under it («شو جاي عبالك اليوم؟»).
class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.label, required this.onTap, this.imageUrl, this.icon = Icons.restaurant});
  final String label;
  final String? imageUrl;
  final IconData icon;
  final VoidCallback onTap;

  static const _font = 13.0, _lineHeight = 1.25;

  /// Room for the tile and two lines of label at the phone's text size.
  static double height(BuildContext context) =>
      8 + 84 + 8 + MediaQuery.textScalerOf(context).scale(_font) * _lineHeight * 2 + 10;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Column(children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .06), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                clipBehavior: Clip.antiAlias,
                child: (imageUrl ?? '').isEmpty
                    ? ColoredBox(color: Brand.orangeSoft, child: Icon(icon, color: Brand.orange, size: 40))
                    : ProductThumb(imageUrl, size: 84, radius: 0, icon: icon),
              ),
              const SizedBox(height: 8),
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

/// Sliding ad banners with dots; moves on by itself every few seconds.
class BannerCarousel extends StatefulWidget {
  const BannerCarousel({super.key, required this.banners, required this.onTap});
  final List<HomeBanner> banners;
  final ValueChanged<HomeBanner> onTap;
  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final _page = PageController();
  Timer? _timer;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      final n = widget.banners.length;
      if (n < 2 || !_page.hasClients) return;
      _page.animateToPage((_i + 1) % n, duration: const Duration(milliseconds: 450), curve: Curves.easeOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.banners;
    return AspectRatio(
      aspectRatio: 5 / 4, // tall picture, like a poster
      child: Stack(children: [
        PageView.builder(
          controller: _page,
          itemCount: list.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => BannerImage(banner: list[i], onTap: () => widget.onTap(list[i])),
        ),
        if (list.length > 1)
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 0; k < list.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: k == _i ? Colors.white : Colors.white.withValues(alpha: .25),
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// One banner. Demo banners (no photo yet) draw a coloured card with their title.
class BannerImage extends StatelessWidget {
  const BannerImage({super.key, required this.banner, required this.onTap});
  final HomeBanner banner;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final u = banner.localImageUrl;
    final photo = u.startsWith('http') || u.startsWith('data:');
    return GestureDetector(
      onTap: onTap,
      child: photo
          ? LayoutBuilder(builder: (_, c) => ProductThumb(u, size: c.maxWidth, radius: 0, icon: Icons.campaign_outlined))
          : _DemoBanner(title: banner.localTitle ?? '', seed: int.tryParse(u.substring(u.indexOf(':') + 1)) ?? u.hashCode),
    );
  }
}

class _DemoBanner extends StatelessWidget {
  const _DemoBanner({required this.title, required this.seed});
  final String title;
  final int seed;
  @override
  Widget build(BuildContext context) {
    // Each built-in slide gets its own colours and picture.
    const looks = [
      ([Color(0xFFFF7900), Color(0xFFFFB347)], Icons.delivery_dining),
      ([Color(0xFF1E9E5A), Color(0xFF8BD17C)], Icons.storefront),
      ([Color(0xFF171717), Color(0xFF5A5A5A)], Icons.inventory_2_outlined),
      ([Color(0xFFD93025), Color(0xFFFF8A65)], Icons.local_offer_outlined),
    ];
    final (p, icon) = looks[seed.abs() % looks.length];
    return Container(
      decoration: BoxDecoration(gradient: LinearGradient(colors: p, begin: Alignment.topRight, end: Alignment.bottomLeft)),
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
      child: Row(children: [
        Expanded(
          child: Text(title,
              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.3)),
        ),
        Icon(icon, color: Colors.white, size: 96),
      ]),
    );
  }
}

/// A section title with the «عرض الكل» pill.
class HomeSectionTitle extends StatelessWidget {
  const HomeSectionTitle(this.title, {super.key, this.subtitle, this.onSeeAll});
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              if (subtitle != null) Text(subtitle!, style: const TextStyle(color: Brand.grey, fontSize: 13)),
            ]),
          ),
          if (onSeeAll != null)
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: Brand.orangeSoft,
                foregroundColor: Brand.orange,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: onSeeAll,
              child: Text(tr('عرض الكل'), style: TextStyle(fontWeight: FontWeight.w800)),
            ),
        ]),
      );
}

/// A horizontal row of store cards.
class StoreRowList extends StatelessWidget {
  const StoreRowList({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final h = 250 + MediaQuery.textScalerOf(context).scale(15.5) * 1.25 * 2;
    return SizedBox(
      height: h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: children.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }
}

/// Two store cards per line; shows four, then «اعرض المزيد» adds four more.
class StoreGrid extends StatefulWidget {
  const StoreGrid({super.key, required this.count, required this.itemBuilder});
  final int count;
  final Widget Function(int i) itemBuilder;
  @override
  State<StoreGrid> createState() => _StoreGridState();
}

class _StoreGridState extends State<StoreGrid> {
  int _shown = 4;
  @override
  Widget build(BuildContext context) {
    final n = widget.count < _shown ? widget.count : _shown;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        for (var r = 0; r < n; r += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: widget.itemBuilder(r)),
                const SizedBox(width: 10),
                Expanded(child: r + 1 < n ? widget.itemBuilder(r + 1) : const SizedBox()),
              ]),
            ),
          ),
        if (widget.count > n)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: Brand.orangeSoft,
              foregroundColor: Brand.orange,
              side: const BorderSide(color: Brand.orange),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => setState(() => _shown += 4),
            icon: const Icon(Icons.keyboard_arrow_down),
            label: Text(tr('اعرض المزيد'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
      ]),
    );
  }
}

/// A white band that groups a section (light grey gap between bands).
class HomeBand extends StatelessWidget {
  const HomeBand({super.key, required this.child, this.padBottom = 14});
  final Widget child;
  final double padBottom;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: EdgeInsets.only(bottom: padBottom),
        color: Colors.white,
        child: child,
      );
}


/// Friendly empty page: big round illustration, title, hint and a button.
class EmptyIllustration extends StatelessWidget {
  const EmptyIllustration(
      {super.key, required this.icon, required this.title, this.hint, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? hint;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 150,
            height: 150,
            decoration: const BoxDecoration(color: Brand.orangeSoft, shape: BoxShape.circle),
            child: Stack(alignment: Alignment.center, children: [
              Icon(icon, size: 74, color: Brand.orange),
              const Positioned(top: 26, right: 28, child: Icon(Icons.auto_awesome, size: 20, color: Color(0xFFFFB74D))),
            ]),
          ),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          if (hint != null) ...[
            const SizedBox(height: 6),
            Text(hint!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey)),
          ],
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                  shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14)),
              onPressed: onAction,
              child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      ),
    );
  }
}

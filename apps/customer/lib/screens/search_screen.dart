import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'home_screen.dart';

/// Search stores by name (or by the name of one of their sections).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _q,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'ابحث عن متجر أو مطعم',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            suffixIcon: _q.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(_q.clear),
                  ),
          ),
        ),
      ),
      body: Live<(List<Store>, List<StoreCategory>, List<Area>)>(
        load: (b) async => (await b.stores(), await b.categories(), await b.areas()),
        builder: (context, d) {
          final (stores, cats, areas) = d;
          final q = normalizeArabic(_q.text);
          if (q.isEmpty) {
            return const _Hint(icon: Icons.search, text: 'اكتب اسم المتجر أو نوع الأكل');
          }
          final catNames = {for (final c in cats) c.id: normalizeArabic(c.name)};
          int rank(Store s) {
            final n = normalizeArabic(s.name);
            if (n.startsWith(q)) return 0;
            if (n.contains(q)) return 1;
            if (s.categoryIds.any((id) => catNames[id]?.contains(q) ?? false)) return 2;
            return -1;
          }

          final hits = [
            for (final s in stores)
              if (rank(s) >= 0) s
          ]..sort((a, b) {
              final r = rank(a).compareTo(rank(b));
              if (r != 0) return r;
              final open = (b.isOpen ? 1 : 0).compareTo(a.isOpen ? 1 : 0);
              return open != 0 ? open : a.name.compareTo(b.name);
            });
          if (hits.isEmpty) {
            return _Hint(icon: Icons.storefront_outlined, text: 'ما لقينا متجر باسم «${_q.text.trim()}»');
          }
          final areaName = {for (final a in areas) a.id: a.name};
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: hits.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 16, endIndent: 16),
            itemBuilder: (_, i) => StoreRow(store: hits[i], areaName: areaName[hits[i].areaId] ?? ''),
          );
        },
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: Brand.grey),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey)),
          ]),
        ),
      );
}

/// Lower-cased, without diacritics, with أ/إ/آ→ا, ة→ه and ى→ي, so
/// «الأمير» matches «الامير».
String normalizeArabic(String s) => s
    .trim()
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي');

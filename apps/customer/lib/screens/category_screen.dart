import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'home_screen.dart';

class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key, required this.category});
  final StoreCategory category;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(category.label)),
      body: Live<(List<Store>, List<Area>)>(
        load: (b) async => (await b.stores(categorySlug: category.slug), await b.areas()),
        builder: (context, d) {
          final (stores, areas) = d;
          int rank(Store s) => s.isComingSoon ? 0 : (s.isOpen ? 2 : 1);
          final sorted = [...stores]..sort((a, b) => rank(b).compareTo(rank(a)));
          if (sorted.isEmpty) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(L.icon(category.icon), size: 64, color: Brand.orange),
                const SizedBox(height: 12),
                Text(tr('قريبًا في {0}', [Brand.name]), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(tr('ما في متاجر بهذا القسم لسا، بنضيف قريبًا'), style: TextStyle(color: Brand.grey)),
              ]),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: sorted.length,
            separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
            itemBuilder: (context, i) => StoreRow(
              store: sorted[i],
              areaName: areas.where((a) => a.id == sorted[i].areaId).firstOrNull?.name ?? '',
            ),
          );
        },
      ),
    );
  }
}

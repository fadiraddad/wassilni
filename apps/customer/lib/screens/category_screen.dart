import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'home_screen.dart';

class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key, required this.category});
  final StoreCategory category;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(category.name)),
      body: Live<(List<Store>, List<Area>)>(
        load: (b) async => (await b.stores(categorySlug: category.slug), await b.areas()),
        builder: (context, d) {
          final (stores, areas) = d;
          final sorted = [...stores]..sort((a, b) => (b.isOpen ? 1 : 0).compareTo(a.isOpen ? 1 : 0));
          if (sorted.isEmpty) return const Center(child: Text('لا يوجد متاجر في هذا القسم بعد'));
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

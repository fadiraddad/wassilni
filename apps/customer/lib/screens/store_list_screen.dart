import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'home_widgets.dart';
import 'store_screen.dart';

/// A list of stores in two columns (offers, favourites, ...).
class StoreListScreen extends StatelessWidget {
  const StoreListScreen({super.key, required this.title, required this.stores, this.offers = const {}, this.empty});
  final String title;
  final List<Store> stores;
  final Map<String, double> offers; // store id → best discount
  final String? empty;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: stores.isEmpty
          ? Center(child: Text(empty ?? tr('ما في متاجر هون'), style: const TextStyle(color: Brand.grey)))
          : ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [
              StoreGrid(
                count: stores.length,
                itemBuilder: (i) => StoreTile(
                  store: stores[i],
                  discountPct: offers[stores[i].id] ?? 0,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(storeId: stores[i].id))),
                ),
              ),
            ]),
    );
  }
}

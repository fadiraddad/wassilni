import 'dart:math';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wassilni_core/wassilni_core.dart';

import 'onboarding.dart';

import 'home_screen.dart';

/// Bottom sheet: choose a saved address or add a new one.
Future<void> pickAddress(BuildContext context) async {
  await showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Live<(List<Address>, List<Area>)>(
        load: (b) async => (await b.myAddresses(), await b.areas()),
        builder: (ctx, d) {
          final (list, areas) = d;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(tr('وين نوصّلك؟'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            for (final a in list)
              RadioListTile<String>(
                value: a.id,
                // ignore: deprecated_member_use
                groupValue: selectedAddress.value?.id,
                // ignore: deprecated_member_use
                onChanged: (_) {
                  selectedAddress.value = a;
                  Navigator.pop(ctx);
                },
                title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${areas.where((x) => x.id == a.areaId).firstOrNull?.name ?? ''} · ${a.details}'),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add_location_alt_outlined),
                label: Text(tr('إضافة عنوان جديد')),
                onPressed: () async {
                  final nav = Navigator.of(ctx);
                  if (!await requireLogin(ctx) || !ctx.mounted) return;
                  final a = await Navigator.push<Address>(ctx, MaterialPageRoute(builder: (_) => const AddAddressScreen()));
                  if (a != null) {
                    selectedAddress.value = a;
                    nav.pop();
                  }
                },
              ),
            ),
          ]);
        },
      ),
    ),
  );
}

class AddAddressScreen extends StatefulWidget {
  const AddAddressScreen({super.key});
  @override
  State<AddAddressScreen> createState() => _AddAddressScreenState();
}

class _AddAddressScreenState extends State<AddAddressScreen> {
  final _label = TextEditingController(text: tr('البيت'));
  final _details = TextEditingController();
  String? _areaId;
  double? _lat;
  double? _lng;
  bool _locating = false;

  Future<void> _useGps(List<Area> areas) async {
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw AppException(tr('ما في صلاحية للموقع. بتقدر تختار منطقتك يدويًا وتكتب وصف المكان.'));
      }
      final pos = await Geolocator.getCurrentPosition();
      // choose the closest delivery area
      Area? best;
      var bestD = double.infinity;
      for (final a in areas.where((a) => a.centerLat != null)) {
        final d = pow(a.centerLat! - pos.latitude, 2) + pow(a.centerLng! - pos.longitude, 2);
        if (d < bestD) {
          bestD = d.toDouble();
          best = a;
        }
      }
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _areaId = best?.id ?? _areaId;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is AppException ? tr(e.message) : tr('ما قدرنا نحدد موقعك. اختر منطقتك يدويًا واكتب وصف المكان.'))));
      }
    }
    if (mounted) setState(() => _locating = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('عنوان جديد'))),
      body: Live<List<Area>>(
        load: (b) => b.areas(),
        builder: (context, areas) => ListView(padding: const EdgeInsets.all(16), children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: _locating
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location, color: Brand.orange),
            label: Text(_lat == null ? tr('استخدم موقعي الحالي (GPS)') : tr('تم تحديد موقعك ✓')),
            onPressed: _locating ? null : () => _useGps(areas),
          ),
          if (_lat != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('الإحداثيات: {0}, {1}', [_lat!.toStringAsFixed(5), _lng!.toStringAsFixed(5)]),
                  textDirection: TextDirection.ltr, textAlign: TextAlign.center, style: const TextStyle(color: Brand.grey, fontSize: 12)),
            ),
          const SizedBox(height: 16),
          Text(tr('المنطقة'), style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final a in areas)
              ChoiceChip(
                label: Text(a.name),
                selected: _areaId == a.id,
                selectedColor: Brand.orange,
                labelStyle: TextStyle(color: _areaId == a.id ? Colors.white : null, fontWeight: FontWeight.w600),
                onSelected: (_) => setState(() => _areaId = a.id),
              ),
          ]),
          const SizedBox(height: 16),
          TextField(controller: _label, decoration: InputDecoration(labelText: tr('اسم العنوان'), hintText: tr('البيت، الشغل...'))),
          const SizedBox(height: 10),
          TextField(
            controller: _details,
            maxLines: 2,
            decoration: InputDecoration(labelText: tr('وصف المكان'), hintText: tr('اسم العمارة، الطابق، علامة مميزة')),
          ),
          const SizedBox(height: 24),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _areaId == null
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    Address? a;
                    final ok = await runAction(context, () async {
                      a = await context.backend.addAddress(
                          areaId: _areaId!, label: _label.text.trim(), details: _details.text.trim(), lat: _lat, lng: _lng);
                    });
                    if (ok) nav.pop(a);
                  },
            child: Text(tr('حفظ العنوان')),
          ),
        ]),
      ),
    );
  }
}

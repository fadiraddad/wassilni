import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Home screen while waiting: the captain on the map with the stores around him.
class IdleMap extends StatefulWidget {
  const IdleMap({super.key});
  @override
  State<IdleMap> createState() => _IdleMapState();
}

class _IdleMapState extends State<IdleMap> {
  final _map = MapController();
  LatLng? _me;
  bool _located = false;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  /// The phone's position (asks once for permission). The demo has no GPS: a fixed point in town.
  Future<void> _locate({bool move = false}) async {
    LatLng? p;
    if (BackendScope.read(context).isDemo) {
      p = const LatLng(32.4728, 35.0982);
    } else {
      try {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
        if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
          final last = await Geolocator.getLastKnownPosition();
          if (last != null && mounted) setState(() => _me = LatLng(last.latitude, last.longitude));
          final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
          p = LatLng(pos.latitude, pos.longitude);
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _me = p ?? _me;
      _located = true;
    });
    if (move && _me != null) _map.move(_me!, 16);
  }

  @override
  Widget build(BuildContext context) {
    return Live<List<Store>>(
      load: (b) => b.stores(),
      builder: (context, stores) {
        final spots = [
          for (final s in stores)
            if (s.lat != null && s.lng != null && !s.isComingSoon)
              MapSpot(point: LatLng(s.lat!, s.lng!), label: '${s.name} · ${s.isOpen ? 'مفتوح' : 'مسكّر'}', active: s.isOpen),
        ];
        final open = spots.where((s) => s.active).length;
        if (spots.isEmpty && _me == null) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_located || _me != null)
              Stack(children: [
                AreaMap(me: _me, spots: spots, height: 240, controller: _map),
                PositionedDirectional(
                  bottom: 10,
                  end: 10,
                  child: FloatingActionButton.small(
                    heroTag: 'idle-map-me',
                    tooltip: 'موقعي',
                    backgroundColor: context.card,
                    foregroundColor: context.ink,
                    onPressed: () => _locate(move: true),
                    child: const Icon(Icons.my_location),
                  ),
                ),
              ])
            else
              const SizedBox(height: 240, child: Center(child: CircularProgressIndicator())),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(children: [
                const Icon(Icons.storefront, color: Brand.orange, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text('$open متجر مفتوح حواليك', style: const TextStyle(fontWeight: FontWeight.w700))),
                const Text('اكبس على المتجر لتشوف اسمه', style: TextStyle(color: Brand.grey, fontSize: 12)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'theme.dart';

/// A small map with the captain, the pickup place and the delivery place.
/// Uses free OpenStreetMap tiles (no key needed).
class LiveMap extends StatelessWidget {
  const LiveMap({super.key, this.captain, this.pickup, this.dropoff, this.height = 240});
  final LatLng? captain;
  final LatLng? pickup;
  final LatLng? dropoff;
  final double height;

  /// Reads {'lat': .., 'lng': ..} from the server; null when missing.
  static LatLng? point(Object? j) {
    if (j is! Map) return null;
    final lat = (j['lat'] as num?)?.toDouble();
    final lng = (j['lng'] as num?)?.toDouble();
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  @override
  Widget build(BuildContext context) {
    final pts = <LatLng>[if (pickup != null) pickup!, if (dropoff != null) dropoff!, if (captain != null) captain!];
    if (pts.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: FlutterMap(
          options: MapOptions(
            initialCenter: pts.first,
            initialZoom: 15,
            initialCameraFit: pts.length > 1
                ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(48), maxZoom: 16)
                : null,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'ps.wassilni.app',
            ),
            MarkerLayer(markers: [
              if (pickup != null) _marker(pickup!, Icons.storefront, Brand.black),
              if (dropoff != null) _marker(dropoff!, Icons.home_rounded, Brand.info),
              if (captain != null) _marker(captain!, Icons.delivery_dining, Brand.orange, size: 46),
            ]),
            const SimpleAttributionWidget(source: Text('OpenStreetMap')),
          ],
        ),
      ),
    );
  }

  Marker _marker(LatLng p, IconData icon, Color color, {double size = 38}) => Marker(
        point: p,
        width: size,
        height: size,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
          ),
          child: Icon(icon, color: Colors.white, size: size * 0.55),
        ),
      );
}

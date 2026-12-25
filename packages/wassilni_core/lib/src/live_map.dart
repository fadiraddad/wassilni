import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'theme.dart';

/// Stadia Maps key, from the build (`--dart-define=STADIA_API_KEY=...`).
/// Without it the maps use the public OpenStreetMap server, which is fine for
/// testing but not for a live app with real traffic.
const _stadiaKey = String.fromEnvironment('STADIA_API_KEY');

/// The map picture under every map in the apps.
Widget mapTiles(BuildContext context) => _stadiaKey.isEmpty
    ? TileLayer(
        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        userAgentPackageName: 'ps.wassilni.app',
      )
    : TileLayer(
        urlTemplate: 'https://tiles.stadiamaps.com/tiles/osm_bright/{z}/{x}/{y}{r}.png?api_key=$_stadiaKey',
        retinaMode: RetinaMode.isHighDensity(context),
        userAgentPackageName: 'ps.wassilni.app',
        maxNativeZoom: 20,
      );

/// The small credit line the map providers ask for.
Widget mapAttribution() => SimpleAttributionWidget(
    source: Text(_stadiaKey.isEmpty ? 'OpenStreetMap' : '© Stadia Maps © OpenMapTiles © OpenStreetMap'));

/// A small map with the captain, the pickup place and the delivery place.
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
            mapTiles(context),
            MarkerLayer(markers: [
              if (pickup != null) _marker(pickup!, Icons.storefront, Brand.black),
              if (dropoff != null) _marker(dropoff!, Icons.home_rounded, Brand.info),
              if (captain != null) _marker(captain!, Icons.delivery_dining, Brand.orange, size: 46),
            ]),
            mapAttribution(),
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

/// A map with a pin fixed in the middle: the customer moves the map until the
/// pin is on their door. [onMoved] gets the point under the pin after each move.
class PinMap extends StatelessWidget {
  const PinMap({super.key, required this.controller, required this.initial, required this.onMoved, this.height = 280});
  final MapController controller;
  final LatLng initial;
  final ValueChanged<LatLng> onMoved;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(alignment: Alignment.center, children: [
        FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCenter: initial,
            initialZoom: 17,
            minZoom: 12,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onMapEvent: (e) {
              if (e is MapEventMoveEnd || e is MapEventFlingAnimationEnd || e is MapEventDoubleTapZoomEnd) {
                onMoved(e.camera.center);
              }
            },
          ),
          children: [
            mapTiles(context),
            mapAttribution(),
          ],
        ),
        // the pin's tip sits on the map centre
        const IgnorePointer(
          child: Padding(
            padding: EdgeInsets.only(bottom: 44),
            child: Icon(Icons.location_on, size: 48, color: Brand.orange, shadows: [Shadow(blurRadius: 8, color: Colors.black38)]),
          ),
        ),
        IgnorePointer(
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
          ),
        ),
      ]),
    );
  }
}

/// A place on [AreaMap]: tap it to see its name.
class MapSpot {
  const MapSpot({required this.point, required this.label, this.active = true});
  final LatLng point;
  final String label;

  /// Open store (orange) or closed (grey).
  final bool active;
}

/// The captain's home map: where he is and the stores around him.
class AreaMap extends StatelessWidget {
  const AreaMap({super.key, this.me, this.spots = const [], this.height = 260, this.controller});
  final LatLng? me;
  final List<MapSpot> spots;
  final double height;
  final MapController? controller;

  @override
  Widget build(BuildContext context) {
    final pts = <LatLng>[if (me != null) me!, for (final s in spots) s.point];
    if (pts.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCenter: me ?? pts.first,
            initialZoom: 16,
            initialCameraFit: me == null && pts.length > 1
                ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(40), maxZoom: 16)
                : null,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            mapTiles(context),
            MarkerLayer(markers: [
              for (final s in spots)
                Marker(
                  point: s.point,
                  width: 34,
                  height: 34,
                  child: Tooltip(
                    message: s.label,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Container(
                      decoration: BoxDecoration(
                        color: s.active ? Brand.orange : Brand.grey,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: const [BoxShadow(blurRadius: 5, color: Colors.black26)],
                      ),
                      child: const Icon(Icons.storefront, color: Colors.white, size: 17),
                    ),
                  ),
                ),
              if (me != null)
                Marker(
                  point: me!,
                  width: 46,
                  height: 46,
                  child: Container(
                    decoration: BoxDecoration(
                      color: Brand.black,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black38)],
                    ),
                    child: const Icon(Icons.delivery_dining, color: Colors.white, size: 26),
                  ),
                ),
            ]),
            mapAttribution(),
          ],
        ),
      ),
    );
  }
}

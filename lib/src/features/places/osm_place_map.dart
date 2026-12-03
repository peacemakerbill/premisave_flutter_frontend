import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../core/theme/brand.dart' show BrandColorX;
import 'package:latlong2/latlong.dart';

import '../../core/theme/palette.dart';
import '../maps/geo_math.dart';
import 'map_overlays.dart';
import 'place_map_view.dart';
import 'place_widgets.dart';

/// The OpenStreetMap implementation of [PlaceMapView]. It is used on desktop and whenever no Google Maps key is set.
class OsmPlaceMap extends StatefulWidget {
  const OsmPlaceMap({
    super.key,
    required this.centre,
    required this.zoom,
    required this.controller,
    required this.interactive,
    required this.minZoom,
    required this.maxZoom,
    required this.onReady,
    required this.onMove,
    required this.onTap,
    this.onLongPress,
    this.markers = const <MapMarker>[],
    this.routes = const <MapRoute>[],
    this.padding = EdgeInsets.zero,
  });

  final LatLng centre;
  final double zoom;
  final PlaceMapController? controller;
  final bool interactive;
  final double minZoom;
  final double maxZoom;
  final VoidCallback? onReady;
  final void Function(LatLng centre, double zoom)? onMove;
  final VoidCallback? onTap;
  final void Function(LatLng point)? onLongPress;
  final List<MapMarker> markers;
  final List<MapRoute> routes;
  final EdgeInsets padding;

  @override
  State<OsmPlaceMap> createState() => _OsmPlaceMapState();
}

class _OsmPlaceMapState extends State<OsmPlaceMap> implements PlaceMapDelegate {
  final MapController _map = MapController();

  @override
  void move(LatLng centre, double zoom, {double? bearing, double? tilt}) {
    // Something covers part of the map, so aim at the middle of what is left.
    final p = widget.padding;
    final target = shiftedByPixels(centre, zoom, (p.right - p.left) / 2, (p.bottom - p.top) / 2);
    if (bearing == null) {
      _map.move(target, zoom);
    } else {
      // The map turns the other way round, so the direction of travel ends up at the top.
      _map.moveAndRotate(target, zoom, -bearing);
    }
  }

  @override
  void fit(List<LatLng> points, {EdgeInsets padding = EdgeInsets.zero, double maxZoom = 17}) {
    if (points.isEmpty) return;
    final (sw, ne) = boundsOf(points);
    final own = widget.padding;
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds(sw, ne),
      padding: EdgeInsets.fromLTRB(padding.left + own.left + 8, padding.top + own.top + 8, padding.right + own.right + 8, padding.bottom + own.bottom + 8),
      maxZoom: maxZoom,
    ));
  }

  @override
  void zoomBy(double delta) {
    final cam = _map.camera;
    _map.move(cam.center, (cam.zoom + delta).clamp(widget.minZoom, widget.maxZoom).toDouble());
  }

  void _ready() {
    widget.controller?.attach(this);
    widget.onReady?.call();
  }

  @override
  void dispose() {
    widget.controller?.dispose();
    _map.dispose();
    super.dispose();
  }

  /// Selected markers last, so they sit on top. The person's own position is above everything.
  List<MapMarker> _ordered(List<MapMarker> all) {
    int rank(MapMarker m) => m.kind == MarkerKind.user || m.kind == MarkerKind.arrow ? 3 : (m.selected ? 2 : (m.kind == MarkerKind.dot ? 0 : 1));
    final sorted = List<MapMarker>.of(all)..sort((a, b) => rank(a).compareTo(rank(b)));
    return sorted;
  }

  Marker _marker(MapMarker m, AppPalette pal) {
    final size = MarkerArt.sizeOf(m);
    final anchor = MarkerArt.anchorOf(m);
    Widget art = SizedBox(width: size.width, height: size.height, child: CustomPaint(painter: MarkerPainter(m, pal)));
    if (m.kind == MarkerKind.arrow) {
      art = Transform.rotate(angle: m.heading * 3.141592653589793 / 180, child: art);
    }
    if (m.onTap != null) art = GestureDetector(behavior: HitTestBehavior.opaque, onTap: m.onTap, child: art);
    return Marker(
      key: ValueKey<String>(m.id),
      point: m.point,
      width: size.width,
      height: size.height,
      alignment: Alignment(1 - 2 * anchor.dx, 1 - 2 * anchor.dy),
      // Pins and prices stay upright when the map turns. The arrow turns with the map instead.
      rotate: m.kind != MarkerKind.arrow,
      child: art,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: widget.centre,
            initialZoom: widget.zoom,
            minZoom: widget.minZoom,
            maxZoom: widget.maxZoom,
            interactionOptions: InteractionOptions(flags: widget.interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none),
            onMapReady: _ready,
            onTap: (_, __) => widget.onTap?.call(),
            onLongPress: widget.onLongPress == null ? null : (_, point) => widget.onLongPress!(point),
            onPositionChanged: (camera, _) => widget.onMove?.call(camera.center, camera.zoom),
          ),
          children: <Widget>[
            const MapTiles(),
            if (widget.routes.isNotEmpty)
              PolylineLayer(
                polylines: <Polyline>[
                  // Grey routes first, so the chosen one is on top. Each has an outline under it.
                  for (final r in <MapRoute>[...widget.routes.where((r) => !r.primary), ...widget.routes.where((r) => r.primary)]) ...<Polyline>[
                    Polyline(points: r.points, strokeWidth: RouteLook.outlineWidth(r), color: RouteLook.outline(r, pal)),
                    Polyline(points: r.points, strokeWidth: RouteLook.lineWidth(r), color: RouteLook.line(r, pal)),
                  ],
                ],
              ),
            if (widget.markers.any((m) => m.kind == MarkerKind.user && (m.accuracy ?? 0) > 25))
              CircleLayer(
                circles: <CircleMarker>[
                  for (final m in widget.markers)
                    if (m.kind == MarkerKind.user && (m.accuracy ?? 0) > 25)
                      CircleMarker(
                        point: m.point,
                        radius: m.accuracy!.clamp(25, 600).toDouble(),
                        useRadiusInMeter: true,
                        color: MarkerArt.userBlue.op(0.12),
                        borderColor: MarkerArt.userBlue.op(0.35),
                        borderStrokeWidth: 1,
                      ),
                ],
              ),
            if (widget.markers.isNotEmpty) MarkerLayer(markers: <Marker>[for (final m in _ordered(widget.markers)) _marker(m, pal)]),
          ],
        ),
        MapAttribution(bottom: 6 + widget.padding.bottom),
      ],
    );
  }
}

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/brand.dart' show BrandColorX;
import '../../core/theme/palette.dart';
import '../maps/geo_math.dart';
import 'google_maps_loader.dart';
import 'map_overlays.dart';
import 'osm_place_map.dart';
import 'place_map_view.dart';

/// The Google Maps implementation of [PlaceMapView]. On the web it first loads Google's script with the public web
/// key. If that cannot be done, the OpenStreetMap map is shown instead, so the screen always works.
class GooglePlaceMap extends StatefulWidget {
  const GooglePlaceMap({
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
    this.style = MapStyle.standard,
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
  final MapStyle style;
  final EdgeInsets padding;

  @override
  State<GooglePlaceMap> createState() => _GooglePlaceMapState();
}

class _GooglePlaceMapState extends State<GooglePlaceMap> implements PlaceMapDelegate {
  late final Future<bool> _loaded = loadGoogleMaps(AppConfig.googleMapsKey);
  gm.GoogleMapController? _map;

  /// The pictures for the markers, by [MapMarker.artKey]. A marker is shown once its picture is ready.
  final Map<String, gm.BitmapDescriptor> _icons = <String, gm.BitmapDescriptor>{};
  final Set<String> _drawing = <String>{};
  double _ratio = 2;
  AppPalette? _pal;

  @override
  void move(LatLng centre, double zoom, {double? bearing, double? tilt}) {
    final target = gm.LatLng(centre.latitude, centre.longitude);
    if (bearing == null && tilt == null) {
      _map?.animateCamera(gm.CameraUpdate.newLatLngZoom(target, zoom));
    } else {
      _map?.animateCamera(gm.CameraUpdate.newCameraPosition(gm.CameraPosition(target: target, zoom: zoom, bearing: bearing ?? 0, tilt: tilt ?? 0)));
    }
  }

  @override
  void fit(List<LatLng> points, {EdgeInsets padding = EdgeInsets.zero, double maxZoom = 17}) {
    final map = _map;
    if (map == null || points.isEmpty) return;
    final (sw, ne) = boundsOf(points);
    final bounds = gm.LatLngBounds(southwest: gm.LatLng(sw.latitude, sw.longitude), northeast: gm.LatLng(ne.latitude, ne.longitude));
    // Google keeps its own padding free already. This is the extra room the caller wants.
    final extra = [padding.left, padding.top, padding.right, padding.bottom].reduce((a, b) => a > b ? a : b) + 48;
    map.animateCamera(gm.CameraUpdate.newLatLngBounds(bounds, extra));
  }

  @override
  void zoomBy(double delta) => _map?.animateCamera(gm.CameraUpdate.zoomBy(delta));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final pal = context.pal;
    if (_pal?.dark != pal.dark || _pal?.accent != pal.accent) _icons.clear();
    _pal = pal;
    _prepareIcons();
  }

  @override
  void didUpdateWidget(GooglePlaceMap old) {
    super.didUpdateWidget(old);
    _prepareIcons();
  }

  /// Draws any marker picture that is not drawn yet. Google needs the picture before the marker can be placed.
  void _prepareIcons() {
    final pal = _pal;
    if (pal == null) return;
    for (final m in widget.markers) {
      final key = m.artKey(pal);
      if (_icons.containsKey(key) || !_drawing.add(key)) continue;
      renderMarkerPng(m, pal, _ratio).then((png) {
        if (!mounted) return;
        setState(() {
          _icons[key] = gm.BitmapDescriptor.bytes(png, imagePixelRatio: _ratio);
          _drawing.remove(key);
        });
      }).catchError((Object e) {
        _drawing.remove(key);
        if (kDebugMode) debugPrint('Marker picture failed: $e');
      });
    }
  }

  Set<gm.Marker> _markers() {
    final pal = _pal;
    if (pal == null) return const <gm.Marker>{};
    final out = <gm.Marker>{};
    for (final m in widget.markers) {
      final icon = _icons[m.artKey(pal)];
      if (icon == null) continue;
      final anchor = MarkerArt.anchorOf(m);
      out.add(gm.Marker(
        markerId: gm.MarkerId(m.id),
        position: gm.LatLng(m.point.latitude, m.point.longitude),
        icon: icon,
        anchor: anchor,
        flat: m.kind == MarkerKind.arrow,
        rotation: m.kind == MarkerKind.arrow ? m.heading : 0,
        // ignore: deprecated_member_use
        zIndex: m.kind == MarkerKind.user || m.kind == MarkerKind.arrow ? 3 : (m.selected ? 2 : 1),
        consumeTapEvents: m.onTap != null,
        onTap: m.onTap,
      ));
    }
    return out;
  }

  Set<gm.Polyline> _lines() {
    final pal = context.pal;
    final out = <gm.Polyline>{};
    // Grey routes first, so the chosen one is drawn on top. Each has an outline under it.
    final ordered = <MapRoute>[...widget.routes.where((r) => !r.primary), ...widget.routes.where((r) => r.primary)];
    var z = 1;
    for (final r in ordered) {
      final pts = <gm.LatLng>[for (final p in r.points) gm.LatLng(p.latitude, p.longitude)];
      out.add(gm.Polyline(
        polylineId: gm.PolylineId('${r.id}-outline'),
        points: pts,
        width: RouteLook.outlineWidth(r).round(),
        color: RouteLook.outline(r, pal),
        jointType: gm.JointType.round,
        startCap: gm.Cap.roundCap,
        endCap: gm.Cap.roundCap,
        zIndex: z++,
      ));
      out.add(gm.Polyline(
        polylineId: gm.PolylineId('${r.id}-line'),
        points: pts,
        width: RouteLook.lineWidth(r).round(),
        color: RouteLook.line(r, pal),
        jointType: gm.JointType.round,
        startCap: gm.Cap.roundCap,
        endCap: gm.Cap.roundCap,
        zIndex: z++,
      ));
    }
    return out;
  }

  Set<gm.Circle> _circles() => <gm.Circle>{
        for (final m in widget.markers)
          if (m.kind == MarkerKind.user && (m.accuracy ?? 0) > 25)
            gm.Circle(
              circleId: gm.CircleId('${m.id}-accuracy'),
              center: gm.LatLng(m.point.latitude, m.point.longitude),
              radius: m.accuracy!.clamp(25, 600).toDouble(),
              fillColor: MarkerArt.userBlue.op(0.12),
              strokeColor: MarkerArt.userBlue.op(0.35),
              strokeWidth: 1,
            ),
      };

  void _created(gm.GoogleMapController controller) {
    _map = controller;
    widget.controller?.attach(this);
    widget.onReady?.call();
  }

  void _moved(gm.CameraPosition p) {
    widget.onMove?.call(LatLng(p.target.latitude, p.target.longitude), p.zoom);
  }

  @override
  void dispose() {
    widget.controller?.dispose();
    _map?.dispose();
    _map = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _loaded,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return ColoredBox(color: context.pal.panel2, child: const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))));
        }
        if (snapshot.data != true) {
          return OsmPlaceMap(
            centre: widget.centre,
            zoom: widget.zoom,
            controller: widget.controller,
            interactive: widget.interactive,
            minZoom: widget.minZoom,
            maxZoom: widget.maxZoom,
            onReady: widget.onReady,
            onMove: widget.onMove,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            markers: widget.markers,
            routes: widget.routes,
            padding: widget.padding,
          );
        }
        final touch = widget.interactive;
        return gm.GoogleMap(
          initialCameraPosition: gm.CameraPosition(target: gm.LatLng(widget.centre.latitude, widget.centre.longitude), zoom: widget.zoom),
          onMapCreated: _created,
          onCameraMove: _moved,
          onTap: widget.onTap == null ? null : (_) => widget.onTap!(),
          onLongPress: widget.onLongPress == null ? null : (p) => widget.onLongPress!(LatLng(p.latitude, p.longitude)),
          mapType: widget.style == MapStyle.satellite ? gm.MapType.hybrid : gm.MapType.normal,
          markers: _markers(),
          polylines: _lines(),
          circles: _circles(),
          padding: widget.padding,
          minMaxZoomPreference: gm.MinMaxZoomPreference(widget.minZoom, widget.maxZoom),
          style: context.pal.dark && widget.style == MapStyle.standard ? _darkStyle : null,
          zoomControlsEnabled: false,
          zoomGesturesEnabled: touch,
          scrollGesturesEnabled: touch,
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          compassEnabled: false,
          mapToolbarEnabled: false,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
        );
      },
    );
  }
}

/// Google's own night map style, used on dark themes.
const String _darkStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#242f3e"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#242f3e"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#746855"}]},
  {"featureType":"administrative.locality","elementType":"labels.text.fill","stylers":[{"color":"#d59563"}]},
  {"featureType":"poi","elementType":"labels.text.fill","stylers":[{"color":"#d59563"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#263c3f"}]},
  {"featureType":"poi.park","elementType":"labels.text.fill","stylers":[{"color":"#6b9a76"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#38414e"}]},
  {"featureType":"road","elementType":"geometry.stroke","stylers":[{"color":"#212a37"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#9ca5b3"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#746855"}]},
  {"featureType":"road.highway","elementType":"geometry.stroke","stylers":[{"color":"#1f2835"}]},
  {"featureType":"road.highway","elementType":"labels.text.fill","stylers":[{"color":"#f3d19c"}]},
  {"featureType":"transit","elementType":"geometry","stylers":[{"color":"#2f3948"}]},
  {"featureType":"transit.station","elementType":"labels.text.fill","stylers":[{"color":"#d59563"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#17263c"}]},
  {"featureType":"water","elementType":"labels.text.fill","stylers":[{"color":"#515c6d"}]},
  {"featureType":"water","elementType":"labels.text.stroke","stylers":[{"color":"#17263c"}]}
]
''';

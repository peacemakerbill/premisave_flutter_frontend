import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import 'google_place_map.dart';
import 'map_overlays.dart';
import 'osm_place_map.dart';

/// What a map implementation offers the screens that use it.
abstract interface class PlaceMapDelegate {
  /// Moves the camera. [bearing] turns the map so that direction is up (0 is north) and [tilt] leans it, which Google
  /// Maps does and OpenStreetMap ignores.
  void move(LatLng centre, double zoom, {double? bearing, double? tilt});

  /// Zooms and moves so every point is visible, keeping [padding] free around the edge.
  void fit(List<LatLng> points, {EdgeInsets padding = EdgeInsets.zero, double maxZoom = 17});

  void zoomBy(double delta);
}

/// Moves the map from outside. It does nothing until the map is ready, which [PlaceMapView.onReady] announces.
class PlaceMapController {
  PlaceMapDelegate? _delegate;

  bool get isReady => _delegate != null;

  /// Called by the map once it can be moved.
  void attach(PlaceMapDelegate delegate) => _delegate = delegate;

  void move(LatLng centre, double zoom, {double? bearing, double? tilt}) => _delegate?.move(centre, zoom, bearing: bearing, tilt: tilt);

  void fit(List<LatLng> points, {EdgeInsets padding = EdgeInsets.zero, double maxZoom = 17}) => _delegate?.fit(points, padding: padding, maxZoom: maxZoom);

  void zoomBy(double delta) => _delegate?.zoomBy(delta);

  void dispose() => _delegate = null;
}

/// The map used for picking and showing places. It is Google Maps on Android, iOS and the web when a key is
/// configured for that platform (see AppConfig.googleMapsKey), and OpenStreetMap everywhere else.
///
/// [centre] and [zoom] only place the camera when the map first appears. After that, use [controller].
///
/// [markers] and [routes] are drawn on top of the map. [padding] is the part of the map that something else covers,
/// such as a sheet at the bottom, so the camera centres on what is left visible.
class PlaceMapView extends StatelessWidget {
  const PlaceMapView({
    super.key,
    required this.centre,
    required this.zoom,
    this.controller,
    this.interactive = true,
    this.minZoom = 2,
    this.maxZoom = 19,
    this.onReady,
    this.onMove,
    this.onTap,
    this.onLongPress,
    this.onTouch,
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

  /// Called while the camera moves, with the point under the middle of the map.
  final void Function(LatLng centre, double zoom)? onMove;
  final VoidCallback? onTap;

  /// Called with the point under a long press.
  final void Function(LatLng point)? onLongPress;

  /// Called when a finger or the mouse goes down on the map, before anything is decided about it.
  final VoidCallback? onTouch;
  final List<MapMarker> markers;
  final List<MapRoute> routes;
  final MapStyle style;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final Widget map = AppConfig.useGoogleMap
        ? GooglePlaceMap(
            centre: centre,
            zoom: zoom,
            controller: controller,
            interactive: interactive,
            minZoom: minZoom,
            maxZoom: maxZoom,
            onReady: onReady,
            onMove: onMove,
            onTap: onTap,
            onLongPress: onLongPress,
            markers: markers,
            routes: routes,
            style: style,
            padding: padding,
          )
        : OsmPlaceMap(
            centre: centre,
            zoom: zoom,
            controller: controller,
            interactive: interactive,
            minZoom: minZoom,
            maxZoom: maxZoom,
            onReady: onReady,
            onMove: onMove,
            onTap: onTap,
            onLongPress: onLongPress,
            markers: markers,
            routes: routes,
            padding: padding,
          );
    if (onTouch == null) return map;
    return Listener(behavior: HitTestBehavior.translucent, onPointerDown: (_) => onTouch!(), child: map);
  }
}

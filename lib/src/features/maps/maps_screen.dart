import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode, kIsWeb;
import 'package:flutter/services.dart' show Clipboard, ClipboardData, HapticFeedback;
import 'package:flutter/widgets.dart' show SizeChangedLayoutNotification, SizeChangedLayoutNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/listing_models.dart';
import '../../data/models/place.dart';
import '../../data/models/route_models.dart';
import '../../state/providers.dart';
import '../listings/explore_screen.dart';
import '../listings/listing_widgets.dart';
import '../places/device_position.dart';
import '../places/map_overlays.dart';
import '../places/map_picker_screen.dart';
import '../places/place_map_view.dart';
import '../places/place_searcher.dart';
import '../places/place_widgets.dart';
import '../shared/service_widgets.dart';
import 'geo_math.dart';
import 'map_format.dart';
import 'nav_hud.dart';
import 'nav_session.dart';
import 'nav_target.dart';
import 'route_panel.dart';

enum _Phase { browse, route, nav }

const List<(String?, String)> _filters = <(String?, String)>[
  (null, 'All'),
  ('SHORT_TERM_RENTAL', 'Short stays'),
  ('LONG_TERM_RENTAL', 'Rentals'),
  ('LEASE', 'Leases'),
  ('HOUSE_SALE', 'Houses'),
  ('LAND_SALE', 'Land'),
];

/// Where the map starts when nothing else is known: central Nairobi, the platform's home market. It moves to the person's
/// position as soon as that is known.
const LatLng _fallbackCentre = LatLng(-1.2921, 36.8219);

/// Maps: search any place or Premisave listing, see homes as price pins, get directions and navigate turn by turn.
///
/// It is a tab for every role. [destination] opens it with that place chosen, and with directions ready when
/// [directions] is true. [standalone] adds a back button, for when it was opened from a listing or a property.
class MapsScreen extends ConsumerStatefulWidget {
  const MapsScreen({super.key, this.destination, this.standalone = false, this.directions = true});

  final NavTarget? destination;
  final bool standalone;
  final bool directions;

  @override
  ConsumerState<MapsScreen> createState() => _MapsScreenState();
}

class _MapsScreenState extends ConsumerState<MapsScreen> {
  final PlaceMapController _map = PlaceMapController();
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode();
  late final PlaceSearcher _searcher;

  // ---- camera
  late LatLng _centre;
  double _zoom = 12;
  bool _ready = false;
  bool _movedByUser = false;
  LatLng? _pendingCentre;
  double _pendingZoom = 15;
  Size _mapSize = const Size(400, 700);
  double _topHeight = 0;
  double _sheetHeight = 0;
  MapStyle _style = MapStyle.standard;

  // ---- the person
  Position? _me;
  StreamSubscription<Position>? _positions;
  LatLng? _prevFix;
  double _heading = 0;
  bool _locating = false;
  String? _locationNote;

  // ---- search
  Timer? _matchWait;
  int _matchTurn = 0;
  bool _matchLoading = false;
  List<ListingModel> _matches = const <ListingModel>[];

  // ---- listings on the map
  Timer? _viewWait;
  final Map<String, ListingModel> _known = <String, ListingModel>{};
  String? _category;
  (LatLng, LatLng)? _loaded;
  bool _tooFar = false;
  bool _listingsFailed = false;
  bool _loadingListings = false;

  // ---- chosen place and directions
  _Phase _phase = _Phase.browse;
  NavTarget? _dest;
  NavTarget? _origin;
  TravelMode _mode = TravelMode.drive;
  final Map<TravelMode, List<RouteInfo>> _routes = <TravelMode, List<RouteInfo>>{};
  final Map<TravelMode, String> _routeErrors = <TravelMode, String>{};
  final Set<TravelMode> _routing = <TravelMode>{};
  int _routeIndex = 0;
  bool _showSteps = false;
  CancelToken? _routeCancel;
  int _routeTurn = 0;

  // ---- navigating
  bool _follow = true;
  NavProgress? _progress;
  DateTime? _offSince;
  DateTime? _lastReroute;
  bool _rerouting = false;
  bool _arrived = false;

  @override
  void initState() {
    super.initState();
    _searcher = PlaceSearcher(ref.read(placeRepositoryProvider));
    _searcher.addListener(_refresh);
    _focus.addListener(_refresh);
    final d = widget.destination;
    _centre = d?.point ?? _fallbackCentre;
    _zoom = d == null ? 12 : 15;
    if (d != null) _dest = d;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _locate(quiet: true, follow: d == null);
      if (d != null && widget.directions) _startDirections();
    });
  }

  @override
  void dispose() {
    _matchWait?.cancel();
    _viewWait?.cancel();
    _routeCancel?.cancel();
    _positions?.cancel();
    _searcher.removeListener(_refresh);
    _searcher.dispose();
    _focus.removeListener(_refresh);
    _focus.dispose();
    _text.dispose();
    _map.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  // ===================================================================== the person's position

  LatLng? get _here => _me == null ? null : LatLng(_me!.latitude, _me!.longitude);

  Future<void> _locate({bool quiet = false, bool follow = false}) async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pos = await readDevicePosition();
      if (!mounted) return;
      _locationNote = null;
      _takeFix(pos);
      _listen();
      if (follow && !_movedByUser) _moveTo(LatLng(pos.latitude, pos.longitude), 15);
    } catch (e) {
      if (!mounted) return;
      _locationNote = e is ApiException ? e.message : 'Could not read your position.';
      if (!quiet) showToast(context, _locationNote!, error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _listen() {
    if (_positions != null) return;
    try {
      _positions = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 4),
      ).listen(_onFix, onError: (Object e) {
        if (kDebugMode) debugPrint('Position stream: $e');
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Position stream could not start: $e');
    }
  }

  void _takeFix(Position p) {
    final here = LatLng(p.latitude, p.longitude);
    final prev = _prevFix;
    if (p.speed > 1.2 && p.heading >= 0) {
      _heading = p.heading;
    } else if (prev != null && metresBetween(prev, here) > 6) {
      _heading = bearingBetween(prev, here);
    }
    if (prev == null || metresBetween(prev, here) > 3) _prevFix = here;
    setState(() => _me = p);
  }

  void _onFix(Position p) {
    if (!mounted) return;
    _takeFix(p);
    if (_phase == _Phase.nav) _navFix(p);
  }

  // ===================================================================== moving the map

  void _moveTo(LatLng point, double zoom) {
    if (!_ready) {
      _pendingCentre = point;
      _pendingZoom = zoom;
      return;
    }
    _map.move(point, zoom);
  }

  void _onReady() {
    _ready = true;
    final p = _pendingCentre;
    if (p != null) {
      _pendingCentre = null;
      _map.move(p, _pendingZoom);
    }
    _scheduleView();
  }

  void _onMove(LatLng centre, double zoom) {
    _centre = centre;
    _zoom = zoom;
    final far = zoom < 11;
    if (far != _tooFar && _phase == _Phase.browse) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _tooFar = far);
      });
    }
    _scheduleView();
  }

  void _scheduleView() {
    _viewWait?.cancel();
    _viewWait = Timer(const Duration(milliseconds: 500), _loadListings);
  }

  /// A finger on the map during navigation means "let me look around": the camera stops following.
  void _onTouch() {
    _movedByUser = true;
    if (_phase == _Phase.nav && _follow) setState(() => _follow = false);
  }

  EdgeInsets _padding(bool wide) => wide ? EdgeInsets.zero : EdgeInsets.only(top: _topHeight, bottom: _sheetHeight);

  // ===================================================================== listings on the map

  Future<void> _loadListings() async {
    if (!mounted || _phase != _Phase.browse || !_ready) return;
    if (_zoom < 11) {
      if (!_tooFar) setState(() => _tooFar = true);
      return;
    }
    if (_tooFar) setState(() => _tooFar = false);
    final (sw, ne) = viewBounds(_centre, _zoom, _mapSize.width, _mapSize.height);
    final have = _loaded;
    if (have != null && have.$1.latitude <= sw.latitude && have.$1.longitude <= sw.longitude && have.$2.latitude >= ne.latitude && have.$2.longitude >= ne.longitude) {
      return;
    }
    // Ask for a little more than the screen shows, so a small pan needs no new request.
    final padLat = (ne.latitude - sw.latitude) * 0.3;
    final padLng = (ne.longitude - sw.longitude) * 0.3;
    final lo = LatLng(sw.latitude - padLat, sw.longitude - padLng);
    final hi = LatLng(ne.latitude + padLat, ne.longitude + padLng);
    setState(() => _loadingListings = true);
    try {
      final found = await ref.read(listingRepositoryProvider).inBounds(minLat: lo.latitude, maxLat: hi.latitude, minLng: lo.longitude, maxLng: hi.longitude);
      if (!mounted) return;
      setState(() {
        for (final l in found) {
          if (l.hasPin && l.id.isNotEmpty) _known[l.id] = l;
        }
        _loaded = (lo, hi);
        _listingsFailed = false;
        _loadingListings = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (kDebugMode) debugPrint('Listings in view failed: $e');
      setState(() {
        _listingsFailed = true;
        _loadingListings = false;
      });
    }
  }

  List<ListingModel> _inView() {
    final (sw, ne) = viewBounds(_centre, _zoom, _mapSize.width, _mapSize.height);
    final out = <ListingModel>[];
    for (final l in _known.values) {
      if (_category != null && l.category != _category) continue;
      if (l.latitude! < sw.latitude || l.latitude! > ne.latitude || l.longitude! < sw.longitude || l.longitude! > ne.longitude) continue;
      out.add(l);
      if (out.length >= 120) break;
    }
    return out;
  }

  // ===================================================================== search

  void _onText(String v) {
    _searcher.search(v);
    _matchWait?.cancel();
    final q = v.trim();
    final turn = ++_matchTurn;
    if (q.length < 2) {
      setState(() {
        _matches = const <ListingModel>[];
        _matchLoading = false;
      });
      return;
    }
    setState(() => _matchLoading = true);
    _matchWait = Timer(const Duration(milliseconds: 380), () async {
      try {
        final found = await ref.read(listingRepositoryProvider).search(query: q);
        if (!mounted || turn != _matchTurn) return;
        setState(() {
          _matches = found.where((l) => l.hasPin).take(4).toList();
          _matchLoading = false;
        });
      } catch (_) {
        if (!mounted || turn != _matchTurn) return;
        setState(() {
          _matches = const <ListingModel>[];
          _matchLoading = false;
        });
      }
    });
  }

  void _clearSearch() {
    _text.clear();
    _searcher.clear();
    _matchWait?.cancel();
    _matchTurn++;
    setState(() {
      _matches = const <ListingModel>[];
      _matchLoading = false;
    });
  }

  Future<void> _choosePlace(PlaceSuggestion s) async {
    final session = _searcher.session;
    _text.text = s.title;
    _searcher.clear();
    _focus.unfocus();
    try {
      final p = await ref.read(placeRepositoryProvider).resolve(s, sessionToken: session);
      if (!mounted) return;
      _searcher.endSession();
      _select(NavTarget(title: p.title, subtitle: p.subtitle.isEmpty ? null : p.subtitle, point: LatLng(p.latitude, p.longitude)));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _chooseListing(ListingModel l) {
    _text.text = l.title;
    _searcher.clear();
    _focus.unfocus();
    final t = NavTarget.ofListing(l);
    if (t == null) return;
    setState(() => _known[l.id] = l);
    _select(t);
  }

  void _select(NavTarget t) {
    _routeCancel?.cancel();
    setState(() {
      _phase = _Phase.browse;
      _dest = t;
      _origin = null;
      _routes.clear();
      _routeErrors.clear();
      _routing.clear();
      _showSteps = false;
      _matches = const <ListingModel>[];
    });
    _movedByUser = true;
    _moveTo(t.point, _zoom < 15 ? 16 : _zoom);
  }

  void _clearSelection() {
    if (_dest == null) return;
    setState(() => _dest = null);
  }

  /// A long press drops a pin and looks up the address under it.
  Future<void> _drop(LatLng point) async {
    HapticFeedback.selectionClick();
    final here = NavTarget(title: 'Dropped pin', subtitle: '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}', point: point);
    _select(here);
    try {
      final Place p = await ref.read(placeRepositoryProvider).reverse(point.latitude, point.longitude);
      if (!mounted || _dest?.point != point || _phase != _Phase.browse) return;
      if (p.isBare) return;
      setState(() => _dest = NavTarget(title: p.title, subtitle: p.subtitle.isEmpty ? here.subtitle : p.subtitle, point: point));
    } catch (_) {
      // The pin stays with its coordinates, which is enough to get directions.
    }
  }

  // ===================================================================== directions

  LatLng? get _originPoint => _origin?.point ?? _here;

  String get _originLabel => _origin?.title ?? (_me != null ? 'Your location' : 'Choose a starting point');

  RouteInfo? get _current {
    final list = _routes[_mode];
    if (list == null || list.isEmpty) return null;
    return list[_routeIndex.clamp(0, list.length - 1)];
  }

  Future<void> _startDirections() async {
    final dest = _dest;
    if (dest == null) return;
    _focus.unfocus();
    setState(() {
      _phase = _Phase.route;
      _showSteps = false;
    });
    if (_originPoint == null) {
      await _locate(quiet: true);
      if (!mounted) return;
      if (_originPoint == null) {
        final start = await _askStart('Where are you starting from?');
        if (!mounted) return;
        if (start == null) {
          setState(() => _phase = _Phase.browse);
          return;
        }
        _origin = start;
      }
    }
    _fetchRoutes();
  }

  Future<NavTarget?> _askStart(String title) async {
    final p = await showMapPicker(context, title: title, centerOn: _dest?.title);
    if (p == null) return null;
    return NavTarget(title: p.title, subtitle: p.subtitle.isEmpty ? null : p.subtitle, point: LatLng(p.latitude, p.longitude));
  }

  Future<void> _changeOrigin() async {
    final start = await _askStart('Starting point');
    if (start == null || !mounted) return;
    setState(() => _origin = start);
    _fetchRoutes();
  }

  void _useMyLocation() {
    setState(() => _origin = null);
    if (_me == null) {
      _locate().then((_) {
        if (mounted && _me != null) _fetchRoutes();
      });
    } else {
      _fetchRoutes();
    }
  }

  void _swap() {
    final from = _originPoint;
    final to = _dest;
    if (from == null || to == null) return;
    final newDest = _origin ?? NavTarget(title: 'Your location', point: from);
    setState(() {
      _origin = NavTarget(title: to.title, subtitle: to.subtitle, point: to.point, listing: to.listing, imageUrl: to.imageUrl);
      _dest = newDest;
    });
    _fetchRoutes();
  }

  void _fetchRoutes() {
    final from = _originPoint;
    final to = _dest?.point;
    if (from == null || to == null) return;
    _routeCancel?.cancel();
    final token = CancelToken();
    _routeCancel = token;
    final turn = ++_routeTurn;
    setState(() {
      _routes.clear();
      _routeErrors.clear();
      _routing
        ..clear()
        ..addAll(TravelMode.values);
      _routeIndex = 0;
    });
    for (final m in TravelMode.values) {
      _fetchMode(m, from, to, token, turn);
    }
  }

  Future<void> _fetchMode(TravelMode m, LatLng from, LatLng to, CancelToken token, int turn) async {
    try {
      final found = await ref.read(directionsRepositoryProvider).routes(from, to, m, cancelToken: token);
      if (!mounted || turn != _routeTurn) return;
      setState(() {
        _routes[m] = found;
        _routing.remove(m);
      });
      if (m == _mode) _fitRoute();
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) return;
      if (!mounted || turn != _routeTurn) return;
      setState(() {
        _routeErrors[m] = ApiException.from(e).message;
        _routing.remove(m);
      });
    }
  }

  void _fitRoute() {
    final r = _current;
    final from = _originPoint;
    final to = _dest?.point;
    if (r == null && (from == null || to == null)) return;
    _movedByUser = true;
    _map.fit(r != null ? r.points : <LatLng>[from!, to!], padding: const EdgeInsets.all(20));
  }

  void _setMode(TravelMode m) {
    if (m == _mode) return;
    setState(() {
      _mode = m;
      _routeIndex = 0;
    });
    _fitRoute();
  }

  void _setRoute(int i) {
    setState(() => _routeIndex = i);
    _fitRoute();
  }

  void _closeDirections() {
    _routeCancel?.cancel();
    setState(() {
      _phase = _Phase.browse;
      _origin = null;
      _routes.clear();
      _routeErrors.clear();
      _routing.clear();
      _showSteps = false;
    });
    if (_dest != null) _moveTo(_dest!.point, 16);
  }

  Future<void> _openExternal({bool transit = false}) async {
    final o = _originPoint;
    final d = _dest?.point;
    if (d == null) return;
    final uri = Uri.https('www.google.com', '/maps/dir/', <String, String>{
      'api': '1',
      if (o != null) 'origin': '${o.latitude},${o.longitude}',
      'destination': '${d.latitude},${d.longitude}',
      'travelmode': transit ? 'transit' : _mode.googleMode,
    });
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) showToast(context, 'Could not open Google Maps.', error: true);
  }

  Future<void> _copyLink() async {
    final d = _dest?.point;
    if (d == null) return;
    await Clipboard.setData(ClipboardData(text: 'https://www.google.com/maps/search/?api=1&query=${d.latitude},${d.longitude}'));
    if (mounted) showToast(context, 'Link copied.');
  }

  // ===================================================================== navigating

  bool get _canStart => _origin == null && _me != null && _current != null;

  String? get _startHint {
    if (_origin != null) return 'Navigation starts from where you are. Switch the start to your location to begin.';
    if (_me == null) return _locationNote ?? 'Turn on location to start navigation. You can still read the steps.';
    return null;
  }

  void _startNav() {
    final r = _current;
    final here = _here;
    if (r == null || here == null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _phase = _Phase.nav;
      _follow = true;
      _arrived = false;
      _showSteps = false;
      _offSince = null;
      _progress = progressOn(r, here);
    });
    _movedByUser = true;
    _map.move(_progress!.snapped, 17.5, bearing: _heading, tilt: 45);
  }

  void _navFix(Position p) {
    final route = _current;
    if (route == null || _arrived) return;
    final here = LatLng(p.latitude, p.longitude);
    final prog = progressOn(route, here);
    setState(() => _progress = prog);
    if (prog.arrived) {
      _arrive();
      return;
    }
    final limit = offRouteLimit(p.accuracy);
    final off = prog.offRoute > limit;
    if (off) {
      _offSince ??= DateTime.now();
      final long = DateTime.now().difference(_offSince!) > const Duration(seconds: 6);
      if (long || prog.offRoute > limit * 2.5) _reroute(here);
    } else {
      _offSince = null;
    }
    if (_follow) _map.move(off ? here : prog.snapped, 17.5, bearing: _heading, tilt: 45);
  }

  Future<void> _reroute(LatLng here) async {
    final to = _dest?.point;
    if (to == null || _rerouting) return;
    final last = _lastReroute;
    if (last != null && DateTime.now().difference(last) < const Duration(seconds: 10)) return;
    _lastReroute = DateTime.now();
    setState(() => _rerouting = true);
    try {
      final found = await ref.read(directionsRepositoryProvider).routes(here, to, _mode);
      if (!mounted || _phase != _Phase.nav) return;
      setState(() {
        _routes[_mode] = found;
        _routeIndex = 0;
        _progress = progressOn(found.first, here);
        _offSince = null;
      });
      HapticFeedback.lightImpact();
    } catch (e) {
      if (mounted) showToast(context, 'Could not find a new route. Keep going and it will try again.', error: true);
    } finally {
      if (mounted) setState(() => _rerouting = false);
    }
  }

  void _arrive() {
    HapticFeedback.heavyImpact();
    setState(() {
      _arrived = true;
      _follow = false;
    });
  }

  void _endNav() {
    setState(() {
      _phase = _Phase.route;
      _progress = null;
      _arrived = false;
      _follow = true;
    });
    final c = _here ?? _centre;
    _map.move(c, 15, bearing: 0, tilt: 0);
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted && _phase == _Phase.route) _fitRoute();
    });
  }

  void _finishArrival() {
    final d = _dest;
    setState(() {
      _phase = _Phase.browse;
      _progress = null;
      _arrived = false;
      _follow = true;
      _routes.clear();
      _routeErrors.clear();
      _origin = null;
    });
    _map.move(d?.point ?? _centre, 17, bearing: 0, tilt: 0);
  }

  void _recenter() {
    final p = _progress;
    setState(() => _follow = true);
    if (p != null) _map.move(p.snapped, 17.5, bearing: _heading, tilt: 45);
  }

  void _overview() {
    setState(() => _follow = false);
    final r = _current;
    if (r != null) _map.fit(r.points, padding: const EdgeInsets.all(20));
  }

  // ===================================================================== back

  void _back() {
    if (_focus.hasFocus) {
      _focus.unfocus();
      return;
    }
    switch (_phase) {
      case _Phase.nav:
        _endNav();
      case _Phase.route:
        _closeDirections();
      case _Phase.browse:
        if (_dest != null) _clearSelection();
    }
  }

  // ===================================================================== markers

  List<MapMarker> _markers() {
    final out = <MapMarker>[];
    final dest = _dest;
    final listingId = dest?.listing?.id;
    if (_phase == _Phase.browse) {
      for (final l in _inView()) {
        if (l.id == listingId) continue;
        out.add(MapMarker(
          id: 'l-${l.id}',
          point: LatLng(l.latitude!, l.longitude!),
          kind: MarkerKind.price,
          label: compactPrice(l.headlinePrice, l.currency),
          onTap: () => _chooseListing(l),
        ));
      }
    }
    if (_phase == _Phase.route) {
      final o = _origin;
      if (o != null) out.add(MapMarker(id: 'origin', point: o.point, kind: MarkerKind.dot, color: Brand.info));
    }
    if (dest != null) {
      out.add(MapMarker(id: 'dest', point: dest.point, kind: MarkerKind.pin, color: Brand.danger, selected: true));
    }
    final here = _here;
    if (here != null) {
      if (_phase == _Phase.nav && _progress != null) {
        final p = _progress!;
        out.add(MapMarker(id: 'me', point: p.offRoute < 60 ? p.snapped : here, kind: MarkerKind.arrow, heading: _heading));
      } else {
        out.add(MapMarker(id: 'me', point: here, kind: MarkerKind.user, accuracy: _me?.accuracy));
      }
    }
    return out;
  }

  List<MapRoute> _lines() {
    if (_phase == _Phase.browse) return const <MapRoute>[];
    final list = _routes[_mode] ?? const <RouteInfo>[];
    return <MapRoute>[
      for (var i = 0; i < list.length; i++)
        if (_phase == _Phase.route || i == _routeIndex) MapRoute(id: 'r$i', points: list[i].points, primary: i == _routeIndex),
    ];
  }

  // ===================================================================== screen

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    return PopScope(
      // Back first closes whatever is open (search, navigation, directions, a chosen place) and only then leaves.
      canPop: _phase == _Phase.browse && !_focus.hasFocus && (_dest == null || widget.standalone),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: context.pal.bg,
        body: wide ? _wideLayout(context) : _narrowLayout(context),
      ),
    );
  }

  Widget _mapView(bool wide) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        if ((size.width - _mapSize.width).abs() > 1 || (size.height - _mapSize.height).abs() > 1) _mapSize = size;
        return PlaceMapView(
          centre: _centre,
          zoom: _zoom,
          controller: _map,
          onReady: _onReady,
          onMove: _onMove,
          onTap: () {
            _focus.unfocus();
            if (_phase == _Phase.browse) _clearSelection();
          },
          onLongPress: _phase == _Phase.browse ? _drop : null,
          onTouch: _onTouch,
          markers: _markers(),
          routes: _lines(),
          style: _style,
          padding: _padding(wide),
        );
      },
    );
  }

  // ---- narrow: map with overlays

  Widget _narrowLayout(BuildContext context) {
    final nav = _phase == _Phase.nav;
    return Stack(
      children: <Widget>[
        Positioned.fill(child: _mapView(false)),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: _Measure(
              onChange: (s) {
                if ((s.height - _topHeight).abs() > 6) setState(() => _topHeight = s.height);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: PointerInterceptor(child: nav ? _navBanner() : _searchArea(includeChips: true)),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 640, maxHeight: _mapSize.height * 0.62),
                child: PointerInterceptor(
                  child: _Measure(
                    onChange: (s) {
                      if ((s.height - _sheetHeight).abs() > 6) setState(() => _sheetHeight = s.height);
                    },
                    child: _bottomSheet(context, floating: nav) ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(right: 12, bottom: _sheetHeight + MediaQuery.paddingOf(context).bottom + 14, child: PointerInterceptor(child: _controls(context))),
        if (_phase == _Phase.browse && _focus.hasFocus == false)
          Positioned(left: 12, bottom: _sheetHeight + MediaQuery.paddingOf(context).bottom + 14, child: PointerInterceptor(child: _viewNote(context))),
      ],
    );
  }

  // ---- wide: a side panel like Google Maps on a computer

  Widget _wideLayout(BuildContext context) {
    final nav = _phase == _Phase.nav;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 400,
          child: Material(
            color: context.surfaceColor,
            elevation: 4,
            child: SafeArea(
              right: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(padding: const EdgeInsets.fromLTRB(14, 14, 14, 8), child: nav ? _navBanner() : _searchArea(includeChips: false)),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                      child: _bottomSheet(context, floating: true) ?? _welcome(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: _mapView(true)),
              if (_phase == _Phase.browse) Positioned(top: 14, left: 14, right: 70, child: PointerInterceptor(child: _chips())),
              Positioned(right: 14, bottom: 28, child: PointerInterceptor(child: _controls(context))),
              if (_phase == _Phase.browse) Positioned(left: 14, bottom: 22, child: PointerInterceptor(child: _viewNote(context))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _welcome(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        children: <Widget>[
          const IconBadge(Icons.map_rounded, size: 56),
          const SizedBox(height: 14),
          Text('Find a place, then get there', style: context.display(size: 18, weight: FontWeight.w800), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Search an address, a landmark or a Premisave home. Tap a price pin to see the listing, or press and hold the map to drop a pin.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, height: 1.45, color: context.mutedColor),
          ),
        ],
      ),
    );
  }

  // ---- search

  Widget _searchArea({required bool includeChips}) {
    final pal = context.pal;
    final text = _text.text.trim();
    final open = _focus.hasFocus;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            if (widget.standalone) ...<Widget>[
              Material(
                color: context.surfaceColor,
                elevation: 4,
                shape: const CircleBorder(),
                child: IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).maybePop()),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Material(
                color: context.surfaceColor,
                elevation: 4,
                shadowColor: Colors.black.op(0.4),
                borderRadius: BorderRadius.circular(context.radius(Brand.radiusLarge)),
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onChanged: _onText,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  decoration: InputDecoration(
                    hintText: 'Search places and Premisave homes',
                    hintStyle: TextStyle(color: context.mutedColor),
                    prefixIcon: Icon(Icons.search_rounded, color: pal.ink3),
                    suffixIcon: (_searcher.loading || _matchLoading)
                        ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                        : (_text.text.isEmpty
                            ? null
                            : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded, size: 20), onPressed: _clearSearch)),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (open) _suggestions(text) else if (includeChips && _phase == _Phase.browse) Padding(padding: const EdgeInsets.only(top: 10), child: _chips()),
      ],
    );
  }

  Widget _suggestions(String text) {
    final pal = context.pal;
    final results = _searcher.results;
    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
          child: Text(t.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: context.mutedColor)),
        );
    final rows = <Widget>[];
    if (text.length < 2) {
      rows.add(SuggestionTile(
        leading: Icon(Icons.my_location_rounded, size: 22, color: MarkerArt.userBlue),
        title: 'Your location',
        subtitle: _me != null ? 'Show where you are' : (_locationNote ?? 'Allow location to see where you are'),
        onTap: () {
          _focus.unfocus();
          final here = _here;
          if (here != null) {
            _movedByUser = true;
            _moveTo(here, 16);
          } else {
            _locate(follow: true);
          }
        },
      ));
      rows.add(const SuggestionNote('Type at least two letters to search places, streets and homes.'));
    } else {
      if (_matches.isNotEmpty) {
        rows.add(header('On Premisave'));
        for (final l in _matches) {
          rows.add(SuggestionTile(
            leading: Icon(Icons.home_work_rounded, size: 22, color: pal.accent),
            title: l.title,
            subtitle: <String>[priceLine(l), l.place].where((e) => e.isNotEmpty).join(' | '),
            onTap: () => _chooseListing(l),
          ));
        }
      }
      if (results.isNotEmpty) {
        rows.add(header('Places'));
        for (final s in results) {
          rows.add(SuggestionTile(
            leading: Icon(Icons.place_outlined, size: 22, color: pal.ink2),
            title: s.title,
            subtitle: s.subtitle,
            onTap: () => _choosePlace(s),
          ));
        }
      }
      final busy = _searcher.loading || _matchLoading;
      if (_matches.isEmpty && results.isEmpty) {
        if (busy) {
          rows.add(const SuggestionNote('Searching', busy: true));
        } else if (_searcher.failed) {
          rows.add(const SuggestionNote('Place search is not available right now. You can still press and hold the map to drop a pin.'));
        } else if (text.length >= 3) {
          rows.add(const SuggestionNote('Nothing found. Try another spelling, or move the map and press and hold to drop a pin.'));
        }
      }
      if (results.any((r) => r.id != null)) rows.add(const PoweredByGoogle());
    }
    return SuggestionPanel(maxHeight: 360, children: rows);
  }

  Widget _chips() {
    return SizedBox(
      height: 40,
      child: ScrollRail(
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: <Widget>[
            for (final (value, label) in _filters)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _category == value,
                  elevation: 2,
                  onSelected: (_) => setState(() => _category = value),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---- the little pill that says what is on the map

  Widget _viewNote(BuildContext context) {
    final pal = context.pal;
    String? text;
    IconData icon = Icons.home_work_outlined;
    if (_tooFar) {
      text = 'Zoom in to see homes';
      icon = Icons.zoom_in_rounded;
    } else if (_listingsFailed) {
      text = 'Homes could not be loaded';
      icon = Icons.cloud_off_rounded;
    } else if (_loadingListings) {
      text = 'Looking for homes';
    } else {
      final n = _inView().length;
      text = n == 0 ? 'No homes in this area' : '$n ${n == 1 ? 'home' : 'homes'} here';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.surfaceColor,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: pal.line2),
        boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.op(0.12), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 16, color: pal.accent),
          const SizedBox(width: 7),
          Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  // ---- buttons beside the map

  Widget _controls(BuildContext context) {
    Widget button(IconData icon, String tip, VoidCallback? onTap, {bool busy = false, bool active = false}) {
      return Material(
        color: context.surfaceColor,
        elevation: 4,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon, size: 22, color: active ? MarkerArt.userBlue : null),
        ),
      );
    }

    final nav = _phase == _Phase.nav;
    final showZoom = kIsWeb || context.isWide;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (AppConfig.useGoogleMap && !nav) ...<Widget>[
          button(
            _style == MapStyle.satellite ? Icons.map_outlined : Icons.layers_rounded,
            _style == MapStyle.satellite ? 'Map view' : 'Satellite view',
            () => setState(() => _style = _style == MapStyle.satellite ? MapStyle.standard : MapStyle.satellite),
          ),
          const SizedBox(height: 10),
        ],
        if (showZoom && !nav) ...<Widget>[
          button(Icons.add_rounded, 'Zoom in', () => _map.zoomBy(1)),
          const SizedBox(height: 6),
          button(Icons.remove_rounded, 'Zoom out', () => _map.zoomBy(-1)),
          const SizedBox(height: 10),
        ],
        button(
          nav ? Icons.navigation_rounded : Icons.my_location_rounded,
          nav ? 'Recenter' : 'My location',
          _locating
              ? null
              : () {
                  if (nav) {
                    _recenter();
                    return;
                  }
                  final here = _here;
                  if (here != null) {
                    _movedByUser = true;
                    _moveTo(here, _zoom < 15 ? 16 : _zoom);
                  } else {
                    _locate(follow: true);
                  }
                },
          busy: _locating,
          active: _me != null,
        ),
      ],
    );
  }

  // ---- navigation banner

  Widget _navBanner() {
    final p = _progress;
    if (p == null) return const SizedBox.shrink();
    if (_arrived) return const SizedBox.shrink();
    return NavBanner(progress: p, mode: _mode, rerouting: _rerouting);
  }

  // ---- the card at the bottom (or in the panel on a wide screen)

  Widget? _bottomSheet(BuildContext context, {required bool floating}) {
    final Widget? body = switch (_phase) {
      _Phase.nav => _navBody(),
      _Phase.route => _routeBody(),
      _Phase.browse => _dest == null ? null : _placeBody(_dest!),
    };
    if (body == null) return null;
    if (_phase == _Phase.nav) {
      return Padding(padding: EdgeInsets.fromLTRB(floating && context.isWide ? 0 : 12, 0, floating && context.isWide ? 0 : 12, 12), child: body);
    }
    if (context.isWide) return body;
    return Material(
      color: context.surfaceColor,
      elevation: 10,
      borderRadius: BorderRadius.vertical(top: Radius.circular(context.radius(Brand.radiusLarge + 2))),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(width: 38, height: 4, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: context.pal.line2, borderRadius: BorderRadius.circular(4))),
            body,
          ],
        ),
      ),
    );
  }

  Widget _navBody() {
    final p = _progress;
    final d = _dest;
    if (p == null || d == null) return const SizedBox.shrink();
    if (_arrived) return ArrivedCard(destination: d.title, onDone: _finishArrival);
    return NavBar(progress: p, destination: d.title, following: _follow, onEnd: _endNav, onRecenter: _recenter, onOverview: _overview);
  }

  Widget _routeBody() {
    final d = _dest;
    if (d == null) return const SizedBox.shrink();
    return RoutePanel(
      destination: d,
      originLabel: _originLabel,
      originIsMe: _origin == null,
      mode: _mode,
      routes: _routes,
      loadingModes: _routing,
      errors: _routeErrors,
      routeIndex: _routeIndex,
      showSteps: _showSteps,
      canStart: _canStart,
      startHint: _startHint,
      onClose: _closeDirections,
      onMode: _setMode,
      onRoute: _setRoute,
      onChangeOrigin: _changeOrigin,
      onUseMyLocation: _useMyLocation,
      onSwap: _swap,
      onToggleSteps: () => setState(() => _showSteps = !_showSteps),
      onStart: _startNav,
      onOpenExternal: _openExternal,
      onTransit: () => _openExternal(transit: true),
      onRetry: _fetchRoutes,
    );
  }

  Widget _placeBody(NavTarget d) {
    final pal = context.pal;
    final l = d.listing;
    final here = _here;
    final away = here == null ? null : distanceText(metresBetween(here, d.point));
    final image = d.imageUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (image != null) ...<Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(context.radius(12)),
                child: SizedBox(width: 92, height: 92, child: FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: 147, height: 92, child: ListingPicture(image)))),
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.display(size: 18, weight: FontWeight.w800, height: 1.2)),
                  if (l != null) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(priceLine(l), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: pal.accent)),
                  ],
                  if (d.subtitle != null && d.subtitle!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(d.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.3, color: context.mutedColor)),
                    ),
                  if (l != null || away != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (l != null) StatusPill(categoryLabel(l.category), color: pal.accent, dense: true),
                          if (away != null) Text('$away away', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.ink3)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            IconButton(tooltip: 'Close', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close_rounded), onPressed: _clearSelection),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: <Widget>[
            PButton(label: 'Directions', icon: Icons.directions_rounded, onPressed: _startDirections),
            if (l != null) PButton(label: 'Details', icon: Icons.info_outline_rounded, kind: PButtonKind.outline, onPressed: () => showFormSheet<void>(context, title: l.title, child: ListingDetail(listing: l))),
            PButton(label: 'Copy link', icon: Icons.link_rounded, kind: PButtonKind.text, onPressed: _copyLink),
          ],
        ),
      ],
    );
  }
}

/// Reports the size of its child after every layout, so the map can keep the part a sheet covers out of its way.
class _Measure extends StatefulWidget {
  const _Measure({required this.child, required this.onChange});

  final Widget child;
  final ValueChanged<Size> onChange;

  @override
  State<_Measure> createState() => _MeasureState();
}

class _MeasureState extends State<_Measure> {
  final GlobalKey _key = GlobalKey();

  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _key.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize) widget.onChange(box.size);
    });
  }

  @override
  void initState() {
    super.initState();
    _report();
  }

  @override
  void didUpdateWidget(_Measure old) {
    super.didUpdateWidget(old);
    _report();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _report();
        return false;
      },
      child: SizeChangedLayoutNotifier(child: KeyedSubtree(key: _key, child: widget.child)),
    );
  }
}

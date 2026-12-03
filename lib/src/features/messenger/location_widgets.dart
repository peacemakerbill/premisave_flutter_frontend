import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart' show CachedNetworkImage;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/messenger_models.dart';
import '../../state/live_location_controller.dart';
import '../maps/nav_target.dart';
import 'live_location_screen.dart';
import 'messenger_common.dart';

/// The blue of "you are here" on every map app. A live location is drawn as this dot, a saved place as a pin.
const Color kLiveBlue = Color(0xFF1A73E8);

/// "less than a minute", "12 min", "1 h 20 min": how long a live location still has.
String timeLeftText(DateTime end) {
  final d = end.difference(DateTime.now());
  if (d.inSeconds < 60) return 'less than a minute';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  final h = d.inHours;
  final m = d.inMinutes - h * 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// "just now", "2 min ago", "1 h ago": how long ago the point last moved.
String updatedAgoText(DateTime? at) {
  if (at == null) return '';
  final d = DateTime.now().difference(at);
  if (d.inSeconds < 20) return 'just now';
  if (d.inSeconds < 60) return '${d.inSeconds} sec ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// Opens the full screen map for a shared place. A live one keeps moving there.
Future<void> openSharedLocation(BuildContext context, MMessage m) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(builder: (_) => LiveLocationScreen(chatId: m.chatId, messageId: m.id)),
  );
}

/// The target to hand the Maps screen for directions to a shared place.
NavTarget navTargetOf(MMessage m, MLocation loc) {
  final who = m.senderName.trim().isEmpty ? 'Shared location' : m.senderName.trim();
  return NavTarget(
    title: loc.label.isNotEmpty ? loc.label : (loc.live ? '$who (live)' : who),
    subtitle: loc.address.isEmpty ? null : loc.address,
    point: LatLng(loc.latitude, loc.longitude),
  );
}

// ------------------------------------------------------------------- map picture

/// A small map picture of a point, made of OpenStreetMap tiles with a pin or a live dot on top.
///
/// It is not an interactive map, so a chat with many places stays light to scroll: a few cached pictures instead of a map
/// engine for each bubble. Tapping it is left to whoever uses it.
class StaticMapThumb extends StatelessWidget {
  const StaticMapThumb({
    super.key,
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.live = false,
    this.dim = false,
    this.width = 240,
    this.height = 140,
    this.zoom = 16,
  });

  final double latitude;
  final double longitude;

  /// Metres of doubt around the point. Drawn as a pale circle when it is a useful size.
  final double? accuracy;

  /// A live dot instead of a pin.
  final bool live;

  /// Faded, for a live location that has ended.
  final bool dim;
  final double width;
  final double height;
  final int zoom;

  static const double _tile = 256;

  /// Where a point is on the whole world picture at this zoom, in pixels.
  static Offset _world(double lat, double lng, int z) {
    final n = _tile * (1 << z);
    final x = (lng + 180) / 360 * n;
    final s = math.sin(lat.clamp(-85.0, 85.0) * math.pi / 180);
    final y = (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n;
    return Offset(x, y);
  }

  String _url(int z, int x, int y) => AppConfig.mapTileUrl
      .replaceAll('{z}', '$z')
      .replaceAll('{x}', '$x')
      .replaceAll('{y}', '$y')
      .replaceAll('{s}', 'a')
      .replaceAll('{r}', '');

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final centre = _world(latitude, longitude, zoom);
    final left = centre.dx - width / 2;
    final top = centre.dy - height / 2;
    final count = 1 << zoom;
    final firstX = (left / _tile).floor();
    final lastX = ((left + width) / _tile).floor();
    final firstY = math.max(0, (top / _tile).floor());
    final lastY = math.min(count - 1, ((top + height) / _tile).floor());

    final tiles = <Widget>[];
    for (var y = firstY; y <= lastY; y++) {
      for (var x = firstX; x <= lastX; x++) {
        final wrapped = ((x % count) + count) % count;
        tiles.add(Positioned(
          left: x * _tile - left,
          top: y * _tile - top,
          width: _tile,
          height: _tile,
          child: CachedNetworkImage(
            imageUrl: _url(zoom, wrapped, y),
            httpHeaders: kIsWeb ? null : const <String, String>{'User-Agent': 'com.premisave.premisave_frontend'},
            fit: BoxFit.cover,
            fadeInDuration: Duration.zero,
            errorWidget: (_, __, ___) => const SizedBox.shrink(),
          ),
        ));
      }
    }

    // Metres to pixels at this latitude and zoom, for the circle of doubt.
    final metresPerPixel = 156543.03392 * math.cos(latitude * math.pi / 180) / (1 << zoom);
    final doubtPx = accuracy == null || metresPerPixel <= 0 ? 0.0 : accuracy! / metresPerPixel;

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          Positioned.fill(child: ColoredBox(color: pal.panel2)),
          ...tiles,
          if (live && doubtPx >= 8 && doubtPx <= height)
            Center(
              child: Container(
                width: doubtPx * 2,
                height: doubtPx * 2,
                decoration: BoxDecoration(shape: BoxShape.circle, color: kLiveBlue.op(0.14), border: Border.all(color: kLiveBlue.op(0.35))),
              ),
            ),
          Center(
            child: live
                ? PulseDot(color: dim ? pal.ink3 : kLiveBlue, animate: !dim)
                : Transform.translate(offset: const Offset(0, -19), child: Icon(Icons.location_on_rounded, size: 42, color: pal.accent, shadows: const <Shadow>[Shadow(color: Colors.black38, blurRadius: 4)])),
          ),
          if (dim) Positioned.fill(child: ColoredBox(color: pal.panel.op(0.45))),
        ],
      ),
    );
  }
}

/// A dot with a ring that spreads out from it and fades, for "this is moving".
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, required this.color, this.size = 14, this.animate = true});

  final Color color;
  final double size;
  final bool animate;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant PulseDot old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.animate && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2.8,
      height: s * 2.8,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = widget.animate ? _c.value : 0.0;
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              if (widget.animate)
                Container(
                  width: s * (1 + 1.7 * t),
                  height: s * (1 + 1.7 * t),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.op(0.38 * (1 - t))),
                ),
              Container(
                width: s,
                height: s,
                decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color, border: Border.all(color: Colors.white, width: 2.4)),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ----------------------------------------------------------------------- bubble

/// A shared place inside a message bubble: the map picture, the name and address, and for a live location how long it still
/// has and when it last moved. The person sharing can stop it from here. Tapping the map opens the full screen map.
class LocationBody extends ConsumerStatefulWidget {
  const LocationBody({super.key, required this.message, required this.mine, required this.fg, required this.soft});

  final MMessage message;
  final bool mine;
  final Color fg;
  final Color soft;

  @override
  ConsumerState<LocationBody> createState() => _LocationBodyState();
}

class _LocationBodyState extends ConsumerState<LocationBody> {
  Timer? _timer;
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(covariant LocationBody old) {
    super.didUpdateWidget(old);
    _arm();
  }

  /// A live location counts down, so the bubble redraws now and then while it is going.
  void _arm() {
    final live = widget.message.location?.running ?? false;
    if (live && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!mounted) return;
        setState(() {});
        if (!(widget.message.location?.running ?? false)) {
          _timer?.cancel();
          _timer = null;
        }
      });
    } else if (!live) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _stop() async {
    final m = widget.message;
    final ok = await confirmDialog(
      context,
      title: 'Stop sharing your location?',
      message: 'People in this chat will keep seeing the last point you shared.',
      confirmLabel: 'Stop sharing',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _stopping = true);
    try {
      await ref.read(liveLocationProvider.notifier).stop(m.chatId, m.id);
    } catch (e) {
      if (mounted) showApiError(context, ApiException.from(e));
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final loc = m.location;
    final fg = widget.fg;
    final soft = widget.soft;
    if (loc == null || !loc.hasPoint) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.location_off_outlined, size: 16, color: soft),
          const SizedBox(width: 6),
          Text('Location not available', style: TextStyle(color: soft, fontSize: 14)),
        ],
      );
    }

    final pal = context.pal;
    final running = loc.running;
    final ended = loc.ended;
    final end = loc.expiresAt;
    final ago = updatedAgoText(loc.updatedAt);
    final status = running
        ? 'Live${end == null ? '' : ' · ends in ${timeLeftText(end)}'}${ago.isEmpty ? '' : ' · updated $ago'}'
        : (ended ? 'Live location ended' : '');

    return SizedBox(
      width: 240,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: m.isPending ? null : () => openSharedLocation(context, m),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: StaticMapThumb(
                  latitude: loc.latitude,
                  longitude: loc.longitude,
                  accuracy: loc.accuracy,
                  live: loc.live,
                  dim: ended,
                  zoom: (loc.accuracy ?? 0) > 400 ? 14 : 16,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Icon(running ? Icons.sensors_rounded : (ended ? Icons.location_off_outlined : Icons.location_on_rounded), size: 18, color: running ? (widget.mine ? fg : pal.good) : fg),
              const SizedBox(width: 6),
              Expanded(child: Text(loc.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 14.5))),
            ],
          ),
          if (loc.address.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(loc.address, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: soft, fontSize: 12.5)),
            ),
          if (status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(status, style: TextStyle(color: soft, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          if (!m.isPending)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 4,
                children: <Widget>[
                  if (!widget.mine || !running)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: fg, padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 34), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                      onPressed: () => openDirections(context, navTargetOf(m, loc)),
                      icon: const Icon(Icons.directions_rounded, size: 17),
                      label: const Text('Directions', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  if (widget.mine && running)
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: fg, padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 34), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                      onPressed: _stopping ? null : _stop,
                      icon: _stopping ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.stop_circle_outlined, size: 18),
                      label: const Text('Stop sharing', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------- banner

/// A strip above the message box while this person is sharing a live location in the chat, with a way to stop it.
class LiveShareBanner extends ConsumerStatefulWidget {
  const LiveShareBanner({super.key, required this.chatId});

  final String chatId;

  @override
  ConsumerState<LiveShareBanner> createState() => _LiveShareBannerState();
}

class _LiveShareBannerState extends ConsumerState<LiveShareBanner> {
  bool _stopping = false;

  Future<void> _stop(LiveShareInfo share) async {
    final ok = await confirmDialog(
      context,
      title: 'Stop sharing your location?',
      message: 'People in this chat will keep seeing the last point you shared.',
      confirmLabel: 'Stop sharing',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _stopping = true);
    try {
      await ref.read(liveLocationProvider.notifier).stop(share.chatId, share.messageId);
    } catch (e) {
      if (mounted) showApiError(context, ApiException.from(e));
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(liveLocationProvider);
    final share = live.inChat(widget.chatId);
    if (share == null) return const SizedBox.shrink();
    final pal = context.pal;
    final end = share.expiresAt;
    final problem = live.problem;
    return Container(
      color: pal.accentSoft,
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(
        children: <Widget>[
          problem == null ? const PulseDot(color: kLiveBlue, size: 10) : Icon(Icons.location_disabled_rounded, size: 22, color: pal.warn),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Sharing your live location', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: pal.ink)),
                Text(
                  problem ?? (end == null ? 'Until you stop' : 'Until ${clock(end)}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: problem == null ? context.mutedColor : pal.warn),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _stopping ? null : () => _stop(share),
            child: _stopping ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Stop', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

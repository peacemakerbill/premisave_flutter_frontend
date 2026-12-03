import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/messenger_models.dart';
import '../../state/live_location_controller.dart';
import '../../state/messenger_controller.dart';
import '../maps/nav_target.dart';
import '../places/map_overlays.dart';
import '../places/place_map_view.dart';
import 'location_widgets.dart';
import 'messenger_common.dart';

/// A shared place on a full screen map. A live location moves on it as new points arrive, with how long it still has and
/// when it last moved, a way to get directions to it, and for the person sharing, a way to stop.
class LiveLocationScreen extends ConsumerStatefulWidget {
  const LiveLocationScreen({super.key, required this.chatId, required this.messageId});

  final String chatId;
  final String messageId;

  @override
  ConsumerState<LiveLocationScreen> createState() => _LiveLocationScreenState();
}

class _LiveLocationScreenState extends ConsumerState<LiveLocationScreen> {
  final PlaceMapController _map = PlaceMapController();
  Timer? _timer;
  double _zoom = 16;
  bool _free = false; // the person moved the map themselves, so it stops following the point
  bool _stopping = false;

  @override
  void initState() {
    super.initState();
    // The text under the map counts down and says how long ago the point moved.
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _map.dispose();
    super.dispose();
  }

  MMessage? _find(MessengerState s) {
    final t = s.threads[widget.chatId];
    if (t == null) return null;
    for (final m in t.messages) {
      if (m.id == widget.messageId) return m;
    }
    return null;
  }

  Future<void> _stop(MMessage m) async {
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

  void _recentre(MLocation loc) {
    setState(() => _free = false);
    _map.move(LatLng(loc.latitude, loc.longitude), math.max(_zoom, 15));
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = ref.watch(messengerProvider.select(_find));

    // Follow the point while the person has not moved the map themselves.
    ref.listen<MLocation?>(messengerProvider.select((s) => _find(s)?.location), (prev, next) {
      if (next == null || _free || !next.hasPoint) return;
      if (prev != null && prev.latitude == next.latitude && prev.longitude == next.longitude) return;
      _map.move(LatLng(next.latitude, next.longitude), _zoom);
    });

    final loc = m?.location;
    if (m == null || loc == null || !loc.hasPoint) {
      return Scaffold(
        appBar: AppBar(title: const Text('Location')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('This location is no longer available.', textAlign: TextAlign.center, style: TextStyle(color: context.mutedColor)),
          ),
        ),
      );
    }

    final myId = ref.read(messengerProvider.notifier).meId;
    final mine = m.senderId == myId;
    final running = loc.running;
    final ended = loc.ended;
    final point = LatLng(loc.latitude, loc.longitude);
    final who = mine ? 'You' : (m.senderName.trim().isEmpty ? 'Shared location' : m.senderName.trim());
    final end = loc.expiresAt;
    final ago = updatedAgoText(loc.updatedAt);
    final status = running
        ? 'Live${end == null ? '' : ' · ends in ${timeLeftText(end)}'}${ago.isEmpty ? '' : ' · updated $ago'}'
        : (ended ? 'Live location ended' : 'Shared at ${clock(m.createdAt)}');

    return Scaffold(
      appBar: AppBar(title: Text(loc.live ? '$who · live location' : '$who · location')),
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: PlaceMapView(
              centre: point,
              zoom: 16,
              controller: _map,
              padding: const EdgeInsets.only(bottom: 210),
              onMove: (_, z) => _zoom = z,
              onTouch: () {
                if (!_free) setState(() => _free = true);
              },
              markers: <MapMarker>[
                MapMarker(
                  id: 'shared',
                  point: point,
                  kind: loc.live ? MarkerKind.user : MarkerKind.pin,
                  accuracy: loc.live ? loc.accuracy : null,
                  color: ended ? pal.ink3 : null,
                ),
              ],
            ),
          ),
          if (_free && running)
            Positioned(
              right: 14,
              bottom: 232,
              child: FloatingActionButton.small(
                heroTag: 'recentre-${widget.messageId}',
                tooltip: 'Follow',
                onPressed: () => _recentre(loc),
                child: const Icon(Icons.my_location_rounded),
              ),
            ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.surfaceColor,
                      borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
                      border: Border.all(color: pal.line2),
                      boxShadow: <BoxShadow>[BoxShadow(color: Colors.black.op(0.14), blurRadius: 18, offset: const Offset(0, 6))],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(running ? Icons.sensors_rounded : (ended ? Icons.location_off_outlined : Icons.location_on_rounded), color: running ? pal.good : pal.accent),
                            const SizedBox(width: 8),
                            Expanded(child: Text(loc.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                          ],
                        ),
                        if (loc.address.isNotEmpty)
                          Padding(padding: const EdgeInsets.only(top: 3), child: Text(loc.address, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.mutedColor))),
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            loc.accuracy != null && loc.accuracy! > 0 ? '$status · about ${loc.accuracy!.round()} m' : status,
                            style: TextStyle(fontSize: 13, color: context.mutedColor, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: PButton(
                                label: 'Directions',
                                icon: Icons.directions_rounded,
                                expand: true,
                                onPressed: () => openDirections(context, navTargetOf(m, loc)),
                              ),
                            ),
                            if (mine && running) ...<Widget>[
                              const SizedBox(width: 10),
                              Expanded(
                                child: PButton(
                                  label: 'Stop sharing',
                                  icon: Icons.stop_circle_outlined,
                                  kind: PButtonKind.outline,
                                  expand: true,
                                  loading: _stopping,
                                  onPressed: () => _stop(m),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

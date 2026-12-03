import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/route_models.dart';
import 'geo_math.dart';
import 'nav_session.dart';

/// The banner at the top while navigating: the next turn, how far away it is and the turn after.
class NavBanner extends StatelessWidget {
  const NavBanner({super.key, required this.progress, required this.mode, required this.rerouting});

  final NavProgress progress;
  final TravelMode mode;
  final bool rerouting;

  @override
  Widget build(BuildContext context) {
    final up = progress.upcoming;
    final cur = progress.current;
    // Before moving off, the first instruction is "Head north on ...". After that, the next turn and how far away it is.
    final start = progress.along < 20 && progress.stepIndex == 0 && cur != null;
    final String headline;
    final String sub;
    final IconData icon;
    if (rerouting) {
      headline = 'Finding a new route';
      sub = 'You went off the route.';
      icon = Icons.sync_rounded;
    } else if (start) {
      final first = cur!;
      headline = first.instruction;
      sub = up == null ? '' : 'Then ${up.instruction.toLowerCase()} in ${distanceText(progress.toUpcoming)}';
      icon = first.icon;
    } else if (up != null) {
      headline = distanceText(progress.toUpcoming);
      sub = up.instruction;
      icon = up.icon;
    } else {
      headline = distanceText(progress.remaining);
      sub = 'to your destination';
      icon = Icons.navigation_rounded;
    }
    final shown = start || rerouting ? null : up;
    final then = progress.following;
    return Material(
      color: Brand.green,
      elevation: 6,
      borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(color: Colors.white.op(0.14), borderRadius: BorderRadius.circular(context.radius(14))),
                  child: rerouting
                      ? const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white))
                      : Icon(icon, size: 34, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(headline, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: start ? 20 : 26, fontWeight: FontWeight.w800, color: Colors.white, height: 1.05)),
                      const SizedBox(height: 3),
                      Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: Colors.white.op(0.92), height: 1.25)),
                    ],
                  ),
                ),
              ],
            ),
            if (then != null && !rerouting && shown != null) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: Colors.white.op(0.12), borderRadius: BorderRadius.circular(99)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text('Then', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white.op(0.8))),
                    const SizedBox(width: 8),
                    Icon(then.icon, size: 18, color: Colors.white),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The bar at the bottom while navigating: time left, distance left, arrival time, and the controls.
class NavBar extends StatelessWidget {
  const NavBar({
    super.key,
    required this.progress,
    required this.destination,
    required this.following,
    required this.onEnd,
    required this.onRecenter,
    required this.onOverview,
  });

  final NavProgress progress;
  final String destination;
  final bool following;
  final VoidCallback onEnd;
  final VoidCallback onRecenter;
  final VoidCallback onOverview;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget stat(String value, String label) => Expanded(
          child: Column(
            children: <Widget>[
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.mutedColor)),
            ],
          ),
        );
    return Material(
      color: context.surfaceColor,
      elevation: 8,
      borderRadius: BorderRadius.circular(context.radius(Brand.radiusLarge)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                stat(durationText(progress.remainingSeconds), 'left'),
                stat(distanceText(progress.remaining), 'to go'),
                stat(arrivalClock(progress.remainingSeconds), 'arrive'),
              ],
            ),
            const SizedBox(height: 10),
            Text('To $destination', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: pal.ink3)),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                if (!following) ...<Widget>[
                  Expanded(child: PButton(label: 'Recenter', icon: Icons.my_location_rounded, kind: PButtonKind.outline, small: true, onPressed: onRecenter)),
                  const SizedBox(width: 10),
                ] else ...<Widget>[
                  Expanded(child: PButton(label: 'Overview', icon: Icons.route_rounded, kind: PButtonKind.outline, small: true, onPressed: onOverview)),
                  const SizedBox(width: 10),
                ],
                Expanded(child: PButton(label: 'End', icon: Icons.close_rounded, kind: PButtonKind.danger, small: true, onPressed: onEnd)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown when the person gets there.
class ArrivedCard extends StatelessWidget {
  const ArrivedCard({super.key, required this.destination, required this.onDone});

  final String destination;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.surfaceColor,
      elevation: 8,
      borderRadius: BorderRadius.circular(context.radius(Brand.radiusLarge)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const IconBadge(Icons.flag_rounded, size: 52, color: Brand.success),
            const SizedBox(height: 12),
            Text('You have arrived', style: context.display(size: 21, weight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(destination, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, color: context.mutedColor)),
            const SizedBox(height: 16),
            PButton(label: 'Done', icon: Icons.check_rounded, expand: true, onPressed: onDone),
          ],
        ),
      ),
    );
  }
}

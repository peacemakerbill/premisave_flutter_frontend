import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../data/models/route_models.dart';
import 'geo_math.dart';

/// Where a person is on a route: how far along, how far off the line, what comes next and how much is left.
class NavProgress {
  const NavProgress({
    required this.along,
    required this.offRoute,
    required this.stepIndex,
    required this.current,
    required this.upcoming,
    required this.toUpcoming,
    required this.following,
    required this.remaining,
    required this.remainingSeconds,
    required this.arrived,
    required this.snapped,
  });

  /// Metres travelled along the line.
  final double along;

  /// Metres between the person and the line.
  final double offRoute;

  /// The instruction the person is carrying out now.
  final int stepIndex;

  /// The instruction itself.
  final RouteStep? current;

  /// The next turn, or the arrival.
  final RouteStep? upcoming;

  /// Metres to [upcoming].
  final double toUpcoming;

  /// The turn after the upcoming one, shown as "Then ...".
  final RouteStep? following;
  final double remaining;
  final double remainingSeconds;
  final bool arrived;

  /// The closest point of the line, for drawing the arrow on the road rather than beside it.
  final LatLng snapped;
}

/// Works out [NavProgress] for a position on [route].
///
/// An instruction counts as carried out a few metres before it, so the screen changes to the next one in time to read it.
NavProgress progressOn(RouteInfo route, LatLng here, {double arriveWithin = 30, double advanceBefore = 12}) {
  final hit = nearestOnPath(route.points, route.cumulative, here);
  final total = route.cumulative.isEmpty ? route.distance : route.cumulative.last;
  final remaining = math.max(0.0, total - hit.along);
  final offsets = route.stepOffsets;

  var current = 0;
  for (var i = 0; i < offsets.length; i++) {
    if (offsets[i] <= hit.along + advanceBefore) current = i;
  }
  final upIndex = current + 1;
  final upcoming = upIndex < route.steps.length ? route.steps[upIndex] : null;
  final toUpcoming = upIndex < offsets.length ? math.max(0.0, offsets[upIndex] - hit.along) : remaining;
  final following = upIndex + 1 < route.steps.length ? route.steps[upIndex + 1] : null;
  final seconds = route.distance <= 0 ? 0.0 : route.duration * (remaining / route.distance);
  final arrived = remaining <= arriveWithin && metresBetween(here, route.points.last) <= arriveWithin * 1.8;
  return NavProgress(
    along: hit.along,
    offRoute: hit.distance,
    stepIndex: current,
    current: current < route.steps.length ? route.steps[current] : null,
    upcoming: upcoming,
    toUpcoming: toUpcoming,
    following: following,
    remaining: remaining,
    remainingSeconds: seconds,
    arrived: arrived,
    snapped: hit.point,
  );
}

/// How far from the line a position may be before it counts as off the route. A poor fix gets more room.
double offRouteLimit(double? accuracy) => math.max(55.0, (accuracy ?? 0) * 1.6);

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/maps/geo_math.dart';
import 'json_utils.dart';

/// How the person travels. Each one has its own route finder profile.
enum TravelMode {
  drive('Drive', Icons.directions_car_rounded, 'car', 'driving'),
  walk('Walk', Icons.directions_walk_rounded, 'foot', 'walking'),
  cycle('Cycle', Icons.directions_bike_rounded, 'bike', 'bicycling');

  const TravelMode(this.label, this.icon, this.profile, this.googleMode);

  final String label;
  final IconData icon;

  /// car, foot or bike: the profile of the route finder.
  final String profile;

  /// The word Google Maps links use for this way of travelling.
  final String googleMode;
}

/// One instruction on a route: what to do, where, and how far the stretch after it runs.
@immutable
class RouteStep {
  const RouteStep({
    required this.type,
    required this.modifier,
    required this.road,
    required this.at,
    required this.distance,
    required this.duration,
    this.exit,
    this.bearingAfter,
  });

  /// turn, depart, arrive, roundabout and so on, as the route finder names them.
  final String type;
  final String? modifier;
  final String road;
  final LatLng at;

  /// Metres from this instruction to the next one.
  final double distance;
  final double duration;
  final int? exit;
  final double? bearingAfter;

  bool get isArrival => type == 'arrive';
  bool get isDeparture => type == 'depart';

  factory RouteStep.fromOsrm(Map<String, dynamic> j) {
    final m = asMap(j['maneuver']);
    final loc = m['location'];
    final lng = loc is List && loc.length >= 2 ? (loc[0] as num).toDouble() : 0.0;
    final lat = loc is List && loc.length >= 2 ? (loc[1] as num).toDouble() : 0.0;
    return RouteStep(
      type: strOr(m['type'], 'continue'),
      modifier: str(m['modifier']),
      road: strOr(j['name']).trim(),
      at: LatLng(lat, lng),
      distance: (j['distance'] as num?)?.toDouble() ?? 0,
      duration: (j['duration'] as num?)?.toDouble() ?? 0,
      exit: intOrNull(m['exit']),
      bearingAfter: doubleOrNull(m['bearing_after']),
    );
  }

  /// "Turn left onto Ngong Road", "At the roundabout take the 2nd exit", "You have arrived".
  String get instruction {
    final onto = road.isEmpty ? '' : ' onto $road';
    final on = road.isEmpty ? '' : ' on $road';
    final mod = modifier == null ? '' : modifier!.replaceAll('uturn', 'around');
    switch (type) {
      case 'depart':
        final dir = bearingAfter == null ? '' : ' ${compassWord(bearingAfter!)}';
        return 'Head$dir$on';
      case 'arrive':
        final side = modifier == 'left' ? ', on your left' : (modifier == 'right' ? ', on your right' : '');
        return 'You have arrived$side';
      case 'turn':
        if (modifier == 'straight') return 'Continue straight$on';
        if (modifier == 'uturn') return 'Make a U-turn$on';
        return 'Turn $mod$onto';
      case 'new name':
        return 'Continue$onto';
      case 'continue':
        return modifier == null || modifier == 'straight' ? 'Continue straight$on' : 'Keep $mod$on';
      case 'merge':
        return 'Merge${modifier == null ? '' : ' $mod'}$onto';
      case 'on ramp':
        return 'Take the ramp$onto';
      case 'off ramp':
        return 'Take the exit$onto';
      case 'fork':
        return 'Keep ${modifier == null ? 'straight' : mod} at the fork$onto';
      case 'end of road':
        return 'Turn $mod at the end of the road$onto';
      case 'roundabout':
      case 'rotary':
        return exit == null ? 'Enter the roundabout$onto' : 'At the roundabout take the ${ordinal(exit!)} exit$onto';
      case 'roundabout turn':
        return 'At the roundabout turn $mod$onto';
      case 'exit roundabout':
      case 'exit rotary':
        return 'Leave the roundabout$onto';
      default:
        return 'Continue$on';
    }
  }

  /// The arrow for this instruction.
  IconData get icon {
    switch (type) {
      case 'depart':
        return Icons.navigation_rounded;
      case 'arrive':
        return Icons.flag_rounded;
      case 'roundabout':
      case 'rotary':
      case 'roundabout turn':
      case 'exit roundabout':
      case 'exit rotary':
        return modifier == 'left' || modifier == 'sharp left' || modifier == 'slight left' ? Icons.roundabout_left_rounded : Icons.roundabout_right_rounded;
      case 'merge':
        return Icons.merge_rounded;
      case 'fork':
        return modifier != null && modifier!.contains('left') ? Icons.fork_left_rounded : Icons.fork_right_rounded;
      case 'on ramp':
      case 'off ramp':
        return modifier != null && modifier!.contains('left') ? Icons.ramp_left_rounded : Icons.ramp_right_rounded;
    }
    switch (modifier) {
      case 'left':
        return Icons.turn_left_rounded;
      case 'right':
        return Icons.turn_right_rounded;
      case 'slight left':
        return Icons.turn_slight_left_rounded;
      case 'slight right':
        return Icons.turn_slight_right_rounded;
      case 'sharp left':
        return Icons.turn_sharp_left_rounded;
      case 'sharp right':
        return Icons.turn_sharp_right_rounded;
      case 'uturn':
        return Icons.u_turn_left_rounded;
      default:
        return Icons.straight_rounded;
    }
  }
}

/// One way to get from A to B: the line to draw, how far and how long, and the instructions.
class RouteInfo {
  RouteInfo({
    required this.points,
    required this.distance,
    required this.duration,
    required this.steps,
    required this.mode,
  }) : cumulative = cumulativeDistances(points);

  final List<LatLng> points;

  /// Metres.
  final double distance;

  /// Seconds.
  final double duration;
  final List<RouteStep> steps;
  final TravelMode mode;

  /// Metres along the line to each point.
  final List<double> cumulative;

  /// Metres along the line where each instruction happens, so progress can be matched to the next instruction.
  late final List<double> stepOffsets = _locateSteps();

  /// The road this route follows for the longest stretch, for "via Ngong Road". Empty when no road has a name.
  String get via {
    final byRoad = <String, double>{};
    for (final s in steps) {
      if (s.road.isEmpty) continue;
      byRoad[s.road] = (byRoad[s.road] ?? 0) + s.distance;
    }
    if (byRoad.isEmpty) return '';
    return byRoad.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  List<double> _locateSteps() {
    final out = <double>[];
    var last = 0.0;
    for (final s in steps) {
      final hit = nearestOnPath(points, cumulative, s.at);
      // Instructions come in order along the line, so an instruction never starts before the one before it.
      final d = hit.along < last ? last : hit.along;
      out.add(d);
      last = d;
    }
    return out;
  }

  static RouteInfo? fromOsrm(Map<String, dynamic> j, TravelMode mode) {
    final geometry = asMap(j['geometry']);
    final coords = geometry['coordinates'];
    if (coords is! List || coords.length < 2) return null;
    final pts = <LatLng>[
      for (final c in coords)
        if (c is List && c.length >= 2 && c[0] is num && c[1] is num) LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
    ];
    if (pts.length < 2) return null;
    final steps = <RouteStep>[];
    final legs = j['legs'];
    if (legs is List) {
      for (final leg in legs) {
        for (final s in mapList(asMap(leg)['steps'])) {
          steps.add(RouteStep.fromOsrm(s));
        }
      }
    }
    return RouteInfo(
      points: pts,
      distance: (j['distance'] as num?)?.toDouble() ?? cumulativeDistances(pts).last,
      duration: (j['duration'] as num?)?.toDouble() ?? 0,
      steps: steps,
      mode: mode,
    );
  }
}

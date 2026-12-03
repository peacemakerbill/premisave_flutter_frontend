import 'dart:math' as math;

import 'dart:ui' show Offset;
import 'package:latlong2/latlong.dart';

const double _earth = 6371008.8;

double _rad(double d) => d * math.pi / 180;
double _deg(double r) => r * 180 / math.pi;

/// Metres between two points on the ground.
double metresBetween(LatLng a, LatLng b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLng = _rad(b.longitude - a.longitude);
  final h = math.pow(math.sin(dLat / 2), 2) + math.cos(_rad(a.latitude)) * math.cos(_rad(b.latitude)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * _earth * math.asin(math.min(1, math.sqrt(h)));
}

/// Compass bearing from [a] to [b] in degrees, 0 to the north, clockwise.
double bearingBetween(LatLng a, LatLng b) {
  final p1 = _rad(a.latitude);
  final p2 = _rad(b.latitude);
  final dl = _rad(b.longitude - a.longitude);
  final y = math.sin(dl) * math.cos(p2);
  final x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl);
  return (_deg(math.atan2(y, x)) + 360) % 360;
}

/// "north", "north east" and so on for a bearing.
String compassWord(double bearing) {
  const names = <String>['north', 'north east', 'east', 'south east', 'south', 'south west', 'west', 'north west'];
  return names[((bearing % 360) / 45).round() % 8];
}

/// 1st, 2nd, 3rd, 4th.
String ordinal(int n) {
  final mod100 = n % 100;
  if (mod100 >= 11 && mod100 <= 13) return '${n}th';
  switch (n % 10) {
    case 1:
      return '${n}st';
    case 2:
      return '${n}nd';
    case 3:
      return '${n}rd';
    default:
      return '${n}th';
  }
}

/// Metres along the line to each of its points, starting at 0.
List<double> cumulativeDistances(List<LatLng> points) {
  final out = List<double>.filled(points.length, 0);
  for (var i = 1; i < points.length; i++) {
    out[i] = out[i - 1] + metresBetween(points[i - 1], points[i]);
  }
  return out;
}

/// The point of a line closest to a position: how far from the line it is, how far along the line it sits, and which
/// piece of the line it is on.
class PathHit {
  const PathHit(this.distance, this.along, this.segment, this.point);

  /// Metres from the position to the line.
  final double distance;

  /// Metres along the line from its start to the closest point.
  final double along;

  /// Index of the first point of the piece the closest point is on.
  final int segment;
  final LatLng point;
}

/// Finds the closest point of [path] to [p]. [cumulative] is what [cumulativeDistances] returned for the same path.
/// Pieces are measured on a flat plane around the position, which is accurate to well under a metre over the distances
/// a route piece covers.
PathHit nearestOnPath(List<LatLng> path, List<double> cumulative, LatLng p) {
  if (path.length < 2) return PathHit(path.isEmpty ? double.infinity : metresBetween(path.first, p), 0, 0, path.isEmpty ? p : path.first);
  final cosLat = math.cos(_rad(p.latitude));
  const mPerDegLat = 111320.0;
  final mPerDegLng = 111320.0 * cosLat;
  var best = double.infinity;
  var bestAlong = 0.0;
  var bestSeg = 0;
  var bestPoint = path.first;
  for (var i = 0; i < path.length - 1; i++) {
    final a = path[i];
    final b = path[i + 1];
    final ax = (a.longitude - p.longitude) * mPerDegLng;
    final ay = (a.latitude - p.latitude) * mPerDegLat;
    final bx = (b.longitude - p.longitude) * mPerDegLng;
    final by = (b.latitude - p.latitude) * mPerDegLat;
    final dx = bx - ax;
    final dy = by - ay;
    final len2 = dx * dx + dy * dy;
    var t = len2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / len2);
    t = t.clamp(0.0, 1.0).toDouble();
    final cx = ax + t * dx;
    final cy = ay + t * dy;
    final d = math.sqrt(cx * cx + cy * cy);
    if (d < best) {
      best = d;
      bestSeg = i;
      bestAlong = cumulative[i] + t * (cumulative[i + 1] - cumulative[i]);
      bestPoint = LatLng(a.latitude + t * (b.latitude - a.latitude), a.longitude + t * (b.longitude - a.longitude));
    }
  }
  return PathHit(best, bestAlong, bestSeg, bestPoint);
}

/// "450 m", "1.2 km", "12 km".
String distanceText(double metres) {
  if (metres < 950) {
    final rounded = metres < 100 ? (metres / 10).round() * 10 : (metres / 50).round() * 50;
    return '${rounded == 0 ? 10 : rounded} m';
  }
  final km = metres / 1000;
  return km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
}

/// "4 min", "1 h 05 min", "2 h".
String durationText(double seconds) {
  final minutes = (seconds / 60).round();
  if (minutes < 1) return '1 min';
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')} min';
}

/// The clock time that is [seconds] from now, for "Arrive 14:32".
String arrivalClock(double seconds, [DateTime? now]) {
  final t = (now ?? DateTime.now()).add(Duration(seconds: seconds.round()));
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// The four corners that hold every point, with a margin for a single point.
(LatLng, LatLng) boundsOf(Iterable<LatLng> points) {
  var minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
  for (final p in points) {
    minLat = math.min(minLat, p.latitude);
    maxLat = math.max(maxLat, p.latitude);
    minLng = math.min(minLng, p.longitude);
    maxLng = math.max(maxLng, p.longitude);
  }
  if (maxLat - minLat < 0.0008) {
    minLat -= 0.0008;
    maxLat += 0.0008;
  }
  if (maxLng - minLng < 0.0008) {
    minLng -= 0.0008;
    maxLng += 0.0008;
  }
  return (LatLng(minLat, minLng), LatLng(maxLat, maxLng));
}

/// Metres of ground in one pixel of a map at [zoom] and [latitude] (256 pixel tiles).
double metresPerPixel(double latitude, double zoom) => 156543.03392 * math.cos(_rad(latitude)) / math.pow(2, zoom);

/// The ground a map shows when it is [width] by [height] pixels, centred on [centre] at [zoom]: southwest and northeast.
(LatLng, LatLng) viewBounds(LatLng centre, double zoom, double width, double height) {
  final mpp = metresPerPixel(centre.latitude, zoom);
  final halfLat = (height / 2 * mpp) / 111320.0;
  final halfLng = (width / 2 * mpp) / (111320.0 * math.max(0.05, math.cos(_rad(centre.latitude))));
  return (
    LatLng((centre.latitude - halfLat).clamp(-85.0, 85.0).toDouble(), (centre.longitude - halfLng).clamp(-180.0, 180.0).toDouble()),
    LatLng((centre.latitude + halfLat).clamp(-85.0, 85.0).toDouble(), (centre.longitude + halfLng).clamp(-180.0, 180.0).toDouble()),
  );
}

/// Web Mercator: the pixel position of a point in the world at [zoom] (256 pixel tiles).
Offset mercatorPixels(LatLng p, double zoom) {
  final world = 256.0 * math.pow(2, zoom);
  final x = (p.longitude + 180) / 360 * world;
  final s = math.sin(_rad(p.latitude.clamp(-85.0511, 85.0511).toDouble()));
  final y = (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * world;
  return Offset(x, y);
}

/// The inverse of [mercatorPixels].
LatLng mercatorLatLng(Offset px, double zoom) {
  final world = 256.0 * math.pow(2, zoom);
  final lng = px.dx / world * 360 - 180;
  final n = math.pi - 2 * math.pi * px.dy / world;
  final lat = _deg(math.atan(0.5 * (math.exp(n) - math.exp(-n))));
  return LatLng(lat, lng);
}

/// A point moved on screen by [dx] and [dy] pixels (positive dy is down). Used to put a place in the middle of the part of
/// the map that a sheet leaves visible.
LatLng shiftedByPixels(LatLng p, double zoom, double dx, double dy) => mercatorLatLng(mercatorPixels(p, zoom) + Offset(dx, dy), zoom);

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
// latlong2 has its own Path class, which would hide the drawing Path used below.
import 'package:latlong2/latlong.dart' hide Path;

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';

/// What a marker looks like.
enum MarkerKind {
  /// A teardrop pin, for a chosen place or a destination.
  pin,

  /// A pill with a price in it, for a listing.
  price,

  /// The person's own position: a blue dot.
  user,

  /// A small dot, for a stop along a route.
  dot,

  /// A navigation arrow that points where the person is heading.
  arrow,
}

/// The base map: streets, or satellite photos (Google only).
enum MapStyle { standard, satellite }

/// Something drawn on the map at one point. The same description is drawn by Google Maps and by OpenStreetMap, so the
/// two look alike.
@immutable
class MapMarker {
  const MapMarker({
    required this.id,
    required this.point,
    this.kind = MarkerKind.pin,
    this.label,
    this.selected = false,
    this.color,
    this.heading = 0,
    this.accuracy,
    this.onTap,
  });

  final String id;
  final LatLng point;
  final MarkerKind kind;

  /// The text of a price pill.
  final String? label;
  final bool selected;

  /// Overrides the theme's accent colour.
  final Color? color;

  /// Degrees clockwise from north, for [MarkerKind.arrow].
  final double heading;

  /// Metres of doubt around a [MarkerKind.user] position. Drawn as a pale circle when it is a useful size.
  final double? accuracy;
  final VoidCallback? onTap;

  /// Two markers with the same key look exactly the same, so one picture serves both.
  String artKey(AppPalette pal) => '${kind.name}|$label|$selected|${(color ?? pal.accent).toARGB32()}|${pal.dark}|${pal.panel.toARGB32()}';
}

/// A line on the map, such as a route.
@immutable
class MapRoute {
  const MapRoute({required this.id, required this.points, this.primary = true, this.color});

  final String id;
  final List<LatLng> points;

  /// The chosen route is drawn in colour. The others are drawn grey, so they can be told apart and tapped.
  final bool primary;
  final Color? color;
}

/// The width and colour of a route line, as the map draws it: an outline, then the line.
class RouteLook {
  RouteLook._();

  static double outlineWidth(MapRoute r) => r.primary ? 9 : 7;
  static double lineWidth(MapRoute r) => r.primary ? 6 : 4.5;
  static Color outline(MapRoute r, AppPalette pal) => pal.dark ? const Color(0xFF0B0B14) : Colors.white;
  static Color line(MapRoute r, AppPalette pal) => r.primary ? (r.color ?? const Color(0xFF1A73E8)) : (pal.dark ? const Color(0xFF8A8AA3) : const Color(0xFF9AA0B5));
}

/// Sizes, anchors and drawing of the markers. Both maps use it: OpenStreetMap through [MarkerPainter] inside a widget,
/// Google Maps through [renderMarkerPng], which draws the same picture into an image.
class MarkerArt {
  MarkerArt._();

  static const Color userBlue = Color(0xFF1A73E8);
  static const double _margin = 5;

  static TextPainter _text(MapMarker m, Color color) => TextPainter(
        text: TextSpan(
          text: m.label ?? '',
          style: TextStyle(fontFamily: Brand.fontFamily, fontSize: m.selected ? 14 : 13, fontWeight: FontWeight.w800, color: color, height: 1.1),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

  /// The size of the picture, shadow margin included.
  static Size sizeOf(MapMarker m) {
    switch (m.kind) {
      case MarkerKind.pin:
        final s = m.selected ? 1.18 : 1.0;
        return Size(40 * s, 52 * s);
      case MarkerKind.price:
        final w = _text(m, Colors.black).width + (m.selected ? 28 : 22);
        return Size(w + _margin * 2, (m.selected ? 32 : 28) + 7 + _margin * 2);
      case MarkerKind.user:
        return const Size(40, 40);
      case MarkerKind.dot:
        return const Size(22, 22);
      case MarkerKind.arrow:
        return const Size(56, 56);
    }
  }

  /// Where the point on the map sits in the picture, as a fraction of its width and height.
  static Offset anchorOf(MapMarker m) {
    switch (m.kind) {
      case MarkerKind.pin:
        return const Offset(0.5, 48 / 52);
      case MarkerKind.price:
        final s = sizeOf(m);
        return Offset(0.5, (s.height - _margin) / s.height);
      case MarkerKind.user:
      case MarkerKind.dot:
      case MarkerKind.arrow:
        return const Offset(0.5, 0.5);
    }
  }

  static void paint(Canvas canvas, Size size, MapMarker m, AppPalette pal) {
    final color = m.color ?? pal.accent;
    switch (m.kind) {
      case MarkerKind.pin:
        _pin(canvas, size, m, color);
      case MarkerKind.price:
        _price(canvas, size, m, pal, color);
      case MarkerKind.user:
        _user(canvas, size);
      case MarkerKind.dot:
        _dot(canvas, size, color);
      case MarkerKind.arrow:
        _arrow(canvas, size, color);
    }
  }

  static void _pin(Canvas canvas, Size size, MapMarker m, Color color) {
    final s = size.width / 40;
    canvas.save();
    canvas.scale(s);
    final head = Path()..addOval(Rect.fromCircle(center: const Offset(20, 19), radius: 15));
    final tail = Path()
      ..moveTo(20, 48)
      ..lineTo(9.6, 28.5)
      ..lineTo(30.4, 28.5)
      ..close();
    final body = Path.combine(PathOperation.union, head, tail);
    canvas.drawShadow(body, Colors.black, 3, false);
    canvas.drawPath(body, Paint()..color = Colors.white);
    final inner = Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: const Offset(20, 19), radius: 12.4)),
      Path()
        ..moveTo(20, 44.6)
        ..lineTo(11.6, 28.5)
        ..lineTo(28.4, 28.5)
        ..close(),
    );
    canvas.drawPath(inner, Paint()..color = color);
    canvas.drawCircle(const Offset(20, 19), 5.2, Paint()..color = Colors.white);
    canvas.restore();
  }

  static void _price(Canvas canvas, Size size, MapMarker m, AppPalette pal, Color color) {
    final sel = m.selected;
    final h = sel ? 32.0 : 28.0;
    final fill = sel ? color : pal.panel;
    final ink = sel ? pal.accentInk : pal.ink;
    final tp = _text(m, ink);
    final body = Rect.fromLTWH(_margin, _margin, size.width - _margin * 2, h);
    final pill = RRect.fromRectAndRadius(body, Radius.circular(h / 2));
    final tip = Path()
      ..moveTo(size.width / 2 - 6, body.bottom - 1)
      ..lineTo(size.width / 2, body.bottom + 7)
      ..lineTo(size.width / 2 + 6, body.bottom - 1)
      ..close();
    final shape = Path.combine(PathOperation.union, Path()..addRRect(pill), tip);
    canvas.drawShadow(shape, Colors.black, sel ? 5 : 3, false);
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sel ? 2 : 1.2
        ..color = sel ? Colors.white : pal.line2,
    );
    tp.paint(canvas, Offset(body.left + (body.width - tp.width) / 2, body.top + (h - tp.height) / 2));
  }

  static void _user(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, 15, Paint()..color = userBlue.op(0.16));
    final ring = Path()..addOval(Rect.fromCircle(center: c, radius: 10.5));
    canvas.drawShadow(ring, Colors.black, 3, true);
    canvas.drawCircle(c, 10.5, Paint()..color = Colors.white);
    canvas.drawCircle(c, 7.8, Paint()..color = userBlue);
  }

  static void _dot(Canvas canvas, Size size, Color color) {
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, 8, Paint()..color = Colors.white);
    canvas.drawCircle(c, 5, Paint()..color = color);
  }

  static void _arrow(Canvas canvas, Size size, Color color) {
    final c = size.center(Offset.zero);
    final disc = Path()..addOval(Rect.fromCircle(center: c, radius: 21));
    canvas.drawShadow(disc, Colors.black, 4, true);
    canvas.drawCircle(c, 21, Paint()..color = Colors.white);
    canvas.drawCircle(c, 18, Paint()..color = userBlue);
    final arrow = Path()
      ..moveTo(c.dx, c.dy - 12)
      ..lineTo(c.dx + 9.5, c.dy + 10)
      ..lineTo(c.dx, c.dy + 4.5)
      ..lineTo(c.dx - 9.5, c.dy + 10)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Colors.white);
  }
}

/// Draws a marker. Used by the OpenStreetMap map.
class MarkerPainter extends CustomPainter {
  MarkerPainter(this.marker, this.pal);

  final MapMarker marker;
  final AppPalette pal;

  @override
  void paint(Canvas canvas, Size size) => MarkerArt.paint(canvas, size, marker, pal);

  @override
  bool shouldRepaint(MarkerPainter old) => old.marker.artKey(old.pal) != marker.artKey(pal);
}

/// A marker as a PNG, for Google Maps, which only takes pictures. [pixelRatio] is the screen's, so the marker is sharp.
Future<Uint8List> renderMarkerPng(MapMarker marker, AppPalette pal, double pixelRatio) async {
  final size = MarkerArt.sizeOf(marker);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(pixelRatio);
  MarkerArt.paint(canvas, size, marker, pal);
  final image = await recorder.endRecording().toImage(math.max(1, (size.width * pixelRatio).ceil()), math.max(1, (size.height * pixelRatio).ceil()));
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

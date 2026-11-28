import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/brand.dart';

/// What a mark draws. Each one is a small animated vector picture of the thing it stands for.
enum MarkKind { phone, shop, wallet, mail, card, bank, waves, coin, flask }

/// An animated tile for a payment provider or one of its parts: a gradient square with a drawn picture on it
/// (a phone sending a signal, a coin dropping into a wallet, a card catching the light, waves flowing and so on).
/// It stands still when the person has asked their device to reduce motion, and it stops ticking while its tab is hidden.
class ProviderMark extends StatefulWidget {
  const ProviderMark(this.kind, {super.key, required this.color, this.size = 44});

  final MarkKind kind;
  final Color color;
  final double size;

  @override
  State<ProviderMark> createState() => _ProviderMarkState();
}

class _ProviderMarkState extends State<ProviderMark> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still) return;
    _still = still;
    if (still) {
      _clock.stop();
      _clock.value = 0.3;
    } else {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(painter: _MarkPainter(widget.kind, widget.color, _clock)),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.kind, this.color, this.clock) : super(repaint: clock);

  final MarkKind kind;
  final Color color;
  final Animation<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final v = clock.value;
    final box = Offset.zero & Size(s, s);
    final tile = RRect.fromRectAndRadius(box, Radius.circular(s * 0.28));

    final hsl = HSLColor.fromColor(color);
    final deep = hsl.withLightness((hsl.lightness * 0.6).clamp(0.0, 1.0)).toColor();

    // The tile, and a soft band of light that slides across it.
    canvas.drawRRect(
      tile,
      Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: <Color>[color, deep]).createShader(box),
    );
    canvas.save();
    canvas.clipRRect(tile);
    final x = (v * 1.9 - 0.55) * s;
    canvas.drawPath(
      Path()
        ..moveTo(x, 0)
        ..lineTo(x + s * 0.2, 0)
        ..lineTo(x + s * 0.2 - s * 0.35, s)
        ..lineTo(x - s * 0.35, s)
        ..close(),
      Paint()..color = Colors.white.op(0.13),
    );

    final g = _Glyph(canvas, s, v, color, deep);
    switch (kind) {
      case MarkKind.phone:
        g.phone();
      case MarkKind.shop:
        g.shop();
      case MarkKind.wallet:
        g.wallet();
      case MarkKind.mail:
        g.mail();
      case MarkKind.card:
        g.card();
      case MarkKind.bank:
        g.bank();
      case MarkKind.waves:
        g.waves();
      case MarkKind.coin:
        g.coin();
      case MarkKind.flask:
        g.flask();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.kind != kind || old.color != color;
}

/// The pictures. Every coordinate is a fraction of the tile, so a mark looks the same at any size.
class _Glyph {
  _Glyph(this.c, this.s, this.v, this.tint, this.deep);

  final Canvas c;
  final double s;
  final double v;
  final Color tint;
  final Color deep;

  static const Color _gold = Color(0xFFFFD66B);
  static const Color _green = Color(0xFF2EC27E);

  Offset o(double x, double y) => Offset(x * s, y * s);
  Rect r(double l, double t, double rt, double b) => Rect.fromLTRB(l * s, t * s, rt * s, b * s);
  RRect rr(double l, double t, double rt, double b, double radius) => RRect.fromRectAndRadius(r(l, t, rt, b), Radius.circular(radius * s));

  Paint get white => Paint()..color = Colors.white.op(0.96);
  Paint line({Color? color, double width = 0.055}) => Paint()
    ..color = color ?? Colors.white
    ..style = PaintingStyle.stroke
    ..strokeWidth = width * s
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  double wave(double phase) => math.sin(2 * math.pi * phase);
  double phase(double offset) => (v + offset) % 1.0;

  /// A phone with a signal spreading over its screen.
  void phone() {
    c.drawRRect(rr(0.31, 0.15, 0.69, 0.85, 0.08), white);
    final screen = rr(0.35, 0.24, 0.65, 0.7, 0.04);
    c.drawRRect(screen, Paint()..color = deep.op(0.9));
    c.save();
    c.clipRRect(screen);
    for (var k = 0; k < 2; k++) {
      final p = phase(k * 0.5);
      c.drawCircle(o(0.5, 0.47), s * (0.04 + 0.2 * p), line(color: Colors.white.op((1 - p) * 0.9), width: 0.03));
    }
    c.drawCircle(o(0.5, 0.47), s * (0.035 + 0.008 * wave(v)), Paint()..color = Colors.white);
    c.restore();
    c.drawRRect(rr(0.45, 0.76, 0.55, 0.785, 0.012), Paint()..color = deep.op(0.5));
  }

  /// A small shop whose awning bobs and whose sign twinkles.
  void shop() {
    c.drawRRect(rr(0.25, 0.46, 0.75, 0.8, 0.03), white);
    c.drawRRect(rr(0.44, 0.58, 0.56, 0.8, 0.02), Paint()..color = deep.op(0.85));
    c.drawRRect(rr(0.31, 0.56, 0.4, 0.66, 0.015), Paint()..color = deep.op(0.35));
    c.drawRRect(rr(0.6, 0.56, 0.69, 0.66, 0.015), Paint()..color = deep.op(0.35));
    final dy = -0.012 * wave(v);
    c.save();
    c.translate(0, dy * s);
    final awning = Path()
      ..moveTo(0.2 * s, 0.46 * s)
      ..lineTo(0.28 * s, 0.26 * s)
      ..lineTo(0.72 * s, 0.26 * s)
      ..lineTo(0.8 * s, 0.46 * s)
      ..close();
    c.drawPath(awning, white);
    for (var i = 0; i < 4; i++) {
      final left = 0.2 + i * 0.15;
      c.drawArc(r(left, 0.4, left + 0.15, 0.52), 0, math.pi, true, Paint()..color = i.isEven ? Colors.white : Colors.white.op(0.78));
    }
    for (var i = 0; i < 3; i++) {
      c.drawLine(o(0.3 + i * 0.15, 0.28), o(0.27 + i * 0.15, 0.45), line(color: deep.op(0.28), width: 0.03));
    }
    c.restore();
    final p = phase(0);
    final a = math.sin(math.pi * p);
    _sparkle(o(0.8, 0.2), 0.07 * (0.4 + a), Colors.white.op(0.4 + 0.6 * a));
  }

  void _sparkle(Offset at, double radius, Color color) {
    final len = radius * s;
    final path = Path()
      ..moveTo(at.dx, at.dy - len)
      ..quadraticBezierTo(at.dx, at.dy, at.dx + len, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + len)
      ..quadraticBezierTo(at.dx, at.dy, at.dx - len, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - len)
      ..close();
    c.drawPath(path, Paint()..color = color);
  }

  /// A wallet with a coin dropping into it.
  void wallet() {
    final q = (phase(0) / 0.7).clamp(0.0, 1.0);
    final eased = q * q;
    final coinY = 0.02 + 0.4 * eased;
    c.drawCircle(o(0.45, coinY), s * 0.075, Paint()..color = _gold);
    c.drawCircle(o(0.45, coinY), s * 0.045, line(color: Colors.white.op(0.7), width: 0.02));
    c.drawRRect(rr(0.2, 0.34, 0.8, 0.77, 0.07), white);
    c.drawRRect(rr(0.2, 0.34, 0.8, 0.42, 0.04), Paint()..color = deep.op(0.18));
    c.drawRRect(rr(0.58, 0.5, 0.82, 0.64, 0.04), Paint()..color = deep.op(0.9));
    c.drawCircle(o(0.65, 0.57), s * (0.026 + 0.004 * wave(v)), Paint()..color = Colors.white);
  }

  /// An envelope whose flap breathes and a tick that pops in.
  void mail() {
    c.drawRRect(rr(0.2, 0.3, 0.8, 0.7, 0.05), white);
    final depth = 0.52 + 0.035 * wave(v);
    final flap = Path()
      ..moveTo(0.22 * s, 0.34 * s)
      ..lineTo(0.5 * s, depth * s)
      ..lineTo(0.78 * s, 0.34 * s);
    c.drawPath(flap, line(color: deep.op(0.75), width: 0.04));
    final pop = 0.88 + 0.12 * wave(v + 0.25);
    c.save();
    c.translate(0.72 * s, 0.68 * s);
    c.scale(pop);
    c.drawCircle(Offset.zero, s * 0.12, Paint()..color = Colors.white);
    c.drawCircle(Offset.zero, s * 0.095, Paint()..color = _green);
    c.drawPath(
      Path()
        ..moveTo(-0.045 * s, 0.0)
        ..lineTo(-0.01 * s, 0.035 * s)
        ..lineTo(0.05 * s, -0.035 * s),
      line(width: 0.03),
    );
    c.restore();
  }

  /// A bank card catching the light.
  void card() {
    final body = rr(0.15, 0.27, 0.85, 0.73, 0.07);
    c.drawRRect(body, white);
    c.save();
    c.clipRRect(body);
    c.drawRect(r(0.15, 0.36, 0.85, 0.45), Paint()..color = deep.op(0.85));
    c.drawRRect(rr(0.22, 0.52, 0.37, 0.64, 0.025), Paint()..color = _gold);
    c.drawLine(o(0.5, 0.6), o(0.78, 0.6), line(color: deep.op(0.35), width: 0.035));
    c.drawLine(o(0.5, 0.66), o(0.68, 0.66), line(color: deep.op(0.2), width: 0.03));
    final x = (v * 1.8 - 0.4) * s;
    c.drawPath(
      Path()
        ..moveTo(x, 0.2 * s)
        ..lineTo(x + 0.14 * s, 0.2 * s)
        ..lineTo(x + 0.14 * s - 0.2 * s, 0.8 * s)
        ..lineTo(x - 0.2 * s, 0.8 * s)
        ..close(),
      Paint()..color = tint.op(0.28),
    );
    c.restore();
  }

  /// A bank front whose columns light up one after another.
  void bank() {
    c.drawPath(
      Path()
        ..moveTo(0.5 * s, 0.17 * s)
        ..lineTo(0.82 * s, 0.37 * s)
        ..lineTo(0.18 * s, 0.37 * s)
        ..close(),
      white,
    );
    c.drawCircle(o(0.5, 0.31), s * (0.032 + 0.006 * wave(v)), Paint()..color = deep.op(0.85));
    for (var i = 0; i < 4; i++) {
      final glow = math.max(0.0, wave(v - i * 0.12));
      c.drawRRect(
        rr(0.255 + i * 0.145, 0.42, 0.325 + i * 0.145, 0.67, 0.015),
        Paint()..color = Colors.white.op(0.62 + 0.38 * glow),
      );
    }
    c.drawRRect(rr(0.18, 0.7, 0.82, 0.77, 0.02), white);
  }

  /// Three lines of water flowing.
  void waves() {
    for (var i = 0; i < 3; i++) {
      final y = 0.36 + i * 0.14;
      final path = Path();
      const steps = 28;
      for (var k = 0; k <= steps; k++) {
        final t = k / steps;
        final px = (0.17 + 0.66 * t) * s;
        final py = (y + 0.055 * math.sin(2 * math.pi * (t * 1.3 + v + i * 0.18))) * s;
        if (k == 0) {
          path.moveTo(px, py);
        } else {
          path.lineTo(px, py);
        }
      }
      c.drawPath(path, line(color: Colors.white.op(1 - i * 0.22), width: 0.06));
    }
  }

  /// A coin that turns on its edge.
  void coin() {
    final turn = math.cos(2 * math.pi * v).abs().clamp(0.14, 1.0);
    final rx = 0.27 * turn;
    c.drawOval(Rect.fromCenter(center: o(0.5, 0.5), width: rx * 2 * s, height: 0.54 * s), Paint()..color = Colors.white.op(0.96));
    if (turn > 0.35) {
      c.drawOval(
        Rect.fromCenter(center: o(0.5, 0.5), width: rx * 2 * 0.72 * s, height: 0.54 * 0.72 * s),
        line(color: deep.op(0.75), width: 0.03),
      );
      c.drawLine(o(0.5, 0.39), o(0.5, 0.61), line(color: deep.op(0.85), width: 0.045));
      c.drawLine(o(0.5 - 0.06 * turn, 0.46), o(0.5 + 0.06 * turn, 0.46), line(color: deep.op(0.85), width: 0.035));
    }
    final a = math.max(0.0, wave(v + 0.1));
    _sparkle(o(0.78, 0.24), 0.06 * (0.3 + a), Colors.white.op(0.3 + 0.7 * a));
  }

  /// A flask with its liquid sloshing and bubbles rising, for the sandbox.
  void flask() {
    final glass = Path()
      ..moveTo(0.42 * s, 0.18 * s)
      ..lineTo(0.58 * s, 0.18 * s)
      ..lineTo(0.58 * s, 0.4 * s)
      ..lineTo(0.77 * s, 0.74 * s)
      ..quadraticBezierTo(0.8 * s, 0.8 * s, 0.73 * s, 0.8 * s)
      ..lineTo(0.27 * s, 0.8 * s)
      ..quadraticBezierTo(0.2 * s, 0.8 * s, 0.23 * s, 0.74 * s)
      ..lineTo(0.42 * s, 0.4 * s)
      ..close();
    c.drawPath(glass, white);
    c.save();
    c.clipPath(glass);
    final top = 0.58;
    final liquid = Path()..moveTo(0.1 * s, 0.9 * s);
    const steps = 16;
    for (var k = 0; k <= steps; k++) {
      final t = k / steps;
      liquid.lineTo((0.1 + 0.8 * t) * s, (top + 0.025 * math.sin(2 * math.pi * (t * 1.2 + v))) * s);
    }
    liquid
      ..lineTo(0.9 * s, 0.9 * s)
      ..close();
    c.drawPath(liquid, Paint()..color = deep.op(0.62));
    for (var k = 0; k < 3; k++) {
      final p = phase(k / 3);
      final bx = 0.4 + k * 0.1 + 0.02 * math.sin(2 * math.pi * (p + k));
      c.drawCircle(o(bx, 0.75 - 0.33 * p), s * (0.022 + 0.01 * (k % 2)), Paint()..color = Colors.white.op((1 - p) * 0.95));
    }
    c.restore();
    c.drawLine(o(0.39, 0.18), o(0.61, 0.18), line(color: Colors.white, width: 0.05));
  }
}

/// Which official logo files are in assets/logos. Read once, then answered at once.
class LogoShelf {
  static Set<String>? _ready;
  static Future<Set<String>>? _loading;

  static String pathOf(String name) => 'assets/logos/$name.svg';

  /// Null until the list has been read.
  static bool? hasNow(String name) => _ready?.contains(pathOf(name));

  static Future<bool> has(String name) async {
    _loading ??= _read();
    return (await _loading!).contains(pathOf(name));
  }

  static Future<Set<String>> _read() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _ready = manifest.listAssets().toSet();
    } catch (_) {
      _ready = <String>{};
    }
    return _ready!;
  }
}

/// A provider's official logo when its file is in assets/logos, on a white tile with a soft moving shine. When there
/// is no name, or no file, it shows the drawn [ProviderMark] instead, so a missing file never leaves a hole.
class ProviderLogo extends StatelessWidget {
  const ProviderLogo(this.name, {super.key, required this.mark, required this.color, this.size = 44});

  final String? name;
  final MarkKind mark;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final file = name;
    if (file == null || file.isEmpty) return ProviderMark(mark, color: color, size: size);
    return FutureBuilder<bool>(
      future: LogoShelf.has(file),
      initialData: LogoShelf.hasNow(file),
      builder: (context, snap) {
        if (snap.data == true) return _LogoTile(path: LogoShelf.pathOf(file), color: color, size: size);
        return ProviderMark(mark, color: color, size: size);
      },
    );
  }
}

class _LogoTile extends StatefulWidget {
  const _LogoTile({required this.path, required this.color, required this.size});

  final String path;
  final Color color;
  final double size;

  @override
  State<_LogoTile> createState() => _LogoTileState();
}

class _LogoTileState extends State<_LogoTile> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still == _still) return;
    _still = still;
    if (still) {
      _clock.stop();
      _clock.value = 0;
    } else {
      _clock.repeat();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final radius = BorderRadius.circular(s * 0.28);
    return RepaintBoundary(
      child: Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: radius,
          border: Border.all(color: widget.color.op(0.25)),
          boxShadow: <BoxShadow>[BoxShadow(color: widget.color.op(0.18), blurRadius: s * 0.22, offset: Offset(0, s * 0.06))],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.all(s * 0.16),
                child: AnimatedBuilder(
                  animation: _clock,
                  builder: (context, child) => Transform.scale(scale: 1 + 0.025 * math.sin(2 * math.pi * _clock.value), child: child),
                  child: SvgPicture.asset(widget.path, fit: BoxFit.contain),
                ),
              ),
              IgnorePointer(child: CustomPaint(painter: _ShinePainter(_clock, widget.color))),
            ],
          ),
        ),
      ),
    );
  }
}

/// A band of light that crosses the tile during the first part of each cycle and then rests.
class _ShinePainter extends CustomPainter {
  _ShinePainter(this.clock, this.color) : super(repaint: clock);

  final Animation<double> clock;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final run = (clock.value / 0.45).clamp(0.0, 1.0);
    if (run <= 0 || run >= 1) return;
    final s = size.shortestSide;
    final x = (run * 1.8 - 0.5) * s;
    canvas.drawPath(
      Path()
        ..moveTo(x, 0)
        ..lineTo(x + s * 0.22, 0)
        ..lineTo(x + s * 0.22 - s * 0.35, s)
        ..lineTo(x - s * 0.35, s)
        ..close(),
      Paint()..color = color.op(0.16),
    );
  }

  @override
  bool shouldRepaint(covariant _ShinePainter old) => old.color != color;
}

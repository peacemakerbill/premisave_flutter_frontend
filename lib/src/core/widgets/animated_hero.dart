import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/brand.dart';
import '../theme/palette.dart';
import '../theme/pattern_painter.dart';

/// A feature card (such as a wallet balance) on a living background: the colour slowly shifts direction, soft glows drift
/// across it and a texture glides behind the content. The content sits on top, unchanged. When the device asks to
/// reduce motion the same background is drawn still.
class AnimatedHeroCard extends StatefulWidget {
  const AnimatedHeroCard({
    super.key,
    required this.child,
    this.color,
    this.radius = 22,
    this.padding = EdgeInsets.zero,
    this.pattern = PatternKind.waves,
  });

  final Widget child;

  /// The main colour. Defaults to the theme's hero colour.
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry padding;
  final PatternKind pattern;

  @override
  State<AnimatedHeroCard> createState() => _AnimatedHeroCardState();
}

class _AnimatedHeroCardState extends State<AnimatedHeroCard> with SingleTickerProviderStateMixin {
  AnimationController? _clock;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wants = !MediaQuery.of(context).disableAnimations;
    if (wants && _clock == null) {
      // The value counts up three units a second over a long loop, so the wrap is rare and unnoticeable.
      _clock = AnimationController(vsync: this, duration: const Duration(seconds: 1200), upperBound: 3600)..repeat();
    } else if (!wants && _clock != null) {
      _clock!.dispose();
      _clock = null;
    }
  }

  @override
  void dispose() {
    _clock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.color ?? context.pal.hero;
    final shape = BorderRadius.circular(widget.radius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: <BoxShadow>[BoxShadow(color: base.op(0.28), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _GlowPainter(base, _clock),
                  foregroundPainter: PatternPainter(
                    kind: widget.pattern,
                    color: Colors.white.op(0.11),
                    color2: Colors.white.op(0.06),
                    drift: _clock,
                  ),
                ),
              ),
            ),
            Padding(padding: widget.padding, child: widget.child),
          ],
        ),
      ),
    );
  }
}

/// The colour of the card: a gradient whose direction turns slowly, with three soft glows drifting over it.
class _GlowPainter extends CustomPainter {
  _GlowPainter(this.base, this.clock) : super(repaint: clock);

  final Color base;
  final Animation<double>? clock;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final seconds = clock?.value ?? 0;
    // One full turn about every minute at the clock's pace.
    final a = seconds * 2 * math.pi / 60;

    final light = Color.lerp(base, Colors.white, 0.2) ?? base;
    final dark = Color.lerp(base, Colors.black, 0.42) ?? base;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-math.cos(a), -math.sin(a)),
          end: Alignment(math.cos(a), math.sin(a)),
          colors: <Color>[light, base, dark],
          stops: const <double>[0, 0.5, 1],
        ).createShader(rect),
    );

    for (var i = 0; i < 3; i++) {
      final centre = Offset(
        size.width * (0.5 + 0.5 * math.cos(a * (1 + i * 0.6) + i * 2.1)),
        size.height * (0.5 + 0.55 * math.sin(a * (0.8 + i * 0.5) + i * 1.3)),
      );
      final radius = size.shortestSide * (0.75 + 0.25 * i);
      canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[Colors.white.op(0.17 - i * 0.04), Colors.white.op(0)],
          ).createShader(Rect.fromCircle(center: centre, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.base != base || old.clock != clock;
}

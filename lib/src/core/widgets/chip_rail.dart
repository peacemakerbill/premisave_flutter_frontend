import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/brand.dart';

/// Lets a mouse, a trackpad or a stylus drag scrollable lists sideways and up and down, as a finger does. Flutter keeps
/// mouse dragging off on desktop and web by default, which leaves rows of chips and tabs with hidden items that nobody
/// can reach. Set once as the app's scroll behaviour.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => <PointerDeviceKind>{
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.invertedStylus,
      };
}

/// A single row of chips (or other small items) that scrolls sideways. Everything in it can be reached whatever the
/// device: drag or swipe, a trackpad or shift plus the wheel, and two arrow buttons that appear on the side where more
/// items are hidden and scroll by a screenful.
class ChipRail extends StatefulWidget {
  const ChipRail({super.key, required this.children, this.height = 44, this.gap = 8});

  final List<Widget> children;
  final double height;
  final double gap;

  @override
  State<ChipRail> createState() => _ChipRailState();
}

class _ChipRailState extends State<ChipRail> {
  final ScrollController _controller = ScrollController();
  bool _canGoLeft = false;
  bool _canGoRight = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void dispose() {
    _controller.removeListener(_update);
    _controller.dispose();
    super.dispose();
  }

  void _update() {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    final left = position.pixels > 2;
    final right = position.pixels < position.maxScrollExtent - 2;
    if (left != _canGoLeft || right != _canGoRight) {
      setState(() {
        _canGoLeft = left;
        _canGoRight = right;
      });
    }
  }

  void _scrollBy(double direction) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final step = (position.viewportDimension * 0.7).clamp(120.0, 600.0);
    final target = (position.pixels + direction * step).clamp(0.0, position.maxScrollExtent);
    _controller.animateTo(target, duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: <Widget>[
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              // The row grew or shrank (the categories arrived, the window was resized): look again after this frame.
              WidgetsBinding.instance.addPostFrameCallback((_) => _update());
              return false;
            },
            child: ListView.separated(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              itemCount: widget.children.length,
              separatorBuilder: (_, __) => SizedBox(width: widget.gap),
              itemBuilder: (_, i) => Center(child: widget.children[i]),
            ),
          ),
          if (_canGoLeft) Positioned(left: 0, top: 0, bottom: 0, child: _Arrow(icon: Icons.chevron_left_rounded, label: 'Scroll left', onTap: () => _scrollBy(-1))),
          if (_canGoRight) Positioned(right: 0, top: 0, bottom: 0, child: _Arrow(icon: Icons.chevron_right_rounded, label: 'Scroll right', onTap: () => _scrollBy(1))),
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Tooltip(
        message: label,
        child: Material(
          color: context.surfaceColor,
          elevation: 2,
          shape: CircleBorder(side: BorderSide(color: context.borderColor)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 34, height: 34, child: Icon(icon, size: 22, color: context.mutedColor)),
          ),
        ),
      ),
    );
  }
}

/// Wraps any sideways scrolling list so it can be reached on every device: the list still drags and swipes, and two
/// arrow buttons appear on the side where more is hidden and move it by most of a screen. Nothing about the list
/// changes, so a row built with a ListView or a SingleChildScrollView only needs this around it.
class ScrollRail extends StatefulWidget {
  const ScrollRail({super.key, required this.child});

  final Widget child;

  @override
  State<ScrollRail> createState() => _ScrollRailState();
}

class _ScrollRailState extends State<ScrollRail> {
  ScrollPosition? _position;
  bool _canGoLeft = false;
  bool _canGoRight = false;

  void _look(ScrollMetrics metrics, BuildContext? scrollContext) {
    if (metrics.axis != Axis.horizontal) return;
    if (scrollContext != null) _position = Scrollable.maybeOf(scrollContext)?.position;
    final left = metrics.pixels > 2;
    final right = metrics.pixels < metrics.maxScrollExtent - 2;
    if (left == _canGoLeft && right == _canGoRight) return;
    // These arrive while the list is laid out, so the arrows change after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _canGoLeft = left;
        _canGoRight = right;
      });
    });
  }

  void _scrollBy(double direction) {
    final position = _position;
    if (position == null || !position.hasPixels) return;
    final step = (position.viewportDimension * 0.7).clamp(120.0, 600.0);
    final target = (position.pixels + direction * step).clamp(0.0, position.maxScrollExtent);
    position.animateTo(target, duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) {
            _look(n.metrics, n.context);
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth == 0) _look(n.metrics, n.context);
              return false;
            },
            child: widget.child,
          ),
        ),
        if (_canGoLeft)
          Positioned(left: 0, top: 0, bottom: 0, child: _Arrow(icon: Icons.chevron_left_rounded, label: 'Scroll left', onTap: () => _scrollBy(-1))),
        if (_canGoRight)
          Positioned(right: 0, top: 0, bottom: 0, child: _Arrow(icon: Icons.chevron_right_rounded, label: 'Scroll right', onTap: () => _scrollBy(1))),
      ],
    );
  }
}

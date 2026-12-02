import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';

/// One stage of the work, as a card that opens the jobs in that stage. The number is large and takes the stage's colour
/// when there is something to do, a stage with nothing in it fades back, and the card lifts and shows its arrow when the
/// pointer is over it, so it reads as a button on a computer and on a phone alike.
class JobStageCard extends StatefulWidget {
  const JobStageCard({
    super.key,
    required this.label,
    required this.count,
    required this.icon,
    required this.tint,
    required this.onTap,
    this.caption,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color tint;
  final String? caption;
  final VoidCallback onTap;

  @override
  State<JobStageCard> createState() => _JobStageCardState();
}

class _JobStageCardState extends State<JobStageCard> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.count > 0;
    final tint = widget.tint;
    final radius = BorderRadius.circular(context.radius(16));
    final surface = context.surfaceColor;
    return Semantics(
      button: true,
      label: '${widget.label}, ${widget.count}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _over = true),
        onExit: (_) => setState(() => _over = false),
        child: AnimatedScale(
          scale: _over ? 1.02 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: <Color>[active ? tint.op(0.11) : context.pal.field, surface],
                stops: const <double>[0, 0.7],
              ),
              border: Border.all(color: _over ? tint.op(0.7) : (active ? tint.op(0.3) : context.borderColor), width: _over ? 1.4 : 1),
              boxShadow: <BoxShadow>[
                if (_over) BoxShadow(color: tint.op(0.2), blurRadius: 18, offset: const Offset(0, 8)),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                onTap: widget.onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 132),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(color: tint.op(active ? 0.16 : 0.09), borderRadius: BorderRadius.circular(11)),
                              child: Icon(widget.icon, size: 19, color: active ? tint : context.mutedColor),
                            ),
                            const Spacer(),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(color: _over ? tint : Colors.transparent, shape: BoxShape.circle),
                              child: Icon(Icons.arrow_outward_rounded, size: 15, color: _over ? Colors.white : context.mutedColor),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${widget.count}',
                          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1, color: active ? tint : context.mutedColor),
                        ),
                        const SizedBox(height: 6),
                        Text(widget.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.2)),
                        const SizedBox(height: 2),
                        Text(
                          widget.caption ?? (active ? 'Tap to open' : 'Nothing here'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: context.mutedColor),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

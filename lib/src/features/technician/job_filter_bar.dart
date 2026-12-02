import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';

/// One choice of the jobs filter: what it is called, how many jobs it holds and how it looks.
class JobFilterOption {
  const JobFilterOption(this.id, this.label, this.count);

  final String id;
  final String label;
  final int count;
}

/// The icon and colour of a stage, the same ones the dashboard cards use, so a card and its filter look alike.
(IconData, Color?) jobFilterLook(String id) {
  switch (id) {
    case 'needs':
      return (Icons.notifications_active_outlined, const Color(0xFFC2410C));
    case 'open':
      return (Icons.lock_open_rounded, null);
    case 'requested':
      return (Icons.mark_email_unread_outlined, const Color(0xFF2B6CB0));
    case 'negotiating':
      return (Icons.forum_outlined, const Color(0xFF6B5BD2));
    case 'agreed':
      return (Icons.handshake_outlined, const Color(0xFF0F8B8D));
    case 'progress':
      return (Icons.build_rounded, const Color(0xFFD9822B));
    case 'payment':
      return (Icons.hourglass_top_rounded, const Color(0xFFC2410C));
    case 'done':
      return (Icons.verified_rounded, const Color(0xFF2F855A));
    case 'closed':
      return (Icons.inventory_2_outlined, null);
    default:
      return (Icons.apps_rounded, null);
  }
}

/// The filter row of a list of jobs. Each stage is a pill with its icon, its name and a count; the chosen one fills with
/// the stage's colour. The row scrolls sideways (drag, swipe or the arrows that appear on its edges) and moves the chosen
/// pill into view, so a stage far to the right is never hidden when a dashboard card opens it.
class JobFilterBar extends StatefulWidget {
  const JobFilterBar({super.key, required this.options, required this.selected, required this.onChanged});

  final List<JobFilterOption> options;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  State<JobFilterBar> createState() => _JobFilterBarState();
}

class _JobFilterBarState extends State<JobFilterBar> {
  final Map<String, GlobalKey> _keys = <String, GlobalKey>{};

  GlobalKey _keyFor(String id) => _keys.putIfAbsent(id, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(covariant JobFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _reveal(animate: true);
  }

  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[widget.selected]?.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: animate ? const Duration(milliseconds: 260) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: ScrollRail(
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: widget.options.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final o = widget.options[i];
            return _Pill(
              key: _keyFor(o.id),
              option: o,
              selected: widget.selected == o.id,
              onTap: () => widget.onChanged(o.id),
            );
          },
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.option, required this.selected, required this.onTap});

  final JobFilterOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = jobFilterLook(option.id);
    final tint = look.$2 ?? context.pal.accent;
    final showCount = option.id != 'all';
    final empty = option.count == 0;
    final fg = selected ? Colors.white : (empty ? context.mutedColor : context.inkColor);
    return Material(
      color: selected ? tint : context.surfaceColor,
      shape: StadiumBorder(side: BorderSide(color: selected ? tint : context.borderColor)),
      elevation: selected ? 1.5 : 0,
      shadowColor: tint.op(0.5),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(look.$1, size: 17, color: selected ? Colors.white : (empty ? context.mutedColor : tint)),
              const SizedBox(width: 7),
              Text(option.label, style: TextStyle(fontWeight: selected ? FontWeight.w800 : FontWeight.w600, fontSize: 13.5, color: fg)),
              if (showCount) ...<Widget>[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.op(0.25) : (empty ? context.borderColor.op(0.5) : tint.op(0.14)),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${option.count}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: selected ? Colors.white : (empty ? context.mutedColor : tint)),
                  ),
                ),
              ] else
                const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

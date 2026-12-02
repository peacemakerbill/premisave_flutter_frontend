import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/technician_models.dart';
import '../../state/technician_providers.dart';
import '../places/device_position.dart';
import 'technician_widgets.dart';

/// The two switches that decide whether customers can find a technician: whether they want work, and where they are now.
/// This is how the platform knows who is near, who is available and who is ready.
class AvailabilityCard extends ConsumerStatefulWidget {
  const AvailabilityCard({super.key});

  @override
  ConsumerState<AvailabilityCard> createState() => _AvailabilityCardState();
}

class _AvailabilityCardState extends ConsumerState<AvailabilityCard> {
  bool _busy = false;

  static const _options = <(String, String, String, IconData)>[
    ('AVAILABLE', 'Available', 'Ready to take new jobs', Icons.bolt_rounded),
    ('BUSY', 'Busy', 'Working, can take a job later', Icons.hourglass_bottom_rounded),
    ('OFFLINE', 'Offline', 'Not taking jobs', Icons.nights_stay_outlined),
  ];

  Future<void> _guard(Future<Object?> Function() call) async {
    setState(() => _busy = true);
    try {
      await call();
      ref.invalidate(myTechnicianProvider);
      ref.invalidate(technicianDashboardProvider);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _set(String status, String? note) => _guard(() => ref.read(technicianRepositoryProvider).setAvailability(status, note: note));

  Future<void> _note(MyTechnician me) async {
    final text = await promptDialog(
      context,
      title: 'Add a note',
      label: 'For example Back on Monday, or Evenings only',
      initial: me.profile.availabilityNote,
      multiline: false,
    );
    if (text == null) return;
    await _set(me.profile.availability, text);
  }

  Future<void> _share(bool on) => _guard(() async {
        final repo = ref.read(technicianRepositoryProvider);
        if (!on) return repo.stopSharingLocation();
        final p = await readDevicePosition();
        return repo.shareLocation(p.latitude, p.longitude);
      });

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(myTechnicianProvider);
    return PCard(
      child: AsyncBody<MyTechnician>(
        value: me,
        onRetry: () => ref.invalidate(myTechnicianProvider),
        loading: const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
        builder: (m) {
          final current = m.profile.availability;
          final option = _options.firstWhere((o) => o.$1 == current, orElse: () => _options.last);
          final tone = availabilityColor(context, option.$1);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: tone.op(0.14), borderRadius: BorderRadius.circular(12)),
                    child: Icon(option.$4, size: 20, color: tone),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('Your status', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 1.2)),
                        const SizedBox(height: 2),
                        Text(
                          '${option.$2}. ${option.$3}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, height: 1.3, color: context.mutedColor),
                        ),
                      ],
                    ),
                  ),
                  if (_busy) const Padding(padding: EdgeInsets.only(left: 8), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))),
                ],
              ),
              const SizedBox(height: 16),
              _StatusSelector(
                options: _options,
                current: current,
                enabled: !_busy,
                onPick: (value) => _set(value, m.profile.availabilityNote),
              ),
              const SizedBox(height: 12),
              _NoteRow(note: m.profile.availabilityNote, enabled: !_busy, onTap: () => _note(m)),
              const SizedBox(height: 10),
              _ShareRow(
                on: m.sharingLocation,
                enabled: !_busy,
                subtitle: m.sharingLocation
                    ? 'Customers see how close you are. Shared ${timeAgo(m.lastLocationAt)}. It switches off by itself after 3 hours.'
                    : 'Without this, customers use your base address to see how far you are.',
                onChanged: _share,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// One rounded track holding the three choices. The chosen one is lifted and tinted in its own colour, so the state reads
/// at a glance, and the labels shrink instead of wrapping when the screen is narrow.
class _StatusSelector extends StatelessWidget {
  const _StatusSelector({required this.options, required this.current, required this.enabled, required this.onPick});

  final List<(String, String, String, IconData)> options;
  final String current;
  final bool enabled;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.pal.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.borderColor.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: <Widget>[
          for (final o in options)
            Expanded(
              child: _StatusSegment(
                label: o.$2,
                icon: o.$4,
                selected: current == o.$1,
                tone: availabilityColor(context, o.$1),
                onTap: !enabled || current == o.$1 ? null : () => onPick(o.$1),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusSegment extends StatelessWidget {
  const _StatusSegment({required this.label, required this.icon, required this.selected, required this.tone, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final Color tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? tone : context.mutedColor;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: selected ? context.surfaceColor : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? tone.op(0.55) : Colors.transparent, width: 1.4),
          boxShadow: selected ? <BoxShadow>[BoxShadow(color: tone.op(0.18), blurRadius: 10, offset: const Offset(0, 3))] : const <BoxShadow>[],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(icon, size: 18, color: fg),
                      const SizedBox(width: 6),
                      Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w800 : FontWeight.w600, fontSize: 13.5, color: selected ? context.pal.ink : fg)),
                    ],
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

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note, required this.enabled, required this.onTap});

  final String? note;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final has = note != null && note!.trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Row(
            children: <Widget>[
              Icon(Icons.sticky_note_2_outlined, size: 18, color: context.mutedColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  has ? note! : 'Add a note for customers',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, height: 1.3, color: has ? context.pal.ink : context.mutedColor),
                ),
              ),
              const SizedBox(width: 8),
              Text(has ? 'Change' : 'Add', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.pal.accent)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({required this.on, required this.enabled, required this.subtitle, required this.onChanged});

  final bool on;
  final bool enabled;
  final String subtitle;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final tone = on ? pal.good : context.mutedColor;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
      decoration: BoxDecoration(
        color: on ? pal.good.op(0.08) : pal.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: on ? pal.good.op(0.4) : context.borderColor.withValues(alpha: 0.7)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: tone.op(0.14), shape: BoxShape.circle),
            child: Icon(on ? Icons.my_location_rounded : Icons.location_searching_rounded, size: 20, color: tone),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Share where I am now', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.2)),
                const SizedBox(height: 3),
                Text(subtitle, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
              ],
            ),
          ),
          Switch.adaptive(value: on, onChanged: enabled ? onChanged : null),
        ],
      ),
    );
  }
}

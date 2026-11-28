import 'package:flutter/material.dart';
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
    final pal = context.pal;
    return PCard(
      child: AsyncBody<MyTechnician>(
        value: me,
        onRetry: () => ref.invalidate(myTechnicianProvider),
        loading: const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
        builder: (m) {
          final current = m.profile.availability;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(child: Text('Your status', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                  if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
                ],
              ),
              const SizedBox(height: 4),
              Text('Customers see who is ready and nearest first.', style: TextStyle(fontSize: 13, color: context.mutedColor)),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  for (final o in _options)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: _busy || current == o.$1 ? null : () => _set(o.$1, m.profile.availabilityNote),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                            decoration: BoxDecoration(
                              color: current == o.$1 ? availabilityColor(context, o.$1).op(0.14) : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: current == o.$1 ? availabilityColor(context, o.$1) : context.borderColor, width: current == o.$1 ? 1.6 : 1),
                            ),
                            child: Column(
                              children: <Widget>[
                                Icon(o.$4, color: current == o.$1 ? availabilityColor(context, o.$1) : context.mutedColor),
                                const SizedBox(height: 4),
                                Text(o.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(_options.firstWhere((o) => o.$1 == current, orElse: () => _options.last).$3, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              Row(
                children: <Widget>[
                  Expanded(child: Text(m.profile.availabilityNote == null ? 'No note' : 'Note: ${m.profile.availabilityNote}', style: TextStyle(fontSize: 13, color: context.mutedColor), overflow: TextOverflow.ellipsis)),
                  TextButton(onPressed: _busy ? null : () => _note(m), child: Text(m.profile.availabilityNote == null ? 'Add note' : 'Change')),
                ],
              ),
              const Divider(height: 22),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: m.sharingLocation,
                onChanged: _busy ? null : _share,
                title: const Text('Share where I am now', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(
                  m.sharingLocation
                      ? 'Customers see how close you are. Shared ${timeAgo(m.lastLocationAt)}. It switches off by itself after 3 hours.'
                      : 'Without this, customers use your base address to see how far you are.',
                  style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor),
                ),
                secondary: Icon(m.sharingLocation ? Icons.my_location_rounded : Icons.location_searching_rounded, color: m.sharingLocation ? pal.good : context.mutedColor),
              ),
            ],
          );
        },
      ),
    );
  }
}

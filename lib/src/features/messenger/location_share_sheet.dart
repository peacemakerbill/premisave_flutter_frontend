import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/messenger_models.dart';
import '../../data/models/place.dart';
import '../../state/messenger_providers.dart';
import '../../state/providers.dart';
import '../places/device_position.dart';
import '../places/map_picker_screen.dart';
import 'location_widgets.dart';

/// What the person chose to send: a point, and for a live location how many minutes it lasts.
class LocationChoice {
  const LocationChoice({required this.latitude, required this.longitude, this.accuracy, this.label, this.address, this.liveMinutes});

  final double latitude;
  final double longitude;
  final double? accuracy;

  /// The name of a place picked on the map, if it has one.
  final String? label;
  final String? address;

  /// Null for a pin that stays. A number of minutes for a live location.
  final int? liveMinutes;

  bool get live => (liveMinutes ?? 0) > 0;
}

/// "15 min", "1 hour", "1 h 30 min", "2 days": a length of time for a button.
String durationLabel(int minutes) {
  if (minutes >= 1440 && minutes % 1440 == 0) {
    final d = minutes ~/ 1440;
    return d == 1 ? '1 day' : '$d days';
  }
  if (minutes >= 60 && minutes % 60 == 0) {
    final h = minutes ~/ 60;
    return h == 1 ? '1 hour' : '$h hours';
  }
  if (minutes > 60) return '${minutes ~/ 60} h ${minutes % 60} min';
  return '$minutes min';
}

/// Opens the sheet for sharing a location: where you are now, a place picked on the map, or a live location for a time you
/// choose. Returns what to send, or null when the person backs out.
Future<LocationChoice?> showLocationShareSheet(BuildContext context) {
  return showCenteredSheet<LocationChoice>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _LocationShareSheet(),
  );
}

class _LocationShareSheet extends ConsumerStatefulWidget {
  const _LocationShareSheet();

  @override
  ConsumerState<_LocationShareSheet> createState() => _LocationShareSheetState();
}

class _LocationShareSheetState extends ConsumerState<_LocationShareSheet> {
  static const List<int> _presets = <int>[15, 60, 480];

  Position? _pos;
  String? _error;
  bool _locating = true;
  bool _busy = false;
  int? _minutes;

  @override
  void initState() {
    super.initState();
    unawaited(_locate());
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final p = await readDevicePosition();
      if (!mounted) return;
      setState(() {
        _pos = p;
        _locating = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.message : 'Your position could not be read.';
        _locating = false;
      });
    }
  }

  /// The address of a point, for the line under the map in the chat. Best effort: a slow or failed lookup sends the pin without one.
  Future<String?> _addressOf(double latitude, double longitude) async {
    try {
      final place = await ref.read(placeRepositoryProvider).reverse(latitude, longitude).timeout(const Duration(seconds: 4));
      return place.isBare ? null : place.summary;
    } catch (_) {
      return null;
    }
  }

  Future<void> _sendHere({int? liveMinutes}) async {
    final p = _pos;
    if (p == null || _busy) return;
    setState(() => _busy = true);
    final address = await _addressOf(p.latitude, p.longitude);
    if (!mounted) return;
    Navigator.of(context).pop(LocationChoice(latitude: p.latitude, longitude: p.longitude, accuracy: p.accuracy, address: address, liveMinutes: liveMinutes));
  }

  Future<void> _pick() async {
    final p = _pos;
    final place = await showMapPicker(context, title: 'Send a place', initial: p == null ? null : Place.point(p.latitude, p.longitude));
    if (place == null || !mounted) return;
    Navigator.of(context).pop(LocationChoice(
      latitude: place.latitude,
      longitude: place.longitude,
      label: place.isBare ? null : place.title,
      address: place.isBare ? null : place.subtitle,
    ));
  }

  Future<void> _askCustom(LiveLimits limits) async {
    final minutes = await showDialog<int>(context: context, builder: (_) => _CustomDurationDialog(limits: limits, start: _minutes));
    if (minutes != null && mounted) setState(() => _minutes = minutes);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final limits = ref.watch(liveLimitsProvider).valueOrNull ?? const LiveLimits();
    final presets = <int>[for (final m in _presets) if (m >= limits.minMinutes && m <= limits.maxMinutes) m];
    final chosen = _minutes ?? (presets.contains(60) ? 60 : (presets.isNotEmpty ? presets.first : limits.minMinutes));
    final custom = !presets.contains(chosen);
    final p = _pos;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('Share location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 150,
                child: p != null
                    ? LayoutBuilder(
                        builder: (context, box) => Center(
                          child: StaticMapThumb(latitude: p.latitude, longitude: p.longitude, accuracy: p.accuracy, live: true, width: box.maxWidth, height: 150),
                        ),
                      )
                    : ColoredBox(
                        color: pal.panel2,
                        child: Center(
                          child: _locating
                              ? Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                                  const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                                  const SizedBox(height: 10),
                                  Text('Finding where you are', style: TextStyle(color: context.mutedColor)),
                                ])
                              : Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 18),
                                  child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                                    Icon(Icons.location_off_outlined, color: context.mutedColor),
                                    const SizedBox(height: 6),
                                    Text(_error ?? 'Your position could not be read.', textAlign: TextAlign.center, style: TextStyle(color: context.mutedColor, fontSize: 13)),
                                    TextButton(onPressed: _locate, child: const Text('Try again')),
                                  ]),
                                ),
                        ),
                      ),
              ),
            ),
            if (p != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 2),
                child: Text(
                  p.accuracy > 0 ? 'Accurate to about ${p.accuracy.round()} m' : 'Your position',
                  style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                ),
              ),
            const SizedBox(height: 6),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: pal.accentSoft, child: Icon(Icons.my_location_rounded, color: pal.accent)),
              title: const Text('Send your current location', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('A pin that stays where you are right now'),
              enabled: p != null && !_busy,
              onTap: () => _sendHere(),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: pal.accentSoft, child: Icon(Icons.edit_location_alt_outlined, color: pal.accent)),
              title: const Text('Pick a place on the map', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Search, or move the pin to any place'),
              enabled: !_busy,
              onTap: _pick,
            ),
            const Divider(height: 22),
            Row(
              children: <Widget>[
                const PulseDot(color: kLiveBlue, size: 10),
                const SizedBox(width: 6),
                const Expanded(child: Text('Share live location', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800))),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'The people in this chat see you move on the map until the time you choose runs out. You can stop at any time.',
              style: TextStyle(fontSize: 13, color: context.mutedColor),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (final m in presets)
                  ChoiceChip(label: Text(durationLabel(m)), selected: chosen == m, onSelected: (_) => setState(() => _minutes = m)),
                ChoiceChip(
                  avatar: const Icon(Icons.timer_outlined, size: 16),
                  label: Text(custom ? 'Custom: ${durationLabel(chosen)}' : 'Custom'),
                  selected: custom,
                  onSelected: (_) => _askCustom(limits),
                ),
              ],
            ),
            const SizedBox(height: 12),
            PButton(
              label: 'Share live location for ${durationLabel(chosen)}',
              icon: Icons.sensors_rounded,
              expand: true,
              loading: _busy,
              onPressed: p == null ? null : () => _sendHere(liveMinutes: chosen),
            ),
            const SizedBox(height: 8),
            Text(
              kIsWeb
                  ? 'Keep this tab open while you share. Your browser only reports your position while the page is open.'
                  : 'Sharing keeps using your location until it ends. A notice shows while it is on.',
              style: TextStyle(fontSize: 12, color: context.mutedColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for a length of time between the shortest and the longest the server allows.
class _CustomDurationDialog extends StatefulWidget {
  const _CustomDurationDialog({required this.limits, this.start});

  final LiveLimits limits;
  final int? start;

  @override
  State<_CustomDurationDialog> createState() => _CustomDurationDialogState();
}

class _CustomDurationDialogState extends State<_CustomDurationDialog> {
  late final TextEditingController _amount;
  bool _hours = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = widget.start ?? 45;
    _hours = s >= 60 && s % 60 == 0;
    _amount = TextEditingController(text: '${_hours ? s ~/ 60 : s}');
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _ok() {
    final n = int.tryParse(_amount.text.trim());
    final minutes = n == null ? null : (_hours ? n * 60 : n);
    final l = widget.limits;
    if (minutes == null || minutes < l.minMinutes || minutes > l.maxMinutes) {
      setState(() => _error = 'Choose from ${durationLabel(l.minMinutes)} to ${durationLabel(l.maxMinutes)}.');
      return;
    }
    Navigator.of(context).pop(minutes);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.surfaceColor,
      surfaceTintColor: Colors.transparent,
      title: const Text('Share for how long?'),
      content: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
              decoration: InputDecoration(errorText: _error, errorMaxLines: 3),
              onSubmitted: (_) => _ok(),
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: DropdownButton<bool>(
              value: _hours,
              underline: const SizedBox.shrink(),
              items: const <DropdownMenuItem<bool>>[
                DropdownMenuItem<bool>(value: false, child: Text('minutes')),
                DropdownMenuItem<bool>(value: true, child: Text('hours')),
              ],
              onChanged: (v) => setState(() {
                _hours = v ?? false;
                _error = null;
              }),
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(onPressed: _ok, child: const Text('Set')),
      ],
    );
  }
}

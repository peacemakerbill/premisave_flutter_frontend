import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/place.dart';
import '../../data/models/technician_models.dart';
import '../../state/technician_providers.dart';
import '../places/address_search_field.dart';
import '../places/device_position.dart';
import 'job_widgets.dart';
import 'technician_widgets.dart';

/// What is already known about a job before a technician is chosen. A repair raised from a tenant's maintenance request
/// brings its own title, kind of work and place, so the customer only has to pick who.
class JobDraft {
  const JobDraft({this.maintenanceId, this.propertyId, this.rentalUnitId, this.title, this.description, this.category, this.address, this.latitude, this.longitude});

  /// Reads a draft from the query of a link such as /technicians?maintenanceId=abc&category=PLUMBING.
  factory JobDraft.fromQuery(Map<String, String> q) => JobDraft(
        maintenanceId: _n(q['maintenanceId']),
        propertyId: _n(q['propertyId']),
        rentalUnitId: _n(q['rentalUnitId']),
        title: _n(q['title']),
        description: _n(q['description']),
        category: _n(q['category'])?.toUpperCase(),
        address: _n(q['address']),
        latitude: double.tryParse(q['lat'] ?? ''),
        longitude: double.tryParse(q['lng'] ?? ''),
      );

  static String? _n(String? v) => v == null || v.trim().isEmpty ? null : v.trim();

  final String? maintenanceId;
  final String? propertyId;
  final String? rentalUnitId;
  final String? title;
  final String? description;
  final String? category;
  final String? address;
  final double? latitude;
  final double? longitude;

  bool get hasPlace => maintenanceId != null || propertyId != null || (latitude != null && longitude != null) || address != null;
  bool get hasPoint => latitude != null && longitude != null;

  /// A link that opens the finder with this draft.
  String get link {
    final q = <String, String>{
      if (maintenanceId != null) 'maintenanceId': maintenanceId!,
      if (propertyId != null) 'propertyId': propertyId!,
      if (rentalUnitId != null) 'rentalUnitId': rentalUnitId!,
      if (title != null) 'title': title!,
      if (description != null) 'description': description!,
      if (category != null) 'category': category!,
      if (address != null) 'address': address!,
      if (latitude != null) 'lat': '$latitude',
      if (longitude != null) 'lng': '$longitude',
    };
    return Uri(path: '/technicians', queryParameters: q.isEmpty ? null : q).toString();
  }
}

/// The form a customer fills in to ask a technician for a job. Opens the job when sent.
Future<void> showRequestJobSheet(BuildContext context, {required TechnicianProfile technician, required TechMeta meta, JobDraft draft = const JobDraft()}) {
  return showCenteredSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _RequestSheet(technician: technician, meta: meta, draft: draft),
  );
}

class _RequestSheet extends ConsumerStatefulWidget {
  const _RequestSheet({required this.technician, required this.meta, required this.draft});

  final TechnicianProfile technician;
  final TechMeta meta;
  final JobDraft draft;

  @override
  ConsumerState<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends ConsumerState<_RequestSheet> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _budget;
  late final TextEditingController _address;
  String? _category;
  String _urgency = 'NORMAL';
  DateTime? _when;
  double? _lat;
  double? _lng;
  bool _locating = false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    _title = TextEditingController(text: d.title ?? '');
    _description = TextEditingController(text: d.description ?? '');
    _budget = TextEditingController();
    _address = TextEditingController(text: d.address ?? '');
    _lat = d.latitude;
    _lng = d.longitude;
    final cats = widget.technician.categories;
    _category = d.category != null && cats.contains(d.category) ? d.category : (cats.length == 1 ? cats.first : null);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _budget.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _here() async {
    setState(() => _locating = true);
    try {
      final p = await readDevicePosition();
      if (!mounted) return;
      setState(() {
        _lat = p.latitude;
        _lng = p.longitude;
        if (_address.text.trim().isEmpty) _address.text = 'My current location';
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _send() async {
    final d = widget.draft;
    if (_category == null) return setState(() => _error = 'Choose the kind of work.');
    if (_title.text.trim().length < 3) return setState(() => _error = 'Give the job a short title, for example "Kitchen tap is leaking".');
    final placeKnown = d.maintenanceId != null || d.propertyId != null || (_lat != null && _lng != null) || _address.text.trim().isNotEmpty;
    if (!placeKnown) return setState(() => _error = 'Say where the work is: type an address or use your current location.');
    final budget = double.tryParse(_budget.text.trim().replaceAll(',', ''));
    setState(() {
      _error = null;
      _sending = true;
    });
    try {
      final job = await ref.read(technicianRepositoryProvider).createJob(
            technicianId: widget.technician.userId,
            category: _category!,
            title: _title.text.trim(),
            description: _description.text.trim(),
            urgency: _urgency,
            preferredAt: _when,
            budget: budget,
            maintenanceId: d.maintenanceId,
            propertyId: d.propertyId,
            rentalUnitId: d.rentalUnitId,
            address: d.maintenanceId == null && _address.text.trim().isNotEmpty ? _address.text.trim() : null,
            latitude: d.maintenanceId == null ? _lat : null,
            longitude: d.maintenanceId == null ? _lng : null,
          );
      refreshJobData(ref);
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, 'Request sent to ${widget.technician.fullName.split(' ').first}');
      context.push('/jobs/${Uri.encodeComponent(job.id)}');
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.technician;
    final d = widget.draft;
    final first = t.fullName.split(' ').first;
    final pal = context.pal;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                UserAvatar(initials: t.initials, imageUrl: t.profilePictureUrl, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('Ask $first for a job', style: context.display(size: 21, weight: FontWeight.w800, spacing: -0.5)),
                      RatingStars(value: t.ratingAverage, count: t.ratingCount, size: 14),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('$first will reply with a price. You can agree it, or talk it over by message or call first. You pay only after the work is done.', style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor)),
            const SizedBox(height: 16),
            if (_error != null) ...<Widget>[InlineMessage(_error!, kind: MessageKind.error), const SizedBox(height: 12)],
            PSelectField<String>(
              label: 'Kind of work',
              hint: 'Choose',
              value: _category,
              options: <PChoice<String>>[for (final c in t.categories) PChoice<String>(c, widget.meta.categoryLabel(c))],
              onChanged: (v) => setState(() => _category = v),
            ),
            const SizedBox(height: 14),
            PTextField(label: 'What needs doing?', controller: _title, hint: 'For example Kitchen tap is leaking', maxLength: 120, prefixIcon: Icons.build_outlined, textCapitalization: TextCapitalization.sentences),
            const SizedBox(height: 14),
            PTextField(label: 'Details', controller: _description, optional: true, hint: 'What you see, when it started, how to get in', minLines: 3, maxLines: 6, maxLength: 1500, textCapitalization: TextCapitalization.sentences),
            const SizedBox(height: 14),
            Text('How soon?', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final u in const <(String, String, IconData)>[('URGENT', 'As soon as possible', Icons.bolt_rounded), ('NORMAL', 'This week', Icons.event_rounded), ('LOW', 'Whenever suits', Icons.schedule_rounded)])
                  ChoiceChip(
                    avatar: Icon(u.$3, size: 17),
                    label: Text(u.$2),
                    selected: _urgency == u.$1,
                    selectedColor: u.$1 == 'URGENT' ? pal.bad.op(0.15) : pal.accentSoft,
                    onSelected: (_) => setState(() => _urgency = u.$1),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            PDateField(label: 'Preferred day', optional: true, value: _when, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)), onChanged: (v) => setState(() => _when = v)),
            const SizedBox(height: 14),
            PTextField(
              label: 'Your budget (optional)',
              controller: _budget,
              optional: true,
              hint: 'The technician still sends their own price',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              prefixIcon: Icons.payments_outlined,
            ),
            const SizedBox(height: 14),
            if (d.maintenanceId != null)
              const InlineMessage('The place comes from your maintenance request.')
            else ...<Widget>[
              AddressSearchField(
                controller: _address,
                label: 'Where is the work?',
                hint: 'Street, building or area',
                prefixIcon: Icons.place_outlined,
                onPlace: (Place p) => setState(() {
                  _lat = p.latitude;
                  _lng = p.longitude;
                }),
              ),
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: _locating ? null : _here,
                    icon: _locating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location_rounded, size: 18),
                    label: const Text('Use my current location'),
                  ),
                  if (_lat != null) Icon(Icons.check_circle_rounded, size: 18, color: pal.good),
                ],
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                PButton(label: 'Cancel', kind: PButtonKind.text, onPressed: () => Navigator.of(context).pop()),
                const SizedBox(width: 8),
                PButton(label: 'Send request', icon: Icons.send_rounded, loading: _sending, onPressed: _send),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

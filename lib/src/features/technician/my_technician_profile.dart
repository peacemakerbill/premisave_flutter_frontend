import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/place.dart';
import '../../data/models/technician_models.dart';
import '../../state/technician_providers.dart';
import '../places/address_search_field.dart';
import 'availability_card.dart';
import 'skills_editor.dart';
import 'technician_widgets.dart';

/// The technician's own profile: what customers see, with everything editable. Skills save the moment they are added.
class MyTechnicianProfileTab extends ConsumerWidget {
  const MyTechnicianProfileTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myTechnicianProvider);
    final meta = ref.watch(technicianMetaProvider);
    return AsyncBody<MyTechnician>(
      value: me,
      onRetry: () => ref.invalidate(myTechnicianProvider),
      builder: (m) => AsyncBody<TechMeta>(
        value: meta,
        onRetry: () => ref.invalidate(technicianMetaProvider),
        builder: (meta) => _Profile(me: m, meta: meta),
      ),
    );
  }
}

class _Profile extends ConsumerStatefulWidget {
  const _Profile({required this.me, required this.meta});

  final MyTechnician me;
  final TechMeta meta;

  @override
  ConsumerState<_Profile> createState() => _ProfileState();
}

class _ProfileState extends ConsumerState<_Profile> {
  late final TextEditingController _headline;
  late final TextEditingController _bio;
  late final TextEditingController _years;
  late final TextEditingController _business;
  late final TextEditingController _address;
  late final TextEditingController _radius;
  late final TextEditingController _callOut;
  late final TextEditingController _hourly;
  late List<TechSkill> _skills;
  late Set<String> _categories;
  double? _lat;
  double? _lng;
  String? _city;
  String? _country;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.me.profile;
    _headline = TextEditingController(text: p.headline ?? '');
    _bio = TextEditingController(text: p.bio ?? '');
    _years = TextEditingController(text: p.yearsExperience?.toString() ?? '');
    _business = TextEditingController(text: p.businessName ?? '');
    _address = TextEditingController(text: widget.me.baseAddress ?? '');
    _radius = TextEditingController(text: p.serviceRadiusKm?.toString() ?? '');
    _callOut = TextEditingController(text: p.callOutFee == null ? '' : groupDigits(p.callOutFee!).replaceAll(',', ''));
    _hourly = TextEditingController(text: p.hourlyRate == null ? '' : groupDigits(p.hourlyRate!).replaceAll(',', ''));
    _skills = List<TechSkill>.of(p.skills);
    _categories = p.categories.toSet();
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_headline, _bio, _years, _business, _address, _radius, _callOut, _hourly]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _addSkill(TechSkill s) async {
    _skills = <TechSkill>[..._skills.where((k) => k.name.toLowerCase() != s.name.toLowerCase()), s];
    if (mounted) setState(() {});
    final m = await ref.read(technicianRepositoryProvider).addSkill(s);
    _skills = List<TechSkill>.of(m.profile.skills);
    if (mounted) setState(() {});
  }

  Future<void> _removeSkill(TechSkill s) async {
    _skills = _skills.where((k) => k.name != s.name).toList();
    if (mounted) setState(() {});
    final m = await ref.read(technicianRepositoryProvider).removeSkill(s.name);
    _skills = List<TechSkill>.of(m.profile.skills);
    if (mounted) setState(() {});
  }

  Future<void> _toggleCategory(String value, bool on) async {
    final next = <String>{..._categories};
    on ? next.add(value) : next.remove(value);
    if (next.isEmpty) {
      showToast(context, 'Keep at least one kind of work.', error: true);
      return;
    }
    setState(() => _categories = next);
    try {
      await ref.read(technicianRepositoryProvider).updateProfile(<String, dynamic>{'categories': next.toList()});
      ref.invalidate(myTechnicianProvider);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref.read(technicianRepositoryProvider).updateProfile(<String, dynamic>{
        'headline': _headline.text.trim(),
        'bio': _bio.text.trim(),
        if (int.tryParse(_years.text.trim()) != null) 'yearsExperience': int.parse(_years.text.trim()),
        'businessName': _business.text.trim(),
        if (_address.text.trim().isNotEmpty) 'baseAddress': _address.text.trim(),
        if (_lat != null && _lng != null) ...<String, dynamic>{'baseLatitude': _lat, 'baseLongitude': _lng},
        if (_city != null && _city!.isNotEmpty) 'city': _city,
        if (_country != null && _country!.isNotEmpty) 'country': _country,
        if (int.tryParse(_radius.text.trim()) != null) 'serviceRadiusKm': int.parse(_radius.text.trim()),
        if (double.tryParse(_callOut.text.trim()) != null) 'callOutFee': double.parse(_callOut.text.trim()),
        if (double.tryParse(_hourly.text.trim()) != null) 'hourlyRate': double.parse(_hourly.text.trim()),
        'currency': platformCurrency,
      });
      ref.invalidate(myTechnicianProvider);
      if (mounted) showToast(context, 'Profile saved');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.me.profile;
    final meta = widget.meta;
    final pal = context.pal;
    return PageBody(
      bottomPadding: 60,
      onRefresh: () async {
        ref.invalidate(myTechnicianProvider);
        await ref.read(myTechnicianProvider.future).then<Object?>((v) => v, onError: (_) => null);
      },
      children: <Widget>[
        PCard(
          child: Row(
            children: <Widget>[
              UserAvatar(initials: p.initials, imageUrl: p.profilePictureUrl, size: 64),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(children: <Widget>[
                      Flexible(child: Text(p.fullName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19), overflow: TextOverflow.ellipsis)),
                      if (p.identityVerified) ...<Widget>[const SizedBox(width: 6), Icon(Icons.verified_rounded, size: 19, color: pal.good)],
                    ]),
                    const SizedBox(height: 4),
                    RatingStars(value: p.ratingAverage, count: p.ratingCount),
                    const SizedBox(height: 4),
                    Text('${plural(p.jobsCompleted, 'job')} completed', style: TextStyle(fontSize: 13, color: context.mutedColor)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const AvailabilityCard(),
        const SectionHeader('Kinds of work'),
        PCard(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final c in meta.categories)
                FilterChip(avatar: Icon(tradeIcon(c.value), size: 18), label: Text(c.label), selected: _categories.contains(c.value), onSelected: (on) => _toggleCategory(c.value, on)),
            ],
          ),
        ),
        const SectionHeader('Skills'),
        PCard(child: SkillsEditor(skills: _skills, levels: meta.skillLevels, suggestions: meta.skillSuggestions, onAdd: _addSkill, onRemove: _removeSkill)),
        const SectionHeader('Details'),
        PCard(
          child: Column(
            children: <Widget>[
              PTextField(label: 'Headline', controller: _headline, maxLength: 100, prefixIcon: Icons.title_rounded),
              const SizedBox(height: 14),
              PTextField(label: 'About you', controller: _bio, minLines: 4, maxLines: 8, maxLength: 1200),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: PTextField(label: 'Years of experience', controller: _years, keyboardType: TextInputType.number, maxLength: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: PTextField(label: 'Business name', controller: _business, optional: true)),
                ],
              ),
              const SizedBox(height: 14),
              AddressSearchField(
                controller: _address,
                label: 'Base address',
                prefixIcon: Icons.place_outlined,
                onPlace: (Place pl) => setState(() {
                  _lat = pl.latitude;
                  _lng = pl.longitude;
                  _city = pl.city;
                  _country = pl.country;
                }),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: PTextField(label: 'Travels up to (km)', controller: _radius, keyboardType: TextInputType.number, maxLength: 3)),
                  const SizedBox(width: 12),
                  Expanded(child: PTextField(label: 'Call-out fee', controller: _callOut, optional: true, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                  const SizedBox(width: 12),
                  Expanded(child: PTextField(label: 'Per hour', controller: _hourly, optional: true, keyboardType: const TextInputType.numberWithOptions(decimal: true))),
                ],
              ),
              const SizedBox(height: 16),
              Align(alignment: Alignment.centerLeft, child: PButton(label: 'Save details', icon: Icons.save_outlined, loading: _saving, onPressed: _save)),
            ],
          ),
        ),
        const SectionHeader('Reviews'),
        _Reviews(userId: p.userId),
      ],
    );
  }
}

class _Reviews extends ConsumerWidget {
  const _Reviews({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(technicianDetailProvider(userId));
    return PCard(
      child: AsyncBody<TechnicianDetail>(
        value: detail,
        onRetry: () => ref.invalidate(technicianDetailProvider(userId)),
        loading: const SizedBox(height: 80, child: Center(child: CircularProgressIndicator())),
        builder: (d) => d.reviews.isEmpty
            ? const EmptyState(icon: Icons.star_outline_rounded, title: 'No reviews yet', message: 'After each job the customer can rate your work.')
            : Column(children: <Widget>[for (final r in d.reviews) ReviewTile(r)]),
      ),
    );
  }
}

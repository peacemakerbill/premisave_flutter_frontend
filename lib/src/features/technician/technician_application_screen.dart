import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/place.dart';
import '../../data/models/technician_models.dart';
import '../../data/repositories/messenger_repository.dart' show LocalFile;
import '../../data/repositories/technician_repository.dart';
import '../../state/session_controller.dart';
import '../shared/document_uploader.dart';
import '../../state/technician_providers.dart';
import '../application/application_widgets.dart' show openApplicationDocument;
import '../places/address_search_field.dart';
import '../places/device_position.dart';
import 'skills_editor.dart';
import 'technician_widgets.dart';

/// Applying to work as a technician: pick the kinds of work, describe yourself, list skills with levels, say where you
/// work and what you charge, add documents, and send it. After sending, the same screen follows the review.
class TechnicianApplicationScreen extends ConsumerWidget {
  const TechnicianApplicationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myTechnicianApplicationProvider);
    final meta = ref.watch(technicianMetaProvider);
    return SubPage(
      title: 'Technician application',
      fallbackRoute: '/home',
      body: AsyncBody<TechMine>(
        value: mine,
        onRetry: () => ref.invalidate(myTechnicianApplicationProvider),
        builder: (m) => AsyncBody<TechMeta>(
          value: meta,
          onRetry: () => ref.invalidate(technicianMetaProvider),
          builder: (meta) {
            final app = m.application;
            if (app == null) return _Intro(mine: m, meta: meta);
            if (app.editable) return _Form(application: app, meta: meta);
            return _Status(application: app, meta: meta);
          },
        ),
      ),
    );
  }
}

// =====================================================================================================================
// Before applying
// =====================================================================================================================

class _Intro extends ConsumerStatefulWidget {
  const _Intro({required this.mine, required this.meta});

  final TechMine mine;
  final TechMeta meta;

  @override
  ConsumerState<_Intro> createState() => _IntroState();
}

class _IntroState extends ConsumerState<_Intro> {
  bool _busy = false;

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await ref.read(technicianRepositoryProvider).save(<String, dynamic>{'currency': platformCurrency});
      ref.invalidate(myTechnicianApplicationProvider);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user;
    final needsId = user != null && !user.idVerified;
    return PageBody(
      children: <Widget>[
        HeroPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const StatusPill('Technicians', color: Brand.gold, icon: Icons.handyman_rounded),
              const SizedBox(height: 16),
              Text('Get repair jobs from home owners and tenants', style: context.display(size: 28, weight: FontWeight.w800, spacing: -0.8, height: 1.12, color: Brand.cream)),
              const SizedBox(height: 10),
              Text('Plumbers, electricians, carpenters, painters, cleaners and more. Customers near you find you, you quote a price, and you are paid straight to your wallet when the work is done.',
                  style: TextStyle(fontSize: 15, height: 1.5, color: Brand.cream.op(0.88))),
            ],
          ),
        ),
        const SectionHeader('How it works'),
        const _Step(1, Icons.edit_note_rounded, 'Apply once', 'Tell us what you do, your skills and where you work. Add proof such as certificates or photos of past work.'),
        const _Step(2, Icons.verified_user_outlined, 'We check it', 'Our team reviews your application. You see every step and any questions here.'),
        const _Step(3, Icons.notifications_active_outlined, 'Get requests nearby', 'Turn on availability and customers can ask you for jobs. You agree the price with them by message or call.'),
        const _Step(4, Icons.account_balance_wallet_outlined, 'Get paid', 'When the work is done, the customer pays you straight into your Premisave wallet.'),
        const SizedBox(height: 22),
        if (needsId)
          PCard(
            borderColor: Brand.warning.op(0.6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('Verify your ID first', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 6),
                Text('Customers let technicians into their homes, so a verified ID is needed. Take a photo of your national ID or driving licence. The answer comes in about a minute.',
                    style: TextStyle(height: 1.45, color: context.mutedColor)),
                const SizedBox(height: 14),
                PButton(label: 'Verify my ID', icon: Icons.badge_outlined, onPressed: () => context.push('/account/profile/identity')),
              ],
            ),
          )
        else if (!widget.mine.canApply)
          InlineMessage(widget.mine.reason ?? 'You cannot apply right now.', kind: MessageKind.warning)
        else
          Align(
            alignment: Alignment.centerLeft,
            child: PButton(label: 'Start my application', icon: Icons.arrow_forward_rounded, loading: _busy, onPressed: _start),
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.n, this.icon, this.title, this.text);

  final int n;
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            IconBadge(icon, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('$n. $title', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 3),
                  Text(text, style: TextStyle(height: 1.45, color: context.mutedColor, fontSize: 13.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================================================================
// The form
// =====================================================================================================================

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.application, required this.meta});

  final TechApplication application;
  final TechMeta meta;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final TextEditingController _headline;
  late final TextEditingController _bio;
  late final TextEditingController _years;
  late final TextEditingController _business;
  late final TextEditingController _address;
  late final TextEditingController _radius;
  late final TextEditingController _callOut;
  late final TextEditingController _hourly;

  late Set<String> _categories;
  late List<TechSkill> _skills;
  late List<TechDocument> _documents;
  late bool _terms;
  late List<String> _issues;
  double? _lat;
  double? _lng;
  String? _city;
  String? _country;

  bool _saving = false;
  bool _sending = false;
  bool _locating = false;
  bool _dirty = false;

  TechnicianRepository get _repo => ref.read(technicianRepositoryProvider);

  @override
  void initState() {
    super.initState();
    final a = widget.application;
    _headline = TextEditingController(text: a.headline ?? '');
    _bio = TextEditingController(text: a.bio ?? '');
    _years = TextEditingController(text: a.yearsExperience?.toString() ?? '');
    _business = TextEditingController(text: a.businessName ?? '');
    _address = TextEditingController(text: a.baseAddress ?? '');
    _radius = TextEditingController(text: (a.serviceRadiusKm ?? 15).toString());
    _callOut = TextEditingController(text: a.callOutFee == null ? '' : groupDigits(a.callOutFee!).replaceAll(',', ''));
    _hourly = TextEditingController(text: a.hourlyRate == null ? '' : groupDigits(a.hourlyRate!).replaceAll(',', ''));
    _categories = a.categories.toSet();
    _skills = List<TechSkill>.of(a.skills);
    _documents = List<TechDocument>.of(a.documents);
    _terms = a.termsAccepted;
    _issues = a.issues;
    _lat = a.baseLatitude;
    _lng = a.baseLongitude;
    _city = a.city;
    _country = a.country;
    for (final c in <TextEditingController>[_headline, _bio, _years, _business, _address, _radius, _callOut, _hourly]) {
      c.addListener(() => _dirty = true);
    }
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[_headline, _bio, _years, _business, _address, _radius, _callOut, _hourly]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Keeps what the server says is still missing, and the lists it holds, in step with the screen.
  void _take(TechApplication a, {bool lists = false}) {
    if (!mounted) return;
    setState(() {
      _issues = a.issues;
      if (lists) {
        _skills = List<TechSkill>.of(a.skills);
        _documents = List<TechDocument>.of(a.documents);
      }
    });
  }

  Map<String, dynamic> _fields() => <String, dynamic>{
        'categories': _categories.toList(),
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
        'termsAccepted': _terms,
      };

  Future<bool> _save({bool quiet = false}) async {
    setState(() => _saving = true);
    try {
      final a = await _repo.save(_fields());
      _dirty = false;
      _take(a);
      if (!quiet && mounted) showToast(context, 'Draft saved');
      return true;
    } catch (e) {
      if (mounted) showApiError(context, e);
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() => _sending = true);
    try {
      await _repo.save(_fields());
      await _repo.submit();
      ref.invalidate(myTechnicianApplicationProvider);
      if (mounted) showToast(context, 'Application sent. We will review it soon.');
    } catch (e) {
      if (mounted) showApiError(context, e);
      // The server may have said what is missing, so refresh the checklist.
      try {
        final fresh = await _repo.mine();
        if (fresh.application != null) _take(fresh.application!);
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      final p = await readDevicePosition();
      if (!mounted) return;
      setState(() {
        _lat = p.latitude;
        _lng = p.longitude;
        _dirty = true;
        if (_address.text.trim().isEmpty) _address.text = 'My current location';
      });
      showToast(context, 'Location set');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // ----------------------------------------------------------------- skills

  Future<void> _addSkill(TechSkill s) async {
    _skills = <TechSkill>[..._skills, s];
    if (mounted) setState(() {});
    final a = await _repo.save(<String, dynamic>{'skills': <Map<String, dynamic>>[for (final k in _skills) k.toJson()]});
    _take(a, lists: true);
  }

  Future<void> _removeSkill(TechSkill s) async {
    _skills = _skills.where((k) => k.name != s.name).toList();
    if (mounted) setState(() {});
    final a = await _repo.save(<String, dynamic>{'skills': <Map<String, dynamic>>[for (final k in _skills) k.toJson()]});
    _take(a, lists: true);
  }

  // ----------------------------------------------------------------- documents

  /// The work proofs are one need with four ways to meet it, so they share a card. Insurance and anything else are extras.
  List<DocSlot> _documentSlots() {
    final meta = widget.meta;
    DocChoice choice(String value, String fallback) {
      for (final t in meta.documentTypes) {
        if (t.value == value) return DocChoice(t.value, t.label);
      }
      return DocChoice(value, fallback);
    }

    int room(String value, int fallback) {
      for (final t in meta.documentTypes) {
        if (t.value == value) return t.maxFiles;
      }
      return fallback;
    }

    const proof = <String>['TRADE_CERTIFICATE', 'TRADE_LICENCE', 'REFERENCE_LETTER', 'PORTFOLIO_PHOTO'];
    final proofTypes = <String>[for (final t in meta.documentTypes) if (t.proof) t.value];
    final slots = <DocSlot>[
      DocSlot(
        key: 'proof',
        label: 'Proof of your work',
        description: 'Add at least one: a certificate, a licence, a reference letter or photos of jobs you have done.',
        choices: <DocChoice>[for (final v in proofTypes.isEmpty ? proof : proofTypes) choice(v, sentence(v))],
        maxFiles: 6,
        noteTypes: const <String>{'PORTFOLIO_PHOTO', 'REFERENCE_LETTER'},
        choiceLabel: 'Which will you add?',
        icon: Icons.workspace_premium_outlined,
      ),
    ];
    for (final t in meta.documentTypes) {
      if (t.proof) continue;
      slots.add(
        DocSlot(
          key: t.value,
          label: t.label,
          description: t.description,
          choices: <DocChoice>[DocChoice(t.value, t.label)],
          required: false,
          maxFiles: room(t.value, 1),
          noteTypes: t.value == 'OTHER' ? const <String>{'OTHER'} : const <String>{},
          icon: t.value == 'INSURANCE' ? Icons.health_and_safety_outlined : Icons.note_add_outlined,
        ),
      );
    }
    return slots;
  }

  Future<void> _sendDocument(DocDraft d) async {
    final f = d.file;
    final a = await _repo.uploadDocument(type: d.choice.type, file: LocalFile(name: f.name, bytes: f.bytes, path: f.path, size: f.size), description: d.note);
    _take(a, lists: true);
  }

  Future<bool> _removeFile(DocFile f) async {
    final ok = await confirmDialog(context, title: 'Remove this document?', message: f.name, confirmLabel: 'Remove', danger: true);
    if (!ok) return false;
    try {
      final a = await _repo.deleteDocument(f.id);
      _take(a, lists: true);
      return true;
    } catch (e) {
      if (mounted) showApiError(context, e);
      return false;
    }
  }

  void _viewFile(DocFile f) {
    for (final d in _documents) {
      if (d.id == f.id) {
        _view(d);
        return;
      }
    }
  }

  void _view(TechDocument d) {
    openApplicationDocument(context, key: 'tech-doc:${d.id}', name: d.fileName, load: () => _repo.downloadMyDocument(d.id));
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final a = widget.application;
    final meta = widget.meta;
    final ready = _issues.isEmpty;
    final total = 8;
    final done = (total - _issues.length).clamp(0, total);
    return PageBody(
      bottomPadding: 60,
      children: <Widget>[
        if (a.needsChanges)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: InlineMessage(
              a.latestReviewerMessage == null ? 'The reviewer needs a few changes.' : 'The reviewer says: ${a.latestReviewerMessage}',
              kind: MessageKind.warning,
            ),
          ),
        _Progress(number: a.applicationNumber, issues: _issues, done: done, total: total),
        const SizedBox(height: 14),
        _Section(
          icon: Icons.handyman_outlined,
          title: 'What work do you do?',
          subtitle: 'Choose every kind of work you take on.',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final c in meta.categories)
                FilterChip(
                  avatar: Icon(tradeIcon(c.value), size: 18),
                  label: Text(c.label),
                  selected: _categories.contains(c.value),
                  onSelected: (on) => setState(() {
                    _dirty = true;
                    on ? _categories.add(c.value) : _categories.remove(c.value);
                  }),
                ),
            ],
          ),
        ),
        _Section(
          icon: Icons.person_outline_rounded,
          title: 'About you',
          subtitle: 'Customers read this before they request a quote from you.',
          child: Column(
            children: <Widget>[
              PTextField(label: 'Headline', controller: _headline, hint: 'For example Licensed plumber, 8 years, fast call-outs', maxLength: 100, prefixIcon: Icons.title_rounded),
              const SizedBox(height: 14),
              PTextField(label: 'Describe your skills and how you work', controller: _bio, hint: 'What you fix, tools you have, how you work with customers', minLines: 4, maxLines: 8, maxLength: 1200),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: PTextField(label: 'Years of experience', controller: _years, keyboardType: TextInputType.number, maxLength: 2, prefixIcon: Icons.history_rounded)),
                  const SizedBox(width: 12),
                  Expanded(child: PTextField(label: 'Business name', controller: _business, optional: true, prefixIcon: Icons.storefront_outlined)),
                ],
              ),
            ],
          ),
        ),
        _Section(
          icon: Icons.stars_rounded,
          title: 'Your skills',
          subtitle: 'Add each skill and how good you are at it. Customers can search by skill.',
          child: SkillsEditor(skills: _skills, levels: meta.skillLevels, suggestions: meta.skillSuggestions, onAdd: _addSkill, onRemove: _removeSkill),
        ),
        _Section(
          icon: Icons.near_me_outlined,
          title: 'Where do you work?',
          subtitle: 'Customers near this place find you first. Your exact spot is never shown to them.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AddressSearchField(
                controller: _address,
                label: 'Your base address',
                hint: 'Street, area or town',
                prefixIcon: Icons.place_outlined,
                onPlace: (Place p) => setState(() {
                  _lat = p.latitude;
                  _lng = p.longitude;
                  _city = p.city;
                  _country = p.country;
                  _dirty = true;
                }),
              ),
              Row(
                children: <Widget>[
                  TextButton.icon(
                    onPressed: _locating ? null : _useMyLocation,
                    icon: _locating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location_rounded, size: 18),
                    label: const Text('Use my current location'),
                  ),
                  if (_lat != null) ...<Widget>[const SizedBox(width: 8), Icon(Icons.check_circle_rounded, size: 18, color: context.pal.good), const SizedBox(width: 4), Text('Location set', style: TextStyle(fontSize: 12.5, color: context.pal.good, fontWeight: FontWeight.w700))],
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: 260,
                child: PTextField(label: 'How far will you travel? (km)', controller: _radius, keyboardType: TextInputType.number, maxLength: 3, prefixIcon: Icons.radar_rounded),
              ),
            ],
          ),
        ),
        _Section(
          icon: Icons.payments_outlined,
          title: 'What you charge',
          subtitle: 'A guide for customers. You still agree the final price for each job. Amounts are in $platformCurrency.',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: PTextField(label: 'Call-out fee', controller: _callOut, optional: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), prefixIcon: Icons.directions_walk_rounded)),
              const SizedBox(width: 12),
              Expanded(child: PTextField(label: 'Per hour', controller: _hourly, optional: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), prefixIcon: Icons.timer_outlined)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: DocumentUploader(
            title: 'Documents',
            slots: _documentSlots(),
            files: <DocFile>[
              for (final d in _documents)
                DocFile(
                  id: d.id,
                  type: d.type,
                  typeLabel: d.typeLabel.isEmpty ? sentence(d.type) : d.typeLabel,
                  name: d.fileName,
                  sizeBytes: d.sizeBytes,
                  note: d.description,
                ),
            ],
            upload: _sendDocument,
            onView: _viewFile,
            onRemove: _removeFile,
            extensions: const <String>['pdf', 'jpg', 'jpeg', 'png', 'webp'],
            maxBytes: meta.limits.maxFileBytes,
            maxLabel: meta.limits.maxFileLabel,
            camera: true,
          ),
        ),
        PCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _terms,
                onChanged: (v) => setState(() {
                  _terms = v ?? false;
                  _dirty = true;
                }),
                title: const Text('I confirm that what I wrote is true and the documents are mine. I will do the work I accept, agree prices openly with customers and treat their homes with care.', style: TextStyle(fontSize: 13.5, height: 1.45)),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                children: <Widget>[
                  PButton(label: 'Save draft', icon: Icons.save_outlined, kind: PButtonKind.outline, loading: _saving, onPressed: _sending ? null : _save),
                  PButton(label: ready ? 'Send application' : 'Send application (${_issues.length} to do)', icon: Icons.send_rounded, loading: _sending, onPressed: _saving ? null : _send),
                ],
              ),
              if (!ready) ...<Widget>[
                const SizedBox(height: 10),
                Text('Finish the list at the top, then send it.', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.number, required this.issues, required this.done, required this.total});

  final String number;
  final List<String> issues;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return PCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(issues.isEmpty ? 'Ready to send' : 'Still to do', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              Text(number, style: TextStyle(fontSize: 12.5, color: context.mutedColor, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: done / total, minHeight: 8, backgroundColor: context.borderColor, color: issues.isEmpty ? pal.good : pal.accent),
          ),
          const SizedBox(height: 12),
          if (issues.isEmpty)
            Row(children: <Widget>[Icon(Icons.check_circle_rounded, color: pal.good, size: 20), const SizedBox(width: 8), const Expanded(child: Text('Everything we need is here. Tick the box at the bottom and send it.'))])
          else
            for (final i in issues)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Icon(Icons.radio_button_unchecked_rounded, size: 18, color: context.mutedColor),
                  const SizedBox(width: 8),
                  Expanded(child: Text(i, style: const TextStyle(height: 1.35))),
                ]),
              ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.subtitle, required this.child});

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                IconBadge(icon, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

// =====================================================================================================================
// After sending
// =====================================================================================================================

class _Status extends ConsumerStatefulWidget {
  const _Status({required this.application, required this.meta});

  final TechApplication application;
  final TechMeta meta;

  @override
  ConsumerState<_Status> createState() => _StatusState();
}

class _StatusState extends ConsumerState<_Status> {
  bool _busy = false;

  Future<void> _withdraw() async {
    final ok = await confirmTwice(
      context,
      title: 'Withdraw your application?',
      message: 'The reviewers will stop looking at it. You can change it and send it again afterwards.',
      confirmLabel: 'Withdraw',
      finalTitle: 'Are you sure?',
      finalMessage: 'Your application leaves review right now and you will have to send it again to be considered.',
      finalLabel: 'Yes, withdraw it',
    );
    if (!ok) return;
    setState(() => _busy = true);
    try {
      await ref.read(technicianRepositoryProvider).withdraw();
      ref.invalidate(myTechnicianApplicationProvider);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.application;
    final pal = context.pal;
    final color = a.approved ? pal.good : (a.rejected ? pal.bad : Brand.info);
    return PageBody(
      children: <Widget>[
        PCard(
          borderColor: color.op(0.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconBadge(a.approved ? Icons.verified_rounded : (a.rejected ? Icons.block_rounded : Icons.hourglass_top_rounded), size: 48, color: color),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(a.statusLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                        Text(a.applicationNumber, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(a.statusDescription, style: const TextStyle(height: 1.5)),
              if (a.latestReviewerMessage != null) ...<Widget>[const SizedBox(height: 12), InlineMessage(a.latestReviewerMessage!, kind: a.rejected ? MessageKind.error : MessageKind.info)],
              if (a.approved) ...<Widget>[
                const SizedBox(height: 14),
                const InlineMessage('Sign out and sign in again to see your technician dashboard.', kind: MessageKind.success),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  if (a.waiting) PButton(label: 'Withdraw', kind: PButtonKind.outline, loading: _busy, onPressed: _withdraw),
                  if (a.rejected) PButton(label: 'Back to home', kind: PButtonKind.outline, onPressed: () => context.go('/home')),
                ],
              ),
            ],
          ),
        ),
        const SectionHeader('Your application'),
        PCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Fact('Work', a.categories.map(widget.meta.categoryLabel).join(', ')),
              Fact('Headline', a.headline),
              Fact('Experience', a.yearsExperience == null ? null : plural(a.yearsExperience!, 'year')),
              Fact('Based at', a.baseAddress),
              Fact('Travels up to', a.serviceRadiusKm == null ? null : '${a.serviceRadiusKm} km'),
              Fact('Documents', plural(a.documents.length, 'file')),
              if (a.skills.isNotEmpty) ...<Widget>[const SizedBox(height: 10), SkillLevelChips(skills: a.skills)],
            ],
          ),
        ),
        if (a.documents.isNotEmpty) ...<Widget>[
          const SectionHeader('Documents'),
          PCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: <Widget>[
                for (final d in a.documents)
                  ListTile(
                    leading: Icon(d.isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined, color: pal.accent),
                    title: Text(d.typeLabel.isEmpty ? sentence(d.type) : d.typeLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${d.description == null ? '' : '${d.description} · '}${d.fileName}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Icon(Icons.visibility_outlined, color: context.mutedColor),
                    onTap: () => openApplicationDocument(context, key: 'tech-doc:${d.id}', name: d.fileName, load: () => ref.read(technicianRepositoryProvider).downloadMyDocument(d.id)),
                  ),
              ],
            ),
          ),
        ],
        if (a.events.isNotEmpty) ...<Widget>[
          const SectionHeader('What happened'),
          PCard(
            child: Column(
              children: <Widget>[
                for (final e in a.events)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(Icons.circle, size: 10, color: pal.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(e.statusLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                              if (e.message.isNotEmpty) Text(e.message, style: TextStyle(color: context.mutedColor, height: 1.4)),
                              Text(formatDateTime(e.at), style: TextStyle(fontSize: 12, color: context.mutedColor)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

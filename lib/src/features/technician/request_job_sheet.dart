import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/place.dart';
import '../../data/models/technician_models.dart';
import '../../state/providers.dart' show listingRepositoryProvider;
import '../../state/service_providers.dart' show walletProvider;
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

/// The form a customer fills in to request a quote from a technician. Opens the job when sent.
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

  /// The currency the budget is typed in: the one chosen on the wallet. Jobs are priced in [platformCurrency], so when
  /// the wallet's currency differs, the amount is converted at today's rate before it is sent.
  String _currency = platformCurrency;
  double? _rate;

  @override
  void initState() {
    super.initState();
    _loadWalletCurrency();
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

  /// Reads the wallet's currency and its rate. Any failure leaves the budget in the platform currency.
  Future<void> _loadWalletCurrency() async {
    try {
      final wallet = await ref.read(walletProvider.future);
      final code = wallet.defaultCurrency.toUpperCase();
      if (code == platformCurrency) return;
      final res = await ref.read(listingRepositoryProvider).currencyRates();
      if (res.base.toUpperCase() != platformCurrency) return;
      final raw = res.rates[code];
      final rate = raw is num ? raw.toDouble() : double.tryParse('$raw');
      if (rate == null || rate <= 0 || !mounted) return;
      setState(() {
        _currency = code;
        _rate = rate;
      });
    } catch (_) {
      // No wallet yet, or no rate: the budget stays in the platform currency.
    }
  }

  /// What is typed, as an amount in the currency jobs are priced in.
  double? _budgetInPlatformCurrency() {
    final typed = double.tryParse(_budget.text.trim().replaceAll(',', ''));
    if (typed == null || typed <= 0) return null;
    final rate = _rate;
    if (rate == null) return typed;
    final converted = double.parse((typed / rate).toStringAsFixed(2));
    return converted < 0.01 ? 0.01 : converted;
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

  /// Under the budget field: which currency it is, and what the amount comes to in the currency jobs are priced in.
  String _budgetHelper() {
    if (_rate == null) return 'Amounts are in $_currency, the currency your wallet and payments use.';
    final usd = _budgetInPlatformCurrency();
    final base = 'In your wallet currency, $_currency. Jobs are priced in $platformCurrency.';
    return usd == null ? base : '$base About ${formatMoney(usd, platformCurrency)} when sent.';
  }

  Future<void> _send() async {
    final d = widget.draft;
    if (_category == null) return setState(() => _error = 'Choose the kind of work.');
    if (_title.text.trim().length < 3) return setState(() => _error = 'Give the job a short title, for example "Kitchen tap is leaking".');
    final placeKnown = d.maintenanceId != null || d.propertyId != null || (_lat != null && _lng != null) || _address.text.trim().isNotEmpty;
    if (!placeKnown) return setState(() => _error = 'Say where the work is: type an address or use your current location.');
    final budget = _budgetInPlatformCurrency();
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

  /// Sets the preferred day from one of the quick buttons.
  void _pickDay(DateTime day) => setState(() => _when = DateUtils.dateOnly(day));

  @override
  Widget build(BuildContext context) {
    final t = widget.technician;
    final d = widget.draft;
    final first = t.fullName.split(' ').first;
    final pal = context.pal;
    final today = DateUtils.dateOnly(DateTime.now());
    final tomorrow = today.add(const Duration(days: 1));
    // The coming Saturday, or today when it is one.
    final weekend = today.add(Duration(days: (DateTime.saturday - today.weekday) % 7));
    bool isDay(DateTime day) => _when != null && DateUtils.isSameDay(_when, day);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AnimatedHeroCard(
              radius: context.radius(20),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                    child: UserAvatar(initials: t.initials, imageUrl: t.profilePictureUrl, size: 50),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Request a quote', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white.op(0.78))),
                        const SizedBox(height: 1),
                        Text(t.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.display(size: 21, weight: FontWeight.w800, spacing: -0.5, color: Colors.white)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                          child: RatingStars(value: t.ratingAverage, count: t.ratingCount, size: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _Note(icon: Icons.verified_user_outlined, text: '$first replies with a price. Agree it, or talk it over by message or call first. You pay only after the work is done.'),
            const SizedBox(height: 14),
            if (_error != null) ...<Widget>[InlineMessage(_error!, kind: MessageKind.error), const SizedBox(height: 12)],
            _Section(
              icon: Icons.handyman_outlined,
              title: 'The job',
              children: <Widget>[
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
              ],
            ),
            const SizedBox(height: 12),
            _Section(
              icon: Icons.schedule_rounded,
              title: 'When',
              children: <Widget>[
                LayoutBuilder(
                  builder: (context, box) {
                    final tiles = <Widget>[
                      for (final u in const <(String, String, String, IconData)>[
                        ('URGENT', 'As soon as possible', 'Today if you can', Icons.bolt_rounded),
                        ('NORMAL', 'This week', 'In the next few days', Icons.event_available_rounded),
                        ('LOW', 'Whenever suits', 'No rush', Icons.schedule_rounded),
                      ])
                        _ChoiceTile(
                          icon: u.$4,
                          title: u.$2,
                          subtitle: u.$3,
                          color: u.$1 == 'URGENT' ? pal.bad : pal.accent,
                          selected: _urgency == u.$1,
                          onTap: () => setState(() => _urgency = u.$1),
                        ),
                    ];
                    if (box.maxWidth < 460) {
                      return Column(children: <Widget>[for (final tile in tiles) Padding(padding: const EdgeInsets.only(bottom: 8), child: tile)]);
                    }
                    // The sheet scrolls, so its height is unbounded. IntrinsicHeight gives the row a height to stretch the tiles to.
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (var i = 0; i < tiles.length; i++) ...<Widget>[if (i > 0) const SizedBox(width: 8), Expanded(child: tiles[i])],
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text('Preferred day', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    ChoiceChip(label: const Text('Today'), selected: isDay(today), onSelected: (_) => _pickDay(today)),
                    ChoiceChip(label: const Text('Tomorrow'), selected: isDay(tomorrow), onSelected: (_) => _pickDay(tomorrow)),
                    if (!DateUtils.isSameDay(weekend, today)) ChoiceChip(label: const Text('This Saturday'), selected: isDay(weekend), onSelected: (_) => _pickDay(weekend)),
                    if (_when != null) ActionChip(avatar: const Icon(Icons.close_rounded, size: 16), label: const Text('Clear'), onPressed: () => setState(() => _when = null)),
                  ],
                ),
                const SizedBox(height: 12),
                PDateField(
                  label: 'Or pick another day',
                  optional: true,
                  value: _when,
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 365)),
                  initialDate: today,
                  onChanged: (v) => setState(() => _when = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _Section(
              icon: Icons.place_outlined,
              title: 'Where',
              children: <Widget>[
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
                  const SizedBox(height: 4),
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
              ],
            ),
            const SizedBox(height: 12),
            _Section(
              icon: Icons.payments_outlined,
              title: 'Budget',
              children: <Widget>[
                PTextField(
                  label: 'Your budget in $_currency (optional)',
                  controller: _budget,
                  optional: true,
                  hint: 'The technician still sends their own price',
                  helper: _budgetHelper(),
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  prefixWidget: Align(
                    alignment: Alignment.center,
                    widthFactor: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: pal.accent.op(0.12), borderRadius: BorderRadius.circular(99)),
                        child: Text(_currency, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: pal.accent)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            PButton(label: 'Send request to $first', icon: Icons.send_rounded, expand: true, loading: _sending, onPressed: _send),
            const SizedBox(height: 4),
            Center(child: PButton(label: 'Cancel', kind: PButtonKind.text, onPressed: () => Navigator.of(context).pop())),
          ],
        ),
      ),
    );
  }
}

/// A short reassuring line with an icon.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 18, color: context.pal.good),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor))),
      ],
    );
  }
}

/// One block of the form with a heading and an icon.
class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.children});

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: pal.panel2.op(0.5),
        borderRadius: BorderRadius.circular(context.radius(18)),
        border: Border.all(color: context.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: pal.accentSoft, borderRadius: BorderRadius.circular(context.radius(9))),
                child: Icon(icon, size: 17, color: pal.accent),
              ),
              const SizedBox(width: 10),
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

/// A big tappable choice with an icon, a title and a line under it.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.icon, required this.title, required this.subtitle, required this.color, required this.selected, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(context.radius(14)),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
          decoration: BoxDecoration(
            color: selected ? color.op(0.12) : pal.panel,
            borderRadius: BorderRadius.circular(context.radius(14)),
            border: Border.all(color: selected ? color : context.borderColor, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 22, color: selected ? color : context.mutedColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: selected ? color : pal.ink)),
                    const SizedBox(height: 1),
                    Text(subtitle, style: TextStyle(fontSize: 11.5, color: context.mutedColor)),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_circle_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

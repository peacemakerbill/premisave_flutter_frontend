import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/application_models.dart';
import '../../state/data_providers.dart';
import '../../state/providers.dart';
import '../application/application_widgets.dart';
import '../shared/person_widgets.dart';
import '../shared/resource_form.dart';

/// The review queue for staff: counters that open filtered lists, filters, sorting, and a paged list of applications.
class ReviewQueueScreen extends ConsumerStatefulWidget {
  const ReviewQueueScreen({super.key, this.embedded = false});

  /// True when the queue sits inside the Applications tabs, which carry the page title.
  final bool embedded;

  @override
  ConsumerState<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

/// A counter on top of the screen and the filter it applies when it is tapped.
class _Preset {
  const _Preset(this.statuses, this.assignee);

  final Set<String> statuses;
  final String? assignee;
}

class _ReviewQueueScreenState extends ConsumerState<ReviewQueueScreen> {
  static const _statusFilters = <(String?, String)>[
    (null, 'All'),
    ('SUBMITTED', 'Submitted'),
    ('PROCESSING', 'In review'),
    ('INFO_REQUESTED', 'Action needed'),
    ('VERIFIED', 'Verified'),
    ('ACCEPTED', 'Accepted'),
    ('REJECTED', 'Rejected'),
  ];

  /// Every order the server can give, with the words shown in the menu.
  static const _sorts = <(String, String, String)>[
    ('oldest', 'Waiting longest', 'Oldest submission first'),
    ('newest', 'Newest', 'Newest submission first'),
    ('updated', 'Recently updated', 'Touched most recently'),
    ('stale', 'Not touched for longest', 'Least recently updated first'),
    ('name', 'Name A to Z', 'Applicants in alphabetical order'),
    ('name_desc', 'Name Z to A', 'Applicants in reverse alphabetical order'),
    ('properties', 'Most properties', 'Largest portfolios first'),
    ('properties_asc', 'Fewest properties', 'Smallest portfolios first'),
    ('resubmitted', 'Most resubmitted', 'Applicants who sent it back the most'),
    ('decided', 'Recently decided', 'Latest decisions first'),
  ];

  static const _awaiting = _Preset(<String>{'SUBMITTED'}, null);
  static const _unassigned = _Preset(<String>{'SUBMITTED', 'PROCESSING'}, 'none');
  static const _mine = _Preset(<String>{'SUBMITTED', 'PROCESSING', 'VERIFIED'}, 'me');
  static const _actionNeeded = _Preset(<String>{'INFO_REQUESTED'}, null);
  static const _ready = _Preset(<String>{'VERIFIED'}, null);
  static const _everything = _Preset(<String>{}, null);

  final _search = TextEditingController();
  Timer? _debounce;

  final List<ApplicationSummary> _items = <ApplicationSummary>[];
  Set<String> _statuses = <String>{};
  String? _assignee;
  String? _ownerType;
  String? _country;
  String _region = '';
  String _sort = 'oldest';
  String _q = '';
  int _page = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  int _total = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool get _filtered => _statuses.isNotEmpty || _assignee != null || _ownerType != null || _country != null || _region.isNotEmpty || _q.isNotEmpty;

  bool _isPreset(_Preset p) => _assignee == p.assignee && _statuses.length == p.statuses.length && _statuses.containsAll(p.statuses) && _ownerType == null && _country == null && _region.isEmpty && _q.isEmpty;

  void _apply(_Preset p) {
    _search.clear();
    _q = '';
    _ownerType = null;
    _country = null;
    _region = '';
    _statuses = <String>{...p.statuses};
    _assignee = p.assignee;
    _refilter();
  }

  void _clearAll() {
    _search.clear();
    _q = '';
    _statuses = <String>{};
    _assignee = null;
    _ownerType = null;
    _country = null;
    _region = '';
    _refilter();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final res = await ref.read(applicationRepositoryProvider).staffSearch(
            q: _q,
            statuses: _statuses.isEmpty ? null : _statuses.toList(),
            assignee: _assignee,
            ownerType: _ownerType,
            country: _country,
            region: _region,
            sort: _sort,
            page: _page,
          );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.items);
        _hasMore = res.hasMore;
        _total = res.totalElements;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _refilter() => _load(reset: true);

  Future<void> _refresh() async {
    ref.invalidate(staffStatsProvider);
    await _load(reset: true);
  }

  /// Takes an application from the list without opening it first.
  Future<void> _claim(ApplicationSummary item) async {
    try {
      await ref.read(applicationRepositoryProvider).claim(item.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${item.applicationNumber} is yours now.')));
      await _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e is ApiException ? e.message : 'Could not take this application.')));
      }
    }
  }

  Future<void> _moreFilters(AppMeta? meta) async {
    await showResourceForm(
      context,
      title: 'More filters',
      submitLabel: 'Apply',
      initial: <String, dynamic>{'ownerType': _ownerType, 'country': _country, 'region': _region},
      fields: <FieldSpec>[
        FieldSpec(
          'ownerType',
          'Kind of owner',
          kind: FieldKind.select,
          clearable: true,
          options: <String, String>{for (final o in meta?.ownerTypes ?? <Option>[]) o.value: o.label},
        ),
        const FieldSpec('country', 'Country', kind: FieldKind.countryCode, clearable: true),
        const FieldSpec('region', 'Region or county', clearable: true),
      ],
      onSubmit: (v) async {
        _ownerType = (v['ownerType'] as String?)?.isEmpty ?? true ? null : v['ownerType'] as String?;
        _country = (v['country'] as String?)?.isEmpty ?? true ? null : v['country'] as String?;
        _region = ((v['region'] as String?) ?? '').trim();
        _refilter();
      },
    );
  }

  String get _sortLabel => _sorts.firstWhere((s) => s.$1 == _sort, orElse: () => _sorts.first).$2;

  @override
  Widget build(BuildContext context) {
    final stats = ref.watch(staffStatsProvider);
    final meta = ref.watch(appMetaProvider).valueOrNull;
    String ownerLabel(String? v) {
      if (v == null || v.isEmpty) return '';
      for (final o in meta?.ownerTypes ?? <Option>[]) {
        if (o.value == v) return o.label;
      }
      return sentence(v);
    }

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: ContentWidth(
                maxWidth: 900,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (!widget.embedded) const PageTitle('Applications', subtitle: 'Home owner applications. Tap a number to see what is behind it.'),
                    const SizedBox(height: 6),
                    stats.maybeWhen(
                      data: (s) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          ResponsiveWrap(
                            minItemWidth: 140,
                            children: <Widget>[
                              _CounterTile(label: 'All applications', value: s.total, icon: Icons.folder_copy_outlined, active: _isPreset(_everything), onTap: () => _apply(_everything)),
                              _CounterTile(label: 'Awaiting review', value: s.awaitingReview, icon: Icons.hourglass_top_rounded, tint: Brand.info, active: _isPreset(_awaiting), onTap: () => _apply(_awaiting)),
                              _CounterTile(label: 'Unassigned', value: s.unassigned, icon: Icons.person_search_outlined, tint: Brand.warning, active: _isPreset(_unassigned), onTap: () => _apply(_unassigned)),
                              _CounterTile(label: 'Mine', value: s.assignedToMe, icon: Icons.assignment_ind_outlined, active: _isPreset(_mine), onTap: () => _apply(_mine)),
                              _CounterTile(label: 'Waiting on the applicant', value: s.needsInfoFromApplicant, icon: Icons.mark_email_unread_outlined, tint: Brand.danger, active: _isPreset(_actionNeeded), onTap: () => _apply(_actionNeeded)),
                              _CounterTile(label: 'Ready to approve', value: s.readyToPromote, icon: Icons.task_alt_rounded, tint: Brand.success, active: _isPreset(_ready), onTap: () => _apply(_ready)),
                            ],
                          ),
                          if (s.oldestWaitingSince != null || s.averageDecisionHours != null) ...<Widget>[
                            const SizedBox(height: 12),
                            _InsightCard(
                              oldestWaitingSince: s.oldestWaitingSince,
                              averageDecisionHours: s.averageDecisionHours,
                              onOpenOldest: s.oldestWaitingApplicationId == null ? null : () => context.push('/staff/${s.oldestWaitingApplicationId}'),
                            ),
                          ],
                        ],
                      ),
                      orElse: () => const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 16),
                    PTextField(
                      label: 'Search',
                      controller: _search,
                      hint: 'Name, email, number, ID or phone',
                      prefixIcon: Icons.search_rounded,
                      onChanged: (v) {
                        _debounce?.cancel();
                        _debounce = Timer(const Duration(milliseconds: 450), () {
                          _q = v.trim();
                          _refilter();
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 40,
                      child: ScrollRail(child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: <Widget>[
                          for (final f in _statusFilters)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(_chipLabel(f, stats.valueOrNull)),
                                selected: f.$1 == null ? _statuses.isEmpty : (_statuses.length == 1 && _statuses.contains(f.$1)),
                                showCheckmark: false,
                                onSelected: (_) {
                                  _statuses = f.$1 == null ? <String>{} : <String>{f.$1!};
                                  _refilter();
                                },
                              ),
                            ),
                        ],
                      )),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: <Widget>[
                              FilterChip(
                                label: const Text('Assigned to me'),
                                selected: _assignee == 'me',
                                showCheckmark: false,
                                onSelected: (on) {
                                  _assignee = on ? 'me' : null;
                                  _refilter();
                                },
                              ),
                              FilterChip(
                                label: const Text('Unassigned'),
                                selected: _assignee == 'none',
                                showCheckmark: false,
                                onSelected: (on) {
                                  _assignee = on ? 'none' : null;
                                  _refilter();
                                },
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.tune_rounded, size: 18),
                                label: Text(_ownerType != null || _country != null || _region.isNotEmpty ? 'More filters (on)' : 'More filters'),
                                onPressed: () => _moreFilters(meta),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Sort the list',
                          position: PopupMenuPosition.under,
                          initialValue: _sort,
                          onSelected: (v) {
                            _sort = v;
                            _refilter();
                          },
                          itemBuilder: (_) => <PopupMenuEntry<String>>[
                            for (final s in _sorts)
                              CheckedPopupMenuItem<String>(
                                value: s.$1,
                                checked: s.$1 == _sort,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(s.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(s.$3, style: TextStyle(fontSize: 11.5, color: context.mutedColor)),
                                  ],
                                ),
                              ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(context.radius(12)),
                              border: Border.all(color: context.pal.accent),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(Icons.swap_vert_rounded, size: 19, color: context.pal.accent),
                                const SizedBox(width: 6),
                                Text(_sortLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!_loading && _error == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 10),
                        child: Row(
                          children: <Widget>[
                            Text(plural(_total, 'application'), style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                            if (_filtered) ...<Widget>[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: _clearAll,
                                child: Text('Clear filters', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: context.pal.accent)),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverToBoxAdapter(child: ContentWidth(maxWidth: 900, child: SkeletonList(count: 4, height: 150, shrink: true, padding: EdgeInsets.only(top: 4))))
            else if (_error != null)
              SliverFillRemaining(hasScrollBody: false, child: ErrorState(error: _error!, onRetry: _refilter))
            else if (_items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'Nothing here',
                  message: 'No applications match these filters.',
                  actionLabel: _filtered ? 'Clear filters' : null,
                  onAction: _clearAll,
                ),
              )
            else ...<Widget>[
              SliverList.separated(
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) => ContentWidth(
                  maxWidth: 900,
                  child: _ApplicationTile(
                    item: _items[i],
                    ownerLabel: ownerLabel(_items[i].ownerType),
                    onClaim: () => _claim(_items[i]),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: _hasMore
                        ? PButton(
                            label: 'Load more',
                            kind: PButtonKind.outline,
                            small: true,
                            loading: _loadingMore,
                            onPressed: _loadingMore
                                ? null
                                : () {
                                    _page++;
                                    _load();
                                  },
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _chipLabel((String?, String) f, StaffStats? s) {
    if (s == null) return f.$2;
    final n = f.$1 == null ? s.total : s.byStatus[f.$1];
    return n == null ? f.$2 : '${f.$2} · $n';
  }
}

/// A number that opens the list behind it. The tile that matches the current filter is outlined.
class _CounterTile extends StatelessWidget {
  const _CounterTile({required this.label, required this.value, required this.icon, required this.onTap, required this.active, this.tint});

  final String label;
  final int value;
  final IconData icon;
  final Color? tint;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = tint ?? context.pal.accent;
    return PCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderColor: active ? c : null,
      color: active ? c.op(0.07) : null,
      child: Row(
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: c.op(0.14), borderRadius: BorderRadius.circular(context.radius(11))),
            child: Icon(icon, color: c, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1)),
                const SizedBox(height: 4),
                Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.mutedColor)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: context.mutedColor),
        ],
      ),
    );
  }
}

/// How long the queue has been waiting and how fast decisions are made. The oldest one opens when tapped.
class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.oldestWaitingSince, required this.averageDecisionHours, required this.onOpenOldest});

  final DateTime? oldestWaitingSince;
  final double? averageDecisionHours;
  final VoidCallback? onOpenOldest;

  @override
  Widget build(BuildContext context) {
    final waitingHours = oldestWaitingSince == null ? 0 : DateTime.now().difference(oldestWaitingSince!).inHours;
    final late = waitingHours > 48;
    return PCard(
      onTap: onOpenOldest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Icon(late ? Icons.warning_amber_rounded : Icons.schedule_rounded, color: late ? Brand.warning : context.mutedColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (oldestWaitingSince != null)
                  Text(
                    'Oldest submission has waited ${waitingLabel(waitingHours)}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: late ? Brand.warning : null),
                  ),
                if (averageDecisionHours != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('Decisions take ${waitingLabel(averageDecisionHours!.round())} on average.', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                  ),
              ],
            ),
          ),
          if (onOpenOldest != null) Text('Open it', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: context.pal.accent)),
        ],
      ),
    );
  }
}

class _ApplicationTile extends StatelessWidget {
  const _ApplicationTile({required this.item, required this.ownerLabel, required this.onClaim});

  final ApplicationSummary item;
  final String ownerLabel;
  final VoidCallback onClaim;

  Widget _fact(BuildContext context, IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 15, color: context.mutedColor),
        const SizedBox(width: 5),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = statusTint(item.statusColor);
    final place = <String>[if (item.region != null) item.region!, if (item.country != null) item.country!].join(', ');
    final name = item.applicantName.isEmpty ? item.applicantEmail : item.applicantName;
    final working = item.status == 'SUBMITTED' || item.status == 'PROCESSING';
    final canTake = item.reviewer == null && working;
    final docs = item.documentCount == 0 ? 0.0 : item.verifiedDocumentCount / item.documentCount;
    final late = working && item.waitingHours > 48;

    return PCard(
      onTap: () => context.push('/staff/${item.id}'),
      padding: const EdgeInsets.all(16),
      borderColor: late ? Brand.warning.op(0.6) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              PersonAvatar(PersonRef(email: item.applicantEmail, name: item.applicantName), size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    const SizedBox(height: 3),
                    Text(
                      <String>[item.applicationNumber, if (ownerLabel.isNotEmpty) ownerLabel].join(' · '),
                      style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(item.statusLabel, color: c, dense: true),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: <Widget>[
              if (item.applicantEmail.isNotEmpty) _fact(context, Icons.mail_outline_rounded, item.applicantEmail),
              if (item.phoneNumber != null && item.phoneNumber!.isNotEmpty) _fact(context, Icons.phone_outlined, item.phoneNumber!),
              if (place.isNotEmpty) _fact(context, Icons.place_outlined, place),
              if (item.numberOfProperties != null) _fact(context, Icons.apartment_rounded, plural(item.numberOfProperties!, 'property', 'properties')),
              if (item.submittedAt != null) _fact(context, Icons.event_available_outlined, 'Submitted ${formatDate(item.submittedAt)}'),
              if (item.submissionCount > 1) _fact(context, Icons.replay_rounded, 'Sent ${item.submissionCount} times'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text('${item.verifiedDocumentCount} of ${item.documentCount} documents verified', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.mutedColor)),
                        if (item.rejectedDocumentCount > 0) ...<Widget>[const SizedBox(width: 8), StatusPill('${item.rejectedDocumentCount} rejected', color: Brand.danger, dense: true)],
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(value: docs, minHeight: 6, color: Brand.success, backgroundColor: context.borderColor),
                    ),
                  ],
                ),
              ),
              if (working && item.submittedAt != null) ...<Widget>[
                const SizedBox(width: 14),
                Text('Waiting ${waitingLabel(item.waitingHours)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: late ? Brand.warning : context.mutedColor)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              if (item.reviewer != null)
                Expanded(child: _fact(context, Icons.assignment_ind_outlined, 'Reviewer: ${item.reviewer!.name}'))
              else
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: working ? const StatusPill('Unassigned', color: Brand.warning, dense: true) : _fact(context, Icons.assignment_ind_outlined, 'No reviewer'),
                  ),
                ),
              if (canTake) TextButton.icon(onPressed: onClaim, icon: const Icon(Icons.back_hand_outlined, size: 18), label: const Text('Take it')),
              TextButton(onPressed: () => context.push('/staff/${item.id}'), child: const Text('Open')),
            ],
          ),
        ],
      ),
    );
  }
}

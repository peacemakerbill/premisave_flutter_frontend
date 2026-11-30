import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/technician_models.dart';
import '../../roles/permissions.dart';
import '../../roles/role_registry.dart';
import '../../state/session_controller.dart';
import '../../state/technician_providers.dart';
import '../application/application_widgets.dart' show showImagePreview;
import 'technician_widgets.dart';

/// Staff: the technician applications waiting for review, with counters that open filtered lists.
class TechnicianReviewQueue extends ConsumerStatefulWidget {
  const TechnicianReviewQueue({super.key, this.embedded = false});

  /// True when the queue sits inside another page (the Applications tabs), so it brings no app bar of its own.
  final bool embedded;

  @override
  ConsumerState<TechnicianReviewQueue> createState() => _QueueState();
}

class _QueueState extends ConsumerState<TechnicianReviewQueue> {
  static const _filters = <(String, String, List<String>)>[
    ('all', 'All', <String>[]),
    ('waiting', 'Waiting', <String>['SUBMITTED']),
    ('review', 'In review', <String>['IN_REVIEW']),
    ('info', 'Action needed', <String>['INFO_REQUESTED']),
    ('approved', 'Approved', <String>['APPROVED']),
    ('rejected', 'Not approved', <String>['REJECTED']),
  ];

  static const _sorts = <(String, String)>[('newest', 'Newest'), ('oldest', 'Waiting longest'), ('updated', 'Recently updated')];

  final _search = TextEditingController();
  Timer? _debounce;
  final List<TechApplicationSummary> _items = <TechApplicationSummary>[];
  String _filter = 'waiting';
  String _sort = 'newest';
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

  List<String> get _statuses => _filters.firstWhere((f) => f.$1 == _filter).$3;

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
      final res = await ref.read(technicianRepositoryProvider).staffSearch(q: _search.text, statuses: _statuses, sort: _sort, page: _page);
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        _items.addAll(res.content);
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

  Future<void> _refresh() async {
    ref.invalidate(technicianStaffStatsProvider);
    await _load(reset: true);
  }

  void _choose(String f) {
    _filter = f;
    _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final stats = ref.watch(technicianStaffStatsProvider);
    final content = PageBody(
        onRefresh: _refresh,
        maxWidth: widget.embedded ? 900 : 1080,
        children: <Widget>[
          stats.maybeWhen(
            data: (s) => ResponsiveWrap(
              minItemWidth: 140,
              children: <Widget>[
                StatTile(label: 'Waiting', value: '${s.awaitingReview}', icon: Icons.hourglass_top_rounded, tint: const Color(0xFF2B6CB0), onTap: () => _choose('waiting')),
                StatTile(label: 'In review', value: '${s.inReview}', icon: Icons.manage_search_rounded, onTap: () => _choose('review')),
                StatTile(label: 'Action needed', value: '${s.infoRequested}', icon: Icons.mark_email_unread_outlined, tint: const Color(0xFFD98E04), onTap: () => _choose('info')),
                StatTile(label: 'Approved', value: '${s.approved}', icon: Icons.verified_rounded, tint: const Color(0xFF1E8E5A), onTap: () => _choose('approved')),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          const SizedBox(height: 14),
          PTextField(
            label: 'Search',
            controller: _search,
            hint: 'Name, email or application number',
            prefixIcon: Icons.search_rounded,
            textInputAction: TextInputAction.search,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), () => _load(reset: true));
            },
            onSubmitted: (_) => _load(reset: true),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: ScrollRail(child: ListView(
              scrollDirection: Axis.horizontal,
              children: <Widget>[
                for (final f in _filters) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(f.$2), selected: _filter == f.$1, onSelected: (_) => _choose(f.$1))),
                PopupMenuButton<String>(
                  tooltip: 'Sort',
                  onSelected: (v) {
                    _sort = v;
                    _load(reset: true);
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[for (final s in _sorts) CheckedPopupMenuItem<String>(value: s.$1, checked: _sort == s.$1, child: Text(s.$2))],
                  child: Padding(padding: const EdgeInsets.all(10), child: Row(children: <Widget>[const Icon(Icons.sort_rounded, size: 19), const SizedBox(width: 6), Text(_sorts.firstWhere((s) => s.$1 == _sort).$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))])),
                ),
              ],
            )),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const SkeletonList(shrink: true)
          else if (_error != null)
            ErrorState(error: _error!, onRetry: () => _load(reset: true))
          else if (_items.isEmpty)
            const EmptyState(icon: Icons.engineering_outlined, title: 'Nothing here', message: 'No technician applications match this filter.')
          else ...<Widget>[
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(plural(_total, 'application'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.mutedColor))),
            for (final a in _items) _Row(item: a, onTap: () => context.push('/technician-review/${Uri.encodeComponent(a.id)}')),
            if (_hasMore) Center(child: PButton(label: 'Show more', kind: PButtonKind.outline, loading: _loadingMore, onPressed: () { _page += 1; _load(); })),
          ],
        ],
    );
    if (widget.embedded) return content;
    return SubPage(title: 'Technician applications', fallbackRoute: '/home', body: content);
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.onTap});

  final TechApplicationSummary item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PCard(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          UserAvatar(initials: initialsOf(item.applicantName), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(children: <Widget>[
                  Expanded(child: Text(item.applicantName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
                  StatusPill(item.statusLabel, color: colorFromHex(item.statusColor), dense: true),
                ]),
                const SizedBox(height: 2),
                Text('${item.applicationNumber} · ${item.applicantEmail}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                const SizedBox(height: 8),
                ChipWrap(labels: <String>[for (final c in item.categories) techCategoryName(c)], icons: <IconData>[for (final c in item.categories) tradeIcon(c)], max: 4),
                const SizedBox(height: 8),
                Wrap(spacing: 14, runSpacing: 4, children: <Widget>[
                  MiniFact(Icons.folder_open_rounded, plural(item.documentCount, 'document')),
                  if ((item.city ?? '').isNotEmpty) MiniFact(Icons.place_outlined, item.city!),
                  if (item.submittedAt != null) MiniFact(Icons.schedule_rounded, 'Sent ${timeAgo(item.submittedAt)}'),
                  if (item.reviewerName != null) MiniFact(Icons.assignment_ind_outlined, item.reviewerName!),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================================================================================

/// Staff: one technician application with the applicant, work, skills, documents, history and the decisions.
class TechnicianReviewDetail extends ConsumerStatefulWidget {
  const TechnicianReviewDetail({super.key, required this.applicationId});

  final String applicationId;

  @override
  ConsumerState<TechnicianReviewDetail> createState() => _DetailState();
}

class _DetailState extends ConsumerState<TechnicianReviewDetail> {
  String? _busy;

  Future<void> _decide(String decision, {String? title, String? label, bool needsMessage = false, String? confirm, bool danger = false}) async {
    String? message;
    if (needsMessage) {
      message = await promptDialog(context, title: title ?? 'Message', label: label ?? 'Message to the applicant', required: true, confirmLabel: confirm ?? 'Send');
      if (message == null) return;
    } else if (confirm != null) {
      final ok = await confirmDialog(context, title: title ?? 'Are you sure?', message: label ?? '', confirmLabel: confirm, danger: danger);
      if (!ok) return;
    }
    setState(() => _busy = decision);
    try {
      await ref.read(technicianRepositoryProvider).decide(widget.applicationId, decision, message: message);
      ref.invalidate(technicianStaffApplicationProvider(widget.applicationId));
      ref.invalidate(technicianStaffStatsProvider);
      if (mounted) showToast(context, decision == 'APPROVE' ? 'Approved. The account is now a Technician account.' : 'Done');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _note() async {
    final text = await promptDialog(context, title: 'Internal note', label: 'Only staff see this', required: true, confirmLabel: 'Save note');
    if (text == null) return;
    setState(() => _busy = 'note');
    try {
      // A note keeps the status as it is and records the text for staff only.
      await ref.read(technicianRepositoryProvider).decide(widget.applicationId, 'NOTE', internalNote: text);
      ref.invalidate(technicianStaffApplicationProvider(widget.applicationId));
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(technicianStaffApplicationProvider(widget.applicationId));
    final meta = ref.watch(technicianMetaProvider);
    final canApprove = ref.watch(sessionProvider.select((s) => s.role)).can(Capability.approveTechnicians);
    return SubPage(
      title: 'Application',
      fallbackRoute: '/technician-review',
      body: AsyncBody<TechStaffApplication>(
        value: detail,
        onRetry: () => ref.invalidate(technicianStaffApplicationProvider(widget.applicationId)),
        builder: (d) {
          final a = d.application;
          final pal = context.pal;
          final open = !a.finalState && a.status != 'DRAFT';
          final names = meta.valueOrNull?.categoryLabel ?? techCategoryName;
          return PageBody(
            bottomPadding: 60,
            children: <Widget>[
              PCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(children: <Widget>[
                      UserAvatar(initials: initialsOf(d.applicantName), size: 54),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                          Text(d.applicantName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                          Text(d.applicantEmail, style: TextStyle(color: context.mutedColor)),
                          if (d.applicantPhone != null) Text(d.applicantPhone!, style: TextStyle(color: context.mutedColor)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                      StatusPill(a.statusLabel, color: colorFromHex(a.statusColor), dense: false),
                      StatusPill(a.applicationNumber, color: context.mutedColor, dense: false),
                      if (d.reviewerName != null) StatusPill('Reviewer: ${d.reviewerName}', color: pal.accent, icon: Icons.assignment_ind_outlined, dense: false),
                    ]),
                    if (a.latestReviewerMessage != null) ...<Widget>[const SizedBox(height: 12), InlineMessage(a.latestReviewerMessage!)],
                    if (open) ...<Widget>[
                      const SizedBox(height: 16),
                      Wrap(spacing: 10, runSpacing: 10, children: <Widget>[
                        if (a.status == 'SUBMITTED') PButton(label: 'Start review', icon: Icons.play_arrow_rounded, loading: _busy == 'START_REVIEW', onPressed: () => _decide('START_REVIEW')),
                        if (canApprove) PButton(label: 'Approve', icon: Icons.verified_rounded, loading: _busy == 'APPROVE', onPressed: () => _decide('APPROVE', title: 'Approve ${d.applicantName}?', label: 'Their account becomes a Technician account and they can take jobs. They need to sign in again.', confirm: 'Approve')),
                        PButton(label: 'Ask for changes', icon: Icons.mark_email_unread_outlined, kind: PButtonKind.outline, loading: _busy == 'REQUEST_INFO', onPressed: () => _decide('REQUEST_INFO', title: 'Ask for changes', label: 'What does the applicant need to fix or add?', needsMessage: true, confirm: 'Send')),
                        if (canApprove) PButton(label: 'Reject', icon: Icons.block_rounded, kind: PButtonKind.danger, loading: _busy == 'REJECT', onPressed: () => _decide('REJECT', title: 'Reject this application', label: 'Why is it not approved? The applicant sees this.', needsMessage: true, confirm: 'Reject')),
                      ]),
                      if (!canApprove) const Padding(padding: EdgeInsets.only(top: 10), child: InlineMessage('Administrators, operations and finance give the final decision. You can start a review and ask for changes.')),
                    ],
                  ],
                ),
              ),
              const SectionHeader('Work'),
              PCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  ChipWrap(labels: <String>[for (final c in a.categories) names(c)], icons: <IconData>[for (final c in a.categories) tradeIcon(c)]),
                  const SizedBox(height: 12),
                  Fact('Headline', a.headline),
                  Fact('Business', a.businessName),
                  Fact('Experience', a.yearsExperience == null ? null : plural(a.yearsExperience!, 'year')),
                  Fact('Based at', a.baseAddress),
                  Fact('Travels up to', a.serviceRadiusKm == null ? null : '${a.serviceRadiusKm} km'),
                  Fact('Call-out fee', a.callOutFee == null ? null : jobMoney(a.callOutFee, a.currency ?? 'USD')),
                  Fact('Per hour', a.hourlyRate == null ? null : jobMoney(a.hourlyRate, a.currency ?? 'USD')),
                  if (a.bio != null) ...<Widget>[const SizedBox(height: 8), Text(a.bio!, style: const TextStyle(height: 1.5))],
                ]),
              ),
              if (a.skills.isNotEmpty) ...<Widget>[const SectionHeader('Skills'), PCard(child: SkillLevelChips(skills: a.skills))],
              SectionHeader('Documents (${a.documents.length})'),
              PCard(
                child: a.documents.isEmpty
                    ? const EmptyState(icon: Icons.folder_off_outlined, title: 'No documents', message: 'The applicant has not added any proof.')
                    : Column(children: <Widget>[for (final doc in a.documents) _Doc(applicationId: a.id, doc: doc)]),
              ),
              const SectionHeader('History'),
              PCard(
                child: Column(children: <Widget>[
                  for (final e in a.events.reversed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                        Icon(Icons.circle, size: 10, color: pal.accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                            Text(e.statusLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                            if (e.message.isNotEmpty) Text(e.message, style: TextStyle(color: context.mutedColor, height: 1.35)),
                            Text('${e.actorName == null ? '' : '${e.actorName} · '}${formatDateTime(e.at)}', style: TextStyle(fontSize: 12, color: context.mutedColor)),
                          ]),
                        ),
                      ]),
                    ),
                ]),
              ),
              Row(children: <Widget>[
                const Expanded(child: SectionHeader('Internal notes')),
                if (open) TextButton.icon(onPressed: _busy == null ? _note : null, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add note')),
              ]),
              PCard(
                child: d.notes.isEmpty
                    ? Text('No notes yet.', style: TextStyle(color: context.mutedColor))
                    : Column(children: <Widget>[
                        for (final n in d.notes.reversed)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                              Text('${n.authorName} · ${n.authorRole}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                              Text(n.text, style: const TextStyle(height: 1.4)),
                              Text(timeAgo(n.at), style: TextStyle(fontSize: 12, color: context.mutedColor)),
                            ]),
                          ),
                      ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Doc extends ConsumerWidget {
  const _Doc({required this.applicationId, required this.doc});

  final String applicationId;
  final TechDocument doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(technicianRepositoryProvider);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(doc.isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined),
      title: Text(doc.typeLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text('${doc.description == null ? '' : '${doc.description} · '}${doc.fileName}'),
      trailing: doc.isImage
          ? TextButton(onPressed: () => showImagePreview(context, doc.fileName, () => repo.downloadStaffDocument(applicationId, doc.id)), child: const Text('View'))
          : const Text('PDF'),
      onTap: doc.isImage ? () => showImagePreview(context, doc.fileName, () => repo.downloadStaffDocument(applicationId, doc.id)) : null,
    );
  }
}

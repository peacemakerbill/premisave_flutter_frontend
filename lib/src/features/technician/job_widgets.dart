import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/call_models.dart';
import '../../data/models/technician_models.dart';
import '../../state/call_controller.dart';
import '../../state/messenger_controller.dart';
import '../../state/technician_providers.dart';
import 'technician_widgets.dart';

/// Everything that shows jobs has to refresh after a change, so one call does all of it.
void refreshJobData(WidgetRef ref, [String? jobId]) {
  if (jobId != null) ref.invalidate(technicianJobProvider(jobId));
  ref.invalidate(technicianJobsProvider('technician'));
  ref.invalidate(technicianJobsProvider('customer'));
  ref.invalidate(technicianDashboardProvider);
  ref.invalidate(customerJobSummaryProvider);
}

/// The jobs the person has to do something about.
bool jobNeedsMe(JobModel j) => j.actions.any((a) => const <String>{'QUOTE', 'COUNTER', 'ACCEPT_OFFER', 'START', 'DONE', 'PAY', 'RATE'}.contains(a));

/// Opens a private chat with the other person on a job.
Future<void> messageOtherParty(BuildContext context, WidgetRef ref, String? userId) async {
  if (userId == null || userId.isEmpty) return;
  try {
    final chatId = await ref.read(messengerProvider.notifier).startPrivateChat(userId);
    if (context.mounted) context.go('/messages/chat/${Uri.encodeComponent(chatId)}');
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

Future<void> callOtherParty(BuildContext context, WidgetRef ref, String? userId, CallMedia media) async {
  if (userId == null || userId.isEmpty) return;
  try {
    final chatId = await ref.read(messengerProvider.notifier).startPrivateChat(userId);
    await ref.read(callProvider.notifier).startCall(chatId, media);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

/// One job in a list.
class JobTile extends StatelessWidget {
  const JobTile({super.key, required this.job, required this.onTap});

  final JobModel job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final needs = jobNeedsMe(job);
    final amount = job.agreedAmount ?? job.latestOffer?.amount;
    return PCard(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: 12),
      borderColor: needs ? pal.accent.op(0.55) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          IconBadge(tradeIcon(job.category), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(child: Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
                    if (job.isUrgent) Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Icons.priority_high_rounded, size: 18, color: pal.bad)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [job.asTechnician ? job.customerName : job.technicianName, if (job.where.isNotEmpty) job.where].where((e) => e.isNotEmpty).join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: context.mutedColor),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    JobStatusPill(job),
                    if (amount != null) Text(jobMoney(amount, job.currency), style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(timeAgo(job.updatedAt ?? job.createdAt), style: TextStyle(fontSize: 12, color: context.mutedColor)),
                  ],
                ),
                if (needs) ...<Widget>[
                  const SizedBox(height: 8),
                  Row(children: <Widget>[Icon(Icons.touch_app_rounded, size: 15, color: pal.accent), const SizedBox(width: 5), Text(_nextStep(job), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: pal.accent))]),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.mutedColor),
        ],
      ),
    );
  }

  /// The one thing this person should do next, in plain words.
  static String _nextStep(JobModel j) {
    if (j.can('PAY')) return 'Pay for the finished work';
    if (j.can('RATE')) return 'Rate the work';
    if (j.can('DONE')) return 'Mark the work as done';
    if (j.can('START')) return 'Start the work';
    if (j.can('ACCEPT_OFFER')) return 'Reply to the price offer';
    if (j.can('QUOTE')) return 'Send your price';
    if (j.can('COUNTER')) return 'Reply with a price';
    return 'Needs your attention';
  }
}

/// The jobs as one side of them, with filters for what needs doing, what is open, done and closed. Newest first.
class JobsList extends ConsumerStatefulWidget {
  const JobsList({super.key, required this.as, this.emptyTitle, this.emptyMessage, this.emptyAction, this.onEmptyAction, this.initialFilter});

  /// `technician` for jobs given to me, `customer` for jobs I asked for.
  final String as;

  /// The stage to show first, for example `requested` or `progress`, when a card on the dashboard opened the list.
  final String? initialFilter;
  final String? emptyTitle;
  final String? emptyMessage;
  final String? emptyAction;
  final VoidCallback? onEmptyAction;

  @override
  ConsumerState<JobsList> createState() => _JobsListState();
}

class _JobsListState extends ConsumerState<JobsList> {
  String _filter = 'all';

  static const _filters = <(String, String)>[
    ('all', 'All'),
    ('needs', 'Needs me'),
    ('open', 'Open'),
    ('requested', 'New requests'),
    ('negotiating', 'Talking price'),
    ('agreed', 'To start'),
    ('progress', 'In progress'),
    ('payment', 'Waiting for payment'),
    ('done', 'Completed'),
    ('closed', 'Closed'),
  ];

  @override
  void initState() {
    super.initState();
    final first = widget.initialFilter;
    if (first != null && _filters.any((f) => f.$1 == first)) _filter = first;
  }

  @override
  void didUpdateWidget(covariant JobsList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A card on the dashboard asked for a stage while this list was already open.
    final next = widget.initialFilter;
    if (next != null && next != oldWidget.initialFilter && _filters.any((f) => f.$1 == next)) {
      setState(() {
        _filter = next;
      });
    }
  }

  bool _keep(JobModel j) {
    switch (_filter) {
      case 'needs':
        return jobNeedsMe(j);
      case 'open':
        return j.isOpen;
      case 'requested':
        return j.status == 'REQUESTED';
      case 'negotiating':
        return j.status == 'NEGOTIATING';
      case 'agreed':
        return j.status == 'AGREED';
      case 'progress':
        return j.status == 'IN_PROGRESS';
      case 'payment':
        return j.status == 'WORK_DONE';
      case 'done':
        return j.status == 'COMPLETED';
      case 'closed':
        return j.status == 'DECLINED' || j.status == 'CANCELLED';
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobs = ref.watch(technicianJobsProvider(widget.as));
    return AsyncBody<List<JobModel>>(
        value: jobs,
        onRetry: () => ref.invalidate(technicianJobsProvider(widget.as)),
        loading: const SkeletonList(),
        builder: (all) {
          final sorted = <JobModel>[...all]..sort((a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(0)).compareTo(a.updatedAt ?? a.createdAt ?? DateTime(0)));
          final shown = sorted.where(_keep).toList();
          int count(String f) {
            final saved = _filter;
            _filter = f;
            final n = sorted.where(_keep).length;
            _filter = saved;
            return n;
          }

          return PageBody(
            onRefresh: () async {
              ref.invalidate(technicianJobsProvider(widget.as));
              await ref.read(technicianJobsProvider(widget.as).future).then<Object?>((v) => v, onError: (_) => null);
            },
            children: <Widget>[
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: <Widget>[
                    for (final f in _filters)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(f.$1 == 'all' ? f.$2 : '${f.$2} (${count(f.$1)})'),
                          selected: _filter == f.$1,
                          onSelected: (_) => setState(() => _filter = f.$1),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                EmptyState(
                  icon: Icons.handyman_outlined,
                  title: _filter == 'all' ? (widget.emptyTitle ?? 'No jobs yet') : 'Nothing here',
                  message: _filter == 'all' ? widget.emptyMessage : 'No jobs match this filter.',
                  actionLabel: _filter == 'all' ? widget.emptyAction : null,
                  onAction: _filter == 'all' ? widget.onEmptyAction : null,
                )
              else
                for (final j in shown) JobTile(job: j, onTap: () => context.push('/jobs/${Uri.encodeComponent(j.id)}')),
            ],
          );
        },
    );
  }
}

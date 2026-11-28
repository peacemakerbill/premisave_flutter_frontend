import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/utils/formatters.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/models/technician_models.dart';
import '../../../roles/role.dart';
import '../../../state/session_controller.dart';
import '../../../state/technician_providers.dart';
import '../../technician/availability_card.dart';
import '../../technician/job_stage_card.dart';
import '../../technician/job_widgets.dart';
import '../../technician/technician_widgets.dart';
import '../shared/overview_widgets.dart';

/// A technician's day at a glance: how much they earned, what needs an answer today, and how customers rate them.
class TechnicianOverview extends ConsumerWidget {
  const TechnicianOverview({super.key, this.compactLinks = false});

  /// Inside the Work hub the tabs are right there, so the shortcut buttons are left out.
  final bool compactLinks;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(technicianDashboardProvider);
    ref.invalidate(myTechnicianProvider);
    await ref.read(technicianDashboardProvider.future).then<Object?>((v) => v, onError: (_) => null);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider).user;
    final dash = ref.watch(technicianDashboardProvider);

    String money(TechDashboard d, double v) => overviewMoney(v, d.currency);

    return PageBody(
      bottomPadding: 48,
      onRefresh: () => _refresh(ref),
      children: <Widget>[
        OverviewHero(
          role: Role.technician,
          user: user,
          message: 'Your jobs, your earnings and your ratings in one view.',
          metrics: <OverviewMetric>[
            OverviewMetric('Earned this month', overviewFigure(dash, (TechDashboard d) => money(d, d.earningsThisMonth)), dash.hasValue ? '${money(dash.value!, dash.value!.earningsTotal)} in total' : '', onTap: () => context.go('/wallet')),
            OverviewMetric('Open jobs', overviewFigure(dash, (TechDashboard d) => '${d.open}'), dash.hasValue ? (dash.value!.newRequests > 0 ? '${plural(dash.value!.newRequests, 'new request')}' : 'No new requests') : '', onTap: () => context.go('/work?tab=jobs')),
            OverviewMetric(
              'Rating',
              overviewFigure(dash, (TechDashboard d) => d.ratingCount == 0 ? 'New' : d.ratingAverage.toStringAsFixed(1)),
              dash.hasValue ? '${plural(dash.value!.ratingCount, 'review')}' : '',
              onTap: () => context.go('/work?tab=profile'),
            ),
          ],
          actions: compactLinks
              ? const <Widget>[]
              : <Widget>[
                  HeroAction(label: 'My jobs', icon: Icons.handyman_outlined, onPressed: () => context.go('/work?tab=jobs')),
                  HeroAction(label: 'Wallet', icon: Icons.account_balance_wallet_outlined, filled: false, onPressed: () => context.go('/wallet')),
                ],
        ),
        const SizedBox(height: 14),
        const AvailabilityCard(),
        OverviewBlock(
          title: 'Your jobs',
          child: OverviewLoad<TechDashboard>(
            value: dash,
            onRetry: () => ref.invalidate(technicianDashboardProvider),
            builder: (d) => ResponsiveWrap(
              minItemWidth: 156,
              children: <Widget>[
                JobStageCard(label: 'New requests', count: d.newRequests, icon: Icons.mark_email_unread_outlined, tint: const Color(0xFF2B6CB0), caption: 'Send a price', onTap: () => context.go('/work?tab=jobs&status=requested')),
                JobStageCard(label: 'Talking price', count: d.negotiating, icon: Icons.forum_outlined, tint: const Color(0xFF6B5BD2), caption: 'Waiting for a reply', onTap: () => context.go('/work?tab=jobs&status=negotiating')),
                JobStageCard(label: 'To start', count: d.toStart, icon: Icons.handshake_outlined, tint: const Color(0xFF0F8B8D), caption: 'Price agreed', onTap: () => context.go('/work?tab=jobs&status=agreed')),
                JobStageCard(label: 'In progress', count: d.inProgress, icon: Icons.build_rounded, tint: const Color(0xFFD9822B), caption: 'Being worked on', onTap: () => context.go('/work?tab=jobs&status=progress')),
                JobStageCard(label: 'Waiting for payment', count: d.awaitingPayment, icon: Icons.hourglass_top_rounded, tint: const Color(0xFFC2410C), caption: d.awaitingAmount > 0 ? money(d, d.awaitingAmount) : 'Work done', onTap: () => context.go('/work?tab=jobs&status=payment')),
                JobStageCard(label: 'Completed', count: d.completed, icon: Icons.verified_rounded, tint: const Color(0xFF2F855A), caption: 'All time', onTap: () => context.go('/work?tab=jobs&status=done')),
              ],
            ),
          ),
        ),
        OverviewColumns(
          left: OverviewBlock(
            title: 'Earnings',
            subtitle: 'Paid jobs over the last 6 months',
            child: OverviewLoad<TechDashboard>(
              value: dash,
              onRetry: () => ref.invalidate(technicianDashboardProvider),
              builder: (d) => d.months.isEmpty
                  ? const EmptyState(icon: Icons.bar_chart_rounded, title: 'No earnings yet', message: 'Your paid jobs show here.')
                  : OverviewBarChart(
                      values: <num>[for (final m in d.months) m.amount],
                      labels: <String>[for (final m in d.months) m.label],
                      tooltip: (v) => overviewMoney(v, d.currency),
                    ),
            ),
          ),
          right: OverviewBlock(
            title: 'Up next',
            actionLabel: 'All jobs',
            onAction: () => context.go('/work?tab=jobs'),
            child: OverviewLoad<TechDashboard>(
              value: dash,
              onRetry: () => ref.invalidate(technicianDashboardProvider),
              builder: (d) => d.upNext.isEmpty
                  ? const EmptyState(icon: Icons.event_available_outlined, title: 'Nothing waiting', message: 'Turn on Available and customers near you can ask you for jobs.')
                  : Column(children: <Widget>[for (final j in d.upNext.take(4)) JobTile(job: j, onTap: () => context.push('/jobs/${Uri.encodeComponent(j.id)}'))]),
            ),
          ),
        ),
        OverviewBlock(
          title: 'What customers say',
          child: OverviewLoad<TechDashboard>(
            value: dash,
            onRetry: () => ref.invalidate(technicianDashboardProvider),
            builder: (d) => d.recentReviews.isEmpty
                ? const EmptyState(icon: Icons.star_outline_rounded, title: 'No reviews yet', message: 'After each job the customer can rate your work.')
                : Column(children: <Widget>[for (final r in d.recentReviews.take(5)) ReviewTile(r)]),
          ),
        ),
      ],
    );
  }
}

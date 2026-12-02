import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../state/technician_providers.dart';
import '../overview/technician/technician_overview.dart';
import '../shared/hub.dart';
import 'job_widgets.dart';
import 'my_technician_profile.dart';
import 'request_job_sheet.dart';
import 'technician_finder.dart';

/// Everything a technician does: the dashboard, the jobs they were given and their public profile.
class WorkHubScreen extends StatelessWidget {
  const WorkHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return HubPage(
      title: 'Work',
      tabs: <HubTab>[
        HubTab('Dashboard', Icons.dashboard_outlined, (_) => const TechnicianOverview(compactLinks: true)),
        HubTab(
          'Jobs',
          Icons.handyman_outlined,
          (context) => JobsList(
            as: 'technician',
            initialFilter: GoRouterState.of(context).uri.queryParameters['status'],
            emptyTitle: 'No jobs yet',
            emptyMessage: 'Set your status to Available. Customers near you can then ask you for jobs, and they show up here.',
          ),
        ),
        HubTab('Profile', Icons.badge_outlined, (_) => const MyTechnicianProfileTab()),
      ],
    );
  }
}

/// Repairs for home owners and tenants: the jobs they asked for, and finding someone new.
class RepairsHubScreen extends ConsumerWidget {
  const RepairsHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return HubPage(
      title: 'Repairs',
      tabs: <HubTab>[
        HubTab('My repairs', Icons.build_circle_outlined, (_) => const _MyRepairs()),
        HubTab('Find a technician', Icons.person_search_outlined, (_) => const TechnicianFinder()),
      ],
    );
  }
}

class _MyRepairs extends ConsumerWidget {
  const _MyRepairs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(customerJobSummaryProvider);
    return Column(
      children: <Widget>[
        summary.maybeWhen(
          data: (s) => s.needsAction == 0
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: InlineMessage(
                    [
                      if (s.needsYourReply > 0) '${plural(s.needsYourReply, 'job')} waiting for your reply',
                      if (s.waitingToBePaid > 0) '${plural(s.waitingToBePaid, 'finished job')} to pay',
                      if (s.toRate > 0) '${plural(s.toRate, 'job')} to rate',
                    ].join(', '),
                    kind: MessageKind.warning,
                  ),
                ),
          orElse: () => const SizedBox.shrink(),
        ),
        Expanded(
          child: JobsList(
            as: 'customer',
            emptyTitle: 'No repairs yet',
            emptyMessage: 'Find a technician near you, tell them what needs fixing, agree a price and pay when it is done.',
            emptyAction: 'Find a technician',
            onEmptyAction: () => DefaultTabController.of(context).animateTo(1),
          ),
        ),
      ],
    );
  }
}

/// Opens the finder from anywhere with a draft, for example from a maintenance request.
void findTechnicianFor(BuildContext context, JobDraft draft) => context.push(draft.link);

/// The page behind /technicians: the finder on its own, carrying a draft job.
class TechnicianFinderPage extends StatelessWidget {
  const TechnicianFinderPage({super.key, required this.draft});

  final JobDraft draft;

  @override
  Widget build(BuildContext context) => SubPage(title: 'Find a technician', fallbackRoute: '/repairs', body: TechnicianFinder(draft: draft));
}

import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/widgets/widgets.dart';
import '../technician/technician_review_screens.dart';
import 'review_queue_screen.dart';

/// Every application waiting for staff in one place, in two tabs: home owners first, then technicians. Each tab keeps its own
/// search, filters and place in the list while the other is open.
class ApplicationsHub extends StatelessWidget {
  const ApplicationsHub({super.key, this.initialTab = ApplicationsTab.homeOwners});

  final ApplicationsTab initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab.index,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            // The title and the tabs sit in the same column as the lists below them, not against the side menu.
            const ContentWidth(maxWidth: 900, child: PageTitle('Applications', subtitle: 'Review home owners and technicians who have applied.')),
            ContentWidth(
              maxWidth: 900,
              padding: EdgeInsets.symmetric(horizontal: context.isCompact ? 0 : Brand.gutter - 12),
              child: const PTabBar(tabs: <Tab>[Tab(text: 'Home owner applications'), Tab(text: 'Technician applications')]),
            ),
            const Expanded(
              child: TabBarView(
                children: <Widget>[
                  _Keep(child: ReviewQueueScreen(embedded: true)),
                  _Keep(child: TechnicianReviewQueue(embedded: true)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The tabs of [ApplicationsHub], in the order they appear.
enum ApplicationsTab { homeOwners, technicians }

/// Keeps a tab built while the other one is open, so its filters and loaded pages are not thrown away.
class _Keep extends StatefulWidget {
  const _Keep({required this.child});

  final Widget child;

  @override
  State<_Keep> createState() => _KeepState();
}

class _KeepState extends State<_Keep> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

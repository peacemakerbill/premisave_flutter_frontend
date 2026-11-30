import 'package:flutter/material.dart';

import '../../core/widgets/widgets.dart';
import '../technician/technician_review_screens.dart';
import 'review_queue_screen.dart';

/// Every application waiting for staff in one place, in two tabs: technicians and home owners. Each tab keeps its own
/// search, filters and place in the list while the other is open.
class ApplicationsHub extends StatelessWidget {
  const ApplicationsHub({super.key, this.initialTab = ApplicationsTab.technicians});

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
            const PageTitle('Applications', subtitle: 'Review technicians and home owners who have applied.'),
            const PTabBar(tabs: <Tab>[Tab(text: 'Technician applications'), Tab(text: 'Home owner applications')]),
            const Expanded(
              child: TabBarView(
                children: <Widget>[
                  _Keep(child: TechnicianReviewQueue(embedded: true)),
                  _Keep(child: ReviewQueueScreen(embedded: true)),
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
enum ApplicationsTab { technicians, homeOwners }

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

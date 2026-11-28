import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/widgets/widgets.dart';

/// One entry of a hub's menu: a name, an icon and the screen it opens.
class HubTab {
  const HubTab(this.label, this.icon, this.builder);

  final String label;
  final IconData icon;
  final WidgetBuilder builder;
}

/// The tab a link such as /finance?tab=to-resolve asks for. The value is a tab's name with spaces as dashes, or its number.
int? _wantedTab(BuildContext context, List<HubTab> tabs) {
  String? raw;
  try {
    raw = GoRouterState.of(context).uri.queryParameters['tab'];
  } catch (_) {
    return null;
  }
  if (raw == null || raw.isEmpty) return null;
  final number = int.tryParse(raw);
  if (number != null) return number;
  String flat(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final want = flat(raw);
  for (var i = 0; i < tabs.length; i++) {
    if (flat(tabs[i].label) == want) return i;
  }
  return null;
}

/// A section of the app with its own menu: a title and a scrollable row of tabs, one screen each. Wallet, listings,
/// bookings, property management and the rest are hubs, so every feature of a service is one tap from its menu.
class HubPage extends StatelessWidget {
  const HubPage({super.key, required this.title, required this.tabs, this.actions, this.initialIndex = 0});

  final String title;
  final List<HubTab> tabs;
  final List<Widget>? actions;
  final int initialIndex;

  @override
  Widget build(BuildContext context) {
    final wanted = _wantedTab(context, tabs);
    return DefaultTabController(
      length: tabs.length,
      initialIndex: (wanted ?? initialIndex).clamp(0, tabs.length - 1),
      child: _HubSync(
        tabs: tabs,
        initialIndex: initialIndex,
        child: PScaffold(
          appBar: AppBar(
            automaticallyImplyLeading: Navigator.of(context).canPop(),
            title: Text(title, style: context.display(size: 22, weight: FontWeight.w800, spacing: -0.6)),
            centerTitle: false,
            elevation: 0,
            scrolledUnderElevation: 0,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            actions: actions,
            bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              dividerColor: context.borderColor,
              labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
              tabs: <Widget>[
                for (final t in tabs) Tab(height: 46, icon: Icon(t.icon, size: 18), text: t.label, iconMargin: const EdgeInsets.only(bottom: 2)),
              ],
            ),
          ),
          body: TabBarView(
            children: <Widget>[for (final t in tabs) Builder(builder: t.builder)],
          ),
        ),
      ),
    );
  }
}

/// Keeps the open tab and the address in step, in both directions.
///
/// A link to a tab, for example a card on a dashboard that opens the jobs, moves the tab even when the hub is already
/// open on another one. And when the person picks a tab by hand, the address follows, so the same link sent again is
/// a change again and not a link to where the address already says they are.
class _HubSync extends StatefulWidget {
  const _HubSync({required this.tabs, required this.initialIndex, required this.child});

  final List<HubTab> tabs;
  final int initialIndex;
  final Widget child;

  @override
  State<_HubSync> createState() => _HubSyncState();
}

class _HubSyncState extends State<_HubSync> {
  TabController? _controller;
  String? _seenLink;

  Uri? _uri() {
    try {
      return GoRouterState.of(context).uri;
    } catch (_) {
      return null;
    }
  }

  int _clamp(int i) => i.clamp(0, widget.tabs.length - 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = DefaultTabController.of(context);
    if (!identical(c, _controller)) {
      _controller?.removeListener(_onTab);
      _controller = c;
      c.addListener(_onTab);
    }
    final link = _uri()?.toString() ?? '';
    if (link == _seenLink) return;
    final first = _seenLink == null;
    _seenLink = link;
    final want = _wantedTab(context, widget.tabs);
    if (first || want == null) return;
    final target = _clamp(want);
    if (target == c.index) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) c.animateTo(target);
    });
  }

  void _onTab() {
    final c = _controller;
    if (c == null || c.indexIsChanging || !mounted) return;
    final want = _clamp(_wantedTab(context, widget.tabs) ?? widget.initialIndex);
    if (want == c.index) return;
    final uri = _uri();
    if (uri == null) return;
    final label = widget.tabs[_clamp(c.index)].label;
    final slug = label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final next = Uri(path: uri.path, queryParameters: <String, String>{'tab': slug}).toString();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go(next);
    });
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTab);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../state/messenger_controller.dart';
import '../../state/session_controller.dart';
import 'nav.dart';

/// Frame around every signed-in screen: bottom bar on phones, side rail on wide screens.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    // Watching the unread count also starts the live messenger connection for as long as someone is signed in.
    final unread = ref.watch(messengerUnreadProvider);
    ref.listen<int>(messengerProvider.select((s) => s.noticeSeq), (prev, next) {
      final text = ref.read(messengerProvider).notice;
      if (text != null && text.isNotEmpty) showToast(context, text, error: true);
    });
    final wide = context.isWide;
    final overflow = wide ? const <NavDest>[] : overflowFor(session.role);
    final dests = wide ? destinationsFor(session.role) : phoneDestinationsFor(session.role);
    var index = dests.indexWhere((d) => d.matches(location));
    if (index < 0 && overflow.any((d) => d.matches(location))) index = dests.length - 1;
    if (index < 0) index = 0;
    final moreHasMessages = overflow.any((d) => d.path == '/messages');

    Widget iconFor(NavDest d, bool selected) {
      final icon = Icon(selected ? d.selectedIcon : d.icon);
      final showsUnread = d.path == '/messages' || (d.path == '/more' && moreHasMessages);
      if (!showsUnread || unread <= 0) return icon;
      return Badge(label: Text(unread > 99 ? '99+' : '$unread'), child: icon);
    }

    void go(int i) {
      if (i != index) context.go(dests[i].path);
    }

    if (wide) {
      final extended = MediaQuery.of(context).size.width >= 1240;
      return PScaffold(
        body: Row(
          children: <Widget>[
            _ScrollingRail(
              child: NavigationRail(
              selectedIndex: index,
              onDestinationSelected: go,
              extended: extended,
              minExtendedWidth: 220,
              labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.fromLTRB(12, 22, 12, 22),
                child: extended
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          BrandMark(size: 34, onDark: context.isDark, ink: context.isDark ? null : context.pal.accent),
                          const SizedBox(width: 10),
                          Text('premisave', style: context.display(size: 19, weight: FontWeight.w800, spacing: -0.6)),
                        ],
                      )
                    : BrandMark(size: 34, onDark: context.isDark, ink: context.isDark ? null : context.pal.accent),
              ),
              destinations: <NavigationRailDestination>[
                for (final d in dests)
                  NavigationRailDestination(
                    icon: iconFor(d, false),
                    selectedIcon: iconFor(d, true),
                    label: Text(d.label),
                  ),
              ],
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(30),
                      onTap: () => context.go('/account'),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: UserAvatar(
                          initials: session.user?.initials ?? 'P',
                          imageUrl: session.user?.profilePictureUrl,
                          size: 38,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )),
            VerticalDivider(width: 1, color: context.borderColor),
            Expanded(child: child),
          ],
        ),
      );
    }

    // An open chat or status takes the whole screen on a phone, like in any messenger.
    final immersive = location.startsWith('/messages/chat/') || location.startsWith('/messages/status/user/') || location == '/messages/status/mine';
    if (immersive) return PScaffold(body: child);

    return PScaffold(
      body: child,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: context.borderColor))),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: go,
          labelBehavior: dests.length > 5
              ? NavigationDestinationLabelBehavior.onlyShowSelected
              : NavigationDestinationLabelBehavior.alwaysShow,
          destinations: <NavigationDestination>[
            for (final d in dests)
              NavigationDestination(
                icon: iconFor(d, false),
                selectedIcon: iconFor(d, true),
                label: d.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// The side menu of a wide screen. When there are more entries than the window is tall (an administrator has eleven), the
/// menu scrolls instead of overflowing, and it still fills the height when there is room so the profile picture stays at
/// the bottom.
class _ScrollingRail extends StatelessWidget {
  const _ScrollingRail({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: IntrinsicHeight(child: child),
        ),
      ),
    );
  }
}

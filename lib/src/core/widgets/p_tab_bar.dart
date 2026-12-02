import 'package:material_ui/material_ui.dart';

import 'chip_rail.dart';

/// The tab bar used everywhere in the app. It always scrolls sideways, so a long list of tabs (Finance, Wallet and the
/// rest) never gets cut off: tabs keep their natural width and start from the left, the bar can be dragged or swiped,
/// and an arrow button appears on the side where more tabs are hidden, so a mouse reaches them as easily as a finger.
///
/// It takes the same arguments as [TabBar] for the parts the app uses, and can sit in an [AppBar.bottom].
class PTabBar extends StatelessWidget implements PreferredSizeWidget {
  const PTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.onTap,
    this.dividerColor,
    this.labelColor,
    this.unselectedLabelColor,
    this.indicatorColor,
    this.labelStyle,
    this.unselectedLabelStyle,
  });

  final List<Widget> tabs;
  final TabController? controller;
  final ValueChanged<int>? onTap;
  final Color? dividerColor;
  final Color? labelColor;
  final Color? unselectedLabelColor;
  final Color? indicatorColor;
  final TextStyle? labelStyle;
  final TextStyle? unselectedLabelStyle;

  TabBar _bar() => TabBar(
        tabs: tabs,
        controller: controller,
        onTap: onTap,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        dividerColor: dividerColor,
        labelColor: labelColor,
        unselectedLabelColor: unselectedLabelColor,
        indicatorColor: indicatorColor,
        labelStyle: labelStyle,
        unselectedLabelStyle: unselectedLabelStyle,
      );

  @override
  Size get preferredSize => _bar().preferredSize;

  @override
  Widget build(BuildContext context) => ScrollRail(child: _bar());
}

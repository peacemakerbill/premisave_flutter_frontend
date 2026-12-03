import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/route_models.dart';
import 'geo_math.dart';
import 'nav_target.dart';

/// The directions sheet: where from and to, how to travel, the routes found and the list of turns.
class RoutePanel extends StatelessWidget {
  const RoutePanel({
    super.key,
    required this.destination,
    required this.originLabel,
    required this.originIsMe,
    required this.mode,
    required this.routes,
    required this.loadingModes,
    required this.errors,
    required this.routeIndex,
    required this.showSteps,
    required this.canStart,
    required this.startHint,
    required this.onClose,
    required this.onMode,
    required this.onRoute,
    required this.onChangeOrigin,
    required this.onUseMyLocation,
    required this.onSwap,
    required this.onToggleSteps,
    required this.onStart,
    required this.onOpenExternal,
    required this.onTransit,
    required this.onRetry,
  });

  final NavTarget destination;
  final String originLabel;
  final bool originIsMe;
  final TravelMode mode;
  final Map<TravelMode, List<RouteInfo>> routes;
  final Set<TravelMode> loadingModes;
  final Map<TravelMode, String> errors;
  final int routeIndex;
  final bool showSteps;
  final bool canStart;
  final String? startHint;
  final VoidCallback onClose;
  final ValueChanged<TravelMode> onMode;
  final ValueChanged<int> onRoute;
  final VoidCallback onChangeOrigin;
  final VoidCallback onUseMyLocation;
  final VoidCallback onSwap;
  final VoidCallback onToggleSteps;
  final VoidCallback onStart;
  final VoidCallback onOpenExternal;
  final VoidCallback onTransit;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final list = routes[mode] ?? const <RouteInfo>[];
    final loading = loadingModes.contains(mode);
    final error = errors[mode];
    final chosen = list.isEmpty ? null : list[routeIndex.clamp(0, list.length - 1)];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text('Directions', style: context.display(size: 19, weight: FontWeight.w800))),
            IconButton(tooltip: 'Close directions', icon: const Icon(Icons.close_rounded), onPressed: onClose),
          ],
        ),
        const SizedBox(height: 6),
        _Endpoints(
          originLabel: originLabel,
          originIsMe: originIsMe,
          destination: destination.title,
          onChangeOrigin: onChangeOrigin,
          onUseMyLocation: onUseMyLocation,
          onSwap: onSwap,
        ),
        const SizedBox(height: 12),
        _ModeBar(mode: mode, routes: routes, loading: loadingModes, errors: errors, onMode: onMode, onTransit: onTransit),
        const SizedBox(height: 12),
        if (loading && list.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 22),
            child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4))),
          )
        else if (error != null && list.isEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              InlineMessage(error, kind: MessageKind.error),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: <Widget>[
                  PButton(label: 'Try again', icon: Icons.refresh_rounded, kind: PButtonKind.outline, small: true, onPressed: onRetry),
                  PButton(label: 'Open in Google Maps', icon: Icons.open_in_new_rounded, kind: PButtonKind.text, small: true, onPressed: onOpenExternal),
                ],
              ),
            ],
          )
        else ...<Widget>[
          for (var i = 0; i < list.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _RouteTile(route: list[i], fastest: i == 0, selected: i == routeIndex, onTap: () => onRoute(i)),
            ),
          if (chosen != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              'Arrive about ${arrivalClock(chosen.duration)}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.mutedColor),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                PButton(label: 'Start', icon: Icons.navigation_rounded, onPressed: canStart ? onStart : null),
                PButton(
                  label: showSteps ? 'Hide steps' : 'Steps',
                  icon: showSteps ? Icons.expand_less_rounded : Icons.format_list_numbered_rounded,
                  kind: PButtonKind.outline,
                  onPressed: onToggleSteps,
                ),
                PButton(label: 'Google Maps', icon: Icons.open_in_new_rounded, kind: PButtonKind.text, onPressed: onOpenExternal),
              ],
            ),
            if (!canStart && startHint != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(startHint!, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
              ),
            if (showSteps) ...<Widget>[const SizedBox(height: 14), StepList(route: chosen)],
          ],
        ],
      ],
    );
  }
}

class _Endpoints extends StatelessWidget {
  const _Endpoints({
    required this.originLabel,
    required this.originIsMe,
    required this.destination,
    required this.onChangeOrigin,
    required this.onUseMyLocation,
    required this.onSwap,
  });

  final String originLabel;
  final bool originIsMe;
  final String destination;
  final VoidCallback onChangeOrigin;
  final VoidCallback onUseMyLocation;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget row(Widget dot, String text, {VoidCallback? onTap, Widget? trailing}) {
      return InkWell(
        borderRadius: BorderRadius.circular(context.radius(10)),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Row(
            children: <Widget>[
              SizedBox(width: 22, child: Center(child: dot)),
              const SizedBox(width: 12),
              Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700))),
              if (trailing != null) trailing,
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: pal.panel2,
        borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
        border: Border.all(color: pal.line2),
      ),
      child: Column(
        children: <Widget>[
          row(
            Container(width: 14, height: 14, decoration: BoxDecoration(color: const Color(0xFF1A73E8), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5))),
            originLabel,
            onTap: onChangeOrigin,
            trailing: originIsMe
                ? Icon(Icons.edit_outlined, size: 17, color: context.mutedColor)
                : TextButton(onPressed: onUseMyLocation, child: const Text('Use my location')),
          ),
          Row(
            children: <Widget>[
              const SizedBox(width: 15),
              Container(width: 2, height: 14, color: pal.line2),
              const Spacer(),
              IconButton(tooltip: 'Swap start and destination', visualDensity: VisualDensity.compact, icon: Icon(Icons.swap_vert_rounded, size: 21, color: pal.ink3), onPressed: onSwap),
            ],
          ),
          row(const Icon(Icons.place_rounded, size: 22, color: Brand.danger), destination),
        ],
      ),
    );
  }
}

class _ModeBar extends StatelessWidget {
  const _ModeBar({required this.mode, required this.routes, required this.loading, required this.errors, required this.onMode, required this.onTransit});

  final TravelMode mode;
  final Map<TravelMode, List<RouteInfo>> routes;
  final Set<TravelMode> loading;
  final Map<TravelMode, String> errors;
  final ValueChanged<TravelMode> onMode;
  final VoidCallback onTransit;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Row(
      children: <Widget>[
        for (final m in TravelMode.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Builder(builder: (context) {
                final selected = m == mode;
                final best = routes[m]?.isEmpty ?? true ? null : routes[m]!.first;
                final busy = loading.contains(m) && best == null;
                final label = best != null ? durationText(best.duration) : (busy ? '...' : (errors.containsKey(m) ? 'None' : m.label));
                return Material(
                  color: selected ? pal.accent : pal.panel2,
                  borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
                    onTap: () => onMode(m),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
                        border: Border.all(color: selected ? pal.accent : pal.line2),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(m.icon, size: 21, color: selected ? pal.accentInk : pal.ink2),
                          const SizedBox(height: 3),
                          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: selected ? pal.accentInk : pal.ink)),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        Expanded(
          child: Tooltip(
            message: 'Public transport opens in Google Maps',
            child: Material(
              color: pal.panel2,
              borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
              child: InkWell(
                borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
                onTap: onTransit,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)), border: Border.all(color: pal.line2)),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.directions_transit_rounded, size: 21, color: pal.ink2),
                      const SizedBox(height: 3),
                      Text('Transit', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: pal.ink)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteTile extends StatelessWidget {
  const _RouteTile({required this.route, required this.fastest, required this.selected, required this.onTap});

  final RouteInfo route;
  final bool fastest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final via = route.via;
    return Material(
      color: selected ? pal.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
      child: InkWell(
        borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
            border: Border.all(color: selected ? pal.accent : pal.line2, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(durationText(route.duration), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 8),
                        Text(distanceText(route.distance), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.mutedColor)),
                        if (fastest) ...<Widget>[const SizedBox(width: 10), const StatusPill('Fastest', color: Brand.success, dense: true)],
                      ],
                    ),
                    if (via.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text('via $via', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.mutedColor)),
                      ),
                  ],
                ),
              ),
              Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, color: selected ? pal.accent : pal.ink3, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every turn of a route, in order, with the distance of the stretch after it.
class StepList extends StatelessWidget {
  const StepList({super.key, required this.route});

  final RouteInfo route;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final steps = route.steps;
    if (steps.isEmpty) return Text('This route has no turn by turn steps.', style: TextStyle(color: context.mutedColor));
    return Column(
      children: <Widget>[
        for (var i = 0; i < steps.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: i == 0 ? Colors.transparent : pal.line))),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: pal.accentSoft, shape: BoxShape.circle),
                  child: Icon(steps[i].icon, size: 19, color: pal.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(steps[i].instruction, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.3)),
                      if (!steps[i].isArrival)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(distanceText(steps[i].distance), style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

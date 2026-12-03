import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/gateway_models.dart';
import '../../state/service_providers.dart';

/// "in about 2 hours" for a time that is close, with the clock time after it: "in about 2 hours (15:30)".
/// A time further away is written as a date and time.
String gatewayBackText(DateTime when) {
  final l = when.toLocal();
  final diff = l.difference(DateTime.now());
  String two(int n) => n.toString().padLeft(2, '0');
  final clock = '${two(l.hour)}:${two(l.minute)}';
  if (diff.inMinutes <= 1) return 'any moment now';
  if (diff.inMinutes < 60) return 'in about ${plural(diff.inMinutes, 'minute')} ($clock)';
  if (diff.inHours < 24) return 'in about ${plural(diff.inHours, 'hour')} ($clock)';
  return formatDateTime(l);
}

IconData gatewayReasonIcon(String? kind) {
  switch (kind) {
    case 'OUTAGE':
      return Icons.cloud_off_rounded;
    case 'MAINTENANCE':
      return Icons.build_circle_outlined;
    case 'SLOW':
      return Icons.hourglass_bottom_rounded;
    case 'SECURITY':
      return Icons.shield_outlined;
    default:
      return Icons.pause_circle_outline_rounded;
  }
}

/// A coloured word for the state of a gateway: green On, amber when only one direction is off, red when it is off.
class GatewayStatePill extends StatelessWidget {
  const GatewayStatePill(this.gateway, {super.key, this.dense = false});

  final PaymentGateway gateway;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (gateway.available) return StatusPill('On', color: Brand.success, icon: Icons.check_circle_rounded, dense: dense);
    return StatusPill(gateway.statusText, color: gateway.fullyOff ? Brand.danger : Brand.warning, icon: Icons.block_rounded, dense: dense);
  }
}

/// What a customer reads about a gateway that is switched off: the reason, the staff message, when it should be back and
/// that their money is safe. [children] go underneath, for example the methods that still work.
class GatewayNoticeCard extends StatelessWidget {
  const GatewayNoticeCard({super.key, required this.gateway, this.deposit, this.children = const <Widget>[]});

  final PaymentGateway gateway;

  /// True or false narrows the heading to deposits or withdrawals. Null names whatever is off.
  final bool? deposit;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final off = gateway.fullyOff || deposit != null;
    final tone = off ? Brand.danger : Brand.warning;
    final what = deposit == null ? gateway.affected : (deposit! ? 'Deposits' : 'Withdrawals');
    final title = deposit == null && gateway.fullyOff ? '${gateway.label} is unavailable right now' : '$what with ${gateway.label} ${what.endsWith('s') ? 'are' : 'is'} unavailable right now';
    final message = gateway.message;
    final back = gateway.reopenAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: tone.op(0.09),
            borderRadius: BorderRadius.circular(context.radius(18)),
            border: Border.all(color: tone.op(0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: tone.op(0.16), borderRadius: BorderRadius.circular(context.radius(14))),
                    child: Icon(gatewayReasonIcon(gateway.reasonKind), color: tone, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, height: 1.25, letterSpacing: -0.2))),
                ],
              ),
              if (gateway.reasonLabel != null) ...<Widget>[
                const SizedBox(height: 12),
                StatusPill(gateway.reasonLabel!, color: tone, dense: true),
              ],
              if (message != null && message.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(message, style: const TextStyle(fontSize: 14.5, height: 1.5)),
              ],
              const SizedBox(height: 14),
              if (back != null)
                _Fact(icon: Icons.schedule_rounded, label: 'Expected back', value: gatewayBackText(back))
              else
                const _Fact(icon: Icons.schedule_rounded, label: 'Expected back', value: 'We will switch it on as soon as we can'),
              if (gateway.since != null) _Fact(icon: Icons.history_rounded, label: 'Unavailable since', value: whenLabel(gateway.since)),
              const _Fact(icon: Icons.verified_user_outlined, label: 'Your money', value: 'Your balance is safe. Payments already on their way are still credited.'),
            ],
          ),
        ),
        ...children,
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 16, color: context.mutedColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(text: '$label  ', style: TextStyle(color: context.mutedColor, fontWeight: FontWeight.w600)),
                  TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown at the top of the wallet when a payment method is unavailable. Tapping it lists every method and its state.
/// It shows nothing while everything works, while loading and when the state cannot be read.
class GatewayBanner extends ConsumerWidget {
  const GatewayBanner({super.key, this.padding = const EdgeInsets.only(bottom: 14)});

  /// Space around the banner. It is applied only while the banner shows, so a hidden banner leaves no gap.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(gatewaysProvider).maybeWhen(data: (d) => d, orElse: () => const <PaymentGateway>[]);
    final down = list.where((g) => !g.available).toList();
    if (down.isEmpty) return const SizedBox.shrink();
    final single = down.length == 1 ? down.first : null;
    final title = single == null ? '${down.length} payment methods are unavailable' : '${single.label} is unavailable right now';
    final detail = single == null
        ? down.map((g) => g.label).join(', ')
        : (single.reopenAt != null ? 'Expected back ${gatewayBackText(single.reopenAt!)}' : (single.message ?? 'Tap to see what works instead'));
    return Padding(
      padding: padding,
      child: Material(
        color: Brand.warning.op(0.11),
        borderRadius: BorderRadius.circular(context.radius(16)),
        child: InkWell(
          borderRadius: BorderRadius.circular(context.radius(16)),
          onTap: () => showGatewayBoard(context),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(context.radius(16)), border: Border.all(color: Brand.warning.op(0.35))),
            child: Row(
              children: <Widget>[
                Icon(single == null ? Icons.warning_amber_rounded : gatewayReasonIcon(single.reasonKind), color: Brand.warning, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: context.mutedColor),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Every payment method and whether it works, in a pop-up.
Future<void> showGatewayBoard(BuildContext context) {
  return showCenteredSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _GatewayBoard(),
  );
}

class _GatewayBoard extends ConsumerWidget {
  const _GatewayBoard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(gatewaysProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text('Payment methods', style: context.display(size: 20, weight: FontWeight.w800))),
              IconButton(tooltip: 'Check again', onPressed: () => ref.invalidate(gatewaysProvider), icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          Text('What works right now.', style: TextStyle(fontSize: 13.5, color: context.mutedColor)),
          const SizedBox(height: 12),
          Flexible(
            child: value.when(
              loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
              error: (e, _) => Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: InlineMessage('Could not check the payment methods. $e', kind: MessageKind.error)),
              data: (list) => ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final g in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: g.available
                          ? PCard(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(children: <Widget>[Expanded(child: Text(g.label, style: const TextStyle(fontWeight: FontWeight.w700))), GatewayStatePill(g, dense: true)]),
                            )
                          : GatewayNoticeCard(gateway: g),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

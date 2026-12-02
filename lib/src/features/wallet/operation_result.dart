import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../shared/resource_view.dart';
import 'callbacks_view.dart';

/// Safaricom answers some calls (account balance, transaction status, reversal, pulled transactions) in two steps. The
/// call returns at once with "received", and the real answer arrives later on a callback the service stores. This
/// widget shows the first reply, then asks for the saved answer every few seconds until it arrives, and lists the
/// callback itself as it comes in, so the person sees the answer here and not only in the service log.
class OperationResult extends StatefulWidget {
  const OperationResult({super.key, required this.ack, required this.poll});

  /// What the call answered at once: a message and the conversation id the answer will carry.
  final Json ack;

  /// Loads the saved operation for a conversation id.
  final Future<Json> Function(String conversationId) poll;

  @override
  State<OperationResult> createState() => _OperationResultState();
}

class _OperationResultState extends State<OperationResult> {
  static const Duration _interval = Duration(seconds: 3);
  static const int _maxTries = 50;

  Timer? _timer;
  Json? _op;
  int _tries = 0;
  bool _timedOut = false;
  String? _problem;

  String get _id => pick(widget.ack, <String>['conversationId']);
  bool get _rejected => widget.ack['success'] == false || _id.isEmpty;

  bool get _finished {
    final s = pick(_op ?? <String, dynamic>{}, <String>['status']).toUpperCase();
    return s.isNotEmpty && s != 'PENDING';
  }

  @override
  void initState() {
    super.initState();
    if (!_rejected) _schedule(const Duration(seconds: 2));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, _check);
  }

  Future<void> _check() async {
    if (!mounted) return;
    _tries++;
    try {
      final op = await widget.poll(_id);
      if (!mounted) return;
      setState(() {
        _op = op;
        _problem = null;
      });
    } catch (e) {
      if (!mounted) return;
      // The record can be missing for a moment after the call. Keep asking, and say what went wrong if it never arrives.
      setState(() => _problem = e is ApiException ? e.message : 'The saved answer could not be loaded.');
    }
    if (!mounted || _finished) return;
    if (_tries >= _maxTries) {
      setState(() => _timedOut = true);
      return;
    }
    _schedule(_interval);
  }

  void _again() {
    setState(() {
      _timedOut = false;
      _tries = 0;
    });
    _schedule(Duration.zero);
  }

  @override
  Widget build(BuildContext context) {
    final message = pick(widget.ack, <String>['message']);
    if (_rejected) {
      return PCard(
        child: _Banner(
          icon: Icons.error_outline_rounded,
          color: Brand.danger,
          title: 'Safaricom did not accept the request',
          body: message.isEmpty ? 'Nothing was sent. Check the details and try again.' : message,
        ),
      );
    }

    final op = _op;
    final status = pick(op ?? <String, dynamic>{}, <String>['status']).toUpperCase();
    final Widget banner;
    if (_finished && status == 'SUCCESS') {
      banner = _Banner(icon: Icons.check_circle_rounded, color: Brand.success, title: 'Safaricom answered', body: pick(op!, <String>['resultDesc']));
    } else if (_finished) {
      banner = _Banner(
        icon: Icons.cancel_rounded,
        color: Brand.danger,
        title: 'Safaricom reported a problem',
        body: pick(op!, <String>['resultDesc'], 'The request was not completed.'),
      );
    } else if (_timedOut) {
      banner = _Banner(
        icon: Icons.hourglass_bottom_rounded,
        color: Brand.warning,
        title: 'No answer yet',
        body: 'Safaricom has not called back. The request stays pending, and its answer will show on the M-Pesa tab when it arrives. '
            'Check that the callback links are registered and that Safaricom can reach this service from the internet.',
        action: TextButton.icon(onPressed: _again, icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('Check again')),
      );
    } else {
      banner = _Banner(
        icon: Icons.hourglass_top_rounded,
        color: Brand.warning,
        title: 'Waiting for Safaricom to answer',
        body: '${message.isEmpty ? 'The request was received.' : message} The answer comes back on a callback, usually within a minute.',
        busy: true,
        footnote: _problem,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PCard(child: banner),
        if (op != null && _finished) ...<Widget>[const SizedBox(height: 12), OperationOutcome(op: op)],
        // The callback itself, so what Safaricom sent can be read here and not in the log.
        const SizedBox(height: 16),
        CallbackWatch(
          key: ValueKey<String>('watch-$_id'),
          q: _id,
          title: 'Callbacks from Safaricom',
          waiting: 'Waiting for Safaricom to call the service back with the answer.',
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.title, required this.body, this.busy = false, this.action, this.footnote});

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final bool busy;
  final Widget? action;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        busy
            ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: color))
            : Icon(icon, color: color, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              if (body.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 3), child: Text(body, style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor))),
              if (footnote != null && footnote!.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text(footnote!, style: TextStyle(fontSize: 12, color: context.mutedColor))),
              if (action != null) action!,
            ],
          ),
        ),
      ],
    );
  }
}

/// What Safaricom answered, read for a person. An account balance becomes one line per account, a pulled transactions
/// callback becomes a list, and anything else is shown field by field.
class OperationOutcome extends StatelessWidget {
  const OperationOutcome({super.key, required this.op});

  final Json op;

  /// Safaricom sends the balance as "Working Account|KES|7.00|7.00|0.00|0.00&Utility Account|KES|...".
  List<List<String>> _accounts(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return <List<String>>[];
    return raw.split('&').map((a) => a.split('|').map((p) => p.trim()).toList()).where((p) => p.length >= 3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final data = asMap(op['resultData']);
    final type = pick(op, <String>['type', 'operationType']).toUpperCase();
    final accounts = type == 'ACCOUNT_BALANCE' ? _accounts(data['AccountBalance']) : <List<String>>[];
    final transactions = data['transactions'];

    final children = <Widget>[];
    if (accounts.isNotEmpty) {
      children.add(const Text('Account balances', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)));
      children.add(const SizedBox(height: 6));
      for (final a in accounts) {
        final amount = double.tryParse(a[2].replaceAll(',', ''));
        final currency = a[1].isEmpty ? 'KES' : a[1];
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: <Widget>[
              Expanded(child: Text(a[0], style: const TextStyle(fontWeight: FontWeight.w600))),
              Text(amount == null ? a[2] : formatMoney(amount, currency), style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ));
      }
      final others = data.keys.where((k) => k != 'AccountBalance').toList();
      if (others.isNotEmpty) {
        children.add(const Divider(height: 20));
        children.add(MapDetail(<String, dynamic>{for (final k in others) k: data[k]}));
      }
    } else if (data.isNotEmpty) {
      children.add(MapDetail(<String, dynamic>{
        for (final e in data.entries)
          if (e.key != 'transactions') e.key: e.value,
      }));
      if (transactions is List && transactions.isNotEmpty) {
        children.add(const SizedBox(height: 10));
        children.add(Text('Transactions (${transactions.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)));
        for (final t in transactions.take(50)) {
          final m = asMap(t);
          children.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(pick(m, <String>['transactionId'], 'Transaction'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        <String>[sentence(pick(m, <String>['type'])), pick(m, <String>['phone']), pick(m, <String>['reference'])].where((s) => s.isNotEmpty).join(' · '),
                        style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                      ),
                    ],
                  ),
                ),
                Text(pick(m, <String>['amount']), style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
          ));
        }
      }
    }

    if (children.isEmpty) {
      final desc = pick(op, <String>['resultDesc']);
      if (desc.isEmpty) return const SizedBox.shrink();
      children.add(Text(desc));
    }
    return PCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  }
}

/// The answer part of a saved M-Pesa operation, for the top of its detail sheet. Nothing while it is still pending and
/// has nothing to show.
Widget operationHeader(BuildContext context, Json op) {
  final status = pick(op, <String>['status']).toUpperCase();
  final hasData = op['resultData'] is Map && (op['resultData'] as Map).isNotEmpty;
  if (status == 'PENDING' && !hasData) {
    return Text('Still waiting for Safaricom to call back with the answer.', style: TextStyle(color: context.mutedColor));
  }
  if (!hasData && pick(op, <String>['resultDesc']).isEmpty) return const SizedBox.shrink();
  return OperationOutcome(op: op);
}

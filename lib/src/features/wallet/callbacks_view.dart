import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../data/repositories/wallet_repository.dart';
import '../../state/providers.dart';
import '../shared/resource_view.dart';
import '../shared/service_widgets.dart';

/// What a payment provider's call to the wallet service is, in words a person reads.
const Map<String, String> _kindLabels = <String, String>{
  'STK_CALLBACK': 'M-Pesa prompt answered',
  'C2B_VALIDATION': 'Pay Bill check',
  'C2B_CONFIRMATION': 'Pay Bill payment',
  'B2C_RESULT': 'Payout result',
  'B2C_TIMEOUT': 'Payout timed out',
  'B2B_RESULT': 'Business payment result',
  'B2B_TIMEOUT': 'Business payment timed out',
  'BALANCE_RESULT': 'Account balance answer',
  'BALANCE_TIMEOUT': 'Account balance timed out',
  'STATUS_RESULT': 'Transaction status answer',
  'STATUS_TIMEOUT': 'Transaction status timed out',
  'REVERSAL_RESULT': 'Reversal result',
  'REVERSAL_TIMEOUT': 'Reversal timed out',
  'POCHI_RESULT': 'Pochi payout result',
  'POCHI_TIMEOUT': 'Pochi payout timed out',
  'PULL_CALLBACK': 'Pulled transactions',
  'WEBHOOK': 'Webhook',
  'CONNECT_WEBHOOK': 'Connect webhook',
  'RAIL_CALLBACK': 'Payment rail callback',
};

const Map<String, String> _providerLabels = <String, String>{
  'MPESA': 'M-Pesa',
  'STRIPE': 'Stripe',
  'PAYPAL': 'PayPal',
  'FLUTTERWAVE': 'Flutterwave',
  'NOWPAYMENTS': 'Crypto',
  'COMMERCIAL': 'Commercial',
};

String callbackTitle(Json m) {
  final kind = pick(m, <String>['kind']).toUpperCase();
  final provider = pick(m, <String>['provider']).toUpperCase();
  final label = _kindLabels[kind] ?? sentence(kind);
  if (kind == 'WEBHOOK' || kind == 'CONNECT_WEBHOOK' || kind == 'RAIL_CALLBACK') {
    return '${_providerLabels[provider] ?? sentence(provider)} ${label.toLowerCase()}';
  }
  return label;
}

/// The few facts a callback carried, on one line: the amount, receipt, phone and result.
String callbackSummaryLine(Json m) {
  final s = asMap(m['summary']);
  String get(List<String> keys) => pick(s, keys);
  final parts = <String>[
    get(<String>['TransAmount', 'Amount']),
    get(<String>['TransID', 'MpesaReceiptNumber', 'TransactionID']),
    get(<String>['BillRefNumber']),
    get(<String>['MSISDN', 'PhoneNumber']),
    get(<String>['ResultDesc']),
  ].where((p) => p.isNotEmpty).toList();
  final note = pick(m, <String>['note']);
  if (note.isNotEmpty) parts.insert(0, note);
  return parts.take(3).join(' · ');
}

String _prettyJson(Object? value) {
  if (value == null) return '';
  if (value is String) return value;
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } catch (_) {
    return '$value';
  }
}

/// One callback as a row.
class CallbackTile extends StatelessWidget {
  const CallbackTile({super.key, required this.callback, required this.onTap});

  final Json callback;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outcome = pick(callback, <String>['outcome', 'status']).toUpperCase();
    final simulated = pick(callback, <String>['source']).toUpperCase() == 'SIMULATED';
    final summary = callbackSummaryLine(callback);
    final created = DateTime.tryParse(pick(callback, <String>['createdAt']));
    return PCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(simulated ? Icons.science_outlined : Icons.sync_alt_rounded, color: statusColor(outcome), size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(callbackTitle(callback), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                if (summary.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 2), child: Text(summary, style: TextStyle(fontSize: 13, color: context.mutedColor))),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '${created == null ? '' : whenLabel(created)}${simulated ? '${created == null ? '' : ' · '}Simulated' : ''}',
                    style: TextStyle(fontSize: 12, color: context.mutedColor),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusChip(outcome),
        ],
      ),
    );
  }
}

/// Opens one callback with what it said and what the service answered.
Future<void> showCallbackDetail(BuildContext context, WalletRepository repo, Json row) {
  return showCenteredSheet<void>(
    context: context,
    isScrollControlled: true,
    maxWidth: 640,
    builder: (_) => _CallbackDetail(repo: repo, row: row),
  );
}

class _CallbackDetail extends StatefulWidget {
  const _CallbackDetail({required this.repo, required this.row});

  final WalletRepository repo;
  final Json row;

  @override
  State<_CallbackDetail> createState() => _CallbackDetailState();
}

class _CallbackDetailState extends State<_CallbackDetail> {
  late Future<Json> _future = widget.repo.callback(pick(widget.row, <String>['id']));

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final outcome = pick(row, <String>['outcome', 'status']).toUpperCase();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
          child: Row(
            children: <Widget>[
              Expanded(child: Text(callbackTitle(row), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
              StatusChip(outcome),
              IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
        Flexible(
          child: FutureBuilder<Json>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(32), child: LoadingState());
              if (snap.hasError) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: ErrorState(error: snap.error!, onRetry: () => setState(() {
                    _future = widget.repo.callback(pick(row, <String>['id']));
                  })),
                );
              }
              final d = snap.data ?? row;
              final note = pick(d, <String>['note']);
              final summary = asMap(d['summary']);
              return ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                children: <Widget>[
                  if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(note, style: const TextStyle(fontSize: 15, height: 1.4))),
                  MapDetail(<String, dynamic>{
                    'source': pick(d, <String>['source']).toUpperCase() == 'SIMULATED' ? 'Simulated here' : 'Sent by the provider',
                    'path': d['path'],
                    'httpStatus': d['httpStatus'],
                    'durationMs': d['durationMs'],
                    'remoteAddress': d['remoteAddress'],
                    'createdAt': d['createdAt'],
                  }),
                  if (summary.isNotEmpty) ...<Widget>[const SizedBox(height: 14), const _Heading('What it carried'), MapDetail(summary)],
                  if (d['payload'] != null) ...<Widget>[const SizedBox(height: 14), _Block('Body received', _prettyJson(d['payload']))],
                  if (d['response'] != null) ...<Widget>[const SizedBox(height: 14), _Block('Our answer', _prettyJson(d['response']))],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)));
}

class _Block extends StatelessWidget {
  const _Block(this.title, this.text);

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: _Heading(title)),
            IconButton(
              tooltip: 'Copy',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
              },
            ),
          ],
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: context.mutedColor.op(0.08), borderRadius: BorderRadius.circular(10)),
          child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.45)),
        ),
      ],
    );
  }
}

/// Shows the callbacks that answer something the person just did, as they arrive, so nobody has to read the service log.
///
/// It asks every few seconds for callbacks that mention [q] (a conversation id, a receipt number, a phone number). With
/// [onlyNew] it ignores the ones already saved when it started, for a question such as a repeated simulation whose words
/// match older callbacks too.
class CallbackWatch extends ConsumerStatefulWidget {
  const CallbackWatch({
    super.key,
    this.q,
    this.kind,
    this.provider,
    this.onlyNew = false,
    this.title = 'Callbacks',
    this.waiting = 'Waiting for the provider to call back.',
    this.maxTries = 40,
  });

  final String? q;
  final String? kind;
  final String? provider;
  final bool onlyNew;
  final String title;
  final String waiting;
  final int maxTries;

  @override
  ConsumerState<CallbackWatch> createState() => _CallbackWatchState();
}

class _CallbackWatchState extends ConsumerState<CallbackWatch> {
  Timer? _timer;
  List<Json> _items = <Json>[];
  final Set<String> _known = <String>{};
  int _tries = 0;
  bool _stopped = false;
  String? _problem;

  WalletRepository get _repo => ref.read(walletRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<List<Json>> _fetch() => _repo.callbacks(q: widget.q, kind: widget.kind, provider: widget.provider, size: 30);

  Future<void> _start() async {
    if (widget.onlyNew) {
      try {
        for (final c in await _fetch()) {
          _known.add(pick(c, <String>['id']));
        }
      } catch (_) {
        // Without a starting point everything that matches is shown, which is still useful.
      }
    }
    await _check();
  }

  Future<void> _check() async {
    if (!mounted) return;
    _tries++;
    try {
      final all = await _fetch();
      if (!mounted) return;
      setState(() {
        _items = all.where((c) => !_known.contains(pick(c, <String>['id']))).toList();
        _problem = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _problem = e is ApiException ? e.message : 'The callbacks could not be loaded.');
    }
    if (!mounted) return;
    if (_tries >= widget.maxTries) {
      setState(() => _stopped = true);
      return;
    }
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 3), _check);
  }

  void _again() {
    setState(() {
      _stopped = false;
      _tries = 0;
    });
    _check();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _items.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            if (!_stopped) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            if (_stopped) TextButton.icon(onPressed: _again, icon: const Icon(Icons.refresh_rounded, size: 18), label: const Text('Check again')),
          ],
        ),
        const SizedBox(height: 8),
        if (waiting)
          PCard(
            child: Row(
              children: <Widget>[
                Icon(_stopped ? Icons.hourglass_bottom_rounded : Icons.hourglass_top_rounded, color: Brand.warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _stopped
                        ? 'Nothing arrived. If this is a Safaricom test, check that the callback links are registered and that Safaricom can reach this service from the internet.'
                        : widget.waiting,
                    style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor),
                  ),
                ),
              ],
            ),
          ),
        for (final c in _items) Padding(padding: const EdgeInsets.only(bottom: 8), child: CallbackTile(callback: c, onTap: () => showCallbackDetail(context, _repo, c))),
        if (_problem != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_problem!, style: TextStyle(fontSize: 12, color: context.mutedColor))),
      ],
    );
  }
}

/// Every callback the wallet service has received, newest first, with filters. This is what the service log used to be
/// the only place to see.
class CallbacksTab extends ConsumerStatefulWidget {
  const CallbacksTab({super.key});

  @override
  ConsumerState<CallbacksTab> createState() => _CallbacksTabState();
}

class _CallbacksTabState extends ConsumerState<CallbacksTab> {
  static const List<(String?, String)> _providers = <(String?, String)>[
    (null, 'All'),
    ('MPESA', 'M-Pesa'),
    ('STRIPE', 'Stripe'),
    ('PAYPAL', 'PayPal'),
    ('FLUTTERWAVE', 'Flutterwave'),
    ('NOWPAYMENTS', 'Crypto'),
  ];
  static const List<(String?, String)> _sources = <(String?, String)>[(null, 'Any'), ('PROVIDER', 'Real'), ('SIMULATED', 'Simulated')];

  final TextEditingController _search = TextEditingController();
  Timer? _timer;
  String? _provider;
  String? _source;
  String? _outcome;
  bool _live = true;
  bool _loading = true;
  Object? _error;
  List<Json> _items = <Json>[];

  WalletRepository get _repo => ref.read(walletRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
    _arm();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _arm() {
    _timer?.cancel();
    if (_live) _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load(quiet: true));
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final items = await _repo.callbacks(provider: _provider, source: _source, outcome: _outcome, q: _search.text.trim(), size: 100);
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      // A failed refresh in the background keeps what is already on screen.
      if (!quiet || _items.isEmpty) setState(() => _error = e);
      setState(() => _loading = false);
    }
  }

  Widget _chips(List<(String?, String)> options, String? value, void Function(String?) pick) {
    return ScrollRail(child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (final o in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(o.$2),
                selected: value == o.$1,
                onSelected: (_) {
                  pick(o.$1);
                  _load();
                },
              ),
            ),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'What M-Pesa, Stripe, PayPal and the other providers sent to the wallet service, and what it did about each one. '
                'Open one to read what it carried and the answer it was given.',
                style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor),
              ),
              const SizedBox(height: 10),
              _chips(_providers, _provider, (v) => setState(() => _provider = v)),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(child: _chips(_sources, _source, (v) => setState(() => _source = v))),
                  const Text('Live', style: TextStyle(fontSize: 13)),
                  Switch(
                    value: _live,
                    onChanged: (v) {
                      setState(() => _live = v);
                      _arm();
                    },
                  ),
                ],
              ),
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Search a receipt number, phone number or reference',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
                onSubmitted: (_) => _load(),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        Expanded(
          child: _loading && _items.isEmpty
              ? const SkeletonList()
              : _error != null && _items.isEmpty
                  ? ErrorState(error: _error!, onRetry: _load)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _items.isEmpty
                          ? ListView(children: const <Widget>[
                              EmptyState(
                                icon: Icons.sync_alt_rounded,
                                title: 'No callbacks yet',
                                message: 'They appear here the moment a provider calls the service, or when you simulate a payment.',
                              ),
                            ])
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                              itemCount: _items.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, i) => CallbackTile(callback: _items[i], onTap: () => showCallbackDetail(context, _repo, _items[i])),
                            ),
                    ),
        ),
      ],
    );
  }
}

/// What a simulated Pay Bill payment came to, with the callbacks it produced listed underneath.
///
/// A local simulation has already run both steps by the time it answers, so its two callbacks are listed at once. With
/// Safaricom's sandbox the answer only says the request was accepted, and the callbacks follow when Safaricom calls.
class SimulationResult extends StatelessWidget {
  const SimulationResult({super.key, required this.answer});

  final Json answer;

  @override
  Widget build(BuildContext context) {
    final local = pick(answer, <String>['mode']).toUpperCase() == 'LOCAL';
    final ok = answer['success'] != false;
    final message = pick(answer, <String>['message']);
    final transId = pick(answer, <String>['transId']);
    final bill = pick(answer, <String>['_billRef']);
    final validation = pick(answer, <String>['validation']);
    final confirmation = pick(answer, <String>['confirmation']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        PCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded, color: ok ? Brand.success : Brand.danger, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(local ? 'Local simulation' : 'Safaricom sandbox', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        if (message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(message, style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor))),
                      ],
                    ),
                  ),
                ],
              ),
              if (validation.isNotEmpty || confirmation.isNotEmpty) const SizedBox(height: 10),
              if (validation.isNotEmpty) _Step('Account check', validation),
              if (confirmation.isNotEmpty) _Step('Payment', confirmation),
              if (transId.isNotEmpty) KeyValueLine('Receipt number', transId, bold: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (local && transId.isNotEmpty)
          CallbackWatch(key: ValueKey<String>('sim-$transId'), q: transId, title: 'Callbacks from this simulation', waiting: 'Loading the callbacks.', maxTries: 3)
        else if (!local && bill.isNotEmpty)
          CallbackWatch(
            key: ValueKey<String>('sim-$bill-${DateTime.now().millisecondsSinceEpoch}'),
            q: bill,
            kind: 'C2B',
            onlyNew: true,
            title: 'Callbacks from Safaricom',
            waiting: 'Waiting for Safaricom to call the validation and confirmation links.',
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.label, this.status);

  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: context.mutedColor))),
          StatusChip(status),
        ],
      ),
    );
  }
}

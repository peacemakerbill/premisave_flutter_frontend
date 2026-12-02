import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/wallet_models.dart';
import '../../state/providers.dart';
import '../shared/export_sheet.dart';
import '../shared/resource_view.dart';
import 'statement_export.dart';

/// Money in and out over a period. A row of ready periods answers most questions in one tap, two small date boxes cover
/// anything else, and the kind of movement narrows it down. The statement opens on this month so the tab is never empty.
class StatementTab extends ConsumerStatefulWidget {
  const StatementTab({super.key});

  @override
  ConsumerState<StatementTab> createState() => _StatementTabState();
}

class _StatementTabState extends ConsumerState<StatementTab> {
  static const _periods = <(String, String)>[
    ('month', 'This month'),
    ('last-month', 'Last month'),
    ('30', 'Last 30 days'),
    ('90', 'Last 90 days'),
    ('year', 'This year'),
  ];

  static const _kinds = <(String?, String)>[
    (null, 'All'),
    ('DEPOSIT', 'Deposits'),
    ('WITHDRAWAL', 'Withdrawals'),
    ('TRANSFER', 'Transfers'),
    ('PAYMENT', 'Payments'),
    ('REFUND', 'Refunds'),
  ];

  String _period = 'month';
  DateTime? _from;
  DateTime? _to;
  String? _kind;
  Json? _answer;
  String? _error;
  bool _loading = false;

  /// Counts the requests, so a slow answer to an old question never replaces the answer to the latest one.
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _apply('month');
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Picks one of the ready periods and shows its statement at once.
  void _apply(String period) {
    final today = _day(DateTime.now());
    switch (period) {
      case 'last-month':
        _from = DateTime(today.year, today.month - 1, 1);
        _to = DateTime(today.year, today.month, 0);
      case '30':
        _from = today.subtract(const Duration(days: 29));
        _to = today;
      case '90':
        _from = today.subtract(const Duration(days: 89));
        _to = today;
      case 'year':
        _from = DateTime(today.year, 1, 1);
        _to = today;
      default:
        _from = DateTime(today.year, today.month, 1);
        _to = today;
    }
    setState(() => _period = period);
    _load();
  }

  Future<void> _pickDate({required bool start}) async {
    final today = _day(DateTime.now());
    final current = start ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 1, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      _period = 'custom';
      if (start) {
        _from = picked;
        if (_to != null && _to!.isBefore(picked)) _to = picked;
      } else {
        _to = picked;
        if (_from != null && _from!.isAfter(picked)) _from = picked;
      }
    });
  }

  Future<void> _load() async {
    final from = _from;
    if (from == null) {
      setState(() => _error = 'Pick the day the statement starts.');
      return;
    }
    final round = ++_round;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final answer = await ref.read(walletRepositoryProvider).statementData(<String, dynamic>{
        'fromDate': _iso(from),
        if (_to != null) 'toDate': _iso(_to!),
        if (_kind != null) 'type': _kind,
      });
      if (!mounted || round != _round) return;
      setState(() {
        _answer = answer;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || round != _round) return;
      setState(() {
        _error = ApiException.from(e).message;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final answer = _answer;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: <Widget>[
        PCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: context.pal.accent.op(0.13), borderRadius: BorderRadius.circular(11)),
                    child: Icon(Icons.receipt_long_outlined, size: 19, color: context.pal.accent),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Statement', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                  if (_loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
                ],
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 48),
                child: Text('What moved in and out of your wallet.', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              ),
              const SizedBox(height: 14),
              _chips<String>(
                values: <(String, String)>[..._periods],
                selected: _period,
                onPick: _apply,
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, c) {
                  final from = _DateBox(label: 'From', value: _from, onTap: () => _pickDate(start: true));
                  final to = _DateBox(label: 'To', value: _to, onTap: () => _pickDate(start: false));
                  if (c.maxWidth < 380) {
                    return Column(children: <Widget>[from, const SizedBox(height: 10), to]);
                  }
                  return Row(children: <Widget>[Expanded(child: from), const SizedBox(width: 10), Expanded(child: to)]);
                },
              ),
              const SizedBox(height: 12),
              _chips<String?>(
                values: <(String?, String)>[..._kinds],
                selected: _kind,
                onPick: (v) {
                  setState(() => _kind = v);
                  _load();
                },
              ),
              if (_period == 'custom') ...<Widget>[
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: PButton(label: 'Show statement', icon: Icons.search_rounded, loading: _loading, onPressed: _loading ? null : _load),
                ),
              ],
            ],
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          InlineMessage(_error!, kind: MessageKind.error, actionLabel: 'Try again', onAction: _load),
        ],
        if (answer != null) ...<Widget>[
          const SizedBox(height: 14),
          Opacity(
            opacity: _loading ? 0.5 : 1,
            child: KeyedSubtree(
              key: ValueKey<int>(_round),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerRight,
                    child: ExportButton(label: 'Export statement', tableBuilder: () => statementTable(WalletStatement.fromJson(answer))),
                  ),
                  const SizedBox(height: 10),
                  PCard(child: MapDetail(answer)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// A single row of choices that scrolls sideways on a narrow screen and wraps nowhere.
  Widget _chips<T>({required List<(T, String)> values, required T selected, required ValueChanged<T> onPick}) {
    return SizedBox(
      height: 38,
      child: ScrollRail(child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final v = values[i];
          final on = v.$1 == selected;
          return ChoiceChip(
            label: Text(v.$2),
            selected: on,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            labelStyle: TextStyle(fontSize: 13, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? context.pal.accent : context.mutedColor),
            selectedColor: context.pal.accent.op(0.13),
            side: BorderSide(color: on ? context.pal.accent.op(0.5) : context.borderColor),
            onSelected: _loading && !on ? null : (_) => onPick(v.$1),
          );
        },
      )),
    );
  }
}

/// A small date box: the label inside, the chosen day beside it, one tap to change it.
class _DateBox extends StatelessWidget {
  const _DateBox({required this.label, required this.value, required this.onTap});

  final String label;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(context.radius(12));
    return Material(
      color: context.pal.field,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: context.borderColor)),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: <Widget>[
              Icon(Icons.calendar_today_outlined, size: 16, color: context.mutedColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.3, color: context.mutedColor)),
                    const SizedBox(height: 1),
                    Text(
                      value == null ? 'Select a date' : formatDate(value),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: value == null ? context.mutedColor : context.inkColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

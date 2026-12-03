import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/gateway_models.dart';
import '../../state/providers.dart';
import '../../state/service_providers.dart';
import 'gateway_status.dart';

IconData _gatewayIcon(String code) {
  switch (code) {
    case 'MPESA':
      return Icons.phone_iphone_rounded;
    case 'PAYPAL':
      return Icons.account_balance_outlined;
    case 'STRIPE':
      return Icons.credit_card_rounded;
    case 'FLUTTERWAVE':
      return Icons.public_rounded;
    default:
      return Icons.currency_bitcoin_rounded;
  }
}

String _scopeWords(String scope, int days) {
  switch (scope) {
    case 'RECENT':
      return 'People who used it in the last $days days';
    case 'ALL':
      return 'Everyone with a wallet';
    default:
      return 'Nobody';
  }
}

/// The payment methods screen for administrators and finance: switch each gateway off when its provider has a problem,
/// tell customers why, choose who to email and when it comes back.
class GatewayControlScreen extends StatelessWidget {
  const GatewayControlScreen({super.key});

  @override
  Widget build(BuildContext context) => const SubPage(title: 'Payment methods', fallbackRoute: '/admin/settings', body: GatewayControlTab());
}

class GatewayControlTab extends ConsumerWidget {
  const GatewayControlTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(adminGatewaysProvider);
    final events = ref.watch(gatewayEventsProvider);
    void reload() {
      ref.invalidate(adminGatewaysProvider);
      ref.invalidate(gatewayEventsProvider);
      ref.invalidate(gatewaysProvider);
    }

    return AsyncBody<GatewayAdminData>(
      value: value,
      onRetry: reload,
      builder: (data) {
        final on = data.gateways.where((g) => g.available).length;
        return PageBody(
          maxWidth: 860,
          onRefresh: () async => reload(),
          children: <Widget>[
            PCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: (on == data.gateways.length ? Brand.success : Brand.warning).op(0.14), borderRadius: BorderRadius.circular(context.radius(14))),
                    child: Icon(on == data.gateways.length ? Icons.check_circle_outline_rounded : Icons.warning_amber_rounded, color: on == data.gateways.length ? Brand.success : Brand.warning),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('$on of ${data.gateways.length} payment methods fully on', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          'When a provider has a problem, switch its method off. Customers see that it is unavailable, why, when it should be back and which methods still work. Money already paid is still credited.',
                          style: TextStyle(fontSize: 13, height: 1.45, color: context.mutedColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!data.canChange)
              const Padding(padding: EdgeInsets.only(top: 12), child: InlineMessage('You can look at these, but only administrators and finance can switch a payment method.')),
            const SizedBox(height: 14),
            ResponsiveWrap(
              minItemWidth: 380,
              maxColumns: 2,
              spacing: 14,
              children: <Widget>[for (final g in data.gateways) _GatewayCard(gateway: g, data: data)],
            ),
            const SectionHeader('History'),
            events.when(
              loading: () => const SkeletonList(),
              error: (e, _) => InlineMessage('The history could not be loaded. $e', kind: MessageKind.error),
              data: (list) {
                if (list.isEmpty) return const InlineMessage('Nothing has been switched yet.');
                return MenuGroup(
                  children: <Widget>[
                    for (final e in list.take(30))
                      MenuTile(
                        icon: _eventIcon(e),
                        tint: _eventTint(e),
                        title: '${_labelOf(data, e.gateway)}: ${e.title}',
                        subtitle: <String>[
                          if (e.actor != null) 'by ${e.actor}',
                          whenLabel(e.at),
                          if (e.notified > 0) '${plural(e.notified, 'person', 'people')} emailed',
                        ].join(' · '),
                        trailing: const SizedBox.shrink(),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  static String _labelOf(GatewayAdminData d, String code) {
    for (final g in d.gateways) {
      if (g.code == code) return g.label;
    }
    return code;
  }

  static IconData _eventIcon(GatewayEvent e) {
    switch (e.action) {
      case 'SWITCHED_OFF':
        return Icons.block_rounded;
      case 'SWITCHED_ON':
      case 'AUTO_SWITCHED_ON':
        return Icons.check_circle_outline_rounded;
      case 'NOTICE_SENT':
        return Icons.mark_email_read_outlined;
      default:
        return Icons.edit_note_rounded;
    }
  }

  static Color _eventTint(GatewayEvent e) {
    switch (e.action) {
      case 'SWITCHED_OFF':
        return Brand.danger;
      case 'SWITCHED_ON':
      case 'AUTO_SWITCHED_ON':
        return Brand.success;
      default:
        return Brand.info;
    }
  }
}

class _GatewayCard extends ConsumerStatefulWidget {
  const _GatewayCard({required this.gateway, required this.data});

  final PaymentGateway gateway;
  final GatewayAdminData data;

  @override
  ConsumerState<_GatewayCard> createState() => _GatewayCardState();
}

class _GatewayCardState extends ConsumerState<_GatewayCard> {
  bool _busy = false;

  PaymentGateway get g => widget.gateway;

  void _reload() {
    ref.invalidate(adminGatewaysProvider);
    ref.invalidate(gatewayEventsProvider);
    ref.invalidate(gatewaysProvider);
  }

  Future<void> _run(Future<void> Function() job, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await job();
      _reload();
      if (mounted) showToast(context, done);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, dynamic> _body({required bool deposits, required bool withdrawals}) {
    final stillOff = !deposits || !withdrawals;
    final back = g.reopenAt;
    return <String, dynamic>{
      'depositsOpen': deposits,
      'withdrawalsOpen': withdrawals,
      if (stillOff) 'reasonKind': g.reasonKind,
      if (stillOff) 'message': g.message,
      if (stillOff && back != null && back.isAfter(DateTime.now())) 'reopenAt': back.toUtc().toIso8601String(),
      'notifyCustomers': g.notifyCustomers,
      'notifyOnReopen': g.notifyOnReopen,
      'alertStaff': g.alertStaff,
      'sendNotice': false,
    };
  }

  Future<void> _turnOn({bool? deposit}) async {
    final both = deposit == null;
    final what = both ? 'everything' : (deposit ? 'deposits' : 'withdrawals');
    final told = g.notifyOnReopen && g.notifyCustomers != 'NONE';
    final ok = await confirmDialog(
      context,
      title: 'Switch $what on for ${g.label}?',
      message: told ? 'Customers can use it again straight away. The people who were emailed will get a short notice that it is back.' : 'Customers can use it again straight away.',
      confirmLabel: 'Switch on',
    );
    if (!ok || !mounted) return;
    final deposits = both || deposit ? true : g.depositsOpen;
    final withdrawals = both || !deposit ? true : g.withdrawalsOpen;
    await _run(() async {
      await ref.read(walletRepositoryProvider).saveGateway(g.code, _body(deposits: deposits, withdrawals: withdrawals));
    }, '${g.label} switched on');
  }

  Future<void> _openSheet({required bool depositsOff, required bool withdrawalsOff, required bool editing}) async {
    final saved = await showCenteredSheet<bool>(
      context: context,
      isScrollControlled: true,
      maxWidth: 640,
      builder: (_) => _SwitchOffSheet(gateway: g, data: widget.data, startDepositsOff: depositsOff, startWithdrawalsOff: withdrawalsOff, editing: editing),
    );
    if (saved == true && mounted) {
      _reload();
      showToast(context, editing ? '${g.label} updated' : '${g.label} switched off');
    }
  }

  Future<void> _notifyAgain() async {
    final ok = await confirmDialog(
      context,
      title: 'Send the notice again?',
      message: '${_scopeWords(g.notifyCustomers, widget.data.recentDays)} will get the email about ${g.label} once more.',
      confirmLabel: 'Send',
    );
    if (!ok || !mounted) return;
    await _run(() async {
      await ref.read(walletRepositoryProvider).notifyGatewayAgain(g.code);
    }, 'Notice sent');
  }

  @override
  Widget build(BuildContext context) {
    final can = widget.data.canChange && !_busy;
    return PCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: context.pal.accent.op(0.12), borderRadius: BorderRadius.circular(context.radius(12))),
                child: Icon(_gatewayIcon(g.code), color: context.pal.accent, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(g.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) else GatewayStatePill(g),
            ],
          ),
          const SizedBox(height: 10),
          _SwitchRow(
            icon: Icons.south_west_rounded,
            label: 'Deposits',
            value: g.depositsOpen,
            onChanged: !can ? null : (on) => on ? _turnOn(deposit: true) : _openSheet(depositsOff: true, withdrawalsOff: !g.withdrawalsOpen, editing: !g.available),
          ),
          _SwitchRow(
            icon: Icons.north_east_rounded,
            label: 'Withdrawals',
            value: g.withdrawalsOpen,
            onChanged: !can ? null : (on) => on ? _turnOn(deposit: false) : _openSheet(depositsOff: !g.depositsOpen, withdrawalsOff: true, editing: !g.available),
          ),
          if (!g.available) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Brand.danger.op(0.07), borderRadius: BorderRadius.circular(context.radius(12))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(gatewayReasonIcon(g.reasonKind), size: 16, color: Brand.danger),
                      const SizedBox(width: 6),
                      Text(g.reasonLabel ?? gatewayReasons[g.reasonKind] ?? 'Switched off', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  if (g.message != null && g.message!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(g.message!, style: const TextStyle(fontSize: 13, height: 1.4))),
                  const SizedBox(height: 8),
                  _Line(g.reopenAt != null ? 'Switches back on ${gatewayBackText(g.reopenAt!)}' : 'Stays off until someone switches it on'),
                  if (g.closedBy != null) _Line('Switched off by ${g.closedBy}${g.since == null ? '' : ', ${whenLabel(g.since)}'}'),
                  _Line(g.notifyCustomers == 'NONE'
                      ? 'Customers were not emailed'
                      : '${_scopeWords(g.notifyCustomers, widget.data.recentDays)} are emailed${g.lastNoticeAt == null ? '' : ' (${plural(g.lastNoticeCount, 'person', 'people')}, ${timeAgo(g.lastNoticeAt)})'}${g.notifyOnReopen ? ', and again when it is back' : ''}'),
                ],
              ),
            ),
          ],
          if (widget.data.canChange) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (g.available)
                  PButton(label: 'Switch off', icon: Icons.power_settings_new_rounded, kind: PButtonKind.outline, small: true, onPressed: can ? () => _openSheet(depositsOff: true, withdrawalsOff: true, editing: false) : null)
                else ...<Widget>[
                  PButton(label: 'Switch everything on', icon: Icons.power_settings_new_rounded, small: true, onPressed: can ? () => _turnOn() : null),
                  PButton(label: 'Edit notice', icon: Icons.edit_outlined, kind: PButtonKind.outline, small: true, onPressed: can ? () => _openSheet(depositsOff: !g.depositsOpen, withdrawalsOff: !g.withdrawalsOpen, editing: true) : null),
                  if (g.notifyCustomers != 'NONE') PButton(label: 'Email again', icon: Icons.forward_to_inbox_rounded, kind: PButtonKind.text, small: true, onPressed: can ? _notifyAgain : null),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 3), child: Text(text, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)));
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.icon, required this.label, required this.value, required this.onChanged});

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: context.mutedColor),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
        Text(value ? 'On' : 'Off', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: value ? Brand.success : Brand.danger)),
        const SizedBox(width: 6),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

/// Where staff write what customers will read, choose how long it lasts and who is emailed.
class _SwitchOffSheet extends ConsumerStatefulWidget {
  const _SwitchOffSheet({required this.gateway, required this.data, required this.startDepositsOff, required this.startWithdrawalsOff, required this.editing});

  final PaymentGateway gateway;
  final GatewayAdminData data;
  final bool startDepositsOff;
  final bool startWithdrawalsOff;
  final bool editing;

  @override
  ConsumerState<_SwitchOffSheet> createState() => _SwitchOffSheetState();
}

class _SwitchOffSheetState extends ConsumerState<_SwitchOffSheet> {
  static const List<String> _templates = <String>[
    'The provider is having problems. We are watching it and will switch it back on as soon as it works.',
    'Planned maintenance. It will be back shortly.',
    'Confirmations are slow right now. Your money is safe. Please use another method for now.',
  ];

  late bool _offDeposits = widget.startDepositsOff;
  late bool _offWithdrawals = widget.startWithdrawalsOff;
  late String _reason = widget.gateway.reasonKind ?? 'OUTAGE';
  late final TextEditingController _message = TextEditingController(text: widget.gateway.message ?? '');
  late DateTime? _reopenAt = widget.gateway.reopenAt != null && widget.gateway.reopenAt!.isAfter(DateTime.now()) ? widget.gateway.reopenAt : null;
  late String _reopenChoice = _reopenAt == null ? 'manual' : 'custom';
  late String _scope = widget.editing ? widget.gateway.notifyCustomers : 'NONE';
  late bool _sendNow = !widget.editing;
  late bool _onReopen = widget.editing ? widget.gateway.notifyOnReopen : false;
  late bool _alertStaff = widget.gateway.alertStaff;
  bool _saving = false;
  String? _error;
  int? _recentCount;
  int? _allCount;

  PaymentGateway get g => widget.gateway;

  @override
  void initState() {
    super.initState();
    _loadAudience();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _loadAudience() async {
    final repo = ref.read(walletRepositoryProvider);
    try {
      final recent = await repo.gatewayAudience(g.code, 'RECENT');
      if (mounted) setState(() => _recentCount = recent);
    } catch (_) {}
    try {
      final all = await repo.gatewayAudience(g.code, 'ALL');
      if (mounted) setState(() => _allCount = all);
    } catch (_) {}
  }

  void _chooseReopen(String key) {
    final now = DateTime.now();
    setState(() {
      _reopenChoice = key;
      switch (key) {
        case '30m':
          _reopenAt = now.add(const Duration(minutes: 30));
        case '1h':
          _reopenAt = now.add(const Duration(hours: 1));
        case '4h':
          _reopenAt = now.add(const Duration(hours: 4));
        case 'tomorrow':
          final t = now.add(const Duration(days: 1));
          _reopenAt = DateTime(t.year, t.month, t.day, 8);
        default:
          _reopenAt = null;
      }
    });
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final day = await showDatePicker(context: context, initialDate: _reopenAt ?? now, firstDate: now, lastDate: now.add(const Duration(days: 60)));
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_reopenAt ?? now.add(const Duration(hours: 1))));
    if (time == null || !mounted) return;
    setState(() {
      _reopenChoice = 'custom';
      _reopenAt = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    });
  }

  PaymentGateway get _draft => PaymentGateway(<String, dynamic>{
        'code': g.code,
        'label': g.label,
        'depositsOpen': !_offDeposits,
        'withdrawalsOpen': !_offWithdrawals,
        'reasonKind': _reason,
        'reasonLabel': gatewayReasons[_reason],
        'message': _message.text.trim(),
        'reopenAt': _reopenAt?.toUtc().toIso8601String(),
        'since': DateTime.now().toUtc().toIso8601String(),
      });

  Future<void> _save() async {
    if (!_offDeposits && !_offWithdrawals) {
      setState(() => _error = 'Choose deposits, withdrawals or both to switch off. To switch everything on, close this and use Switch on.');
      return;
    }
    if (_reopenAt != null && !_reopenAt!.isAfter(DateTime.now())) {
      setState(() => _error = 'The time to switch it back on has already passed. Pick a later time.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(walletRepositoryProvider).saveGateway(g.code, <String, dynamic>{
        'depositsOpen': !_offDeposits,
        'withdrawalsOpen': !_offWithdrawals,
        'reasonKind': _reason,
        'message': _message.text.trim(),
        if (_reopenAt != null) 'reopenAt': _reopenAt!.toUtc().toIso8601String(),
        'notifyCustomers': _scope,
        'notifyOnReopen': _scope != 'NONE' && _onReopen,
        'alertStaff': _alertStaff,
        'sendNotice': _scope != 'NONE' && _sendNow,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiException.from(e).message;
        });
      }
    }
  }

  Widget _label(String text, {String? hint}) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor))),
          ],
        ),
      );

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(label: Text(label), selected: selected, onSelected: _saving ? null : (_) => onTap());

  @override
  Widget build(BuildContext context) {
    final days = widget.data.recentDays;
    final recent = _recentCount == null ? '' : ' (${_recentCount!})';
    final all = _allCount == null ? '' : ' (${_allCount!})';
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(widget.editing ? 'Notice for ${g.label}' : 'Switch off ${g.label}', style: context.display(size: 20, weight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Customers see this on the deposit and withdraw screens, and you choose who is emailed.', style: TextStyle(fontSize: 13.5, height: 1.4, color: context.mutedColor)),
          _label('What to switch off'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilterChip(label: const Text('Deposits'), selected: _offDeposits, onSelected: _saving ? null : (v) => setState(() => _offDeposits = v)),
              FilterChip(label: const Text('Withdrawals'), selected: _offWithdrawals, onSelected: _saving ? null : (v) => setState(() => _offWithdrawals = v)),
            ],
          ),
          _label('Why', hint: 'Shown to customers as a short heading.'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[for (final e in gatewayReasons.entries) _chip(e.value, _reason == e.key, () => setState(() => _reason = e.key))],
          ),
          _label('Message for customers', hint: 'Plain words. Say what is wrong and what they can do.'),
          PTextField(label: 'Message', controller: _message, optional: true, maxLines: 4, minLines: 3, maxLength: widget.data.maxMessageLength, onChanged: (_) => setState(() {})),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (var i = 0; i < _templates.length; i++)
                ActionChip(
                  label: Text(const <String>['Provider problem', 'Maintenance', 'Slow confirmations'][i]),
                  onPressed: _saving ? null : () => setState(() => _message.text = _templates[i]),
                ),
            ],
          ),
          _label('Switch back on', hint: 'It opens by itself at that time, and customers see it as when to expect it back.'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _chip('I will do it myself', _reopenChoice == 'manual', () => _chooseReopen('manual')),
              _chip('In 30 minutes', _reopenChoice == '30m', () => _chooseReopen('30m')),
              _chip('In 1 hour', _reopenChoice == '1h', () => _chooseReopen('1h')),
              _chip('In 4 hours', _reopenChoice == '4h', () => _chooseReopen('4h')),
              _chip('Tomorrow 08:00', _reopenChoice == 'tomorrow', () => _chooseReopen('tomorrow')),
              _chip(_reopenChoice == 'custom' && _reopenAt != null ? formatDateTime(_reopenAt) : 'Pick a time', _reopenChoice == 'custom', _pickTime),
            ],
          ),
          _label('Email customers', hint: 'Choose who gets an email about it.'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _chip('Nobody', _scope == 'NONE', () => setState(() => _scope = 'NONE')),
              _chip('Recent users$recent', _scope == 'RECENT', () => setState(() => _scope = 'RECENT')),
              _chip('Everyone$all', _scope == 'ALL', () => setState(() => _scope = 'ALL')),
            ],
          ),
          if (_scope == 'RECENT')
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('Recent users are people who deposited or withdrew with ${g.label} in the last $days days.', style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
          if (_scope != 'NONE') ...<Widget>[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(widget.editing ? 'Send the email now' : 'Send the email when I save', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text(widget.editing ? 'Off by default so that changing the wording does not email people again.' : 'Turn off to save the switch without emailing anyone yet.', style: const TextStyle(fontSize: 12.5)),
              value: _sendNow,
              onChanged: _saving ? null : (v) => setState(() => _sendNow = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Email them again when it is back', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              value: _onReopen,
              onChanged: _saving ? null : (v) => setState(() => _onReopen = v),
            ),
          ],
          _label('Staff'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Email staff about this switch', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text(widget.data.staffAddressesConfigured ? 'The staff addresses set on the server and you.' : 'You. Set GATEWAY_STAFF_EMAILS on the wallet service to reach others too.', style: const TextStyle(fontSize: 12.5)),
            value: _alertStaff,
            onChanged: _saving ? null : (v) => setState(() => _alertStaff = v),
          ),
          _label('What customers will see'),
          GatewayNoticeCard(gateway: _draft, deposit: _offDeposits && _offWithdrawals ? null : _offDeposits),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: InlineMessage(_error!, kind: MessageKind.error)),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(child: PButton(label: 'Cancel', kind: PButtonKind.outline, expand: true, onPressed: _saving ? null : () => Navigator.of(context).pop(false))),
              const SizedBox(width: 12),
              Expanded(child: PButton(label: widget.editing ? 'Save' : 'Switch off', kind: PButtonKind.danger, expand: true, loading: _saving, onPressed: _save)),
            ],
          ),
        ],
      ),
    );
  }
}

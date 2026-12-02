import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/call_models.dart';
import '../../data/models/technician_models.dart';
import '../../data/repositories/technician_repository.dart';
import '../../state/technician_providers.dart';
import 'job_widgets.dart';
import 'technician_widgets.dart';

/// One job from start to finish: what is wanted, the price talks, what happens next, payment and the rating. The buttons
/// shown come from the server's list of what this person may do now, so the screen never repeats the rules.
class JobDetailScreen extends ConsumerStatefulWidget {
  const JobDetailScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends ConsumerState<JobDetailScreen> {
  String? _busy;

  Future<void> _run(String key, Future<Object?> Function() call, {String? done}) async {
    setState(() => _busy = key);
    try {
      await call();
      refreshJobData(ref, widget.jobId);
      if (mounted && done != null) showToast(context, done);
    } catch (e) {
      if (mounted) {
        showApiError(context, e);
        refreshJobData(ref, widget.jobId);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  TechnicianRepository get _repo => ref.read(technicianRepositoryProvider);

  Future<void> _price(JobModel j, {required bool counter}) async {
    final res = await showCenteredSheet<_PriceAnswer>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PriceSheet(job: j, counter: counter),
    );
    if (res == null) return;
    await _run('offer', () => _repo.offer(j.id, res.amount, message: res.message), done: counter ? 'Your price was sent' : 'Your quote was sent');
  }

  Future<void> _accept(JobModel j) async {
    final o = j.latestOffer;
    if (o == null) return;
    final ok = await confirmDialog(
      context,
      title: 'Agree on ${jobMoney(o.amount, j.currency)}?',
      message: j.asCustomer
          ? 'You will pay ${j.technicianName} this amount after the work is done. Nothing is charged now.'
          : 'You will do this job for ${jobMoney(o.amount, j.currency)}. ${j.customerName} pays you after the work is done.',
      confirmLabel: 'Agree',
    );
    if (!ok) return;
    await _run('accept', () => _repo.acceptOffer(j.id), done: 'Price agreed');
  }

  Future<void> _decline(JobModel j) async {
    final reason = await promptDialog(context, title: 'Decline this job?', label: 'Reason (optional)', confirmLabel: 'Decline');
    if (reason == null || !mounted) return;
    final sure = await confirmDialog(context, title: 'Are you sure?', message: 'The customer is told you declined and the job closes.', confirmLabel: 'Yes, decline it', cancelLabel: 'Go back', danger: true);
    if (!sure) return;
    await _run('decline', () => _repo.decline(j.id, reason: reason), done: 'Job declined');
  }

  Future<void> _cancel(JobModel j) async {
    final reason = await promptDialog(context, title: 'Cancel this job?', label: 'Reason (optional)', confirmLabel: 'Cancel job');
    if (reason == null || !mounted) return;
    final sure = await confirmDialog(context, title: 'Are you sure?', message: 'The job closes straight away and the technician is told. This cannot be taken back.', confirmLabel: 'Yes, cancel the job', cancelLabel: 'Keep the job', danger: true);
    if (!sure) return;
    await _run('cancel', () => _repo.cancel(j.id, reason: reason), done: 'Job cancelled');
  }

  Future<void> _start(JobModel j) async {
    await _run('start', () => _repo.start(j.id), done: 'Work started');
  }

  Future<void> _finish(JobModel j) async {
    final note = await promptDialog(
      context,
      title: 'Work finished?',
      label: 'What did you do? (optional)',
      message: '${j.customerName} will be asked to pay ${jobMoney(j.agreedAmount, j.currency)}.',
      confirmLabel: 'Mark as done',
    );
    if (note == null) return;
    await _run('done', () => _repo.done(j.id, note: note), done: 'Marked as done. The customer can pay now.');
  }

  Future<void> _pay(JobModel j) async {
    final ok = await confirmDialog(
      context,
      title: 'Pay ${jobMoney(j.agreedAmount, j.currency)}?',
      message: 'This is paid from your wallet straight to ${j.technicianName}. ${j.technicianName} receives the full amount. The wallet may add its own small transfer fee on top.',
      confirmLabel: 'Pay now',
    );
    if (!ok) return;
    await _run('pay', () => _repo.pay(j.id), done: 'Paid. Thank you!');
  }

  Future<void> _rate(JobModel j) async {
    final res = await showCenteredSheet<_RatingAnswer>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RateSheet(name: j.technicianName),
    );
    if (res == null) return;
    await _run('rate', () => _repo.rate(j.id, res.stars, comment: res.comment), done: 'Thanks for rating');
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(technicianJobProvider(widget.jobId));
    return SubPage(
      title: 'Job',
      fallbackRoute: '/home',
      actions: <Widget>[IconButton(tooltip: 'Refresh', onPressed: () => refreshJobData(ref, widget.jobId), icon: const Icon(Icons.refresh_rounded))],
      body: AsyncBody<JobModel>(
        value: job,
        onRetry: () => ref.invalidate(technicianJobProvider(widget.jobId)),
        builder: (j) => PageBody(
          bottomPadding: 60,
          onRefresh: () async {
            ref.invalidate(technicianJobProvider(widget.jobId));
            await ref.read(technicianJobProvider(widget.jobId).future).then<Object?>((v) => v, onError: (_) => null);
          },
          children: <Widget>[
            _Header(job: j),
            const SizedBox(height: 14),
            _NextStep(job: j, busy: _busy, onQuote: () => _price(j, counter: false), onCounter: () => _price(j, counter: true), onAccept: () => _accept(j), onDecline: () => _decline(j), onCancel: () => _cancel(j), onStart: () => _start(j), onDone: () => _finish(j), onPay: () => _pay(j), onRate: () => _rate(j)),
            if (j.otherPartyId != null && j.isOpen) ...<Widget>[const SizedBox(height: 14), _Talk(job: j)],
            if (j.offers.isNotEmpty) ...<Widget>[const SectionHeader('Price talks'), _Offers(job: j)],
            const SectionHeader('The job'),
            _Details(job: j),
            if (j.status == 'COMPLETED' && j.ratingStars != null) ...<Widget>[const SectionHeader('Rating'), _Rating(job: j)],
            const SectionHeader('What happened'),
            _Timeline(events: j.events),
          ],
        ),
      ),
    );
  }
}

// =====================================================================================================================

class _Header extends StatelessWidget {
  const _Header({required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context) {
    final color = jobColor(context, job.status);
    return PCard(
      borderColor: color.op(0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              IconBadge(tradeIcon(job.category), size: 50),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(job.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19, height: 1.2)),
                    const SizedBox(height: 3),
                    Text(job.reference, style: TextStyle(fontSize: 12.5, color: context.mutedColor, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: <Widget>[JobStatusPill(job, dense: false), if (job.isUrgent) StatusPill(job.urgencyLabel.isEmpty ? 'Urgent' : job.urgencyLabel, color: context.pal.bad, icon: Icons.priority_high_rounded)]),
          if (job.statusDescription.isNotEmpty) ...<Widget>[const SizedBox(height: 12), Text(job.statusDescription, style: TextStyle(height: 1.45, color: context.mutedColor))],
        ],
      ),
    );
  }
}

/// The big card: the price and the buttons that move the job on.
class _NextStep extends StatelessWidget {
  const _NextStep({
    required this.job,
    required this.busy,
    required this.onQuote,
    required this.onCounter,
    required this.onAccept,
    required this.onDecline,
    required this.onCancel,
    required this.onStart,
    required this.onDone,
    required this.onPay,
    required this.onRate,
  });

  final JobModel job;
  final String? busy;
  final VoidCallback onQuote, onCounter, onAccept, onDecline, onCancel, onStart, onDone, onPay, onRate;

  @override
  Widget build(BuildContext context) {
    final j = job;
    final pal = context.pal;
    final o = j.latestOffer;
    final agreed = j.agreedAmount;

    String headline;
    String? sub;
    if (j.status == 'COMPLETED') {
      headline = j.paymentStatus == 'PAID' ? 'Paid ${jobMoney(agreed, j.currency)}' : 'Completed';
      sub = j.paidAt == null ? null : 'Paid ${formatDateTime(j.paidAt)}';
    } else if (agreed != null) {
      headline = jobMoney(agreed, j.currency);
      sub = 'Agreed price';
    } else if (o != null && o.pending) {
      headline = jobMoney(o.amount, j.currency);
      sub = o.byCustomer ? '${o.byName} offered' : '${o.byName} quoted';
    } else if (j.status == 'DECLINED' || j.status == 'CANCELLED') {
      headline = j.status == 'DECLINED' ? 'Declined' : 'Cancelled';
      sub = j.declineReason ?? j.cancelReason;
    } else {
      headline = 'No price yet';
      sub = j.asTechnician ? 'Send your price so the customer can agree.' : 'Waiting for ${j.technicianName} to send a price.';
    }

    final primary = <Widget>[];
    if (j.can('PAY')) primary.add(PButton(label: 'Pay ${jobMoney(agreed, j.currency)}', icon: Icons.account_balance_wallet_rounded, loading: busy == 'pay', onPressed: onPay));
    if (j.can('ACCEPT_OFFER') && o != null) primary.add(PButton(label: 'Agree ${jobMoney(o.amount, j.currency)}', icon: Icons.handshake_rounded, loading: busy == 'accept', onPressed: onAccept));
    if (j.can('START')) primary.add(PButton(label: 'Start work', icon: Icons.play_arrow_rounded, loading: busy == 'start', onPressed: onStart));
    if (j.can('DONE')) primary.add(PButton(label: 'Work is done', icon: Icons.task_alt_rounded, loading: busy == 'done', onPressed: onDone));
    if (j.can('RATE')) primary.add(PButton(label: 'Rate the work', icon: Icons.star_rounded, kind: PButtonKind.accent, loading: busy == 'rate', onPressed: onRate));
    if (j.can('QUOTE')) primary.add(PButton(label: o == null ? 'Send my price' : 'Change my price', icon: Icons.sell_outlined, kind: j.can('ACCEPT_OFFER') ? PButtonKind.outline : PButtonKind.primary, loading: busy == 'offer', onPressed: onQuote));
    if (j.can('COUNTER')) primary.add(PButton(label: 'Offer another price', icon: Icons.swap_horiz_rounded, kind: PButtonKind.outline, loading: busy == 'offer', onPressed: onCounter));

    final secondary = <Widget>[
      if (j.can('DECLINE')) PButton(label: 'Decline', kind: PButtonKind.text, loading: busy == 'decline', onPressed: onDecline),
      if (j.can('CANCEL')) PButton(label: 'Cancel job', kind: PButtonKind.text, loading: busy == 'cancel', onPressed: onCancel),
    ];

    return PCard(
      color: pal.accentSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(headline, style: context.display(size: 30, weight: FontWeight.w800, spacing: -1)),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, style: TextStyle(color: context.mutedColor, fontWeight: FontWeight.w600))),
          if (j.budget != null && agreed == null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Customer budget ${jobMoney(j.budget, j.currency)}', style: TextStyle(fontSize: 13, color: context.mutedColor))),
          if (o != null && o.message != null && o.pending) Padding(padding: const EdgeInsets.only(top: 10), child: Text('"${o.message}"', style: const TextStyle(fontStyle: FontStyle.italic, height: 1.4))),
          if (j.paymentStatus == 'FAILED' && j.paymentFailureReason != null) ...<Widget>[const SizedBox(height: 12), InlineMessage(j.paymentFailureReason!, kind: MessageKind.error)],
          if (j.status == 'WORK_DONE' && j.asTechnician) ...<Widget>[const SizedBox(height: 12), const InlineMessage('Waiting for the customer to pay. You are paid straight into your wallet.')],
          if (j.status == 'AGREED' && j.asCustomer) ...<Widget>[const SizedBox(height: 12), const InlineMessage('Price agreed. The technician will start the work. You pay after it is done.')],
          if (primary.isNotEmpty) ...<Widget>[const SizedBox(height: 16), Wrap(spacing: 10, runSpacing: 10, children: primary)],
          if (secondary.isNotEmpty) ...<Widget>[const SizedBox(height: 6), Wrap(spacing: 4, children: secondary)],
        ],
      ),
    );
  }
}

class _Talk extends ConsumerWidget {
  const _Talk({required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = (job.otherPartyName ?? 'them').split(' ').first;
    return PCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Talk to $name', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
          const SizedBox(height: 4),
          Text('Agree the price and the time by message or a call. Then agree it here so both of you have it on record.', style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              PButton(label: 'Message', icon: Icons.chat_bubble_outline_rounded, kind: PButtonKind.outline, onPressed: () => messageOtherParty(context, ref, job.otherPartyId)),
              PButton(label: 'Call', icon: Icons.call_outlined, kind: PButtonKind.outline, onPressed: () => callOtherParty(context, ref, job.otherPartyId, CallMedia.audio)),
              PButton(label: 'Video', icon: Icons.videocam_outlined, kind: PButtonKind.outline, onPressed: () => callOtherParty(context, ref, job.otherPartyId, CallMedia.video)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Offers extends StatelessWidget {
  const _Offers({required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final list = job.offers.reversed.toList();
    return PCard(
      child: Column(
        children: <Widget>[
          for (var i = 0; i < list.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(list[i].byCustomer ? Icons.person_outline_rounded : Icons.engineering_outlined, size: 22, color: context.mutedColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('${list[i].byName} ${list[i].byCustomer ? 'offered' : 'quoted'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        if (list[i].message != null) Text(list[i].message!, style: TextStyle(color: context.mutedColor, height: 1.35)),
                        Text(timeAgo(list[i].at), style: TextStyle(fontSize: 12, color: context.mutedColor)),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(jobMoney(list[i].amount, job.currency), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                      if (list[i].state == 'ACCEPTED') StatusPill('Agreed', color: pal.good, dense: true) else if (list[i].state == 'SUPERSEDED') Text('Replaced', style: TextStyle(fontSize: 12, color: context.mutedColor)),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context) {
    final j = job;
    return PCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (j.description != null) ...<Widget>[Text(j.description!, style: const TextStyle(height: 1.5)), const SizedBox(height: 12)],
          Fact('Customer', j.customerName),
          Fact('Technician', j.technicianName),
          Fact('Where', j.where),
          if (j.address != null && j.address != j.where) Fact('Address', j.address),
          Fact('When', j.preferredAt == null ? null : formatDateTime(j.preferredAt)),
          Fact('Urgency', j.urgencyLabel),
          Fact('Asked', formatDateTime(j.createdAt)),
          Fact('Agreed', j.agreedAt == null ? null : formatDateTime(j.agreedAt)),
          Fact('Started', j.startedAt == null ? null : formatDateTime(j.startedAt)),
          Fact('Finished', j.doneAt == null ? null : formatDateTime(j.doneAt)),
          Fact('Work note', j.completionNote),
        ],
      ),
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating({required this.job});

  final JobModel job;

  @override
  Widget build(BuildContext context) {
    return PCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          RatingStars(value: (job.ratingStars ?? 0).toDouble(), size: 22, showNumber: false),
          if (job.ratingComment != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(job.ratingComment!, style: const TextStyle(height: 1.45))),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.events});

  final List<JobEventModel> events;

  @override
  Widget build(BuildContext context) {
    final list = events.reversed.toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return PCard(
      child: Column(
        children: <Widget>[
          for (final e in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(jobIcon(e.status), size: 18, color: jobColor(context, e.status)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(e.text, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35)),
                        Text('${e.actorName == null ? '' : '${e.actorName} · '}${formatDateTime(e.at)}', style: TextStyle(fontSize: 12, color: context.mutedColor)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// =====================================================================================================================
// Sheets
// =====================================================================================================================

class _PriceAnswer {
  const _PriceAnswer(this.amount, this.message);

  final double amount;
  final String? message;
}

class _PriceSheet extends StatefulWidget {
  const _PriceSheet({required this.job, required this.counter});

  final JobModel job;
  final bool counter;

  @override
  State<_PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends State<_PriceSheet> {
  late final TextEditingController _amount;
  final _message = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final start = widget.job.latestOffer?.amount ?? widget.job.budget;
    _amount = TextEditingController(text: start == null ? '' : (start == start.roundToDouble() ? start.toStringAsFixed(0) : start.toStringAsFixed(2)));
  }

  @override
  void dispose() {
    _amount.dispose();
    _message.dispose();
    super.dispose();
  }

  void _send() {
    final v = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (v == null || v <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    Navigator.of(context).pop(_PriceAnswer(v, _message.text.trim().isEmpty ? null : _message.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.counter ? 'Offer a price' : 'Your price for this job', style: context.display(size: 22, weight: FontWeight.w800, spacing: -0.5)),
            const SizedBox(height: 6),
            Text(
              widget.counter
                  ? '${j.technicianName} can agree, or answer with another price. You can also talk it over by message or call.'
                  : 'Tell ${j.customerName} the total to do this job. They can agree, or offer a different price.',
              style: TextStyle(height: 1.4, color: context.mutedColor),
            ),
            if (j.budget != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Customer budget: ${jobMoney(j.budget, j.currency)}', style: const TextStyle(fontWeight: FontWeight.w700))),
            const SizedBox(height: 16),
            PTextField(
              label: 'Amount (${j.currency})',
              controller: _amount,
              autofocus: true,
              errorText: _error,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              prefixIcon: Icons.payments_outlined,
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 14),
            PTextField(label: 'Message', controller: _message, optional: true, hint: 'What the price covers, materials, how long it takes', minLines: 2, maxLines: 4, maxLength: 500),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                PButton(label: 'Cancel', kind: PButtonKind.text, onPressed: () => Navigator.of(context).pop()),
                const SizedBox(width: 8),
                PButton(label: widget.counter ? 'Send offer' : 'Send price', icon: Icons.send_rounded, onPressed: _send),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RatingAnswer {
  const _RatingAnswer(this.stars, this.comment);

  final int stars;
  final String? comment;
}

class _RateSheet extends StatefulWidget {
  const _RateSheet({required this.name});

  final String name;

  @override
  State<_RateSheet> createState() => _RateSheetState();
}

class _RateSheetState extends State<_RateSheet> {
  int _stars = 0;
  final _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('How was ${widget.name}\'s work?', textAlign: TextAlign.center, style: context.display(size: 22, weight: FontWeight.w800, spacing: -0.5)),
            const SizedBox(height: 14),
            StarPicker(value: _stars, onChanged: (v) => setState(() => _stars = v)),
            const SizedBox(height: 14),
            PTextField(label: 'Tell others about it', controller: _comment, optional: true, hint: 'On time? Tidy? Fair price?', minLines: 3, maxLines: 5, maxLength: 600),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                PButton(label: 'Not now', kind: PButtonKind.text, onPressed: () => Navigator.of(context).pop()),
                const SizedBox(width: 8),
                PButton(label: 'Send rating', icon: Icons.star_rounded, kind: PButtonKind.accent, onPressed: _stars == 0 ? null : () => Navigator.of(context).pop(_RatingAnswer(_stars, _comment.text.trim().isEmpty ? null : _comment.text.trim()))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

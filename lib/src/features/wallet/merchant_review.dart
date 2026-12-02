import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../state/providers.dart';
import '../shared/person_widgets.dart';
import '../shared/resource_form.dart';
import '../shared/resource_view.dart';
import '../shared/service_widgets.dart';
import 'merchant_application_view.dart';

/// Merchant applications for Admin, Finance and Operations staff. The developers team applies for a business on the
/// developer portal, and staff review the documents here and decide. What each person may do follows their role.
class MerchantReviewTab extends ConsumerStatefulWidget {
  const MerchantReviewTab({super.key});

  @override
  ConsumerState<MerchantReviewTab> createState() => _MerchantReviewTabState();
}

class _MerchantReviewTabState extends ConsumerState<MerchantReviewTab> {
  static const List<(String?, String)> _filters = <(String?, String)>[
    (null, 'All'),
    ('SUBMITTED', 'Waiting'),
    ('IN_REVIEW', 'In review'),
    ('RETURNED', 'Returned'),
    ('APPROVED', 'Approved'),
    ('REJECTED', 'Rejected'),
    ('DRAFT', 'Drafts'),
  ];

  String? _status;
  int _bump = 0;

  Future<void> _open(BuildContext context, Json item) async {
    final id = pick(item, <String>['applicationId']);
    if (id.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SubPage(
          title: pick(item, <String>['businessName'], 'Merchant application'),
          body: MerchantApplicationReview(applicationId: id),
        ),
      ),
    );
    if (mounted) setState(() => _bump++);
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(walletRepositoryProvider);
    return Column(
      children: <Widget>[
        SizedBox(
          height: 52,
          child: ScrollRail(child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: <Widget>[
              for (final f in _filters)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(f.$2), selected: _status == f.$1, onSelected: (_) => setState(() => _status = f.$1)),
                ),
            ],
          )),
        ),
        Expanded(
          child: ResourceSection(
            refreshKey: '$_status$_bump',
            load: () => repo.adminMerchantApplications(status: _status),
            intro: 'Applications from the developers team. Open one to read its documents and decide.',
            emptyTitle: 'No applications',
            emptyMessage: 'Business applications made on the developer portal appear here once they are started.',
            emptyIcon: Icons.storefront_outlined,
            onOpen: _open,
            row: RowView(
              icon: Icons.storefront_outlined,
              leading: (context, m) => PersonAvatar(
                PersonRef(
                  email: pick(m, <String>['applicantEmail']).isEmpty ? null : pick(m, <String>['applicantEmail']),
                  name: pick(m, <String>['applicantName']).isEmpty ? null : pick(m, <String>['applicantName']),
                ),
                tappable: false,
                fallback: const Icon(Icons.storefront_outlined),
              ),
              title: (m) => pick(m, <String>['businessName', 'tradingName'], 'Application'),
              subtitle: (m) => <String>[
                pick(m, <String>['applicantName']),
                if (pick(m, <String>['submittedAt']).isNotEmpty) 'Sent ${displayValue(m['submittedAt'])}' else 'Not sent yet',
              ].where((e) => e.isNotEmpty).join('  ·  '),
              status: (m) => pick(m, <String>['status']),
              trailing: (m) => pick(m, <String>['merchantNumber']),
            ),
          ),
        ),
      ],
    );
  }
}

/// One application for a reviewer: who applied, the documents (open them to read, mark each one), the details, the
/// timeline, and the steps this role may take now. It reloads after every step.
class MerchantApplicationReview extends ConsumerStatefulWidget {
  const MerchantApplicationReview({super.key, required this.applicationId});

  final String applicationId;

  @override
  ConsumerState<MerchantApplicationReview> createState() => _MerchantApplicationReviewState();
}

class _MerchantApplicationReviewState extends ConsumerState<MerchantApplicationReview> {
  static const Map<String, String> _returnFields = <String, String>{
    'registeredName': 'Registered name',
    'tradingName': 'Trading name',
    'registrationNumber': 'Registration number',
    'taxPin': 'Tax PIN',
    'businessType': 'Business type',
    'country': 'Country',
    'city': 'City',
    'physicalAddress': 'Physical address',
    'industry': 'Industry',
    'businessDescription': 'Business description',
    'expectedMonthlyVolumeUsd': 'Expected monthly volume',
    'contactName': 'Contact name',
    'contactEmail': 'Contact email',
    'contactPhone': 'Contact phone',
    'directors': 'Directors',
    'walletAccountNumber': 'Wallet account',
    'document:BUSINESS_REGISTRATION': 'Document: business registration',
    'document:CERTIFICATE_OF_INCORPORATION': 'Document: certificate of incorporation',
    'document:TAX_COMPLIANCE': 'Document: tax compliance',
    'document:DIRECTOR_ID': 'Document: director ID',
    'document:PROOF_OF_ADDRESS': 'Document: proof of address',
    'document:BANK_STATEMENT': 'Document: bank statement',
    'document:AUTHORISATION_LETTER': 'Document: authorisation letter',
    'document:OTHER': 'Document: other',
  };

  Json? _app;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final app = await ref.read(walletRepositoryProvider).adminMerchantApplication(widget.applicationId);
      if (!mounted) return;
      setState(() {
        _app = _shaped(app);
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  /// The staff view names the applicant inside the form and the people in the timeline as objects. The shared header reads
  /// flat fields, so they are copied out here.
  static Json _shaped(Json a) {
    final form = asMap(a['form']);
    String text(Object? v) => v == null ? '' : v.toString();
    final events = <Json>[
      for (final e in listOf(a['timeline']))
        <String, dynamic>{...e, 'by': _who(asMap(e['actor']))},
    ];
    return <String, dynamic>{
      ...a,
      'applicantName': text(form['contactName']),
      'applicantEmail': text(form['contactEmail']),
      'applicantRole': text(form['applicantRole']),
      'applicant': <String, dynamic>{'phone': text(form['contactPhone'])},
      'appliedOnBehalf': form['onBehalf'] == true,
      'timeline': events,
    };
  }

  static String _who(Json actor) {
    final type = pick(actor, <String>['type']);
    if (type == 'APPLICANT') return 'Applicant';
    if (type == 'SYSTEM') return 'System';
    final name = pick(actor, <String>['name']);
    final role = pick(actor, <String>['role']);
    return <String>[name, if (role.isNotEmpty) sentence(role)].where((e) => e.isNotEmpty).join(', ');
  }

  bool _can(Json m, String step) => asMap(m['can'])[step] == true;

  Future<void> _mark(Json doc, String verdict) async {
    final repo = ref.read(walletRepositoryProvider);
    final id = pick(doc, <String>['documentId']);
    if (verdict == 'REJECTED') {
      final ok = await showResourceForm(
        context,
        title: 'Reject document',
        subtitle: 'The applicant is told what to fix.',
        submitLabel: 'Reject document',
        danger: true,
        fields: const <FieldSpec>[FieldSpec('note', 'Why it is rejected', kind: FieldKind.multiline, required: true, maxLength: 1000)],
        onSubmit: (v) async {
          await repo.adminMerchantVerdict(widget.applicationId, id, verdict, note: '${v['note'] ?? ''}'.trim());
        },
      );
      if (ok) await _load();
      return;
    }
    try {
      await repo.adminMerchantVerdict(widget.applicationId, id, verdict);
      if (mounted) showToast(context, verdict == 'ACCEPTED' ? 'Document accepted' : 'Document marked as pending');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  List<ItemAction> _actions() {
    final repo = ref.read(walletRepositoryProvider);
    final id = widget.applicationId;
    Future<void> step(String name, [Map<String, dynamic>? body]) => repo.adminMerchantStep(id, name, body: body);
    String? clean(Object? v) {
      final s = v?.toString().trim() ?? '';
      return s.isEmpty ? null : s;
    }

    return <ItemAction>[
      ItemAction(
        'Start review',
        Icons.play_arrow_rounded,
        visible: (m) => _can(m, 'startReview'),
        confirm: 'You will be shown as the reviewer of this application.',
        done: 'Review started',
        run: (m, _) => step('start-review'),
      ),
      ItemAction(
        'Add note',
        Icons.sticky_note_2_outlined,
        visible: (m) => _can(m, 'note'),
        subtitle: 'Only staff can see notes.',
        submitLabel: 'Add note',
        done: 'Note added',
        fields: const <FieldSpec>[FieldSpec('note', 'Note', kind: FieldKind.multiline, required: true, maxLength: 2000)],
        run: (m, v) => step('notes', <String, dynamic>{'note': '${v['note'] ?? ''}'.trim()}),
      ),
      ItemAction(
        'Return for correction',
        Icons.undo_rounded,
        visible: (m) => _can(m, 'returnForCorrection'),
        subtitle: 'The applicant can change the form and documents, then send it again.',
        submitLabel: 'Return',
        done: 'Returned to the applicant',
        fields: const <FieldSpec>[
          FieldSpec('message', 'Message to the applicant', kind: FieldKind.multiline, required: true, maxLength: 2000),
          FieldSpec('field', 'What needs fixing', kind: FieldKind.select, required: true, options: _returnFields),
          FieldSpec('itemMessage', 'What to change', kind: FieldKind.multiline, required: true, maxLength: 1000, helper: 'For the item chosen above.'),
        ],
        run: (m, v) => step('return', <String, dynamic>{
          'message': '${v['message'] ?? ''}'.trim(),
          'items': <Map<String, dynamic>>[
            <String, dynamic>{'field': '${v['field'] ?? ''}', 'message': '${v['itemMessage'] ?? ''}'.trim()},
          ],
        }),
      ),
      ItemAction(
        'Approve',
        Icons.check_circle_outline_rounded,
        visible: (m) => _can(m, 'approve'),
        subtitle: 'Approving gives the business its merchant number and switches production on.',
        submitLabel: 'Approve',
        done: 'Application approved',
        fields: const <FieldSpec>[FieldSpec('message', 'Message to the applicant', kind: FieldKind.multiline, maxLength: 2000)],
        run: (m, v) => step('approve', <String, dynamic>{if (clean(v['message']) != null) 'message': clean(v['message'])}),
      ),
      ItemAction(
        'Reject',
        Icons.cancel_outlined,
        danger: true,
        visible: (m) => _can(m, 'reject'),
        subtitle: 'Only an administrator can open a rejected application again.',
        submitLabel: 'Reject',
        done: 'Application rejected',
        fields: const <FieldSpec>[FieldSpec('message', 'Reason', kind: FieldKind.multiline, required: true, maxLength: 2000)],
        run: (m, v) => step('reject', <String, dynamic>{'message': '${v['message'] ?? ''}'.trim()}),
      ),
      ItemAction(
        'Reopen',
        Icons.lock_open_rounded,
        visible: (m) => _can(m, 'reopen'),
        submitLabel: 'Reopen',
        done: 'Application reopened',
        fields: const <FieldSpec>[FieldSpec('message', 'Reason', kind: FieldKind.multiline, required: true, maxLength: 2000)],
        run: (m, v) => step('reopen', <String, dynamic>{'message': '${v['message'] ?? ''}'.trim()}),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final app = _app;
    if (app == null) return ErrorState(error: _error ?? ApiException('Could not load the application.'), onRetry: _load);
    final repo = ref.read(walletRepositoryProvider);
    final form = asMap(app['form']);
    final reviewer = asMap(app['reviewer']);
    final decision = asMap(app['decision']);
    final returns = listOf(app['returnItems']);
    final number = pick(app, <String>['merchantNumber']);
    final canMark = _can(app, 'verdict');
    return PageBody(
      maxWidth: 820,
      onRefresh: _load,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  StatusChip(pick(app, <String>['status'])),
                  if (number.isNotEmpty) ...<Widget>[const SizedBox(width: 8), StatusPill(number, color: Brand.success, dense: true)],
                  const Spacer(),
                  if (pick(app, <String>['submittedAt']).isNotEmpty)
                    Text('Sent ${displayValue(app['submittedAt'])}', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                ],
              ),
              if (pick(reviewer, <String>['name']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Reviewer: ${pick(reviewer, <String>['name'])}', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                ),
              const SizedBox(height: 12),
              ApplicationHeader(
                app,
                loadDocument: repo.adminMerchantDocument,
                onVerdict: canMark ? _mark : null,
                staff: true,
              ),
              if (decision.isNotEmpty && pick(decision, <String>['message']).isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InlineMessage('Decision: ${pick(decision, <String>['message'])}', kind: MessageKind.info),
                ),
              ],
              for (final r in returns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InlineMessage(
                    '${humanize(pick(r, <String>['field']))}: ${pick(r, <String>['message'])}'
                    '${r['addressed'] == true ? '  (fixed by the applicant)' : ''}',
                    kind: r['addressed'] == true ? MessageKind.success : MessageKind.warning,
                  ),
                ),
              MapDetail(form),
              const SizedBox(height: 16),
              ActionBar(actions: _actions(), item: app, onChanged: _load),
            ],
          ),
        ),
      ],
    );
  }
}

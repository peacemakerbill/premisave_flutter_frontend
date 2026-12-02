import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/utils/currencies.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../data/repositories/developer_repository.dart';
import '../../data/repositories/messenger_repository.dart' show LocalFile;
import '../../state/providers.dart';
import '../shared/business_documents.dart';
import '../shared/document_uploader.dart';
import '../shared/media_viewer.dart';
import '../shared/resource_form.dart';
import '../shared/resource_view.dart';

const Map<String, String> _methods = <String, String>{
  'MOBILE_MONEY': 'Mobile money',
  'CARD': 'Card',
  'BANK_TRANSFER': 'Bank transfer',
  'PAYPAL': 'PayPal',
  'CRYPTO': 'Crypto',
  'PREMISAVE_WALLET': 'Premisave wallet',
};

const Map<String, String> _businessTypes = <String, String>{
  'SOLE_PROPRIETOR': 'Sole proprietor',
  'PARTNERSHIP': 'Partnership',
  'LIMITED_COMPANY': 'Limited company',
  'NGO': 'NGO',
  'OTHER': 'Other',
};

/// The businesses of the developer account. A business is only needed to take real payments, never for the sandbox.
class DeveloperBusinessesTab extends ConsumerWidget {
  const DeveloperBusinessesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(developerRepositoryProvider);
    return ResourceSection(
      load: () => repo.businesses(),
      onOpen: (context, item) => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => SubPage(title: pick(item, <String>['name'], 'Business'), body: DeveloperBusinessPage(businessId: pick(item, <String>['businessId'])))),
      ),
      intro: 'Only needed to take real payments. Sandbox apps never need a business.',
      emptyTitle: 'No businesses yet',
      emptyMessage: 'Add a business, fill in its application and upload its documents. Once it is approved you can create live apps.',
      emptyIcon: Icons.business_center_outlined,
      row: RowView(
        icon: Icons.business_center_outlined,
        title: (m) => pick(m, <String>['name'], 'Business'),
        subtitle: (m) {
          final base = '${pick(m, <String>['country'])}  ${pick(m, <String>['merchantNumber'])}  ${pick(m, <String>['nextStep.message'])}'.trim();
          final pending = pendingDocumentTypes(asMap(m['application']));
          return pending.isEmpty ? base : '$base  Documents needed: ${pendingDocumentWords(pending)}.'.trim();
        },
        status: (m) => pick(m, <String>['application.status', 'status.production.status']),
      ),
      headerActions: <ItemAction>[
        ItemAction(
          'Add a business',
          Icons.add_business_outlined,
          title: 'Add a business',
          subtitle: 'Its application is started for you. Complete it from the business page.',
          fields: <FieldSpec>[
            const FieldSpec('name', 'Business name', required: true, maxLength: 160),
            const FieldSpec('tradingName', 'Trading name', maxLength: 160),
            const FieldSpec('country', 'Country', kind: FieldKind.countryCode, required: true),
            FieldSpec('currency', 'Currency', kind: FieldKind.select, options: currencyOptions),
            const FieldSpec('paymentMethods', 'Payment methods', kind: FieldKind.multiSelect, options: _methods),
            const FieldSpec('contactEmail', 'Contact email', kind: FieldKind.email),
            const FieldSpec('contactPhone', 'Contact phone', kind: FieldKind.phone, maxLength: 20),
          ],
          run: (_, v) async {
            await repo.applyForBusiness(<String, dynamic>{
              ...v,
              if (v['country'] is String) 'country': (v['country'] as String).toUpperCase(),
              if (v['currency'] is String) 'currency': (v['currency'] as String).toUpperCase(),
            });
          },
          done: 'Business added',
        ),
      ],
    );
  }
}

/// One business: where it stands, its onboarding application, documents, history and apps.
class DeveloperBusinessPage extends ConsumerStatefulWidget {
  const DeveloperBusinessPage({super.key, required this.businessId});

  final String businessId;

  @override
  ConsumerState<DeveloperBusinessPage> createState() => _DeveloperBusinessPageState();
}

class _DeveloperBusinessPageState extends ConsumerState<DeveloperBusinessPage> {
  int _bump = 0;

  void _reload() => setState(() => _bump++);

  /// The application with its form fields lifted to the top, so the edit form can start from them. Starts the
  /// application when the business has none yet.
  Future<Json> _loadApplication(DeveloperRepository repo) async {
    Json app;
    try {
      app = await repo.application(widget.businessId);
    } catch (e) {
      if (!ApiException.from(e).isNotFound) rethrow;
      app = await repo.startApplication(widget.businessId);
    }
    final flat = Map<String, dynamic>.of(app);
    flat.addAll(asMap(flat.remove('form')));
    return flat;
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(developerRepositoryProvider);
    final id = widget.businessId;
    return DefaultTabController(
      length: 5,
      child: Column(
        children: <Widget>[
          const PTabBar(
            tabs: <Tab>[Tab(text: 'Overview'), Tab(text: 'Application'), Tab(text: 'Documents'), Tab(text: 'Timeline'), Tab(text: 'Apps')],
          ),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                ResourceView(refreshKey: _bump, load: () => repo.business(id)),
                ResourceView(
                  refreshKey: _bump,
                  load: () => _loadApplication(repo),
                  hidden: const <String>{'documents', 'requiredDocuments', 'returnItems'},
                  intro: 'Fill in the form, upload the documents, then submit. A reviewer decides, and may send it back with questions.',
                  actions: _applicationActions(repo, id),
                ),
                _DocumentsTab(businessId: id, refreshKey: _bump, onChanged: _reload, loader: () => _loadApplication(repo)),
                ResourceSection(
                  refreshKey: _bump,
                  load: () => repo.applicationTimeline(id),
                  emptyTitle: 'No events yet',
                  emptyIcon: Icons.timeline_rounded,
                  row: RowView(
                    icon: Icons.timeline_rounded,
                    title: (m) => sentence(pick(m, <String>['type'], 'Event')),
                    subtitle: (m) => '${displayValue(m['at'])}  ${pick(m, <String>['message'])}'.trim(),
                    status: (m) => pick(m, <String>['toStatus']),
                  ),
                ),
                ResourceSection(
                  refreshKey: _bump,
                  load: () => repo.appsRaw(businessId: id),
                  intro: 'Apps created for this business. Create one from the Apps menu once the business is approved.',
                  emptyTitle: 'No apps for this business',
                  emptyIcon: Icons.extension_outlined,
                  row: RowView(
                    icon: Icons.extension_outlined,
                    title: (m) => pick(m, <String>['name'], 'App'),
                    subtitle: (m) => pick(m, <String>['environment']),
                    status: (m) => pick(m, <String>['status']),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<ItemAction> _applicationActions(DeveloperRepository repo, String id) {
    bool editable(Json m) => const <String>{'DRAFT', 'RETURNED'}.contains(pick(m, <String>['status']));
    return <ItemAction>[
      ItemAction(
        'Edit the form',
        Icons.edit_outlined,
        title: 'Business details',
        initialFromItem: true,
        visible: editable,
        fields: const <FieldSpec>[
          FieldSpec('businessType', 'Type of business', kind: FieldKind.select, options: _businessTypes),
          FieldSpec('registeredName', 'Registered name', maxLength: 160),
          FieldSpec('tradingName', 'Trading name', maxLength: 160),
          FieldSpec('registrationNumber', 'Registration number', maxLength: 60),
          FieldSpec('taxPin', 'Tax PIN', maxLength: 30),
          FieldSpec('country', 'Country', kind: FieldKind.countryCode),
          FieldSpec(
            'physicalAddress',
            'Physical address',
            kind: FieldKind.address,
            countryKey: 'country',
            fills: <String, String>{'street': 'physicalAddress', 'city': 'city'},
          ),
          FieldSpec('city', 'City', maxLength: 80),
          FieldSpec('website', 'Website', maxLength: 200),
          FieldSpec('industry', 'Industry', maxLength: 120),
          FieldSpec('businessDescription', 'What the business does', kind: FieldKind.multiline, maxLength: 2000),
          FieldSpec('expectedMonthlyVolumeUsd', 'Expected monthly volume (USD)', kind: FieldKind.integer),
          FieldSpec('contactName', 'Contact name', maxLength: 120),
          FieldSpec('contactEmail', 'Contact email', kind: FieldKind.email),
          FieldSpec('contactPhone', 'Contact phone', kind: FieldKind.phone, maxLength: 20),
          FieldSpec('walletAccountNumber', 'Premisave wallet email for payouts', kind: FieldKind.email),
          FieldSpec('onBehalf', 'I am applying on behalf of this business', kind: FieldKind.toggle),
          FieldSpec('applicantRole', 'My role in the business', maxLength: 80),
        ],
        run: (_, v) async {
          await repo.saveApplication(id, v);
        },
        done: 'Application saved',
      ),
      ItemAction(
        'Add a director',
        Icons.person_add_alt_outlined,
        title: 'Add a director',
        visible: editable,
        fields: const <FieldSpec>[
          FieldSpec('fullName', 'Full name', required: true, maxLength: 160),
          FieldSpec('idNumber', 'ID number', maxLength: 40),
          FieldSpec('role', 'Role', maxLength: 60, hint: 'Director, shareholder'),
          FieldSpec('ownershipPercent', 'Ownership (percent)', kind: FieldKind.integer),
        ],
        run: (item, v) async {
          // Directors sent to the service replace the whole list, so the existing ones are sent back with the new one.
          final directors = <Json>[...listOf(item['directors']), v];
          await repo.saveApplication(id, <String, dynamic>{'directors': directors});
        },
        done: 'Director added',
      ),
      ItemAction(
        'Remove a director',
        Icons.person_remove_outlined,
        title: 'Remove a director',
        danger: true,
        visible: (m) => editable(m) && listOf(m['directors']).isNotEmpty,
        fields: const <FieldSpec>[FieldSpec('number', 'Director number', kind: FieldKind.integer, required: true, helper: '1 is the first director in the list above.')],
        run: (item, v) async {
          final directors = <Json>[...listOf(item['directors'])];
          final n = (v['number'] as num).toInt();
          if (n < 1 || n > directors.length) throw ApiException('There is no director number $n.');
          directors.removeAt(n - 1);
          await repo.saveApplication(id, <String, dynamic>{'directors': directors});
        },
        done: 'Director removed',
      ),
      ItemAction(
        'Upload documents',
        Icons.upload_file_outlined,
        title: 'Documents',
        visible: editable,
        page: (item) => _UploadDocumentPage(businessId: id, application: item, onChanged: _reload),
      ),
      ItemAction(
        'Submit',
        Icons.send_rounded,
        title: 'Submit the application',
        visible: editable,
        page: (item) => _SubmitPage(businessId: id, application: item),
      ),
    ];
  }
}

/// The Documents tab: what is still needed, a card to choose each file, and the documents already in.
class _DocumentsTab extends ConsumerStatefulWidget {
  const _DocumentsTab({required this.businessId, required this.refreshKey, required this.onChanged, required this.loader});

  final String businessId;
  final Object refreshKey;
  final VoidCallback onChanged;
  final Future<Json> Function() loader;

  @override
  ConsumerState<_DocumentsTab> createState() => _DocumentsTabState();
}

class _DocumentsTabState extends ConsumerState<_DocumentsTab> {
  Json? _application;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_DocumentsTab old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) _load();
  }

  /// Keeps showing what was loaded while a newer copy comes, so choosing files is never interrupted.
  Future<void> _load() async {
    try {
      final a = await widget.loader();
      if (!mounted) return;
      setState(() {
        _application = a;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _application;
    if (a == null) {
      return _error != null ? ErrorState(error: _error!, onRetry: _load) : const SkeletonList();
    }
    return _BusinessDocuments(businessId: widget.businessId, application: a, onChanged: widget.onChanged);
  }
}

/// The checklist and uploader of a business application, shared by the Documents tab and the upload page.
class _BusinessDocuments extends ConsumerWidget {
  const _BusinessDocuments({required this.businessId, required this.application, required this.onChanged, this.onDone});

  final String businessId;
  final Json application;
  final VoidCallback onChanged;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(developerRepositoryProvider);
    final editable = const <String>{'DRAFT', 'RETURNED'}.contains(pick(application, <String>['status']));
    final uploader = DocumentUploader(
      title: 'Documents',
      slots: editable ? businessDocumentSlots(application) : const <DocSlot>[],
      files: businessDocumentFiles(application),
      upload: (draft) async {
        await repo.uploadApplicationDocument(
          businessId,
          LocalFile(name: draft.file.name, bytes: draft.file.bytes, path: draft.file.path, size: draft.file.size),
          type: draft.choice.type,
        );
      },
      onChanged: onChanged,
      onDone: onDone,
      // Images zoom and PDFs scroll page by page in the same viewer the chat uses.
      onView: (f) {
        final lower = f.name.toLowerCase();
        openProtectedFile(
          context,
          key: 'business-doc:$businessId:${f.id}',
          name: f.name,
          mime: lower.endsWith('.pdf') ? 'application/pdf' : (lower.endsWith('.png') ? 'image/png' : 'image/jpeg'),
          load: () => repo.downloadApplicationDocument(businessId, f.id),
        );
      },
      onRemove: editable
          ? (f) async {
              final ok = await confirmDialog(context, title: 'Remove this document?', message: f.name, confirmLabel: 'Remove', danger: true);
              if (!ok) return false;
              try {
                await repo.removeApplicationDocument(businessId, f.id);
                return true;
              } catch (e) {
                if (context.mounted) showApiError(context, e);
                return false;
              }
            }
          : null,
    );
    return PageBody(
      maxWidth: 640,
      children: <Widget>[Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: uploader)],
    );
  }
}

String formatBytesShort(int n) {
  if (n < 1024) return '$n B';
  if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
  return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _UploadDocumentPage extends StatelessWidget {
  const _UploadDocumentPage({required this.businessId, required this.application, required this.onChanged});

  final String businessId;
  final Json application;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return _BusinessDocuments(businessId: businessId, application: application, onChanged: onChanged, onDone: () => Navigator.of(context).pop(true));
  }
}

class _SubmitPage extends ConsumerStatefulWidget {
  const _SubmitPage({required this.businessId, required this.application});

  final String businessId;
  final Json application;

  @override
  ConsumerState<_SubmitPage> createState() => _SubmitPageState();
}

class _SubmitPageState extends ConsumerState<_SubmitPage> {
  final _message = TextEditingController();
  final Map<String, TextEditingController> _answers = <String, TextEditingController>{};
  bool _busy = false;
  String? _error;

  List<Json> get _items => listOf(widget.application['returnItems']).where((i) => i['addressed'] != true).toList();

  @override
  void dispose() {
    _message.dispose();
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final responses = <Json>[
        for (final i in _items)
          if ((_answers[pick(i, <String>['itemId'])]?.text ?? '').trim().isNotEmpty)
            <String, dynamic>{'itemId': pick(i, <String>['itemId']), 'response': _answers[pick(i, <String>['itemId'])]!.text.trim()},
      ];
      await ref.read(developerRepositoryProvider).submitApplication(
            widget.businessId,
            message: _message.text.trim().isEmpty ? null : _message.text.trim(),
            responses: responses.isEmpty ? null : responses,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showToast(context, 'Application submitted');
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "document:TAX_COMPLIANCE" becomes "Tax compliance document".
  static String _missingLine(Json m) {
    final field = pick(m, <String>['field']);
    final issue = pick(m, <String>['issue']);
    final label = field.startsWith('document:') ? '${businessDocumentLabel(field.substring(9))} document' : sentence(field);
    return issue.isEmpty ? label : '$label: $issue';
  }

  @override
  Widget build(BuildContext context) {
    final missing = <String>[for (final m in listOf(widget.application['missing'])) _missingLine(m)];
    return PageBody(
      maxWidth: 620,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (missing.isNotEmpty) InlineMessage('Still missing: ${missing.join(', ')}.', kind: MessageKind.warning),
              if (_items.isNotEmpty) ...<Widget>[
                const BlockTitle('Questions from the reviewer'),
                for (final i in _items) ...<Widget>[
                  Text(pick(i, <String>['message']), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  PTextField(
                    label: 'Your answer about ${humanize(pick(i, <String>['field'], 'this'))}',
                    controller: _answers.putIfAbsent(pick(i, <String>['itemId']), TextEditingController.new),
                    maxLines: 3,
                    minLines: 2,
                  ),
                  const SizedBox(height: 14),
                ],
              ],
              PTextField(label: 'Note to the reviewer', controller: _message, optional: true, maxLines: 4, minLines: 3, maxLength: 2000),
              if (_error != null) ...<Widget>[const SizedBox(height: 12), InlineMessage(_error!, kind: MessageKind.error)],
              const SizedBox(height: 18),
              PButton(label: 'Submit for review', icon: Icons.send_rounded, loading: _busy, onPressed: _submit),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/files/file_chooser.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/currencies.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../data/repositories/wallet_repository.dart';
import '../shared/resource_form.dart';
import '../shared/resource_view.dart';
import '../shared/service_widgets.dart';

// Applying for a merchant number from the wallet. A person starts the application here, fills in the business details,
// attaches the documents and submits it. The same reviewers and rules as the Developers portal apply.

const Map<String, String> _businessTypes = <String, String>{
  'SOLE_PROPRIETOR': 'Sole proprietor',
  'PARTNERSHIP': 'Partnership',
  'LIMITED_COMPANY': 'Limited company',
  'NGO': 'NGO',
  'OTHER': 'Other',
};

const Map<String, String> _documentTypes = <String, String>{
  'BUSINESS_REGISTRATION': 'Business registration',
  'CERTIFICATE_OF_INCORPORATION': 'Certificate of incorporation',
  'TAX_COMPLIANCE': 'Tax compliance',
  'DIRECTOR_ID': 'Director ID',
  'PROOF_OF_ADDRESS': 'Proof of address',
  'BANK_STATEMENT': 'Bank statement',
  'AUTHORISATION_LETTER': 'Authorisation letter',
  'OTHER': 'Other',
};

/// The statuses in which the person may still change the application.
bool _editable(Json m) => m['editable'] == true;

/// The detail of an application. One the person started in the app comes with every field of its form lifted to the top,
/// so the edit form starts from them, and with what is still missing. Others stay as the owner endpoint gives them.
Future<Json> loadMerchantApplication(WalletRepository repo, Json row) async {
  final id = pick(row, <String>['applicationId', 'id']);
  final base = await repo.merchantApplication(id);
  if (base['editable'] != true) return base;
  final full = await repo.merchantApplicationForm(id);
  final flat = <String, dynamic>{...base};
  flat.remove('form');
  flat.addAll(asMap(full['form']));
  flat['documents'] = full['documents'];
  flat['requiredDocuments'] = full['requiredDocuments'];
  flat['returnItems'] = full['returnItems'];
  flat['missing'] = full['missing'];
  flat['readyToSubmit'] = full['readyToSubmit'];
  return flat;
}

/// The button at the top of the list: start an application.
ItemAction applyForMerchantAction(WalletRepository repo, VoidCallback changed) {
  return ItemAction(
    'Apply for a merchant number',
    Icons.add_business_outlined,
    title: 'Apply for a merchant number',
    subtitle: 'Tell us about the business. The application opens as a draft, and you complete it and upload the documents next.',
    fields: <FieldSpec>[
      const FieldSpec('businessName', 'Business name', required: true, maxLength: 160),
      const FieldSpec('tradingName', 'Trading name', maxLength: 160, helper: 'The name customers know it by, if it differs.'),
      const FieldSpec('country', 'Country', kind: FieldKind.countryCode, required: true),
      FieldSpec('defaultCurrency', 'Currency', kind: FieldKind.select, options: currencyOptions, helper: 'The money the business is paid in.'),
      const FieldSpec('contactName', 'Contact name', maxLength: 120),
      const FieldSpec('contactEmail', 'Contact email', kind: FieldKind.email, helper: 'Leave empty to use your wallet email.'),
      const FieldSpec('contactPhone', 'Contact phone', kind: FieldKind.phone, maxLength: 20, verifyOwner: true),
    ],
    run: (_, v) async {
      await repo.startMerchantApplication(<String, dynamic>{
        ...v,
        if (v['country'] is String) 'country': (v['country'] as String).toUpperCase(),
        if (v['defaultCurrency'] is String) 'defaultCurrency': (v['defaultCurrency'] as String).toUpperCase(),
      });
      changed();
    },
    done: 'Application started. Open it to fill in the details and add the documents.',
  );
}

/// What a person can do to an application they started: fill in the form, add or remove directors and documents, submit.
List<ItemAction> merchantApplicationActions(WalletRepository repo, VoidCallback changed) {
  String id(Json m) => pick(m, <String>['applicationId', 'id']);
  return <ItemAction>[
    ItemAction(
      'Edit the form',
      Icons.edit_outlined,
      title: 'Business details',
      initialFromItem: true,
      visible: _editable,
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
        FieldSpec('contactPhone', 'Contact phone', kind: FieldKind.phone, maxLength: 20, verifyOwner: true),
        FieldSpec('applicantRole', 'Your role in the business', maxLength: 80, hint: 'Owner, director'),
      ],
      run: (item, v) async {
        await repo.saveMerchantApplicationForm(id(item), v);
        changed();
      },
      done: 'Application saved',
    ),
    ItemAction(
      'Add a director',
      Icons.person_add_alt_outlined,
      title: 'Add a director',
      visible: _editable,
      fields: const <FieldSpec>[
        FieldSpec('fullName', 'Full name', required: true, maxLength: 160),
        FieldSpec('idNumber', 'ID number', maxLength: 40),
        FieldSpec('role', 'Role', maxLength: 60, hint: 'Director, shareholder'),
        FieldSpec('ownershipPercent', 'Ownership (percent)', kind: FieldKind.integer),
      ],
      run: (item, v) async {
        // The directors sent replace the whole list, so the ones already there are sent back with the new one.
        final directors = <Json>[...listOf(item['directors']), v];
        await repo.saveMerchantApplicationForm(id(item), <String, dynamic>{'directors': directors});
        changed();
      },
      done: 'Director added',
    ),
    ItemAction(
      'Remove a director',
      Icons.person_remove_outlined,
      title: 'Remove a director',
      danger: true,
      visible: (m) => _editable(m) && listOf(m['directors']).isNotEmpty,
      fields: const <FieldSpec>[FieldSpec('number', 'Director number', kind: FieldKind.integer, required: true, helper: '1 is the first director in the list.')],
      run: (item, v) async {
        final directors = <Json>[...listOf(item['directors'])];
        final n = (v['number'] as num).toInt();
        if (n < 1 || n > directors.length) throw ApiException('There is no director number $n.');
        directors.removeAt(n - 1);
        await repo.saveMerchantApplicationForm(id(item), <String, dynamic>{'directors': directors});
        changed();
      },
      done: 'Director removed',
    ),
    ItemAction(
      'Upload a document',
      Icons.upload_file_outlined,
      title: 'Upload a document',
      visible: _editable,
      page: (item) => _UploadPage(repo: repo, applicationId: id(item), required: stringsOf(item['requiredDocuments']), onDone: changed),
    ),
    ItemAction(
      'Remove a document',
      Icons.delete_outline_rounded,
      title: 'Remove a document',
      danger: true,
      visible: (m) => _editable(m) && listOf(m['documents']).isNotEmpty,
      fields: const <FieldSpec>[FieldSpec('number', 'Document number', kind: FieldKind.integer, required: true, helper: '1 is the first document in the list.')],
      run: (item, v) async {
        final documents = listOf(item['documents']);
        final n = (v['number'] as num).toInt();
        if (n < 1 || n > documents.length) throw ApiException('There is no document number $n.');
        await repo.removeMerchantApplicationDocument(id(item), pick(documents[n - 1], <String>['documentId']));
        changed();
      },
      done: 'Document removed',
    ),
    ItemAction(
      'Submit',
      Icons.send_rounded,
      title: 'Submit the application',
      visible: _editable,
      page: (item) => _SubmitPage(repo: repo, applicationId: id(item), application: item, onDone: changed),
    ),
  ];
}

List<String> stringsOf(Object? v) => v is List ? <String>[for (final e in v) '$e'] : const <String>[];

// ------------------------------------------------------------------- the card

/// An application in the list. Once it is approved the merchant number is on the card, with a copy button.
Widget merchantApplicationCard(BuildContext context, Json m, VoidCallback onTap) {
  final name = pick(m, <String>['businessName', 'tradingName', 'name'], 'Application');
  final status = pick(m, <String>['status']);
  final number = pick(m, <String>['merchantNumber']);
  final production = pick(m, <String>['productionStatus']);
  final via = pick(m, <String>['submittedVia']);
  final country = pick(m, <String>['country']);
  final editable = _editable(m);
  final summary = <String>[sentence(status), if (country.isNotEmpty) country, if (via.isNotEmpty) via].where((e) => e.isNotEmpty).join(' - ');

  return PCard(
    margin: const EdgeInsets.only(bottom: 10),
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconBadge(Icons.storefront_outlined, size: 44, color: number.isNotEmpty ? Brand.success : context.pal.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (status.isNotEmpty) StatusChip(status),
          ],
        ),
        if (number.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _NumberStrip(number: number, production: production),
        ] else if (editable) ...<Widget>[
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Icon(status == 'RETURNED' ? Icons.reply_rounded : Icons.edit_note_rounded, size: 16, color: Brand.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status == 'RETURNED' ? 'Changes were asked for. Open it to answer and submit again.' : 'Draft. Open it to finish the form, add documents and submit.',
                  style: TextStyle(fontSize: 12, color: context.mutedColor),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _NumberStrip extends StatelessWidget {
  const _NumberStrip({required this.number, required this.production});

  final String number;
  final String production;

  @override
  Widget build(BuildContext context) {
    final live = production == 'ACTIVE';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: Brand.success.op(0.10),
        borderRadius: BorderRadius.circular(context.radius(12)),
        border: Border.all(color: Brand.success.op(0.35)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.pin_outlined, size: 20, color: Brand.success),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Merchant number', style: TextStyle(fontSize: 11.5, color: context.mutedColor, fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(number, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
              ],
            ),
          ),
          if (production.isNotEmpty) StatusPill(live ? 'Live' : sentence(production), color: live ? Brand.success : Brand.warning, dense: true),
          IconButton(
            tooltip: 'Copy merchant number',
            icon: const Icon(Icons.copy_rounded, size: 18),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: number));
              if (context.mounted) showToast(context, 'Merchant number copied');
            },
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- upload page

class _UploadPage extends StatefulWidget {
  const _UploadPage({required this.repo, required this.applicationId, required this.required, required this.onDone});

  final WalletRepository repo;
  final String applicationId;
  final List<String> required;
  final VoidCallback onDone;

  @override
  State<_UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<_UploadPage> {
  late String _type = widget.required.isNotEmpty && _documentTypes.containsKey(widget.required.first) ? widget.required.first : 'BUSINESS_REGISTRATION';
  ChosenFile? _file;
  bool _busy = false;
  String? _error;

  Future<void> _choose() async {
    final picked = await chooseFiles(extensions: const <String>['pdf', 'png', 'jpg', 'jpeg'], withData: true);
    if (picked.isNotEmpty) setState(() => _file = picked.first);
  }

  static String _contentType(String name) {
    final ext = name.toLowerCase().split('.').last;
    if (ext == 'pdf') return 'application/pdf';
    if (ext == 'png') return 'image/png';
    return 'image/jpeg';
  }

  Future<void> _upload() async {
    final f = _file;
    if (f == null || f.bytes == null) {
      setState(() => _error = 'Choose a file first.');
      return;
    }
    if (f.size > 8 * 1024 * 1024) {
      setState(() => _error = 'The file is over 8 MB. Choose a smaller one.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repo.uploadMerchantApplicationDocument(
        widget.applicationId,
        type: _type,
        fileName: f.name,
        contentType: _contentType(f.name),
        bytes: f.bytes!,
      );
      widget.onDone();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showToast(context, 'Document uploaded');
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageBody(
      maxWidth: 560,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.required.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text('Needed: ${widget.required.map((t) => _documentTypes[t] ?? sentence(t)).join(', ')}.', style: TextStyle(fontSize: 13, color: context.mutedColor, height: 1.4)),
                ),
              PSelectField<String>(
                label: 'What is it?',
                value: _type,
                options: <PChoice<String>>[for (final e in _documentTypes.entries) PChoice<String>(e.key, e.value)],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
              const SizedBox(height: 14),
              PButton(label: _file == null ? 'Choose a file' : _file!.name, icon: Icons.attach_file_rounded, kind: PButtonKind.outline, onPressed: _choose),
              const SizedBox(height: 6),
              Text('PDF, PNG or JPEG, up to 8 MB.', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              if (_error != null) ...<Widget>[const SizedBox(height: 12), InlineMessage(_error!, kind: MessageKind.error)],
              const SizedBox(height: 18),
              PButton(label: 'Upload', icon: Icons.cloud_upload_outlined, loading: _busy, onPressed: _upload),
            ],
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------- submit page

class _SubmitPage extends StatefulWidget {
  const _SubmitPage({required this.repo, required this.applicationId, required this.application, required this.onDone});

  final WalletRepository repo;
  final String applicationId;
  final Json application;
  final VoidCallback onDone;

  @override
  State<_SubmitPage> createState() => _SubmitPageState();
}

class _SubmitPageState extends State<_SubmitPage> {
  final TextEditingController _message = TextEditingController();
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
      await widget.repo.submitMerchantApplication(
        widget.applicationId,
        message: _message.text.trim().isEmpty ? null : _message.text.trim(),
        responses: responses.isEmpty ? null : responses,
      );
      widget.onDone();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      showToast(context, 'Application submitted. A reviewer will look at it.');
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
    final label = field.startsWith('document:') ? '${sentence(field.substring(9))} document' : sentence(field);
    return issue.isEmpty ? label : '$label: $issue';
  }

  @override
  Widget build(BuildContext context) {
    final missing = listOf(widget.application['missing']);
    return PageBody(
      maxWidth: 620,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (missing.isNotEmpty)
                InlineMessage('Still missing: ${missing.map(_missingLine).join('; ')}.', kind: MessageKind.warning)
              else
                const InlineMessage('Everything needed is filled in. A reviewer decides, and may send it back with questions.', kind: MessageKind.success),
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
              const SizedBox(height: 12),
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

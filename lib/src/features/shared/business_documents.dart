import 'package:material_ui/material_ui.dart';

import '../../core/utils/formatters.dart';
import 'document_uploader.dart';
import 'resource_view.dart';

// The documents a business application asks for. The wallet merchant application and the Developers portal business
// application are the same application, so they share the names, the hints and the way pending documents are worked out.

const Map<String, String> businessDocumentLabels = <String, String>{
  'BUSINESS_REGISTRATION': 'Business registration',
  'CERTIFICATE_OF_INCORPORATION': 'Certificate of incorporation',
  'TAX_COMPLIANCE': 'Tax compliance',
  'DIRECTOR_ID': 'Director ID',
  'PROOF_OF_ADDRESS': 'Proof of address',
  'BANK_STATEMENT': 'Bank statement',
  'AUTHORISATION_LETTER': 'Authorisation letter',
  'OTHER': 'Other',
};

const Map<String, String> _hints = <String, String>{
  'BUSINESS_REGISTRATION': 'The certificate from the registrar of businesses or companies.',
  'CERTIFICATE_OF_INCORPORATION': 'For limited companies and NGOs.',
  'TAX_COMPLIANCE': 'A current tax compliance certificate.',
  'DIRECTOR_ID': 'National ID or passport of a director or owner.',
  'PROOF_OF_ADDRESS': 'A utility bill or lease from the last three months.',
  'BANK_STATEMENT': 'A recent statement of the business account.',
  'AUTHORISATION_LETTER': 'A signed letter from the owner allowing you to apply for them.',
};

const Map<String, IconData> _icons = <String, IconData>{
  'BUSINESS_REGISTRATION': Icons.app_registration_rounded,
  'CERTIFICATE_OF_INCORPORATION': Icons.workspace_premium_outlined,
  'TAX_COMPLIANCE': Icons.receipt_long_outlined,
  'DIRECTOR_ID': Icons.badge_outlined,
  'PROOF_OF_ADDRESS': Icons.home_work_outlined,
  'BANK_STATEMENT': Icons.account_balance_outlined,
  'AUTHORISATION_LETTER': Icons.history_edu_outlined,
};

String businessDocumentLabel(String type) => businessDocumentLabels[type] ?? sentence(type);

/// The document types an application still needs, taken from what the service says is missing. Both shapes are read: the
/// list of {field, issue} items, whose document ones read "document:TAX_COMPLIANCE", and the plain list of types the
/// summary of an application carries.
List<String> pendingDocumentTypes(Map<String, dynamic> application) {
  final out = <String>[];
  final missing = application['missing'];
  if (missing is List) {
    for (final m in missing) {
      final field = m is Map ? '${m['field'] ?? ''}' : '$m';
      if (field.startsWith('document:')) out.add(field.substring(9).trim());
    }
    return out;
  }
  final pending = application['pendingDocuments'];
  if (pending is List) return <String>[for (final e in pending) '$e'];
  return out;
}

/// The words for pending documents on a card or a header: "Tax compliance, Director ID".
String pendingDocumentWords(List<String> types) => types.map(businessDocumentLabel).join(', ');

/// The slots of a business application's uploader: one for each required document, then a slot for anything extra.
List<DocSlot> businessDocumentSlots(Map<String, dynamic> application) {
  final known = application['missing'] is List || application['pendingDocuments'] is List;
  final pending = pendingDocumentTypes(application).toSet();
  final held = listOf(application['documents']).map((d) => pick(d, <String>['type'])).toSet();
  final required = <String>[
    if (application['requiredDocuments'] is List) for (final e in application['requiredDocuments'] as List) '$e',
  ];
  for (final t in pending) {
    if (!required.contains(t)) required.add(t);
  }
  return <DocSlot>[
    for (final t in required)
      DocSlot(
        key: t,
        label: businessDocumentLabel(t),
        description: _hints[t] ?? '',
        choices: <DocChoice>[DocChoice(t, businessDocumentLabel(t))],
        done: known ? !pending.contains(t) : null,
        attention: known && pending.contains(t) && held.contains(t),
        icon: _icons[t] ?? Icons.description_outlined,
      ),
    DocSlot(
      key: 'another',
      label: 'Another document',
      description: 'Anything else that helps the reviewer, such as the ID of a second director.',
      choices: <DocChoice>[for (final e in businessDocumentLabels.entries) DocChoice(e.key, e.value)],
      required: false,
      repeatable: true,
      choiceLabel: 'What is it?',
      icon: Icons.note_add_outlined,
    ),
  ];
}

/// The documents already on an application, in the uploader's shape.
List<DocFile> businessDocumentFiles(Map<String, dynamic> application) {
  return <DocFile>[
    for (final d in listOf(application['documents']))
      DocFile(
        id: pick(d, <String>['documentId', 'id']),
        type: pick(d, <String>['type']),
        typeLabel: businessDocumentLabel(pick(d, <String>['type'], 'OTHER')),
        name: pick(d, <String>['fileName'], 'Document'),
        sizeBytes: d['sizeBytes'] is num ? (d['sizeBytes'] as num).toInt() : 0,
        status: pick(d, <String>['verdict']),
        reason: pick(d, <String>['verdictNote']).isEmpty ? null : pick(d, <String>['verdictNote']),
      ),
  ];
}

/// The content type of a file chosen for a business application, from its name.
String businessDocumentContentType(String name) {
  final ext = name.toLowerCase().split('.').last;
  if (ext == 'pdf') return 'application/pdf';
  if (ext == 'png') return 'image/png';
  return 'image/jpeg';
}

/// A note for a card or the top of an application: how many documents are still needed, and which.
class PendingDocumentsNote extends StatelessWidget {
  const PendingDocumentsNote(this.types, {super.key, this.staff = false});

  final List<String> types;

  /// True where a reviewer reads it, so it speaks of the applicant and not of "you".
  final bool staff;

  @override
  Widget build(BuildContext context) => PendingDocumentsBanner(labels: types.map(businessDocumentLabel).toList(), staff: staff);
}

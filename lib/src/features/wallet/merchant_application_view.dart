import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../state/providers.dart';
import '../shared/business_documents.dart';
import '../shared/media_viewer.dart';
import '../shared/person_widgets.dart';
import '../shared/resource_view.dart';
import '../shared/service_widgets.dart';

/// The top of a merchant application's detail pop-up: who applied, with their picture, that it came from the developers
/// team, how far it has got, the attached files that open in the viewer, and the timeline. The plain field list of the
/// application follows underneath.
class ApplicationHeader extends ConsumerWidget {
  const ApplicationHeader(this.application, {super.key, this.loadDocument, this.onVerdict, this.staff = false});

  final Json application;

  /// Where the bytes of a document come from. The wallet owner's own endpoint when this is null.
  final Future<Uint8List> Function(String applicationId, String documentId)? loadDocument;

  /// Given to staff who may mark documents. Called with the document and ACCEPTED, REJECTED or PENDING.
  final void Function(Json document, String verdict)? onVerdict;

  /// True on the staff review screen, where the wording speaks to a reviewer and not to the wallet owner.
  final bool staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = application;
    final applicant = asMap(a['applicant']);
    final name = pick(a, <String>['applicantName']).isNotEmpty ? pick(a, <String>['applicantName']) : pick(applicant, <String>['name']);
    final email = pick(a, <String>['applicantEmail']).isNotEmpty ? pick(a, <String>['applicantEmail']) : pick(applicant, <String>['email']);
    final role = pick(a, <String>['applicantRole']).isNotEmpty ? pick(a, <String>['applicantRole']) : pick(applicant, <String>['role']);
    final phone = pick(applicant, <String>['phone']);
    final onBehalf = a['appliedOnBehalf'] == true || applicant['onBehalf'] == true;
    final via = pick(a, <String>['submittedVia'], 'Developers team');
    final progress = asMap(a['progress']);
    final steps = listOf(progress['steps']);
    final summary = pick(progress, <String>['summary']);
    final docs = listOf(a['documents']);
    final pending = pendingDocumentTypes(a);
    final events = listOf(a['timeline']);
    final applicationId = pick(a, <String>['applicationId', 'id']);
    final muted = context.mutedColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (name.isNotEmpty || email.isNotEmpty)
          PersonCard(
            PersonRef(email: email.isEmpty ? null : email, name: name.isEmpty ? null : name),
            role: 'Applicant',
            details: <String>[if (role.isNotEmpty) sentence(role), if (phone.isNotEmpty) phone],
            badges: <Widget>[
              StatusPill(via, color: Brand.info, icon: Icons.code_rounded, dense: true),
              if (onBehalf) StatusPill(staff ? 'Applied for the wallet owner' : 'Applied on your behalf', color: Brand.warning, dense: true),
            ],
          ),
        if (pending.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: PendingDocumentsNote(pending, staff: staff)),
        if (summary.isNotEmpty) ...<Widget>[
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(summary, style: TextStyle(fontSize: 13.5, height: 1.4, color: muted))),
        ],
        if (steps.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final s in steps)
                  StatusPill(
                    pick(s, <String>['label', 'code']),
                    dense: true,
                    icon: switch (pick(s, <String>['state'])) {
                      'DONE' || 'APPROVED' => Icons.check_circle_rounded,
                      'REJECTED' => Icons.cancel_rounded,
                      'CURRENT' => Icons.timelapse_rounded,
                      _ => Icons.radio_button_unchecked_rounded,
                    },
                    color: switch (pick(s, <String>['state'])) {
                      'DONE' || 'APPROVED' => Brand.success,
                      'REJECTED' => Brand.danger,
                      'CURRENT' => context.pal.accent,
                      _ => Brand.muted,
                    },
                  ),
              ],
            ),
          ),
        if (docs.isNotEmpty) ...<Widget>[
          _Title('Documents', docs.length),
          for (final d in docs) _DocumentTile(applicationId: applicationId, document: d, loadDocument: loadDocument, onVerdict: onVerdict),
          const SizedBox(height: 4),
        ],
        if (events.isNotEmpty) ...<Widget>[
          _Title('Timeline', events.length),
          for (final e in events) _EventRow(e),
          const SizedBox(height: 8),
        ],
        if (docs.isNotEmpty || events.isNotEmpty) const _Title('Details', null),
      ],
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, this.count);

  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: Text(
        count == null ? text.toUpperCase() : '${text.toUpperCase()} ($count)',
        style: TextStyle(fontSize: 11, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: context.pal.accent),
      ),
    );
  }
}

class _DocumentTile extends ConsumerWidget {
  const _DocumentTile({required this.applicationId, required this.document, this.loadDocument, this.onVerdict});

  final String applicationId;
  final Json document;
  final Future<Uint8List> Function(String applicationId, String documentId)? loadDocument;
  final void Function(Json document, String verdict)? onVerdict;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = document;
    final id = pick(d, <String>['documentId', 'id']);
    final fileName = pick(d, <String>['fileName'], 'Document');
    final type = pick(d, <String>['contentType']);
    final size = d['sizeBytes'];
    final lower = fileName.toLowerCase();
    final isPdf = type == 'application/pdf' || lower.endsWith('.pdf');
    final isImage = type.startsWith('image/') || RegExp(r'\.(jpe?g|png|gif|webp)$').hasMatch(lower);
    final icon = isPdf ? Icons.picture_as_pdf_outlined : (isImage ? Icons.image_outlined : Icons.description_outlined);
    final openable = id.isNotEmpty && applicationId.isNotEmpty;
    final radius = BorderRadius.circular(context.radius(12));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: context.pal.accent.op(0.06),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: !openable
              ? null
              : () => openProtectedFile(
                    context,
                    key: 'merchant-app:$applicationId:$id',
                    name: fileName,
                    mime: type.isEmpty ? null : type,
                    load: () => loadDocument != null
                        ? loadDocument!(applicationId, id)
                        : ref.read(walletRepositoryProvider).merchantApplicationDocument(applicationId, id),
                  ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: context.pal.accent.op(0.12), borderRadius: BorderRadius.circular(context.radius(10))),
                  child: Icon(icon, color: context.pal.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(sentence(pick(d, <String>['type'], 'Document')), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                      Text(
                        <String>[fileName, if (size is num) formatBytes(size.toInt())].join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: context.mutedColor),
                      ),
                      if (pick(d, <String>['verdictNote']).isNotEmpty)
                        Text(pick(d, <String>['verdictNote']), style: TextStyle(fontSize: 12, height: 1.3, color: context.mutedColor)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (pick(d, <String>['verdict']).isNotEmpty) StatusChip(pick(d, <String>['verdict'])),
                if (onVerdict != null)
                  PopupMenuButton<String>(
                    tooltip: 'Mark this document',
                    icon: Icon(Icons.more_vert_rounded, color: context.mutedColor),
                    onSelected: (v) => onVerdict!(d, v),
                    itemBuilder: (_) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(value: 'ACCEPTED', child: Text('Accept')),
                      PopupMenuItem<String>(value: 'REJECTED', child: Text('Reject')),
                      PopupMenuItem<String>(value: 'PENDING', child: Text('Mark as pending')),
                    ],
                  )
                else if (openable) ...<Widget>[const SizedBox(width: 4), Icon(Icons.chevron_right_rounded, color: context.mutedColor)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.event);

  final Json event;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final message = pick(e, <String>['message']);
    final by = pick(e, <String>['by', 'actor']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 5, right: 10),
            child: Container(width: 8, height: 8, decoration: BoxDecoration(color: context.pal.accent, shape: BoxShape.circle)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(sentence(pick(e, <String>['type'], 'Update')), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                if (message.isNotEmpty) Text(message, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
                Text(
                  <String>[displayValue(e['at']), if (by.isNotEmpty) by].where((s) => s.isNotEmpty && s != 'None').join('  ·  '),
                  style: TextStyle(fontSize: 11.5, color: context.mutedColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

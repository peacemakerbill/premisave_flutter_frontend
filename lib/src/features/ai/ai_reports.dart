import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files/file_store.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/ai_models.dart';
import '../../state/ai_controller.dart';
import '../../state/providers.dart';
import 'ai_markdown.dart';

/// Opens one file the agent made: a PDF, Word or Excel file, a CSV, a chart image, or a text file. Pictures and text are
/// shown here; PDF, Word and Excel files are shown as the text they were made from, and every file can be downloaded
/// as the real file. Nothing in a file is ever run.
Future<void> showAiReport(BuildContext context, String id, [bool developer = false]) {
  return showCenteredSheet<void>(
    context: context,
    maxWidth: 760,
    builder: (_) => _ReportView(id: id, developer: developer),
  );
}

class _ReportView extends ConsumerStatefulWidget {
  const _ReportView({required this.id, required this.developer});

  final String id;
  final bool developer;

  @override
  ConsumerState<_ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends ConsumerState<_ReportView> {
  late Future<AiReport> _future = ref.read(aiRepositoryForProvider(widget.developer)).report(widget.id);
  bool _saving = false;

  /// Where the last download went. Null until the person saves, or when they cancelled.
  String? _savedTo;

  Future<void> _download(AiReport r) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final Uint8List bytes = await ref.read(aiRepositoryForProvider(widget.developer)).reportBytes(r.id);
      final where = await fileStoreSaveAs(bytes: bytes, fileName: r.saveName, mimeType: r.mime);
      if (!mounted) return;
      if (where != null) {
        setState(() => _savedTo = where);
        showToast(context, kIsWeb ? 'Downloaded ${r.saveName}.' : 'Saved to $where');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openSaved() async {
    final path = _savedTo;
    if (path == null) return;
    final ok = await fileStoreOpen(path);
    if (!ok && mounted) showToast(context, 'No app on this device opens that kind of file.', error: true);
  }

  /// The file as a card: what it is, how big, and the buttons to get it. Used on its own for PDF, Word and Excel files, and
  /// above the text they were made from.
  Widget _fileCard(BuildContext context, AiReport r) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: pal.panel2, borderRadius: BorderRadius.circular(context.radius(Brand.radius)), border: Border.all(color: pal.line)),
      child: Row(
        children: <Widget>[
          Icon(r.format.toLowerCase() == 'xlsx' ? Icons.table_chart_outlined : (r.format.toLowerCase() == 'pdf' ? Icons.picture_as_pdf_outlined : Icons.article_outlined), size: 30, color: pal.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(r.saveName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                Text('${r.kindLabel}${r.size > 0 ? ' - ${formatBytes(r.size)}' : ''}', style: TextStyle(fontSize: 12, color: context.mutedColor)),
                if (_savedTo != null && !kIsWeb)
                  Text('Saved to $_savedTo', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: context.mutedColor)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (_savedTo != null && !kIsWeb) TextButton(onPressed: _openSaved, child: const Text('Open')),
          PButton(label: 'Download', small: true, kind: PButtonKind.accent, loading: _saving, onPressed: () => _download(r)),
        ],
      ),
    );
  }

  Widget _image(BuildContext context, AiReport r) {
    final pal = context.pal;
    Widget picture;
    final b64 = r.imageBase64;
    if (r.format.toLowerCase() == 'png' && b64 != null && b64.isNotEmpty) {
      Uint8List? bytes;
      try {
        bytes = base64Decode(b64);
      } catch (_) {
        bytes = null;
      }
      picture = bytes == null
          ? const Text('This picture could not be shown. Download it instead.')
          : Image.memory(bytes, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Text('This picture could not be shown. Download it instead.'));
    } else if (r.format.toLowerCase() == 'svg' && (r.content ?? '').trim().isNotEmpty) {
      picture = SvgPicture.string(r.content!, fit: BoxFit.contain);
    } else {
      picture = const Text('There is no picture to show. Download the file instead.');
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(context.radius(Brand.radius)), border: Border.all(color: pal.line)),
      child: picture,
    );
  }

  List<List<String>> _csv(String text) {
    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    for (var i = 0; i < text.length && rows.length < 500; i++) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"') {
        quoted = true;
      } else if (ch == ',') {
        row.add(cell.toString());
        cell.clear();
      } else if (ch == '\n' || ch == '\r') {
        if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
        row.add(cell.toString());
        cell.clear();
        rows.add(row);
        row = <String>[];
      } else {
        cell.write(ch);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) {
      row.add(cell.toString());
      rows.add(row);
    }
    return rows;
  }

  Widget _body(BuildContext context, AiReport r) {
    final content = r.content ?? '';
    switch (r.format.toLowerCase()) {
      case 'png':
      case 'svg':
        return _image(context, r);
      case 'pdf':
      case 'docx':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _fileCard(context, r),
            if (content.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Text('Text of this file', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.mutedColor)),
              const SizedBox(height: 8),
              AiMarkdown(content),
            ],
          ],
        );
      case 'xlsx':
        final isTable = content.split('\n').any((l) => l.trimLeft().startsWith('|'));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _fileCard(context, r),
            if (content.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Text('Data in this file', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.mutedColor)),
              const SizedBox(height: 8),
              isTable ? AiMarkdown(content) : _csvTable(context, content),
            ],
          ],
        );
      case 'markdown':
        return AiMarkdown(content);
      case 'csv':
        return _csvTable(context, content);
      default:
        // HTML and other text is shown as its source, so nothing in it can run.
        return SelectableText(content, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.45));
    }
  }

  Widget _csvTable(BuildContext context, String content) {
    final pal = context.pal;
    final rows = _csv(content);
    if (rows.isEmpty) return const Text('The file is empty.');
    final width = rows.map((x) => x.length).fold<int>(0, (a, b) => a > b ? a : b);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: pal.line),
        children: <TableRow>[
          for (var i = 0; i < rows.length; i++)
            TableRow(
              decoration: i == 0 ? BoxDecoration(color: pal.panel2) : null,
              children: <Widget>[
                for (var c = 0; c < width; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(c < rows[i].length ? rows[i][c] : '', style: TextStyle(fontSize: 12.5, fontWeight: i == 0 ? FontWeight.w800 : FontWeight.w500)),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AiReport>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox(height: 220, child: LoadingState());
        }
        if (snap.hasError) {
          return SizedBox(height: 260, child: ErrorState(error: snap.error!, onRetry: () => setState(() => _future = ref.read(aiRepositoryForProvider(widget.developer)).report(widget.id))));
        }
        final r = snap.data!;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(r.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                        Text('${r.kindLabel}${r.size > 0 ? ' - ${formatBytes(r.size)}' : ''}${r.createdAt == null ? '' : ' - ${formatDateTime(r.createdAt)}'}',
                            style: TextStyle(fontSize: 12, color: context.mutedColor)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Download',
                    icon: _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.download_rounded),
                    onPressed: _saving ? null : () => _download(r),
                  ),
                  if (!r.isImage && (r.content ?? '').isNotEmpty)
                    IconButton(
                      tooltip: 'Copy text',
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: r.content ?? ''));
                        showToast(context, 'Text copied.');
                      },
                    ),
                  IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: _body(context, r),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Every report the agent has written for the signed in person.
Future<void> showAiReportList(BuildContext context, [bool developer = false]) {
  return showCenteredSheet<void>(context: context, maxWidth: 560, builder: (_) => _ReportList(developer: developer));
}

class _ReportList extends ConsumerWidget {
  const _ReportList({required this.developer});

  final bool developer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(aiReportsProvider(developer));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
          child: Row(
            children: <Widget>[
              const Expanded(child: Text('Reports', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
              IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: value.when(
            loading: () => const SizedBox(height: 180, child: LoadingState()),
            error: (e, _) => SizedBox(height: 240, child: ErrorState(error: e, onRetry: () => ref.invalidate(aiReportsProvider(developer)))),
            data: (list) {
              if (list.isEmpty) {
                return const SizedBox(
                  height: 220,
                  child: EmptyState(icon: Icons.description_outlined, title: 'No reports yet', message: 'Ask Premisave AI to write one, for example a summary of your rent payments.'),
                );
              }
              return ListView.separated(
                shrinkWrap: true,
                itemCount: list.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final r = list[i];
                  return ListTile(
                    leading: Icon(switch (r.format.toLowerCase()) {
                      'pdf' => Icons.picture_as_pdf_outlined,
                      'docx' => Icons.article_outlined,
                      'xlsx' || 'csv' => Icons.table_chart_outlined,
                      'png' || 'svg' => Icons.image_outlined,
                      _ => Icons.description_outlined,
                    }),
                    title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${r.kindLabel}${r.size > 0 ? ' - ${formatBytes(r.size)}' : ''} - ${timeAgo(r.createdAt)}'),
                    onTap: () => showAiReport(context, r.id, developer),
                    trailing: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded, color: Brand.danger),
                      onPressed: () async {
                        final ok = await confirmDialog(context, title: 'Delete this report?', message: 'It is removed for good.', confirmLabel: 'Delete', danger: true);
                        if (!ok) return;
                        try {
                          await ref.read(aiRepositoryForProvider(developer)).deleteReport(r.id);
                          ref.invalidate(aiReportsProvider(developer));
                        } catch (e) {
                          if (context.mounted) showApiError(context, e);
                        }
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

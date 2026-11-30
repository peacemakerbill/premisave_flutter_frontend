import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/ai_models.dart';
import '../../state/ai_controller.dart';
import '../../state/providers.dart';
import 'ai_markdown.dart';

/// Opens one report the agent wrote. A report can be Markdown, CSV, HTML, JSON or plain text. It is shown as text, never run.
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
    final pal = context.pal;
    switch (r.format.toLowerCase()) {
      case 'markdown':
        return AiMarkdown(content);
      case 'csv':
        final rows = _csv(content);
        if (rows.isEmpty) return const Text('The report is empty.');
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
      default:
        // HTML is shown as its source, so nothing in it can run.
        return SelectableText(content, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.45));
    }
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
                        Text('${r.format}${r.filename.isEmpty ? '' : ' - ${r.filename}'}${r.createdAt == null ? '' : ' - ${formatDateTime(r.createdAt)}'}',
                            style: TextStyle(fontSize: 12, color: context.mutedColor)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: r.content ?? ''));
                      showToast(context, 'Report copied.');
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
                    leading: const Icon(Icons.description_outlined),
                    title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${r.format} - ${timeAgo(r.createdAt)}'),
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

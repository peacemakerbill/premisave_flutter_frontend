import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';

/// The small part of Markdown the agent writes: headings, paragraphs, lists, quotes, code, tables, bold, italic, code and links.
class AiMarkdown extends StatefulWidget {
  const AiMarkdown(this.text, {super.key, this.selectable = true, this.size = 14.5});

  final String text;
  final bool selectable;
  final double size;

  @override
  State<AiMarkdown> createState() => _AiMarkdownState();
}

class _AiMarkdownState extends State<AiMarkdown> {
  final List<TapGestureRecognizer> _links = <TapGestureRecognizer>[];

  void _freeLinks() {
    for (final r in _links) {
      r.dispose();
    }
    _links.clear();
  }

  @override
  void dispose() {
    _freeLinks();
    super.dispose();
  }

  static final RegExp _inline = RegExp(r'(`[^`\n]+`)|(\*\*[^*\n]+\*\*)|(__[^_\n]+__)|(\*[^*\s][^*\n]*\*)|(\[[^\]\n]+\]\((https?://[^)\s]+)\))|(https?://[^\s<>)]+)');

  List<InlineSpan> _spans(String text, TextStyle base, BuildContext context) {
    final pal = context.pal;
    final out = <InlineSpan>[];
    var at = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > at) out.add(TextSpan(text: text.substring(at, m.start)));
      final tok = m.group(0)!;
      if (m.group(1) != null) {
        out.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(fontFamily: 'monospace', fontSize: base.fontSize! - 1, backgroundColor: pal.panel2),
        ));
      } else if (m.group(2) != null || m.group(3) != null) {
        out.add(TextSpan(text: tok.substring(2, tok.length - 2), style: const TextStyle(fontWeight: FontWeight.w800)));
      } else if (m.group(4) != null) {
        out.add(TextSpan(text: tok.substring(1, tok.length - 1), style: const TextStyle(fontStyle: FontStyle.italic)));
      } else if (m.group(5) != null) {
        final label = tok.substring(1, tok.indexOf(']'));
        out.add(_link(label, m.group(6)!, pal));
      } else {
        out.add(_link(tok, tok, pal));
      }
      at = m.end;
    }
    if (at < text.length) out.add(TextSpan(text: text.substring(at)));
    return out;
  }

  InlineSpan _link(String label, String url, AppPalette pal) {
    final r = TapGestureRecognizer()..onTap = () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    _links.add(r);
    return TextSpan(
      text: label,
      recognizer: r,
      style: TextStyle(color: pal.accent, decoration: TextDecoration.underline, fontWeight: FontWeight.w600),
    );
  }

  Widget _rich(List<InlineSpan> spans, TextStyle style) {
    final t = Text.rich(TextSpan(style: style, children: spans));
    return t;
  }

  @override
  Widget build(BuildContext context) {
    _freeLinks();
    final pal = context.pal;
    final base = TextStyle(fontSize: widget.size, height: 1.5, color: pal.ink, fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily);
    final lines = widget.text.replaceAll('\r\n', '\n').split('\n');
    final blocks = <Widget>[];
    var i = 0;

    Widget gap() => const SizedBox(height: 8);

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        i++;
        continue;
      }
      if (trimmed.startsWith('```')) {
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          code.add(lines[i]);
          i++;
        }
        i++;
        blocks.add(_CodeBlock(code.join('\n')));
        continue;
      }
      final heading = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(trimmed);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final size = <double>[widget.size + 5, widget.size + 3, widget.size + 1.5, widget.size + 0.5][level - 1];
        blocks.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _rich(_spans(heading.group(2)!, base, context), base.copyWith(fontSize: size, fontWeight: FontWeight.w800, height: 1.3)),
        ));
        i++;
        continue;
      }
      if (RegExp(r'^(-{3,}|\*{3,})$').hasMatch(trimmed)) {
        blocks.add(Divider(color: pal.line, height: 20));
        i++;
        continue;
      }
      if (trimmed.startsWith('|') && i + 1 < lines.length && RegExp(r'^\|?\s*:?-{2,}').hasMatch(lines[i + 1].trim())) {
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          final row = lines[i].trim();
          if (!RegExp(r'^\|?[\s:\-|]+\|?$').hasMatch(row)) {
            var cells = row.split('|').map((c) => c.trim()).toList();
            if (cells.isNotEmpty && cells.first.isEmpty) cells = cells.sublist(1);
            if (cells.isNotEmpty && cells.last.isEmpty) cells = cells.sublist(0, cells.length - 1);
            rows.add(cells);
          }
          i++;
        }
        blocks.add(_table(rows, base, context));
        continue;
      }
      if (trimmed.startsWith('>')) {
        final quote = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          quote.add(lines[i].trim().replaceFirst(RegExp(r'^>\s?'), ''));
          i++;
        }
        blocks.add(Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: pal.accent, width: 3))),
          child: _rich(_spans(quote.join(' '), base, context), base.copyWith(color: pal.ink2)),
        ));
        continue;
      }
      final bullet = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$').firstMatch(line);
      if (bullet != null) {
        final items = <Widget>[];
        while (i < lines.length) {
          final m = RegExp(r'^(\s*)([-*+]|\d+[.)])\s+(.*)$').firstMatch(lines[i]);
          if (m == null) break;
          final indent = (m.group(1)!.length ~/ 2).clamp(0, 4);
          final marker = RegExp(r'^\d').hasMatch(m.group(2)!) ? m.group(2)! : '\u2022';
          items.add(Padding(
            padding: EdgeInsets.only(left: 6.0 + indent * 16, top: 2, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(width: 22, child: Text(marker, style: base.copyWith(color: pal.ink3))),
                Expanded(child: _rich(_spans(m.group(3)!, base, context), base)),
              ],
            ),
          ));
          i++;
        }
        blocks.add(Column(crossAxisAlignment: CrossAxisAlignment.start, children: items));
        continue;
      }
      final para = <String>[];
      while (i < lines.length) {
        final t = lines[i].trim();
        if (t.isEmpty || t.startsWith('```') || t.startsWith('#') || t.startsWith('>') || t.startsWith('|') || RegExp(r'^(\s*)([-*+]|\d+[.)])\s+').hasMatch(lines[i])) break;
        para.add(t);
        i++;
      }
      if (para.isEmpty) {
        para.add(trimmed);
        i++;
      }
      blocks.add(_rich(_spans(para.join('\n'), base, context), base));
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (var k = 0; k < blocks.length; k++) ...<Widget>[if (k > 0) gap(), blocks[k]],
      ],
    );
    return widget.selectable ? SelectionArea(child: column) : column;
  }

  Widget _table(List<List<String>> rows, TextStyle base, BuildContext context) {
    final pal = context.pal;
    if (rows.isEmpty) return const SizedBox.shrink();
    final width = rows.map((r) => r.length).fold<int>(0, (a, b) => a > b ? a : b);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: pal.line, width: 1),
        children: <TableRow>[
          for (var r = 0; r < rows.length; r++)
            TableRow(
              decoration: r == 0 ? BoxDecoration(color: pal.panel2) : null,
              children: <Widget>[
                for (var c = 0; c < width; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: _rich(
                      _spans(c < rows[r].length ? rows[r][c] : '', base, context),
                      base.copyWith(fontSize: base.fontSize! - 1, fontWeight: r == 0 ? FontWeight.w800 : FontWeight.w500),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: pal.panel2, borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall)), border: Border.all(color: pal.line)),
      child: Stack(
        children: <Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 40, 10),
            child: Text(code, style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.45, color: pal.ink)),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: IconButton(
              tooltip: 'Copy',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.copy_rounded, color: pal.ink3),
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            ),
          ),
        ],
      ),
    );
  }
}


import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/ai_models.dart';
import '../shared/person_widgets.dart' show PersonAvatar, PersonRef, showPersonPreviewFrom;
import 'ai_markdown.dart';

/// The text of a message with the @ mentions in colour. A tagged person shows as a small chip with their picture, like in the
/// messenger, and tapping it opens their profile.
class _MentionText extends StatelessWidget {
  const _MentionText(this.text, this.mentions, this.style, {this.people = true});

  final String text;
  final List<AiMention> mentions;
  final TextStyle style;

  /// False in the developer portal, where there is no Premisave account to look people up with.
  final bool people;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final spots = <({int start, int end, AiMention mention})>[];
    for (final m in mentions) {
      if (m.label.isEmpty) continue;
      final tag = '@${m.label}';
      var from = 0;
      while (true) {
        final at = text.indexOf(tag, from);
        if (at < 0) break;
        spots.add((start: at, end: at + tag.length, mention: m));
        from = at + tag.length;
      }
    }
    spots.sort((a, b) => a.start.compareTo(b.start));
    final spans = <InlineSpan>[];
    var chips = false;
    var at = 0;
    for (final s in spots) {
      if (s.start < at) continue;
      if (s.start > at) spans.add(TextSpan(text: text.substring(at, s.start)));
      final written = text.substring(s.start, s.end);
      if (people && s.mention.kind == 'PERSON') {
        chips = true;
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _PersonChip(person: s.mention, label: written, color: pal.accent, fontSize: style.fontSize ?? 14.5),
        ));
      } else {
        spans.add(TextSpan(text: written, style: TextStyle(color: pal.accent, fontWeight: FontWeight.w800)));
      }
      at = s.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    final rich = TextSpan(style: style, children: spans);
    // A selectable text cannot hold the picture chips, so a message with people is selected through a selection area instead.
    return chips ? SelectionArea(child: Text.rich(rich)) : SelectableText.rich(rich);
  }
}

/// A tagged person inside a message: a very small picture and their @name on a soft pill. Tapping it opens their profile.
class _PersonChip extends StatelessWidget {
  const _PersonChip({required this.person, required this.label, required this.color, required this.fontSize});

  final AiMention person;
  final String label;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final ref = PersonRef(id: person.id, email: person.email, name: person.label, picture: person.picture);
    final size = fontSize + 5;
    final chip = Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.fromLTRB(2, 1, 8, 1),
      decoration: BoxDecoration(color: color.op(0.16), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          PersonAvatar(ref, size: size, tappable: false),
          const SizedBox(width: 4),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: fontSize - 0.5, fontWeight: FontWeight.w800, height: 1.15))),
        ],
      ),
    );
    if (!ref.isKnown) return chip;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => showPersonPreviewFrom(context, ref), child: chip),
    );
  }
}

/// What the person wrote, on the right.
class AiUserBubble extends StatelessWidget {
  const AiUserBubble({super.key, required this.message, this.onEdit, this.enabled = true, this.people = true});

  final AiMessage message;

  /// Whether tagged people show as picture chips that open their profile. Off in the developer portal.
  final bool people;
  final VoidCallback? onEdit;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final width = MediaQuery.sizeOf(context).width;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width < 700 ? width * 0.86 : 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            if (message.attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: <Widget>[for (final a in message.attachments) _FileChip(a.name, a.size, image: a.image)],
                ),
              ),
            if (message.content.trim().isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: pal.accentSoft,
                  border: Border.all(color: pal.accent.op(0.35)),
                  borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
                ),
                child: _MentionText(message.content, message.mentions, TextStyle(fontSize: 14.5, height: 1.45, color: pal.ink), people: people),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (message.editedAt != null) Text('edited  ', style: TextStyle(fontSize: 11, color: pal.ink3)),
                  Text(timeAgo(message.createdAt), style: TextStyle(fontSize: 11, color: pal.ink3)),
                  if (onEdit != null)
                    IconButton(
                      tooltip: 'Edit and ask again',
                      iconSize: 15,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.edit_outlined, color: pal.ink3),
                      onPressed: enabled ? onEdit : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FileChip extends StatelessWidget {
  const _FileChip(this.name, this.size, {this.image = false, this.onRemove});

  final String name;
  final int size;
  final bool image;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(color: pal.panel, border: Border.all(color: pal.line), borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(image ? Icons.image_outlined : Icons.attach_file_rounded, size: 16, color: pal.ink3),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
          if (size > 0) ...<Widget>[
            const SizedBox(width: 6),
            Text(formatBytes(size), style: TextStyle(fontSize: 11, color: pal.ink3)),
          ],
          if (onRemove != null)
            InkWell(
              onTap: onRemove,
              borderRadius: BorderRadius.circular(12),
              child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 14, color: pal.ink3)),
            )
          else
            const SizedBox(width: 4),
        ],
      ),
    );
  }
}

/// A file chip that can be taken off, for the composer.
class AiFileChip extends StatelessWidget {
  const AiFileChip({super.key, required this.name, required this.size, required this.image, required this.onRemove});

  final String name;
  final int size;
  final bool image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => _FileChip(name, size, image: image, onRemove: onRemove);
}

/// What the agent wrote and did: its words, the actions it took or wants to take, and the buttons under the answer.
class AiAssistantBlock extends StatelessWidget {
  const AiAssistantBlock({
    super.key,
    required this.message,
    required this.onDecide,
    required this.deciding,
    required this.onOpenReport,
    this.onRegenerate,
    this.onFeedback,
    this.steps,
    this.stepsOpen = false,
  });

  final AiMessage message;
  final void Function(Map<String, bool> decisions) onDecide;
  final bool deciding;
  final void Function(String reportId) onOpenReport;
  final VoidCallback? onRegenerate;
  final void Function(String value)? onFeedback;

  /// The finished steps this message shows in its folded group. Null means its own. A message whose steps were folded into
  /// the first message of its turn is given an empty list (see [foldSteps]).
  final List<AiToolCall>? steps;

  /// The person's setting: show the steps open instead of folded.
  final bool stepsOpen;

  /// One model call makes one assistant message, so a single question can run through several of them. This gathers the
  /// finished steps of every run of assistant messages into the first message of the run, so the whole turn shows one group
  /// that opens and closes, as the steps do in Claude's own chat. Steps that wait for a yes stay with their own message.
  static Map<String, List<AiToolCall>> foldSteps(List<AiMessage> messages) {
    final out = <String, List<AiToolCall>>{};
    List<AiToolCall>? run;
    for (final m in messages) {
      if (!m.isAssistant) {
        run = null;
        continue;
      }
      final own = m.toolCalls.where((c) => !c.pending).toList();
      if (run == null) {
        run = own;
        out[m.id] = run;
      } else {
        run.addAll(own);
        out[m.id] = const <AiToolCall>[];
      }
    }
    return out;
  }

  /// True when a message has nothing left to show on its own, because its steps were folded into an earlier message.
  static bool isBlank(AiMessage m, List<AiToolCall>? steps) {
    final shownSteps = steps ?? m.toolCalls.where((c) => !c.pending).toList();
    return m.content.trim().isEmpty &&
        (m.error ?? '').trim().isEmpty &&
        !m.hasPending &&
        shownSteps.isEmpty &&
        !m.toolCalls.any((c) => c.report != null);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final width = MediaQuery.sizeOf(context).width;
    final pending = message.toolCalls.where((c) => c.pending).toList();
    final folded = steps ?? message.toolCalls.where((c) => !c.pending).toList();
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width < 700 ? width - 24 : 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (message.content.trim().isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: pal.panel,
                  border: Border.all(color: pal.line),
                  borderRadius: BorderRadius.circular(context.radius(Brand.radius)),
                ),
                child: AiMarkdown(message.content),
              ),
            if (folded.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              _AiStepsGroup(key: ValueKey<String>('steps-${message.id}'), calls: folded, initiallyOpen: stepsOpen),
            ],
            for (final c in pending) ...<Widget>[
              const SizedBox(height: 8),
              AiToolCardView(call: c, deciding: deciding, onDecide: (yes) => onDecide(<String, bool>{c.id: yes})),
            ],
            for (final c in message.toolCalls)
              if (c.report != null) _ReportLink(call: c, onOpen: onOpenReport),
            if (pending.length > 1) ...<Widget>[
              const SizedBox(height: 8),
              PCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text('${pending.length} actions are waiting for you', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
                    PButton(
                      label: 'Decline all',
                      kind: PButtonKind.outline,
                      small: true,
                      onPressed: deciding ? null : () => onDecide(<String, bool>{for (final c in pending) c.id: false}),
                    ),
                    const SizedBox(width: 8),
                    PButton(
                      label: 'Approve all',
                      small: true,
                      loading: deciding,
                      onPressed: () => onDecide(<String, bool>{for (final c in pending) c.id: true}),
                    ),
                  ],
                ),
              ),
            ],
            if (message.error != null && message.error!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(Icons.error_outline_rounded, size: 18, color: Brand.danger),
                    const SizedBox(width: 8),
                    Expanded(child: Text(message.error!, style: const TextStyle(fontSize: 13, color: Brand.danger, height: 1.4))),
                  ],
                ),
              ),
            if (message.content.trim().isNotEmpty && !message.streaming)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _IconAction(
                      icon: Icons.copy_rounded,
                      tooltip: 'Copy',
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: message.content));
                        showToast(context, 'Copied.');
                      },
                    ),
                    if (onFeedback != null) ...<Widget>[
                      _IconAction(
                        icon: message.feedback == 'UP' ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined,
                        tooltip: 'Good answer',
                        onTap: () => onFeedback!(message.feedback == 'UP' ? '' : 'UP'),
                      ),
                      _IconAction(
                        icon: message.feedback == 'DOWN' ? Icons.thumb_down_alt_rounded : Icons.thumb_down_alt_outlined,
                        tooltip: 'Not helpful',
                        onTap: () => onFeedback!(message.feedback == 'DOWN' ? '' : 'DOWN'),
                      ),
                    ],
                    if (onRegenerate != null) _IconAction(icon: Icons.refresh_rounded, tooltip: 'Answer again', onTap: onRegenerate!),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      iconSize: 16,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, color: context.pal.ink3),
      onPressed: onTap,
    );
  }
}

/// The icon for a kind of file the agent made.
IconData _reportIcon(String format) => switch (format.toLowerCase()) {
      'pdf' => Icons.picture_as_pdf_outlined,
      'docx' => Icons.article_outlined,
      'xlsx' || 'csv' => Icons.table_chart_outlined,
      'png' || 'svg' => Icons.image_outlined,
      _ => Icons.description_outlined,
    };

class _ReportLink extends StatelessWidget {
  const _ReportLink({required this.call, required this.onOpen});

  final AiToolCall call;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final r = call.report;
    if (r == null || r.id.isEmpty) return const SizedBox.shrink();
    final id = r.id;
    final title = r.title.isNotEmpty ? r.title : (r.filename.isNotEmpty ? r.filename : 'Report');
    final format = r.format;
    final detail = <String>[
      if (format.isNotEmpty) format.toUpperCase(),
      if (r.size > 0) formatBytes(r.size),
    ].join(' - ');
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: PCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        child: Row(
          children: <Widget>[
            Icon(_reportIcon(format)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  if (detail.isNotEmpty) Text(detail, style: TextStyle(fontSize: 12, color: context.mutedColor)),
                ],
              ),
            ),
            PButton(label: 'Open', small: true, kind: PButtonKind.accent, onPressed: () => onOpen(id)),
          ],
        ),
      ),
    );
  }
}

/// The steps the agent took, folded into one row that opens and closes like the steps in Claude's own chat. Closed, it says
/// what happened in a line (and what is happening now while a step runs). Open, it lists every step as its full card, with
/// the whole description. Steps that wait for a yes are never folded in here, so they cannot be missed.
class _AiStepsGroup extends StatefulWidget {
  const _AiStepsGroup({super.key, required this.calls, this.initiallyOpen = false});

  final List<AiToolCall> calls;

  /// Where the group starts, and where it goes again when the person changes that setting.
  final bool initiallyOpen;

  @override
  State<_AiStepsGroup> createState() => _AiStepsGroupState();
}

class _AiStepsGroupState extends State<_AiStepsGroup> {
  late bool _open = widget.initiallyOpen;

  @override
  void didUpdateWidget(covariant _AiStepsGroup old) {
    super.didUpdateWidget(old);
    if (old.initiallyOpen != widget.initiallyOpen) _open = widget.initiallyOpen;
  }

  /// The titles of the steps in order, with a repeated one counted: "Look up information in your wallet (2 times)".
  String _outline() {
    final counts = <String, int>{};
    for (final c in widget.calls) {
      counts[c.title] = (counts[c.title] ?? 0) + 1;
    }
    return counts.entries.map((e) => e.value > 1 ? '${e.key} (${e.value} times)' : e.key).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final calls = widget.calls;
    final running = calls.where((c) => c.running).toList();
    final failed = calls.where((c) => c.failed).length;
    final declined = calls.where((c) => c.denied).length;
    final busy = running.isNotEmpty;
    final count = calls.length == 1 ? '1 step' : '${calls.length} steps';
    final title = busy
        ? '${running.last.title}…'
        : <String>[count, if (failed > 0) '$failed failed', if (declined > 0) '$declined declined'].join(', ');
    final radius = BorderRadius.circular(context.radius(Brand.radiusSmall + 2));
    return Material(
      color: pal.panel2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: pal.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : failed > 0
                          ? const Icon(Icons.error_outline_rounded, size: 18, color: Brand.danger)
                          : const Icon(Icons.check_circle_outline_rounded, size: 18, color: Brand.success),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                        if (!_open)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              _outline(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, height: 1.3, color: pal.ink3),
                            ),
                          ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.expand_more_rounded, size: 22, color: pal.ink3),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (final c in calls)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: AiToolCardView(call: c, onDecide: (_) {}),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// One action of the agent. A change, a payment or an email waits here for a yes before it runs.
class AiToolCardView extends StatefulWidget {
  const AiToolCardView({super.key, required this.call, required this.onDecide, this.deciding = false});

  final AiToolCall call;
  final void Function(bool approve) onDecide;
  final bool deciding;

  @override
  State<AiToolCardView> createState() => _AiToolCardViewState();
}

class _AiToolCardViewState extends State<AiToolCardView> {
  static String _riskLabel(String risk) {
    switch (risk) {
      case 'MONEY':
        return 'Moves money';
      case 'EMAIL':
        return 'Sends email';
      case 'DELETE':
        return 'Deletes';
      case 'WRITE':
        return 'Changes data';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = widget.call;
    final risky = c.sensitive;
    final riskText = _riskLabel(c.risk);
    final (String label, Color color) = c.pending
        ? ('Waiting for you', Brand.warning)
        : c.running
            ? ('Working', Brand.info)
            : c.failed
                ? ('Failed', Brand.danger)
                : c.denied
                    ? ('Declined', Brand.muted)
                    : ('Done', Brand.success);
    final facts = c.pending ? c.details : const <AiDetail>[];
    return Container(
      decoration: BoxDecoration(
        color: c.pending ? pal.accentSoft : pal.panel2,
        border: Border.all(color: c.pending ? (risky ? Brand.warning : pal.accent) : pal.line, width: c.pending ? 1.6 : 1),
        borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: c.running
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(
                          c.failed
                              ? Icons.error_outline_rounded
                              : c.denied
                                  ? Icons.block_rounded
                                  : c.pending
                                      ? Icons.pending_actions_rounded
                                      : Icons.check_circle_outline_rounded,
                          size: 18,
                          color: color,
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(c.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      if (facts.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              for (final d in facts)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text.rich(
                                    TextSpan(
                                      children: <InlineSpan>[
                                        TextSpan(text: '${d.label}: ', style: TextStyle(color: pal.ink3)),
                                        TextSpan(text: d.value, style: const TextStyle(fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                    style: TextStyle(fontSize: 12.5, height: 1.35, color: pal.ink2),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (!c.pending && c.result.isNotEmpty && !c.running)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(c.result, style: TextStyle(fontSize: 12.5, height: 1.35, color: pal.ink2)),
                        ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: <Widget>[
                          StatusPill(label, color: color, dense: true),
                          if (riskText.isNotEmpty) StatusPill(riskText, color: risky ? Brand.warning : Brand.muted, dense: true),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (c.pending)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  PButton(label: 'Decline', kind: PButtonKind.outline, small: true, onPressed: widget.deciding ? null : () => widget.onDecide(false)),
                  const SizedBox(width: 8),
                  PButton(label: 'Approve', small: true, loading: widget.deciding, onPressed: () => widget.onDecide(true)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

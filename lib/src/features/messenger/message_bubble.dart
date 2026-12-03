import 'package:cached_network_image/cached_network_image.dart' show CachedNetworkImage;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../data/models/file_ref.dart';
import '../../data/models/messenger_models.dart';
import 'file_preview.dart';
import 'file_viewer_screen.dart';
import 'location_widgets.dart';
import '../calls/call_bubble.dart';
import '../shared/person_widgets.dart' show PersonAvatar, PersonRef, showPersonPreviewFrom;
import 'messenger_common.dart';

/// Someone tagged in a message: their id, their name as it is written after the @ and their picture. [isAll] is the @all tag,
/// which names everyone in a group and has no profile to open.
class MentionedPerson {
  const MentionedPerson({this.id = '', required this.name, this.photo, this.isAll = false});

  const MentionedPerson.everyone()
      : id = '',
        name = 'all',
        photo = null,
        isAll = true;

  final String id;
  final String name;
  final String? photo;
  final bool isAll;
}

/// One message as a bubble: reply preview, text or file, reactions, time and delivery ticks.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.myId,
    this.showName = false,
    this.nameOf,
    this.onLongPress,
    this.onReact,
    this.onRetry,
    this.onOpenReply,
    this.onOpenInvite,
    this.onOpenSender,
    this.highlight = '',
    this.mentions = const <MentionedPerson>[],
  });

  /// The people tagged in this message, so their @tags show a small picture and open their profile when tapped.
  final List<MentionedPerson> mentions;

  final MMessage message;
  final bool mine;
  final String myId;

  /// Show the sender's name above the text, for others' messages in a group.
  final bool showName;
  final String Function(String userId)? nameOf;
  final VoidCallback? onLongPress;
  final ValueChanged<String>? onReact;
  final VoidCallback? onRetry;
  final ValueChanged<String>? onOpenReply;
  final ValueChanged<String>? onOpenInvite;

  /// Opens the sender's profile card. When set, the sender's name above the text can be tapped.
  final VoidCallback? onOpenSender;

  /// Text to mark inside the message while searching.
  final String highlight;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = message;
    final bg = mine ? pal.accent : pal.panel;
    final fg = mine ? pal.accentInk : pal.ink;
    final soft = mine ? pal.accentInk.op(0.75) : context.mutedColor;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(mine ? 16 : 4),
      bottomRight: Radius.circular(mine ? 4 : 16),
    );
    final maxWidth = MediaQuery.of(context).size.width * (context.isWide ? 0.38 : 0.78);

    final deleted = m.deleted || m.deletedForEveryone;
    final children = <Widget>[];

    if (showName && !mine) {
      final id = m.senderId;
      final name = nameOf != null ? nameOf!(id) : m.senderName;
      final label = Text(name.isEmpty ? 'Member' : name, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: nameColor(context, id)));
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: onOpenSender == null
            ? label
            : MouseRegion(cursor: SystemMouseCursors.click, child: GestureDetector(onTap: onOpenSender, child: label)),
      ));
    }

    if (!deleted && m.reply != null) {
      children.add(_ReplyPreview(reply: m.reply!, mine: mine, onTap: onOpenReply == null ? null : () => onOpenReply!(m.reply!.messageId)));
    }

    if (deleted) {
      children.add(Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.block_rounded, size: 15, color: soft),
          const SizedBox(width: 6),
          Text('This message was deleted', style: TextStyle(fontStyle: FontStyle.italic, color: soft, fontSize: 14)),
        ],
      ));
    } else if (m.type == MType.location) {
      children.add(LocationBody(message: m, mine: mine, fg: fg, soft: soft));
    } else if (m.type == MType.call && m.call != null) {
      children.add(CallLineBody(line: m.call!, chatId: m.chatId, mine: mine, myId: myId, fg: fg, soft: soft));
    } else {
      if (m.hasFile) children.add(m.type == MType.image ? _ImageBody(message: m) : FileAttachment(message: m, mine: mine, fg: fg, soft: soft));
      if (m.content.trim().isNotEmpty) {
        children.add(Padding(
          padding: EdgeInsets.only(top: m.hasFile ? 6 : 0),
          child: _RichText(text: m.content, color: fg, linkColor: mine ? pal.accentInk : pal.accent, highlight: highlight, onInvite: onOpenInvite, mentions: mentions),
        ));
      }
    }

    children.add(Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          if (m.editedAt != null && !deleted) Padding(padding: const EdgeInsets.only(right: 5), child: Text('edited', style: TextStyle(fontSize: 11, color: soft))),
          Text(clock(m.createdAt), style: TextStyle(fontSize: 11, color: soft)),
          if (mine) ...<Widget>[const SizedBox(width: 4), DeliveryTicks(status: m.status, color: soft, size: 14)],
        ],
      ),
    ));

    final canAct = onLongPress != null && !deleted && !m.isPending;
    final bubble = _HoverMore(
      enabled: canAct,
      color: bg,
      iconColor: fg,
      onTap: onLongPress,
      child: GestureDetector(
      onLongPress: onLongPress,
      onSecondaryTap: onLongPress,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: mine ? null : Border.all(color: context.borderColor),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: children),
      ),
      ),
    );

    final reactions = deleted ? const <String, List<String>>{} : m.reactions;
    return Column(
      crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: <Widget>[
        bubble,
        if (reactions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: <Widget>[
                for (final e in reactions.entries)
                  InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: onReact == null ? null : () => onReact!(e.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: e.value.contains(myId) ? pal.accentSoft : pal.panel2,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: e.value.contains(myId) ? pal.accent : context.borderColor),
                      ),
                      child: Text('${e.key} ${e.value.length}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: pal.ink)),
                    ),
                  ),
              ],
            ),
          ),
        if (m.status == MDelivery.failed && mine)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: InkWell(
              onTap: onRetry,
              child: Text('Not sent. Tap to try again', style: TextStyle(fontSize: 12, color: pal.bad, fontWeight: FontWeight.w700)),
            ),
          ),
      ],
    );
  }
}

class _ReplyPreview extends StatelessWidget {
  const _ReplyPreview({required this.reply, required this.mine, this.onTap});

  final MReply reply;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fg = mine ? pal.accentInk : pal.ink;
    final tint = mine ? pal.accentInk.op(0.16) : pal.accentSoft;
    final text = reply.content.trim().isNotEmpty ? reply.content.trim() : (reply.type == MType.text ? 'Message' : typeLabel(reply.type));
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          decoration: BoxDecoration(
            color: tint,
            borderRadius: BorderRadius.circular(8),
            border: Border(left: BorderSide(color: mine ? pal.accentInk : pal.accent, width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(reply.senderName.isEmpty ? 'Message' : reply.senderName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: fg)),
              const SizedBox(height: 1),
              Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: fg.op(0.85))),
            ],
          ),
        ),
      ),
    );
  }
}

/// A photo inside a bubble. Tapping it opens the viewer, where it can be zoomed and downloaded.
class _ImageBody extends StatelessWidget {
  const _ImageBody({required this.message});

  final MMessage message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final url = resolveMedia(m.mediaUrl);
    final pending = m.status == MDelivery.sending && m.progress != null;
    return GestureDetector(
      onTap: url == null ? null : () => openFileViewer(context, FileRef.fromMessage(m, url)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280, maxHeight: 320, minWidth: 160, minHeight: 120),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              if (url != null)
                CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  width: 280,
                  placeholder: (_, __) => Container(height: 160, color: context.pal.panel2, alignment: Alignment.center, child: const CircularProgressIndicator(strokeWidth: 2)),
                  errorWidget: (_, __, ___) => _brokenImage(context),
                )
              else
                Container(width: 220, height: 160, color: context.pal.panel2, alignment: Alignment.center, child: Icon(Icons.image_outlined, color: context.mutedColor, size: 36)),
              if (pending) _ProgressRing(value: m.progress ?? 0),
            ],
          ),
        ),
      ),
    );
  }

  Widget _brokenImage(BuildContext context) => Container(
        width: 220,
        height: 140,
        color: context.pal.panel2,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.broken_image_outlined, color: context.mutedColor),
            const SizedBox(height: 6),
            Text('Photo unavailable', style: TextStyle(fontSize: 12, color: context.mutedColor)),
          ],
        ),
      );
}

/// Shows a small arrow on a bubble while the pointer is over it, so on a computer the message actions
/// (reply, react, edit, delete) are one click away instead of hidden behind a right click.
class _HoverMore extends StatefulWidget {
  const _HoverMore({required this.child, required this.enabled, required this.color, required this.iconColor, this.onTap});

  final Widget child;
  final bool enabled;
  final Color color;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  State<_HoverMore> createState() => _HoverMoreState();
}

class _HoverMoreState extends State<_HoverMore> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          widget.child,
          if (_hover)
            Positioned(
              top: 3,
              right: 3,
              child: Material(
                color: widget.color.op(0.92),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: widget.onTap,
                  child: Padding(padding: const EdgeInsets.all(2), child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: widget.iconColor)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 62,
      height: 62,
      decoration: const BoxDecoration(color: Color(0x88000000), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: SizedBox(
        width: 46,
        height: 46,
        child: CircularProgressIndicator(value: value <= 0 ? null : value, strokeWidth: 3, color: Colors.white),
      ),
    );
  }
}

/// Message text with links you can tap, invite links that open the join screen, and the words being searched marked.
class _RichText extends StatefulWidget {
  const _RichText({required this.text, required this.color, required this.linkColor, this.highlight = '', this.onInvite, this.mentions = const <MentionedPerson>[]});

  final String text;
  final Color color;
  final Color linkColor;
  final String highlight;
  final ValueChanged<String>? onInvite;
  final List<MentionedPerson> mentions;

  @override
  State<_RichText> createState() => _RichTextState();
}

class _RichTextState extends State<_RichText> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  static final RegExp _url = RegExp(r'(https?://[^\s]+)|(www\.[^\s]+)');

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  /// Plain text where each tagged person (and @all) becomes a small chip: their picture and @name, which opens their
  /// profile when tapped.
  void _withMentions(String s, TextStyle base, List<InlineSpan> spans) {
    final byName = <String, MentionedPerson>{};
    for (final p in widget.mentions) {
      final name = p.name.trim();
      if (name.isNotEmpty) byName.putIfAbsent(name.toLowerCase(), () => p);
    }
    if (byName.isEmpty) {
      spans.add(TextSpan(text: s, style: base));
      return;
    }
    final alternatives = (byName.values.map((p) => RegExp.escape(p.name.trim())).toList()..sort((a, b) => b.length.compareTo(a.length))).join('|');
    final tag = RegExp('@(?:$alternatives)(?![\\p{L}\\p{N}])', caseSensitive: false, unicode: true);
    var i = 0;
    for (final m in tag.allMatches(s)) {
      if (m.start > i) spans.add(TextSpan(text: s.substring(i, m.start), style: base));
      final written = (m.group(0) ?? '').substring(1);
      final person = byName[written.toLowerCase()];
      if (person == null) {
        spans.add(TextSpan(text: m.group(0), style: base.copyWith(color: widget.linkColor, fontWeight: FontWeight.w700)));
      } else {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _MentionChip(person: person, label: '@$written', color: widget.linkColor, fontSize: base.fontSize ?? 15),
        ));
      }
      i = m.end;
    }
    if (i < s.length) spans.add(TextSpan(text: s.substring(i), style: base));
  }

  List<InlineSpan> _spans() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final base = TextStyle(color: widget.color, fontSize: 15, height: 1.32);
    final spans = <InlineSpan>[];
    var last = 0;

    void plain(String s) {
      if (s.isEmpty) return;
      final q = widget.highlight.trim().toLowerCase();
      if (q.isEmpty) {
        _withMentions(s, base, spans);
        return;
      }
      final lower = s.toLowerCase();
      var i = 0;
      while (true) {
        final at = lower.indexOf(q, i);
        if (at < 0) {
          spans.add(TextSpan(text: s.substring(i), style: base));
          break;
        }
        if (at > i) spans.add(TextSpan(text: s.substring(i, at), style: base));
        spans.add(TextSpan(text: s.substring(at, at + q.length), style: base.copyWith(backgroundColor: const Color(0x55FFD54F), fontWeight: FontWeight.w700)));
        i = at + q.length;
      }
    }

    for (final match in _url.allMatches(widget.text)) {
      plain(widget.text.substring(last, match.start));
      var link = match.group(0) ?? '';
      var trailing = '';
      while (link.isNotEmpty && '.,;:!?)'.contains(link[link.length - 1])) {
        trailing = link[link.length - 1] + trailing;
        link = link.substring(0, link.length - 1);
      }
      final code = inviteCodeFromLink(link);
      final recognizer = TapGestureRecognizer()
        ..onTap = () {
          if (code != null && widget.onInvite != null) {
            widget.onInvite!(code);
          } else {
            launchUrl(Uri.parse(link.startsWith('http') ? link : 'https://$link'), mode: LaunchMode.externalApplication);
          }
        };
      _recognizers.add(recognizer);
      spans.add(TextSpan(
        text: code != null ? 'Group invite link' : link,
        style: base.copyWith(color: widget.linkColor, decoration: TextDecoration.underline, fontWeight: code != null ? FontWeight.w700 : null),
        recognizer: recognizer,
      ));
      if (trailing.isNotEmpty) plain(trailing);
      last = match.end;
    }
    plain(widget.text.substring(last));
    return spans;
  }

  @override
  Widget build(BuildContext context) => Text.rich(TextSpan(children: _spans()));
}

/// A tagged person inside a message: a very small picture and their @name on a soft pill. Tapping it opens their profile.
class _MentionChip extends StatelessWidget {
  const _MentionChip({required this.person, required this.label, required this.color, required this.fontSize});

  final MentionedPerson person;
  final String label;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final ref = PersonRef(id: person.id, name: person.name, picture: person.photo);
    final openable = !person.isAll && ref.isKnown;
    final size = fontSize + 3;
    final chip = Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.fromLTRB(2, 1, 7, 1),
      decoration: BoxDecoration(color: color.op(0.16), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (person.isAll)
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color.op(0.25)),
              child: Icon(Icons.groups_rounded, size: size * 0.7, color: color),
            )
          else
            PersonAvatar(ref, size: size, tappable: false),
          const SizedBox(width: 4),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: fontSize - 0.5, fontWeight: FontWeight.w700, height: 1.15))),
        ],
      ),
    );
    if (!openable) return chip;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => showPersonPreviewFrom(context, ref), child: chip),
    );
  }
}

/// The invite code when [link] is a group invite link, otherwise null.
String? inviteCodeFromLink(String link) => inviteLinkPattern.hasMatch(link) ? inviteCodeFrom(link) : null;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/files/file_chooser.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/ai_models.dart';
import '../../state/ai_controller.dart';
import '../../state/providers.dart';
import 'ai_message_views.dart';
import 'ai_preferences_sheet.dart';
import 'ai_reports.dart';

/// Premisave AI: a chat with an agent that can look things up and act on Premisave as the signed in person. Anything that
/// changes data, moves money or sends an email waits for a yes first.
class AiScreen extends ConsumerWidget {
  /// [developer] is true inside the developer portal, where the developer account signs in instead of a Premisave account.
  const AiScreen({super.key, this.developer = false});

  final bool developer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(aiChatProvider(developer));
    final controller = ref.read(aiChatProvider(developer).notifier);
    final wide = context.isWide;

    if (s.status == null && s.statusError != null) {
      return SafeArea(bottom: false, child: ErrorState(error: s.statusError!, onRetry: controller.start));
    }
    if (s.status == null) {
      return const SafeArea(bottom: false, child: LoadingState(label: 'Opening Premisave AI'));
    }
    if (!s.status!.enabled) {
      return const SafeArea(
        bottom: false,
        child: EmptyState(icon: Icons.auto_awesome_outlined, title: 'Premisave AI is switched off', message: 'An administrator can switch it on in the admin settings.'),
      );
    }
    return SafeArea(
      bottom: false,
      child: wide
          ? Row(
              children: <Widget>[
                SizedBox(width: 300, child: _ConversationPanel(developer: developer, onPicked: (_) {})),
                VerticalDivider(width: 1, color: context.borderColor),
                Expanded(child: _ChatPane(developer: developer)),
              ],
            )
          : _ChatPane(developer: developer),
    );
  }
}

/// Asks for a new title. The dialog owns its text controller, so the controller is only disposed once the dialog has gone.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename chat'),
      content: PTextField(label: 'Title', controller: _text, autofocus: true, onSubmitted: (v) => Navigator.of(context).pop(v)),
      actions: <Widget>[
        PButton(label: 'Cancel', kind: PButtonKind.text, small: true, onPressed: () => Navigator.of(context).pop()),
        PButton(label: 'Save', small: true, onPressed: () => Navigator.of(context).pop(_text.text)),
      ],
    );
  }
}

class _ConversationPanel extends ConsumerWidget {
  const _ConversationPanel({required this.developer, required this.onPicked});

  final bool developer;
  final void Function(String id) onPicked;

  Future<void> _rename(BuildContext context, WidgetRef ref, AiConversation c) async {
    final title = await showDialog<String>(context: context, builder: (_) => _RenameDialog(initial: c.title));
    if (title == null || title.trim().isEmpty || !context.mounted) return;
    try {
      await ref.read(aiChatProvider(developer).notifier).rename(c.id, title.trim());
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(aiChatProvider(developer));
    final controller = ref.read(aiChatProvider(developer).notifier);
    final pal = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
          child: Row(
            children: <Widget>[
              Expanded(child: Text('Chats', style: context.display(size: 20, weight: FontWeight.w800))),
              IconButton(
                tooltip: s.showArchived ? 'Show current chats' : 'Show archived chats',
                icon: Icon(s.showArchived ? Icons.inbox_rounded : Icons.archive_outlined),
                onPressed: () => controller.setShowArchived(!s.showArchived),
              ),
              IconButton(
                tooltip: 'New chat',
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: () {
                  controller.newChat();
                  onPicked('');
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: s.loadingList
              ? const LoadingState()
              : s.listError != null && s.conversations.isEmpty
                  ? ErrorState(error: s.listError!, onRetry: controller.loadList)
                  : s.conversations.isEmpty
                      ? EmptyState(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: s.showArchived ? 'No archived chats' : 'No chats yet',
                          message: s.showArchived ? null : 'Start one and ask Premisave AI for anything.',
                        )
                      : RefreshIndicator(
                          onRefresh: controller.loadList,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: s.conversations.length,
                            itemBuilder: (context, i) {
                              final c = s.conversations[i];
                              final selected = c.id == s.currentId;
                              return Material(
                                color: selected ? pal.accentSoft : Colors.transparent,
                                child: ListTile(
                                  dense: true,
                                  onTap: () {
                                    controller.open(c.id);
                                    onPicked(c.id);
                                  },
                                  leading: c.running
                                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                      : Icon(c.waitingApproval ? Icons.pending_actions_rounded : (c.pinned ? Icons.push_pin_rounded : Icons.chat_bubble_outline_rounded),
                                          size: 18, color: c.waitingApproval ? Brand.warning : pal.ink3),
                                  title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                  subtitle: Text(
                                    c.waitingApproval ? 'Waiting for your answer' : (c.preview.isEmpty ? timeAgo(c.updatedAt) : c.preview),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: c.waitingApproval ? Brand.warning : pal.ink3),
                                  ),
                                  trailing: PopupMenuButton<String>(
                                    tooltip: 'Chat options',
                                    icon: Icon(Icons.more_vert_rounded, size: 18, color: pal.ink3),
                                    onSelected: (v) async {
                                      try {
                                        switch (v) {
                                          case 'rename':
                                            await _rename(context, ref, c);
                                            break;
                                          case 'pin':
                                            await controller.pin(c.id, !c.pinned);
                                            break;
                                          case 'archive':
                                            await controller.archive(c.id, !c.archived);
                                            break;
                                          case 'delete':
                                            final ok = await confirmDialog(context, title: 'Delete this chat?', message: 'The messages are removed for good.', confirmLabel: 'Delete', danger: true);
                                            if (ok) await controller.delete(c.id);
                                            break;
                                        }
                                      } catch (e) {
                                        if (context.mounted) showApiError(context, e);
                                      }
                                    },
                                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                                      const PopupMenuItem<String>(value: 'rename', child: Text('Rename')),
                                      PopupMenuItem<String>(value: 'pin', child: Text(c.pinned ? 'Unpin' : 'Pin')),
                                      PopupMenuItem<String>(value: 'archive', child: Text(c.archived ? 'Move back' : 'Archive')),
                                      const PopupMenuItem<String>(value: 'delete', child: Text('Delete')),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

class _ChatPane extends ConsumerStatefulWidget {
  const _ChatPane({required this.developer});

  final bool developer;

  @override
  ConsumerState<_ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends ConsumerState<_ChatPane> {
  final TextEditingController _text = TextEditingController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  final ScrollController _scroll = ScrollController();

  final List<({AiAttachment file, String name})> _files = <({AiAttachment file, String name})>[];
  final List<AiMention> _mentions = <AiMention>[];
  List<AiMention> _suggestions = const <AiMention>[];
  int _mentionFrom = -1;
  int _mentionSeq = 0;
  Timer? _mentionTimer;
  bool _uploading = false;
  AiMessage? _editing;
  String _lastScrollKey = '';

  @override
  void dispose() {
    _mentionTimer?.cancel();
    _text.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final p = _scroll.position;
      if (force || p.maxScrollExtent - p.pixels < 260) {
        _scroll.animateTo(p.maxScrollExtent, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
      }
    });
  }

  void _onText(String value) {
    final sel = _text.selection;
    final pos = sel.isValid && sel.baseOffset >= 0 ? sel.baseOffset.clamp(0, value.length) : value.length;
    final m = RegExp(r'(?:^|\s)@([^\s@]*)$').firstMatch(value.substring(0, pos));
    if (m == null) {
      _mentionTimer?.cancel();
      if (_suggestions.isNotEmpty || _mentionFrom >= 0) {
        setState(() {
          _suggestions = const <AiMention>[];
          _mentionFrom = -1;
        });
      }
      return;
    }
    final query = m.group(1)!;
    _mentionFrom = pos - query.length - 1;
    _mentionTimer?.cancel();
    _mentionTimer = Timer(const Duration(milliseconds: 220), () async {
      final seq = ++_mentionSeq;
      try {
        final list = await ref.read(aiRepositoryForProvider(widget.developer)).suggestMentions(query);
        if (!mounted || seq != _mentionSeq || _mentionFrom < 0) return;
        setState(() => _suggestions = list.take(8).toList());
      } catch (_) {
        if (mounted && seq == _mentionSeq) setState(() => _suggestions = const <AiMention>[]);
      }
    });
  }

  void _pick(AiMention m) {
    final sel = _text.selection;
    final value = _text.text;
    final pos = sel.isValid && sel.baseOffset >= 0 ? sel.baseOffset.clamp(0, value.length) : value.length;
    final from = _mentionFrom.clamp(0, pos);
    final inserted = '@${m.label} ';
    _text.value = TextEditingValue(
      text: value.replaceRange(from, pos, inserted),
      selection: TextSelection.collapsed(offset: from + inserted.length),
    );
    if (!_mentions.any(m.same)) _mentions.add(m);
    setState(() {
      _suggestions = const <AiMention>[];
      _mentionFrom = -1;
    });
    _focus.requestFocus();
  }

  Future<void> _attach() async {
    try {
      final chosen = await chooseFiles(multiple: true, withData: true);
      if (chosen.isEmpty || !mounted) return;
      setState(() => _uploading = true);
      for (final f in chosen) {
        final bytes = f.bytes;
        if (bytes == null) {
          if (mounted) showToast(context, '${f.name} could not be read.', error: true);
          continue;
        }
        final saved = await ref.read(aiRepositoryForProvider(widget.developer)).upload(bytes: bytes, fileName: f.name);
        if (mounted) setState(() => _files.add((file: saved, name: f.name)));
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  /// A hardware keyboard. With "Press Enter to send" on, Enter sends and Shift+Enter starts a new line. Off, Enter starts a new
  /// line and Ctrl+Enter (Cmd+Enter on a Mac) sends. A word still being composed (an input method) is never cut short.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) return KeyEventResult.ignored;
    if (_text.value.composing.isValid && !_text.value.composing.isCollapsed) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    final enterSends = ref.read(aiPreferencesProvider(widget.developer)).valueOrNull?.enterToSend ?? true;
    final send = enterSends ? !keys.isShiftPressed : (keys.isControlPressed || keys.isMetaPressed);
    if (!send) return KeyEventResult.ignored;
    final s = ref.read(aiChatProvider(widget.developer));
    if (!s.busy && !_uploading) unawaited(_send());
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    final controller = ref.read(aiChatProvider(widget.developer).notifier);
    final s = ref.read(aiChatProvider(widget.developer));
    final text = _text.text.trim();
    if (s.busy || _uploading) return;
    try {
      final editing = _editing;
      if (editing != null) {
        if (text.isEmpty) return;
        await controller.editMessage(editing, text);
        if (!mounted) return;
        setState(() => _editing = null);
        _text.clear();
        _toBottom(force: true);
        return;
      }
      if (text.isEmpty && _files.isEmpty) return;
      final tags = _mentions.where((m) => text.contains('@${m.label}')).toList();
      await controller.send(text, attachmentIds: _files.map((f) => f.file.id).toList(), mentions: tags);
      if (!mounted) return;
      _text.clear();
      setState(() {
        _files.clear();
        _mentions.clear();
        _suggestions = const <AiMention>[];
      });
      _toBottom(force: true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _decide(AiMessage m, Map<String, bool> decisions) async {
    try {
      await ref.read(aiChatProvider(widget.developer).notifier).decide(m, decisions);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _run(Future<void> Function() job) async {
    try {
      await job();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _openChats() {
    showCenteredSheet<void>(
      context: context,
      maxWidth: 480,
      builder: (ctx) => SizedBox(height: MediaQuery.sizeOf(ctx).height * 0.7, child: _ConversationPanel(developer: widget.developer, onPicked: (_) => Navigator.of(ctx).pop())),
    );
  }

  void _startEdit(AiMessage m) {
    setState(() => _editing = m);
    _text.text = m.content;
    _text.selection = TextSelection.collapsed(offset: m.content.length);
    _focus.requestFocus();
  }

  void _cancelEdit() {
    setState(() => _editing = null);
    _text.clear();
  }

  void _suggest(String text) {
    _text.text = text;
    _text.selection = TextSelection.collapsed(offset: text.length);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(aiChatProvider(widget.developer));
    final controller = ref.read(aiChatProvider(widget.developer).notifier);
    final prefs = ref.watch(aiPreferencesProvider(widget.developer)).valueOrNull ?? const AiPreferences();
    final pal = context.pal;
    final wide = context.isWide;
    final shown = s.shown;
    // The steps of a whole turn are folded into one group that opens and closes, shown with the first message of the turn.
    final steps = AiAssistantBlock.foldSteps(shown);
    final last = s.messages.isEmpty ? null : s.messages.last;

    final key = '${s.currentId}|${s.messages.length}|${last?.content.length}|${last?.toolCalls.map((c) => c.status).join(',')}|${s.current?.runState}';
    if (key != _lastScrollKey) {
      final switched = !_lastScrollKey.startsWith('${s.currentId}|');
      _lastScrollKey = key;
      _toBottom(force: switched);
    }

    final status = s.status;
    final title = s.current?.title ?? 'New chat';
    final lastAssistant = shown.isNotEmpty && shown.last.isAssistant ? shown.last : null;
    final working = s.current?.running == true || s.sending;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
          child: Row(
            children: <Widget>[
              if (!wide) IconButton(tooltip: 'Chats', icon: const Icon(Icons.forum_outlined), onPressed: _openChats),
              Icon(Icons.auto_awesome_rounded, color: pal.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.display(size: 18, weight: FontWeight.w800)),
                  ],
                ),
              ),
              IconButton(tooltip: 'Reports', icon: const Icon(Icons.description_outlined), onPressed: () => showAiReportList(context, widget.developer)),
              if (status?.admin == true && !widget.developer) IconButton(tooltip: 'AI settings', icon: const Icon(Icons.tune_rounded), onPressed: () => context.push('/admin/ai')),
              IconButton(tooltip: 'My AI settings', icon: const Icon(Icons.settings_outlined), onPressed: () => showAiPreferences(context, widget.developer)),
              IconButton(tooltip: 'New chat', icon: const Icon(Icons.add_comment_outlined), onPressed: controller.newChat),
            ],
          ),
        ),
        Divider(height: 1, color: pal.line),
        if (status != null && !status.ready)
          Container(
            width: double.infinity,
            color: Brand.warning.op(0.14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: <Widget>[
                const Icon(Icons.key_rounded, size: 18, color: Brand.warning),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    status.admin && !widget.developer ? 'No AI provider has a key yet. Add one in the AI settings.' : 'Premisave AI is not set up yet. Ask an administrator.',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                if (status.admin && !widget.developer) PButton(label: 'Add key', small: true, onPressed: () => context.push('/admin/ai')),
              ],
            ),
          ),
        Expanded(
          child: s.loadingChat
              ? const LoadingState()
              : s.chatError != null && shown.isEmpty
                  ? ErrorState(error: s.chatError!, onRetry: controller.reload)
                  : shown.isEmpty
                      ? _Welcome(onPick: _suggest, developer: status?.developerConnected ?? false)
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
                          itemCount: shown.length + (working || s.current?.runState == 'ERROR' ? 1 : 0),
                          itemBuilder: (context, i) {
                            if (i >= shown.length) {
                              return _RunFooter(conversation: s.current, working: working, onRetry: () => _run(controller.regenerate));
                            }
                            final m = shown[i];
                            if (m.isAssistant && AiAssistantBlock.isBlank(m, steps[m.id])) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: m.isUser
                                  ? AiUserBubble(message: m, enabled: !s.busy, people: !widget.developer, onEdit: () => _startEdit(m))
                                  : AiAssistantBlock(
                                      message: m,
                                      steps: steps[m.id],
                                      stepsOpen: prefs.stepsOpen,
                                      deciding: s.deciding.contains(m.id),
                                      onDecide: (d) => _decide(m, d),
                                      onOpenReport: (id) => showAiReport(context, id, widget.developer),
                                      onFeedback: (v) => _run(() => controller.feedback(m, v)),
                                      onRegenerate: identical(m, lastAssistant) && !s.busy ? () => _run(controller.regenerate) : null,
                                    ),
                            );
                          },
                        ),
        ),
        _composer(context, s, working),
      ],
    );
  }

  Widget _composer(BuildContext context, AiChatState s, bool working) {
    final pal = context.pal;
    final controller = ref.read(aiChatProvider(widget.developer).notifier);
    final waiting = s.current?.waitingApproval == true;
    return Container(
      decoration: BoxDecoration(color: pal.bg, border: Border(top: BorderSide(color: pal.line))),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_suggestions.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 240),
              margin: const EdgeInsets.only(bottom: 8),
              // The colour and border sit on a Material, because a ListTile paints its background and ripple on the nearest
              // Material and a coloured box in between would hide them.
              child: Material(
                color: pal.panel,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  side: BorderSide(color: pal.line),
                  borderRadius: BorderRadius.circular(context.radius(Brand.radiusSmall + 2)),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: _suggestions.length,
                  itemBuilder: (context, i) {
                    final m = _suggestions[i];
                    return ListTile(
                      dense: true,
                      leading: m.kind == 'PERSON'
                          ? UserAvatar(initials: initialsOf(m.label), imageUrl: m.picture, size: 32)
                          : Icon(m.kind == 'REPORT' ? Icons.description_outlined : Icons.hub_outlined, size: 20),
                      title: Text(m.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: m.sub == null ? null : Text(m.sub!, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Text(sentence(m.kind), style: TextStyle(fontSize: 11, color: pal.ink3)),
                      onTap: () => _pick(m),
                    );
                  },
                ),
              ),
            ),
          if (_editing != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: <Widget>[
                  Icon(Icons.edit_outlined, size: 16, color: pal.accent),
                  const SizedBox(width: 6),
                  const Expanded(child: Text('Editing your message. Everything after it is asked again.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                  TextButton(onPressed: _cancelEdit, child: const Text('Cancel')),
                ],
              ),
            ),
          if (_files.isNotEmpty || _uploading)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final f in _files)
                    AiFileChip(name: f.name, size: f.file.size, image: f.file.image, onRemove: () => setState(() => _files.remove(f))),
                  if (_uploading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
            ),
          if (waiting)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text('Premisave AI is waiting for your answer on the actions above.', style: TextStyle(fontSize: 12.5, color: Brand.warning, fontWeight: FontWeight.w700)),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              if (_editing == null) IconButton(tooltip: 'Attach files', icon: const Icon(Icons.attach_file_rounded), onPressed: _uploading || s.busy ? null : _attach),
              Expanded(
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.newline,
                  onChanged: _onText,
                  decoration: InputDecoration(
                    hintText: 'Ask anything. Type @ to tag a service, report or person.',
                    filled: true,
                    fillColor: pal.panel,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(context.radius(Brand.radius)), borderSide: BorderSide(color: pal.line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(context.radius(Brand.radius)), borderSide: BorderSide(color: pal.line)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(context.radius(Brand.radius)), borderSide: BorderSide(color: pal.accent, width: 1.8)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (working && s.current != null)
                IconButton.filled(
                  tooltip: 'Stop',
                  style: IconButton.styleFrom(backgroundColor: pal.bad, foregroundColor: Colors.white),
                  icon: const Icon(Icons.stop_rounded),
                  onPressed: s.current?.running == true ? () => _run(controller.stop) : null,
                )
              else
                IconButton.filled(
                  tooltip: _editing == null ? 'Send' : 'Save and ask again',
                  style: IconButton.styleFrom(backgroundColor: pal.accent, foregroundColor: pal.accentInk),
                  icon: s.sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.arrow_upward_rounded),
                  onPressed: s.busy || _uploading ? null : _send,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RunFooter extends StatelessWidget {
  const _RunFooter({required this.conversation, required this.working, required this.onRetry});

  final AiConversation? conversation;
  final bool working;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (working) {
      return Row(
        children: <Widget>[
          const SizedBox(width: 6),
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Text('Working on it', style: TextStyle(fontSize: 13, color: pal.ink3, fontWeight: FontWeight.w600)),
        ],
      );
    }
    final error = conversation?.runError;
    return PCard(
      color: Brand.danger.op(0.08),
      borderColor: Brand.danger.op(0.4),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Icon(Icons.error_outline_rounded, color: Brand.danger, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(error == null || error.isEmpty ? 'The last answer failed.' : error, style: const TextStyle(fontSize: 13, height: 1.4))),
          PButton(label: 'Try again', small: true, kind: PButtonKind.outline, onPressed: onRetry),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onPick, required this.developer});

  final void Function(String text) onPick;
  final bool developer;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final ideas = <String>[
      'What is my wallet balance and what came in this week?',
      'Show my unpaid rent and who owes me.',
      'Write a report of my bookings this month as a table.',
      'Which of my listings got the most enquiries?',
      if (developer) 'List my developer apps and their API keys status.',
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 16),
      children: <Widget>[
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: pal.accentSoft, shape: BoxShape.circle, border: Border.all(color: pal.accent.op(0.4))),
            child: Icon(Icons.auto_awesome_rounded, size: 30, color: pal.accent),
          ),
        ),
        const SizedBox(height: 16),
        Center(child: Text('Premisave AI', style: context.display(size: 24, weight: FontWeight.w800))),
        const SizedBox(height: 8),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              'Ask in plain words. It works across wallet, listings, property management and messages with your own permissions, and asks you before it changes anything, sends an email or moves money.',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.5, color: pal.ink3),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Center(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: <Widget>[
              for (final t in ideas) ActionChip(label: Text(t, style: const TextStyle(fontSize: 12.5)), onPressed: () => onPick(t)),
            ],
          ),
        ),
      ],
    );
  }
}

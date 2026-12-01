import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../state/ai_controller.dart';

/// The person's own settings for Premisave AI: how the message box behaves, how answers are shown, which file to make,
/// email receipts and notes on how the AI should write to them. They are saved on the server, so they follow the person
/// to every device and to the web console.
Future<void> showAiPreferences(BuildContext context, [bool developer = false]) {
  return showCenteredSheet<void>(
    context: context,
    maxWidth: 560,
    isScrollControlled: true,
    builder: (_) => _PreferencesView(developer: developer),
  );
}

const Map<String, String> _fileNames = <String, String>{
  'auto': 'Let the AI choose',
  'pdf': 'PDF',
  'docx': 'Word',
  'xlsx': 'Excel',
  'csv': 'CSV',
  'markdown': 'Markdown',
  'text': 'Plain text',
};

class _PreferencesView extends ConsumerStatefulWidget {
  const _PreferencesView({required this.developer});

  final bool developer;

  @override
  ConsumerState<_PreferencesView> createState() => _PreferencesViewState();
}

class _PreferencesViewState extends ConsumerState<_PreferencesView> {
  final TextEditingController _notes = TextEditingController();
  bool _notesLoaded = false;
  bool _savingNotes = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  AiPreferencesController get _controller => ref.read(aiPreferencesProvider(widget.developer).notifier);

  Future<void> _change({bool? enterToSend, bool? stepsOpen, String? defaultFile, String? emailReceipts}) async {
    try {
      await _controller.save(enterToSend: enterToSend, stepsOpen: stepsOpen, defaultFile: defaultFile, emailReceipts: emailReceipts);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _saveNotes() async {
    setState(() => _savingNotes = true);
    try {
      await _controller.save(instructions: _notes.text);
      if (mounted) showToast(context, 'Saved.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _savingNotes = false);
    }
  }

  Future<void> _reset() async {
    final ok = await confirmDialog(
      context,
      title: 'Reset your AI settings?',
      message: 'Every setting here goes back to how it was when you started. Your chats and files are not touched.',
      confirmLabel: 'Reset',
    );
    if (!ok) return;
    try {
      await _controller.reset();
      _notes.text = '';
      if (mounted) showToast(context, 'Settings reset.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 4),
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: context.mutedColor)),
      );

  Widget _switch(String title, String hint, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
      subtitle: Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor))),
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _choices({
    required String title,
    required String hint,
    required List<String> options,
    required String value,
    required String Function(String) label,
    required ValueChanged<String> onPick,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 2), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5))),
        Text(hint, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: <Widget>[
            for (final o in options)
              ChoiceChip(
                label: Text(label(o)),
                selected: o == value,
                onSelected: (_) {
                  if (o != value) onPick(o);
                },
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(aiPreferencesProvider(widget.developer));
    final p = value.valueOrNull;
    if (p != null && !_notesLoaded) {
      _notesLoaded = true;
      _notes.text = p.instructions;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
          child: Row(
            children: <Widget>[
              const Expanded(child: Text('My AI settings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
              IconButton(tooltip: 'Close', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
        const Divider(height: 1),
        Flexible(
          child: p == null
              ? const SizedBox(height: 220, child: LoadingState())
              : SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _section('Writing a message'),
                      _switch(
                        'Press Enter to send',
                        'On: Enter sends and Shift+Enter starts a new line. Off: Enter starts a new line and Ctrl+Enter (Cmd+Enter on a Mac) sends. '
                            'On a phone the keyboard always starts a new line, and the arrow button sends.',
                        p.enterToSend,
                        (v) => _change(enterToSend: v),
                      ),
                      _section('Answers'),
                      _switch(
                        'Show the AI\'s steps open',
                        'Each answer folds what the AI did into one row. Turn this on to see every step already open.',
                        p.stepsOpen,
                        (v) => _change(stepsOpen: v),
                      ),
                      _choices(
                        title: 'File to make when I do not say',
                        hint: 'Used when you ask for a report or a file without naming a type. You can always ask for another one.',
                        options: p.fileChoices,
                        value: p.defaultFile,
                        label: (o) => _fileNames[o] ?? o,
                        onPick: (o) => _change(defaultFile: o),
                      ),
                      _section('Email'),
                      _choices(
                        title: 'Email me a receipt after the AI changes something',
                        hint: 'A short note to your own address after money moves or something is changed or deleted for you.',
                        options: p.receiptChoices,
                        value: p.emailReceipts,
                        label: (o) => switch (o) {
                          'on' => 'Always send me one',
                          'off' => 'Never send me one',
                          _ => 'Follow the workspace (now ${p.workspaceReceipts ? 'on' : 'off'})',
                        },
                        onPick: (o) => _change(emailReceipts: o),
                      ),
                      _section('How the AI writes to me'),
                      TextField(
                        controller: _notes,
                        minLines: 4,
                        maxLines: 8,
                        maxLength: p.instructionsMax,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: 'For example: Answer in Swahili. Keep answers short. Show amounts in KES with thousands separators.',
                          filled: true,
                          fillColor: context.pal.panel,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(context.radius(Brand.radius)), borderSide: BorderSide(color: context.pal.line)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(context.radius(Brand.radius)), borderSide: BorderSide(color: context.pal.line)),
                        ),
                      ),
                      Text(
                        'These shape tone, language and length. They never change what the AI is allowed to do, and approvals always stay.',
                        style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          TextButton(onPressed: _reset, child: const Text('Reset to defaults')),
                          const Spacer(),
                          PButton(label: 'Save notes', small: true, loading: _savingNotes, onPressed: _saveNotes),
                        ],
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

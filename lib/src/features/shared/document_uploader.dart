import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/files/file_chooser.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';

// One way to hand in documents, used by every application in the app (home owner, technician, developer business and
// wallet merchant). It shows what is still needed, lets the person choose a file for each one, and then upload the
// chosen files together. Each card can also upload on its own, so a person can send one now and carry on later.
// Documents that are already in are tucked into an "Uploaded" list and never offered again.

/// One kind of document a person can choose when filling a slot. A slot with several choices is "any one of these".
class DocChoice {
  const DocChoice(this.type, this.label);

  final String type;
  final String label;
}

/// One thing the application asks for.
class DocSlot {
  const DocSlot({
    required this.key,
    required this.label,
    required this.choices,
    this.description = '',
    this.required = true,
    this.maxFiles = 1,
    this.done,
    this.attention = false,
    this.repeatable = false,
    this.numberTypes = const <String>{},
    this.noteTypes = const <String>{},
    this.choiceLabel = 'What is it?',
    this.icon = Icons.description_outlined,
  });

  final String key;
  final String label;
  final String description;
  final List<DocChoice> choices;
  final bool required;

  /// How many files this slot takes. More than one lets the person add further files after the first.
  final int maxFiles;

  /// When the server already says whether the slot is satisfied, this wins over counting the files here.
  final bool? done;

  /// A file is in, but the reviewer wants a new one.
  final bool attention;

  /// Always offered, for extra documents. It is never counted as done and never in the progress.
  final bool repeatable;

  /// Choices that also ask for a document number and expiry date.
  final Set<String> numberTypes;

  /// Choices that also ask what the file is.
  final Set<String> noteTypes;
  final String choiceLabel;
  final IconData icon;

  bool covers(String type) => choices.any((c) => c.type == type);
}

/// A document that is already on the application.
class DocFile {
  const DocFile({
    this.id = '',
    required this.type,
    required this.typeLabel,
    required this.name,
    this.sizeBytes = 0,
    this.status = '',
    this.reason,
    this.note,
  });

  final String id;
  final String type;
  final String typeLabel;
  final String name;
  final int sizeBytes;

  /// VERIFIED, ACCEPTED, REJECTED, PENDING and so on, in whatever words the service uses.
  final String status;
  final String? reason;
  final String? note;
}

/// What the person chose for one slot, handed to the upload call.
class DocDraft {
  const DocDraft({required this.file, required this.choice, this.number = '', this.expiry, this.note = ''});

  final ChosenFile file;
  final DocChoice choice;
  final String number;
  final DateTime? expiry;
  final String note;
}

enum _Phase { idle, uploading, failed }

class _Draft {
  ChosenFile? file;
  String? type;
  _Phase phase = _Phase.idle;
  String? error;
  DateTime? expiry;
  final TextEditingController number = TextEditingController();
  final TextEditingController note = TextEditingController();

  void reset() {
    file = null;
    phase = _Phase.idle;
    error = null;
    expiry = null;
    number.clear();
    note.clear();
  }
}

String _sig(List<DocFile> files) => files.map((f) => '${f.id}|${f.type}|${f.name}|${f.status}').join(';');

bool _isImageName(String name) => RegExp(r'\.(jpe?g|png|gif|webp)$').hasMatch(name.toLowerCase());

/// Turns a document status into words and a colour, whatever the service called it.
({String label, Color color}) _statusLook(String raw) {
  final s = raw.toUpperCase();
  if (s.isEmpty) return (label: 'Uploaded', color: Brand.info);
  if (s.contains('REJECT') || s.contains('FAIL') || s.contains('FLAG')) return (label: 'Rejected', color: Brand.danger);
  if (s.contains('VERIF') || s.contains('APPROV') || s.contains('ACCEPT') || s == 'OK' || s.contains('PASS')) return (label: 'Verified', color: Brand.success);
  return (label: 'In review', color: Brand.warning);
}

class DocumentUploader extends StatefulWidget {
  const DocumentUploader({
    super.key,
    required this.slots,
    required this.files,
    required this.upload,
    this.onChanged,
    this.onView,
    this.onRemove,
    this.onDone,
    this.extensions = const <String>['pdf', 'jpg', 'jpeg', 'png'],
    this.maxBytes = 8 * 1024 * 1024,
    this.maxLabel = '8 MB',
    this.camera = false,
    this.title = 'Documents',
  });

  /// Everything the application asks for, required ones first or not. The order given is the order shown.
  final List<DocSlot> slots;

  /// What is already uploaded.
  final List<DocFile> files;

  /// Sends one document. Throw to say it failed; the message is shown on its card.
  final Future<void> Function(DocDraft draft) upload;

  /// Called after uploads finish, so the page behind can refresh.
  final VoidCallback? onChanged;
  final void Function(DocFile file)? onView;

  /// Removes a document. Return true when it was removed, false when the person changed their mind.
  final Future<bool> Function(DocFile file)? onRemove;

  /// Shows a button at the end that leaves the page.
  final VoidCallback? onDone;
  final List<String> extensions;
  final int maxBytes;
  final String maxLabel;

  /// Offers "Take a photo" on phones and tablets.
  final bool camera;
  final String title;

  @override
  State<DocumentUploader> createState() => _DocumentUploaderState();
}

class _DocumentUploaderState extends State<DocumentUploader> {
  late List<DocFile> _files = List<DocFile>.of(widget.files);
  final Map<String, _Draft> _drafts = <String, _Draft>{};
  final Set<String> _more = <String>{};

  /// Slots filled during this visit, so they drop out of "Still needed" before the page behind has refreshed.
  final Set<String> _filled = <String>{};
  bool _busy = false;

  bool get _phone => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void didUpdateWidget(DocumentUploader old) {
    super.didUpdateWidget(old);
    if (_sig(old.files) != _sig(widget.files)) {
      _files = List<DocFile>.of(widget.files);
      // The page behind has brought fresh facts, so what it says about each slot counts again.
      _filled.clear();
    }
  }

  @override
  void dispose() {
    for (final d in _drafts.values) {
      d.number.dispose();
      d.note.dispose();
    }
    super.dispose();
  }

  _Draft _draft(DocSlot s) => _drafts.putIfAbsent(s.key, _Draft.new);

  DocChoice? _choiceOf(DocSlot s, _Draft d) {
    if (s.choices.length == 1) return s.choices.first;
    for (final c in s.choices) {
      if (c.type == d.type) return c;
    }
    return null;
  }

  int _count(DocSlot s) => _files.where((f) => s.covers(f.type)).length;

  bool _satisfied(DocSlot s) {
    if (s.repeatable) return false;
    if (_filled.contains(s.key)) return true;
    return s.done ?? _count(s) >= 1;
  }

  bool _attention(DocSlot s) => s.attention && !_filled.contains(s.key);

  bool _shown(DocSlot s) {
    final d = _drafts[s.key];
    if (d != null && (d.file != null || d.phase != _Phase.idle)) return true;
    if (_more.contains(s.key)) return true;
    if (s.repeatable || _attention(s)) return true;
    return !_satisfied(s);
  }

  DocSlot? _slotFor(DocFile f) {
    for (final s in widget.slots) {
      if (s.covers(f.type)) return s;
    }
    return null;
  }

  // ------------------------------------------------------------------ choosing

  Future<void> _pick(DocSlot slot) async {
    final d = _draft(slot);
    if (_choiceOf(slot, d) == null) {
      showToast(context, 'Choose what it is first', error: true);
      return;
    }
    var how = 'file';
    if (widget.camera && _phone) {
      final picked = await showCenteredSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.of(ctx).pop('camera')),
              ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose a picture'), onTap: () => Navigator.of(ctx).pop('gallery')),
              ListTile(leading: const Icon(Icons.attach_file_rounded), title: const Text('Choose a file'), onTap: () => Navigator.of(ctx).pop('file')),
            ],
          ),
        ),
      );
      if (picked == null) return;
      how = picked;
    }
    ChosenFile? chosen;
    try {
      if (how == 'file') {
        final res = await chooseFiles(extensions: widget.extensions, withData: true);
        if (res.isEmpty) return;
        chosen = res.first;
      } else {
        final x = await ImagePicker().pickImage(source: how == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 2600, imageQuality: 90);
        if (x == null) return;
        final bytes = await x.readAsBytes();
        chosen = ChosenFile(name: x.name.isEmpty ? 'photo.jpg' : x.name, bytes: bytes, size: bytes.length);
      }
    } catch (_) {
      if (mounted) showToast(context, how == 'camera' ? 'The camera could not be opened. Allow camera access or choose a picture.' : 'That file could not be read.', error: true);
      return;
    }
    final file = chosen;
    if (file == null) return;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (mounted) showToast(context, 'That file could not be read. Try another one.', error: true);
      return;
    }
    final size = file.size > 0 ? file.size : bytes.length;
    if (size > widget.maxBytes) {
      if (mounted) showToast(context, 'That file is larger than ${widget.maxLabel}. Choose a smaller one.', error: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      d.file = ChosenFile(name: file.name, path: file.path, bytes: bytes, size: size);
      d.phase = _Phase.idle;
      d.error = null;
    });
  }

  void _unstage(DocSlot slot) {
    final d = _draft(slot);
    setState(() {
      d.reset();
      _more.remove(slot.key);
    });
  }

  // ------------------------------------------------------------------ uploading

  Future<bool> _uploadOne(DocSlot slot) async {
    final d = _draft(slot);
    final file = d.file;
    final choice = _choiceOf(slot, d);
    if (file == null || choice == null) return false;
    setState(() {
      d.phase = _Phase.uploading;
      d.error = null;
    });
    try {
      await widget.upload(DocDraft(file: file, choice: choice, number: d.number.text.trim(), expiry: d.expiry, note: d.note.text.trim()));
      if (!mounted) return true;
      setState(() {
        _files = <DocFile>[..._files, DocFile(type: choice.type, typeLabel: choice.label, name: file.name, sizeBytes: file.size)];
        _filled.add(slot.key);
        d.reset();
        _more.remove(slot.key);
      });
      return true;
    } catch (e) {
      if (mounted) {
        setState(() {
          d.phase = _Phase.failed;
          d.error = ApiException.from(e).message;
        });
      }
      return false;
    }
  }

  Future<void> _uploadSingle(DocSlot slot) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await _uploadOne(slot);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onChanged?.call();
      showToast(context, 'Uploaded');
    }
  }

  Future<void> _uploadAll() async {
    if (_busy) return;
    final queue = <DocSlot>[
      for (final s in widget.slots)
        if (_drafts[s.key]?.file != null && _choiceOf(s, _drafts[s.key]!) != null) s,
    ];
    if (queue.isEmpty) return;
    setState(() => _busy = true);
    var sent = 0;
    var failed = 0;
    for (final s in queue) {
      if (!mounted) return;
      if (await _uploadOne(s)) {
        sent++;
      } else {
        failed++;
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (sent > 0) widget.onChanged?.call();
    if (failed == 0) {
      showToast(context, sent == 1 ? 'Document uploaded' : '$sent documents uploaded');
    } else {
      showToast(context, sent == 0 ? 'Nothing could be uploaded. See the cards marked in red.' : '$sent uploaded, $failed could not be. See the cards marked in red.', error: true);
    }
  }

  Future<void> _remove(DocFile f) async {
    final remover = widget.onRemove;
    if (remover == null) return;
    final removed = await remover(f);
    if (!mounted || !removed) return;
    setState(() => _files = _files.where((x) => !(x.id == f.id && x.id.isNotEmpty)).toList());
    widget.onChanged?.call();
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final required = widget.slots.where((s) => s.required && !s.repeatable).toList();
    final requiredDone = required.where((s) => _satisfied(s) && !_attention(s)).toList().length;
    final pendingRequired = widget.slots.where((s) => s.required && !s.repeatable && _shown(s)).toList();
    final pendingOptional = widget.slots.where((s) => (!s.required || s.repeatable) && _shown(s)).toList();
    final stagedCount = widget.slots.where((s) => _drafts[s.key]?.file != null && _choiceOf(s, _drafts[s.key]!) != null).length;

    var index = 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Header(title: widget.title, total: required.length, done: requiredDone, uploaded: _files.length),
        const SizedBox(height: 16),
        if (pendingRequired.isNotEmpty) ...<Widget>[
          _Title('Still needed', pendingRequired.length, Brand.warning),
          for (final s in pendingRequired) _Appear(key: ValueKey<String>('slot-${s.key}'), index: index++, child: _card(s)),
        ],
        if (pendingOptional.isNotEmpty) ...<Widget>[
          _Title(required.isEmpty ? 'Add documents' : 'Optional extras', pendingOptional.length, Brand.muted),
          for (final s in pendingOptional) _Appear(key: ValueKey<String>('slot-${s.key}'), index: index++, child: _card(s)),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: stagedCount == 0 ? const SizedBox(width: double.infinity) : _UploadBar(count: stagedCount, busy: _busy, onUpload: _uploadAll),
        ),
        if (_files.isNotEmpty) ...<Widget>[
          _Title('Uploaded', _files.length, Brand.success),
          for (var i = 0; i < _files.length; i++)
            _Appear(
              key: ValueKey<String>('file-${_files[i].id.isEmpty ? '${_files[i].type}-${_files[i].name}' : _files[i].id}'),
              index: i,
              child: _doneTile(_files[i]),
            ),
        ],
        if (widget.onDone != null) ...<Widget>[
          const SizedBox(height: 12),
          PButton(
            label: pendingRequired.isEmpty && stagedCount == 0 ? 'Done' : 'Continue later',
            icon: pendingRequired.isEmpty && stagedCount == 0 ? Icons.check_rounded : Icons.schedule_rounded,
            kind: PButtonKind.outline,
            onPressed: widget.onDone,
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  // ------------------------------------------------------------------ a card for a document still needed

  Widget _card(DocSlot slot) {
    final d = _draft(slot);
    final choice = _choiceOf(slot, d);
    final staged = d.file != null;
    final uploading = d.phase == _Phase.uploading;
    final failed = d.phase == _Phase.failed;
    final accent = context.pal.accent;
    final attention = _attention(slot);
    final border = failed ? Brand.danger : (attention ? Brand.danger.op(0.6) : (staged ? accent : null));
    final pill = attention
        ? const StatusPill('Needs a new file', color: Brand.danger, dense: true)
        : (slot.required ? const StatusPill('Required', color: Brand.warning, dense: true) : const StatusPill('Optional', color: Brand.muted, dense: true));

    return PCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      borderColor: border,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                IconBadge(staged ? Icons.task_outlined : slot.icon, size: 42, color: staged ? accent : (attention ? Brand.danger : context.mutedColor)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(slot.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      if (slot.description.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(slot.description, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                pill,
              ],
            ),
            if (slot.choices.length > 1) ...<Widget>[
              const SizedBox(height: 12),
              _choicePicker(slot, d, uploading),
            ],
            const SizedBox(height: 12),
            if (!staged)
              _DropZone(
                enabled: !uploading,
                label: slot.choices.length > 1 && choice == null ? 'Choose what it is, then pick a file' : 'Choose a file',
                hint: '${widget.extensions.map((e) => e.toUpperCase()).join(', ')} up to ${widget.maxLabel}${widget.camera && _phone ? '. You can take a photo too.' : ''}',
                onTap: () => _pick(slot),
              )
            else ...<Widget>[
              _StagedFile(file: d.file!, uploading: uploading, onReplace: () => _pick(slot), onRemove: () => _unstage(slot)),
              if (choice != null && slot.numberTypes.contains(choice.type)) ...<Widget>[
                const SizedBox(height: 12),
                PTextField(label: 'Document number', controller: d.number, optional: true),
                const SizedBox(height: 12),
                PDateField(
                  label: 'Expiry date',
                  optional: true,
                  value: d.expiry,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365 * 30)),
                  initialDate: DateTime.now().add(const Duration(days: 365)),
                  onChanged: (v) => setState(() => d.expiry = v),
                ),
              ],
              if (choice != null && slot.noteTypes.contains(choice.type)) ...<Widget>[
                const SizedBox(height: 12),
                PTextField(label: 'What is this? (optional)', controller: d.note, optional: true),
              ],
              if (failed && d.error != null) ...<Widget>[const SizedBox(height: 10), InlineMessage(d.error!, kind: MessageKind.error)],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      failed ? 'Not sent. Try again.' : 'Chosen. It is sent when you upload.',
                      style: TextStyle(fontSize: 12, color: failed ? Brand.danger : context.mutedColor),
                    ),
                  ),
                  PButton(
                    label: failed ? 'Try again' : 'Upload now',
                    icon: Icons.cloud_upload_outlined,
                    small: true,
                    kind: PButtonKind.outline,
                    loading: uploading,
                    onPressed: (_busy || choice == null) ? null : () => _uploadSingle(slot),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _choicePicker(DocSlot slot, _Draft d, bool locked) {
    if (slot.choices.length > 4) {
      return PSelectField<String>(
        label: slot.choiceLabel,
        searchable: true,
        value: d.type,
        options: <PChoice<String>>[for (final c in slot.choices) PChoice<String>(c.type, c.label)],
        onChanged: (v) => setState(() => d.type = v),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: <Widget>[
        for (final c in slot.choices)
          ChoiceChip(
            label: Text(c.label),
            selected: d.type == c.type,
            onSelected: locked ? null : (_) => setState(() => d.type = c.type),
          ),
      ],
    );
  }

  // ------------------------------------------------------------------ a document that is already in

  Widget _doneTile(DocFile f) {
    final look = _statusLook(f.status);
    final slot = _slotFor(f);
    final room = slot != null && !slot.repeatable && slot.maxFiles > 1 && _count(slot) < slot.maxFiles && !_more.contains(slot.key);
    final detail = <String>[
      f.name,
      if (f.sizeBytes > 0) formatBytes(f.sizeBytes),
    ].join('  ·  ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: Brand.success.op(0.06),
        borderRadius: BorderRadius.circular(context.radius(14)),
        border: Border.all(color: Brand.success.op(0.25)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: Brand.success.op(0.14), shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Brand.success, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(f.typeLabel.isEmpty ? sentence(f.type) : f.typeLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                if (f.note != null && f.note!.isNotEmpty) Text(f.note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: context.mutedColor)),
                if (f.reason != null && f.reason!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(f.reason!, style: TextStyle(fontSize: 12, height: 1.3, color: look.color))),
              ],
            ),
          ),
          const SizedBox(width: 6),
          StatusPill(look.label, color: look.color, dense: true),
          if (room) TextButton(onPressed: () => setState(() => _more.add(slot.key)), child: const Text('Add more')),
          if (widget.onView != null && f.id.isNotEmpty) IconButton(tooltip: 'View', visualDensity: VisualDensity.compact, onPressed: () => widget.onView!(f), icon: const Icon(Icons.visibility_outlined, size: 20)),
          if (widget.onRemove != null && f.id.isNotEmpty) IconButton(tooltip: 'Remove', visualDensity: VisualDensity.compact, onPressed: () => _remove(f), icon: const Icon(Icons.delete_outline_rounded, size: 20)),
        ],
      ),
    );
  }
}

// ======================================================================================================== parts

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.total, required this.done, required this.uploaded});

  final String title;
  final int total;
  final int done;
  final int uploaded;

  @override
  Widget build(BuildContext context) {
    final complete = total > 0 && done >= total;
    final base = complete ? Brand.success : context.pal.accent;
    final left = total - done;
    final headline = total == 0
        ? (uploaded == 0 ? 'Add your documents' : '$uploaded ${uploaded == 1 ? 'document' : 'documents'} uploaded')
        : (complete ? 'Everything required is in' : '$left ${left == 1 ? 'document' : 'documents'} still needed');
    final sub = complete
        ? 'Nothing more is needed here. You can still add extras.'
        : 'Choose a file for each one, then upload them together. Or upload one now and carry on later.';
    final frac = total == 0 ? (uploaded > 0 ? 1.0 : 0.0) : done / total;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.radius(20)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[base, Color.lerp(base, Colors.black, 0.32) ?? base],
        ),
        boxShadow: <BoxShadow>[BoxShadow(color: base.op(0.28), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Row(
        children: <Widget>[
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: frac),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => SizedBox(
              width: 68,
              height: 68,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: CircularProgressIndicator(value: v, strokeWidth: 7, backgroundColor: Colors.white.op(0.22), color: Colors.white),
                  ),
                  if (complete)
                    const Icon(Icons.check_rounded, color: Colors.white, size: 34)
                  else
                    Text(total == 0 ? '$uploaded' : '$done/$total', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title.toUpperCase(), style: TextStyle(fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w800, color: Colors.white.op(0.75))),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text(headline, key: ValueKey<String>(headline), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18, height: 1.2)),
                ),
                const SizedBox(height: 6),
                Text(sub, style: TextStyle(color: Colors.white.op(0.85), fontSize: 12.5, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, this.count, this.color);

  final String text;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      child: Row(
        children: <Widget>[
          Text(text.toUpperCase(), style: TextStyle(fontSize: 11.5, letterSpacing: 0.8, fontWeight: FontWeight.w800, color: context.mutedColor)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
            decoration: BoxDecoration(color: color.op(0.14), borderRadius: BorderRadius.circular(99)),
            child: Text('$count', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color)),
          ),
        ],
      ),
    );
  }
}

class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final step = index > 6 ? 6 : index;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 280 + 70 * step),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(opacity: t, child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: child)),
      child: child,
    );
  }
}

class _DropZone extends StatelessWidget {
  const _DropZone({required this.enabled, required this.label, required this.hint, required this.onTap});

  final bool enabled;
  final String label;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    final radius = BorderRadius.circular(context.radius(14));
    return Material(
      color: accent.op(0.05),
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: enabled ? onTap : null,
        child: CustomPaint(
          painter: _DashedBorder(color: accent.op(0.55), radius: context.radius(14)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: accent.op(0.14), shape: BoxShape.circle),
                  child: Icon(Icons.cloud_upload_outlined, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: accent)),
                      const SizedBox(height: 2),
                      Text(hint, style: TextStyle(fontSize: 12, height: 1.3, color: context.mutedColor)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final metric in path.computeMetrics()) {
      double at = 0;
      while (at < metric.length) {
        canvas.drawPath(metric.extractPath(at, at + 6), paint);
        at += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}

class _StagedFile extends StatelessWidget {
  const _StagedFile({required this.file, required this.uploading, required this.onReplace, required this.onRemove});

  final ChosenFile file;
  final bool uploading;
  final VoidCallback onReplace;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    final bytes = file.bytes;
    final isImage = _isImageName(file.name);
    final isPdf = file.name.toLowerCase().endsWith('.pdf');
    final fallback = Icon(isPdf ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined, color: accent);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(
        color: accent.op(0.06),
        borderRadius: BorderRadius.circular(context.radius(12)),
        border: Border.all(color: accent.op(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(context.radius(10)),
                child: SizedBox(
                  width: 46,
                  height: 46,
                  child: isImage && bytes != null
                      ? Image.memory(bytes, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Center(child: fallback))
                      : Container(color: accent.op(0.12), child: Center(child: fallback)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    const SizedBox(height: 1),
                    Text(uploading ? 'Uploading...' : formatBytes(file.size), style: TextStyle(fontSize: 12, color: context.mutedColor)),
                  ],
                ),
              ),
              if (!uploading) ...<Widget>[
                TextButton(onPressed: onReplace, child: const Text('Replace')),
                IconButton(tooltip: 'Remove', visualDensity: VisualDensity.compact, onPressed: onRemove, icon: const Icon(Icons.close_rounded, size: 20)),
              ],
            ],
          ),
          if (uploading) ...<Widget>[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(minHeight: 5, color: accent, backgroundColor: accent.op(0.15))),
            ),
          ],
        ],
      ),
    );
  }
}

class _UploadBar extends StatelessWidget {
  const _UploadBar({required this.count, required this.busy, required this.onUpload});

  final int count;
  final bool busy;
  final VoidCallback onUpload;

  @override
  Widget build(BuildContext context) {
    final accent = context.pal.accent;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.op(0.08),
        borderRadius: BorderRadius.circular(context.radius(16)),
        border: Border.all(color: accent.op(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.inventory_2_outlined, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  count == 1 ? '1 file is ready to upload' : '$count files are ready to upload',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 34),
            child: Text('Still choosing? Pick the rest first, then send them all in one go.', style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
          ),
          const SizedBox(height: 12),
          PButton(label: count == 1 ? 'Upload the selected file' : 'Upload $count selected', icon: Icons.cloud_upload_rounded, loading: busy, onPressed: busy ? null : onUpload),
        ],
      ),
    );
  }
}

/// A note for a card or the top of an application: how many documents are still needed, and which.
class PendingDocumentsBanner extends StatelessWidget {
  const PendingDocumentsBanner({super.key, required this.labels, this.staff = false});

  final List<String> labels;

  /// True where a reviewer reads it, so it speaks of the applicant and not of "you".
  final bool staff;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final n = labels.length;
    final what = n == 1 ? 'document' : 'documents';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Brand.warning.op(0.10),
        borderRadius: BorderRadius.circular(context.radius(12)),
        border: Border.all(color: Brand.warning.op(0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(padding: EdgeInsets.only(top: 1), child: Icon(Icons.folder_open_rounded, size: 18, color: Brand.warning)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(staff ? '$n $what not uploaded yet' : '$n $what still needed', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(height: 2),
                Text(labels.join(', '), style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/id_check_models.dart';
import '../../data/models/user_model.dart' show idTypeLabelOf;
import '../../data/repositories/messenger_repository.dart' show LocalFile;
import '../../state/providers.dart';
import '../../state/session_controller.dart';

/// The server's limit for one picture is 8 MB.
const int _maxPhotoBytes = 8 * 1024 * 1024;

/// Adding an identity document to the profile. The person takes a photo or picks one, sends it, and gets the answer at
/// once: which checks passed, which failed and why. A profile is complete only after this passes. The picture is not kept.
class IdVerificationScreen extends ConsumerStatefulWidget {
  const IdVerificationScreen({super.key});

  @override
  ConsumerState<IdVerificationScreen> createState() => _IdVerificationScreenState();
}

class _IdVerificationScreenState extends ConsumerState<IdVerificationScreen> {
  final _number = TextEditingController();
  IdDocumentType _type = IdDocumentType.nationalId;
  LocalFile? _front;
  LocalFile? _back;
  bool _busy = false;
  bool _replacing = false;
  String? _error;
  IdCheckResult? _result;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _take(bool back, ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 2600, imageQuality: 92);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > _maxPhotoBytes) {
        if (mounted) setState(() => _error = 'That picture is larger than 8 MB. Take it again with the camera, or pick a smaller one.');
        return;
      }
      final file = LocalFile(name: picked.name.isEmpty ? 'document.jpg' : picked.name, bytes: bytes, size: bytes.length);
      if (!mounted) return;
      setState(() {
        if (back) {
          _back = file;
        } else {
          _front = file;
        }
        _error = null;
        // New pictures mean a new try, so the old answer and the typed number no longer apply.
        _result = null;
        _number.clear();
      });
    } catch (e) {
      if (!mounted) return;
      final cameraTrouble = source == ImageSource.camera;
      setState(() => _error = cameraTrouble
          ? 'The camera could not be opened. Allow camera access for this app, or choose a picture instead.'
          : ApiException.from(e).message);
    }
  }

  Future<void> _send() async {
    final front = _front;
    if (front == null) {
      setState(() => _error = 'Add a picture of the front of the document first.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(profileRepositoryProvider).verifyId(
            type: _type,
            front: front,
            back: _back,
            idNumber: _number.text,
          );
      if (res.verified) await ref.read(sessionProvider.notifier).refreshUser();
      if (!mounted) return;
      setState(() => _result = res);
      if (res.verified) showToast(context, 'Your identity is verified');
    } catch (e) {
      final err = ApiException.from(e);
      if (mounted) setState(() => _error = err.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/account/profile');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user;
    return SubPage(
      title: 'Verify your ID',
      fallbackRoute: '/account/profile',
      body: user == null
          ? const LoadingState()
          : PageBody(
              maxWidth: 640,
              children: <Widget>[
                if (user.idVerified && !_replacing && _result == null)
                  _VerifiedSummary(
                    label: user.idTypeLabel,
                    number: user.idNumber,
                    onReplace: () => setState(() => _replacing = true),
                    onDone: _close,
                  )
                else if (_result?.verified == true)
                  _VerifiedSummary(
                    label: idTypeLabelOf(_result!.idType),
                    number: _result!.idNumberMasked,
                    expiresAt: _result!.expiresAt,
                    onDone: _close,
                  )
                else
                  ..._form(user.firstName.trim().isEmpty || user.lastName.trim().isEmpty),
              ],
            ),
    );
  }

  List<Widget> _form(bool nameMissing) {
    final pal = context.pal;
    final result = _result;
    return <Widget>[
      Text(
        'A profile is complete once it has a verified national ID, driving licence, passport or residence permit. '
        'It takes about a minute and the answer comes straight away.',
        style: TextStyle(color: context.mutedColor, height: 1.45),
      ),
      const SizedBox(height: 16),
      if (nameMissing) ...<Widget>[
        InlineMessage(
          'Add your first and last name to your profile first. The name on the document has to match.',
          kind: MessageKind.warning,
          actionLabel: 'Edit profile',
          onAction: () => context.push('/account/profile/edit'),
        ),
        const SizedBox(height: 16),
      ],
      const SectionHeader('Which document', padding: EdgeInsets.only(bottom: 10)),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          for (final t in IdDocumentType.values)
            ChoiceChip(
              label: Text(t.label),
              selected: _type == t,
              onSelected: _busy
                  ? null
                  : (_) => setState(() {
                        _type = t;
                        if (!t.hasBack) _back = null;
                        _result = null;
                      }),
            ),
        ],
      ),
      const SizedBox(height: 18),
      _PhotoSlot(
        title: 'Front',
        hint: _type.frontHint,
        file: _front,
        busy: _busy,
        onCamera: () => _take(false, ImageSource.camera),
        onGallery: () => _take(false, ImageSource.gallery),
        onClear: () => setState(() {
          _front = null;
          _result = null;
        }),
      ),
      if (_type.hasBack) ...<Widget>[
        const SizedBox(height: 14),
        _PhotoSlot(
          title: 'Back (if it has writing)',
          hint: 'Optional, but it helps the reader find the number.',
          file: _back,
          busy: _busy,
          onCamera: () => _take(true, ImageSource.camera),
          onGallery: () => _take(true, ImageSource.gallery),
          onClear: () => setState(() {
            _back = null;
            _result = null;
          }),
        ),
      ],
      const SizedBox(height: 14),
      PCard(
        color: pal.accent.op(0.06),
        borderColor: pal.accent.op(0.2),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('For a clear photo', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            for (final tip in const <String>[
              'Lay the document flat in even light, without a flash glare.',
              'Keep all four corners in view and get close, so the card is large in the picture. We crop, turn and straighten it for you.',
              'Take it with the camera. Pictures saved from an editing app are refused.',
              'We read the name, number and expiry date. The picture is deleted straight away and never stored.',
            ])
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('•  ', style: TextStyle(color: context.mutedColor)),
                    Expanded(child: Text(tip, style: TextStyle(fontSize: 13, height: 1.4, color: context.mutedColor))),
                  ],
                ),
              ),
          ],
        ),
      ),
      if (_error != null) ...<Widget>[const SizedBox(height: 14), InlineMessage(_error!, kind: MessageKind.error)],
      if (result != null && !result.verified) ...<Widget>[const SizedBox(height: 14), _ResultPanel(result: result)],
      if (result?.needsNumber == true) ...<Widget>[
        const SizedBox(height: 14),
        PTextField(
          label: 'Document number',
          controller: _number,
          prefixIcon: Icons.pin_outlined,
          textCapitalization: TextCapitalization.characters,
          helper: 'Type it exactly as printed on the document. It has to appear on the picture.',
        ),
      ],
      const SizedBox(height: 18),
      PButton(
        label: result == null ? 'Check my document' : 'Check again',
        icon: Icons.verified_user_outlined,
        expand: true,
        loading: _busy,
        onPressed: _busy || nameMissing ? null : _send,
      ),
      if (_busy) ...<Widget>[
        const SizedBox(height: 8),
        Center(
          child: Text(
            'Reading your document. This can take up to a minute, please wait.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: context.mutedColor),
          ),
        ),
      ],
      if (result?.attemptsLeftToday != null) ...<Widget>[
        const SizedBox(height: 8),
        Center(
          child: Text(
            '${result!.attemptsLeftToday} ${result.attemptsLeftToday == 1 ? 'try' : 'tries'} left today',
            style: TextStyle(fontSize: 12.5, color: context.mutedColor),
          ),
        ),
      ],
    ];
  }
}

class _VerifiedSummary extends StatelessWidget {
  const _VerifiedSummary({required this.label, required this.number, required this.onDone, this.onReplace, this.expiresAt});

  final String label;
  final String number;
  final String? expiresAt;
  final VoidCallback onDone;
  final VoidCallback? onReplace;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: <Widget>[
              const Icon(Icons.verified_rounded, size: 56, color: Brand.success),
              const SizedBox(height: 10),
              const Text('Your identity is verified', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(
                <String>[label, if (number.isNotEmpty) maskedNumber(number)].join('  '),
                textAlign: TextAlign.center,
                style: TextStyle(color: context.mutedColor, fontWeight: FontWeight.w600),
              ),
              if (expiresAt != null && expiresAt!.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 4), child: Text('Valid until $expiresAt', style: TextStyle(fontSize: 13, color: context.mutedColor))),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PButton(label: 'Done', expand: true, onPressed: onDone),
        if (onReplace != null) ...<Widget>[
          const SizedBox(height: 10),
          PButton(label: 'Use a different document', kind: PButtonKind.outline, expand: true, onPressed: onReplace),
        ],
      ],
    );
  }
}

/// All but the last four characters hidden, so the number is never shown in full on screen after it is saved.
String maskedNumber(String number) {
  final n = number.trim();
  if (n.contains('*') || n.contains('•')) return n;
  if (n.length <= 4) return n;
  return '${'•' * (n.length - 4)}${n.substring(n.length - 4)}';
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({
    required this.title,
    required this.hint,
    required this.file,
    required this.busy,
    required this.onCamera,
    required this.onGallery,
    required this.onClear,
  });

  final String title;
  final String hint;
  final LocalFile? file;
  final bool busy;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final bytes = file?.bytes;
    return PCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(hint, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
          const SizedBox(height: 10),
          if (bytes != null)
            Stack(
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(aspectRatio: 1.6, child: Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true)),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: 'Remove picture',
                      iconSize: 18,
                      color: Colors.white,
                      icon: const Icon(Icons.close_rounded),
                      onPressed: busy ? null : onClear,
                    ),
                  ),
                ),
              ],
            ),
          if (bytes != null) const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: PButton(
                  label: bytes == null ? 'Take a photo' : 'Retake',
                  icon: Icons.photo_camera_outlined,
                  kind: PButtonKind.outline,
                  small: true,
                  onPressed: busy ? null : onCamera,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PButton(
                  label: 'Choose a photo',
                  icon: Icons.photo_library_outlined,
                  kind: PButtonKind.outline,
                  small: true,
                  onPressed: busy ? null : onGallery,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the check found: a sentence, then each check that did not pass with its reason, then the ones that did.
class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.result});

  final IdCheckResult result;

  @override
  Widget build(BuildContext context) {
    final failed = result.failed;
    final passed = result.checks.where((c) => c.passed).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InlineMessage(result.message.isEmpty ? 'The document could not be verified.' : result.message,
            kind: result.needsNumber ? MessageKind.info : MessageKind.warning),
        if (failed.isNotEmpty || passed.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          PCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: <Widget>[
                for (final c in failed) _CheckRow(c),
                for (final c in passed) _CheckRow(c),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow(this.item);

  final IdCheckItem item;

  @override
  Widget build(BuildContext context) {
    final color = item.passed ? Brand.success : Brand.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(item.passed ? Icons.check_circle_rounded : Icons.cancel_rounded, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                if (item.detail.isNotEmpty) Text(item.detail, style: TextStyle(fontSize: 12.5, height: 1.35, color: context.mutedColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

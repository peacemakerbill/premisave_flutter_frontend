import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../state/data_providers.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import '../shared/media_viewer.dart' show openImageUrl;
import '../shared/picture_card.dart';

/// Lets the signed in person choose a new cover picture for their profile, sends it and reloads the profile.
Future<void> changeMyCover(BuildContext context, WidgetRef ref) async {
  final picture = await pickCoverFile(context, maxWidth: 2000);
  final bytes = picture?.bytes;
  if (picture == null || bytes == null) return;
  try {
    await ref.read(profileRepositoryProvider).uploadCover(bytes: bytes, fileName: picture.name);
    await _reloadMine(ref);
    if (context.mounted) showToast(context, 'Cover picture updated');
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

/// Takes the cover picture off the signed in person's profile, after asking.
Future<void> removeMyCover(BuildContext context, WidgetRef ref) async {
  final yes = await confirmDialog(context, title: 'Remove your cover picture?', message: 'Your profile goes back to the plain banner.', confirmLabel: 'Remove', danger: true);
  if (!yes) return;
  try {
    await ref.read(profileRepositoryProvider).removeCover();
    await _reloadMine(ref);
    if (context.mounted) showToast(context, 'Cover picture removed');
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

Future<void> _reloadMine(WidgetRef ref) async {
  await ref.read(sessionProvider.notifier).refreshUser();
  final myId = ref.read(sessionProvider).user?.id;
  if (myId != null) ref.invalidate(publicProfileProvider(myId));
}

/// The top of a profile, as on a social app: a wide cover picture with the person's photo overlapping its lower edge, then
/// the name, the handle and a row of labels. On your own profile the cover has buttons to change or remove it.
class ProfileHeader extends StatefulWidget {
  const ProfileHeader({
    super.key,
    required this.name,
    required this.initials,
    this.avatarUrl,
    this.coverUrl,
    this.username,
    this.chips = const <Widget>[],
    this.onChangeCover,
    this.onRemoveCover,
  });

  final String name;
  final String initials;
  final String? avatarUrl;
  final String? coverUrl;
  final String? username;
  final List<Widget> chips;

  /// Give these on your own profile only. Without them the cover has no buttons.
  final Future<void> Function()? onChangeCover;
  final Future<void> Function()? onRemoveCover;

  static const double _coverHeight = 170;
  static const double _avatarSize = 96;

  @override
  State<ProfileHeader> createState() => _ProfileHeaderState();
}

class _ProfileHeaderState extends State<ProfileHeader> {
  bool _busy = false;

  Future<void> _run(Future<void> Function()? call) async {
    if (call == null || _busy) return;
    setState(() => _busy = true);
    try {
      await call();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final pal = context.pal;
    final cover = AppConfig.mediaUrl(w.coverUrl);
    final editable = w.onChangeCover != null;
    final hasHandle = w.username != null && w.username!.isNotEmpty;
    final plain = Container(
      color: pal.accent.op(0.16),
      alignment: Alignment.center,
      child: editable
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.add_photo_alternate_outlined, size: 34, color: pal.accent.op(0.8)),
                const SizedBox(height: 6),
                Text('Add a cover picture', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.mutedColor)),
              ],
            )
          : null,
    );
    const overlap = ProfileHeader._avatarSize / 2;
    return PCard(
      radius: 24,
      padding: EdgeInsets.zero,
      child: Stack(
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                height: ProfileHeader._coverHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (cover != null)
                      GestureDetector(
                        onTap: () => openImageUrl(context, cover),
                        child: Image.network(cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => plain, loadingBuilder: (c, child, progress) => progress == null ? child : plain),
                      )
                    else if (editable)
                      GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _run(w.onChangeCover), child: plain)
                    else
                      plain,
                    if (editable)
                      Positioned(
                        right: 10,
                        top: 10,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            PhotoButton(icon: Icons.photo_camera_outlined, tooltip: cover == null ? 'Add a cover picture' : 'Change cover picture', busy: _busy, onTap: () => _run(w.onChangeCover)),
                            if (cover != null && w.onRemoveCover != null) ...<Widget>[
                              const SizedBox(width: 8),
                              PhotoButton(icon: Icons.delete_outline_rounded, tooltip: 'Remove cover picture', onTap: _busy ? null : () => _run(w.onRemoveCover)),
                            ],
                          ],
                        ),
                      ),
                    if (_busy) Positioned.fill(child: IgnorePointer(child: Container(color: Colors.black.op(0.25)))),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, overlap + 10, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(w.name, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
                    if (hasHandle) Text('@${w.username}', style: TextStyle(color: context.mutedColor, fontWeight: FontWeight.w600)),
                    if (w.chips.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 6, children: w.chips),
                    ],
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            left: 18,
            top: ProfileHeader._coverHeight - overlap,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: context.surfaceColor, borderRadius: BorderRadius.circular(context.radius(32))),
              child: UserAvatar(initials: w.initials, imageUrl: w.avatarUrl, size: ProfileHeader._avatarSize, cornerRadius: context.radius(28)),
            ),
          ),
        ],
      ),
    );
  }
}

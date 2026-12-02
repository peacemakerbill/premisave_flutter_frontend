import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../state/messenger_controller.dart';
import '../../state/session_controller.dart';
import 'person_widgets.dart';
import 'picture_card.dart';

/// A record about a person (a lease, a tenant, a move in) as a portrait card, in the style of the people cards: the
/// person's photo fills the top with the status and the amount laid on it, the title and a line of detail sit underneath,
/// with a Profile button and a Message button. Tapping the card opens the record.
class PortraitCard extends ConsumerStatefulWidget {
  const PortraitCard({
    super.key,
    required this.person,
    required this.title,
    this.subtitle,
    this.status,
    this.amount,
    this.onTap,
  });

  final PersonRef person;
  final String title;
  final String? subtitle;
  final String? status;
  final String? amount;
  final VoidCallback? onTap;

  /// Height of one card in a [PictureGrid.portraits]. The photo takes what the text and buttons leave.
  static const double cardHeight = 352;

  @override
  ConsumerState<PortraitCard> createState() => _PortraitCardState();
}

class _PortraitCardState extends ConsumerState<PortraitCard> {
  bool _chatBusy = false;

  Future<void> _message(String userId) async {
    if (_chatBusy) return;
    setState(() => _chatBusy = true);
    try {
      final chatId = await ref.read(messengerProvider.notifier).startPrivateChat(userId);
      if (mounted) context.go('/messages/chat/${Uri.encodeComponent(chatId)}');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _chatBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final key = w.person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final myId = ref.watch(sessionProvider.select((s) => s.user?.id));
    final known = user == null || user.fullName.trim().isEmpty ? w.person.label : user.fullName;
    final name = known == 'Someone' ? w.title : known;
    final photo = AppConfig.mediaUrl(user?.profilePictureUrl ?? w.person.picture);
    final initials = initialsOf(name);
    final userId = user?.id ?? '';
    final canMessage = userId.isNotEmpty && userId != myId;
    final showName = name.isNotEmpty && name != 'Someone' && !w.title.toLowerCase().contains(name.toLowerCase());
    final status = w.status;
    final amount = w.amount;
    final subtitle = w.subtitle;
    return PCard(
      radius: 24,
      padding: EdgeInsets.zero,
      onTap: w.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                _Portrait(initials: initials, seed: userId.isEmpty ? name : userId, url: photo),
                if (status != null && status.isNotEmpty) Positioned(left: 10, top: 10, child: PhotoChip(text: _label(status), strong: _isLive(status), warning: _isBad(status))),
                if (amount != null && amount.isNotEmpty) Positioned(right: 10, top: 10, child: PhotoChip(text: amount)),
                if (showName) Positioned(left: 10, bottom: 10, right: 10, child: Align(alignment: Alignment.bottomLeft, child: PhotoChip(text: name, icon: Icons.person_rounded))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(w.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, letterSpacing: -0.2)),
                SizedBox(
                  height: 34,
                  child: Text(subtitle ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.3, color: context.mutedColor)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(child: _ProfileButton(onTap: w.person.isKnown ? () => openPerson(context, ref, w.person) : null)),
                    if (canMessage) ...<Widget>[
                      const SizedBox(width: 8),
                      _MessageIcon(busy: _chatBusy, onTap: () => _message(userId)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static bool _isLive(String status) {
    final s = status.toUpperCase();
    return s == 'ACTIVE' || s == 'RENEWED' || s == 'PAID' || s == 'COMPLETED' || s == 'APPROVED';
  }

  static bool _isBad(String status) {
    final s = status.toUpperCase();
    return s == 'TERMINATED' || s == 'REJECTED' || s == 'FAILED' || s == 'CANCELLED' || s == 'EXPIRED' || s == 'OVERDUE' || s == 'BLACKLISTED';
  }

  static String _label(String status) {
    final text = status.replaceAll('_', ' ').toLowerCase().trim();
    return text.isEmpty ? status : '${text[0].toUpperCase()}${text.substring(1)}';
  }
}

/// The person's photo, or a flat block of colour with their initials that stays the same for the same person.
class _Portrait extends StatelessWidget {
  const _Portrait({required this.initials, required this.seed, this.url});

  final String initials;
  final String seed;
  final String? url;

  static const List<Color> _tones = <Color>[Brand.green, Brand.info, Brand.goldDeep, Brand.success, Color(0xFF6D4AA8), Color(0xFFB4492F)];

  @override
  Widget build(BuildContext context) {
    var sum = 0;
    for (final unit in seed.codeUnits) {
      sum = (sum + unit) % 9973;
    }
    final fallback = Container(
      color: _tones[sum % _tones.length],
      alignment: Alignment.center,
      child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 46, fontWeight: FontWeight.w800, letterSpacing: 1)),
    );
    final resolved = url;
    if (resolved == null) return fallback;
    return Image.network(
      resolved,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      errorBuilder: (_, __, ___) => fallback,
      loadingBuilder: (context, child, progress) => progress == null ? child : fallback,
    );
  }
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: onTap == null ? pal.panel2 : pal.accent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(context.radius(12))),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 36,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.person_outline_rounded, size: 16, color: onTap == null ? context.mutedColor : pal.accentInk),
                const SizedBox(width: 5),
                Text('Profile', style: TextStyle(color: onTap == null ? context.mutedColor : pal.accentInk, fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageIcon extends StatelessWidget {
  const _MessageIcon({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Message',
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(context.radius(12)), side: BorderSide(color: context.borderColor)),
        child: InkWell(
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: 38,
            height: 36,
            child: Center(
              child: busy
                  ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: context.inkColor))
                  : Icon(Icons.chat_bubble_outline_rounded, size: 18, color: context.inkColor),
            ),
          ),
        ),
      ),
    );
  }
}

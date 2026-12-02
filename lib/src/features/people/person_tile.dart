import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/social_models.dart';
import '../../data/models/user_model.dart';
import '../../roles/role.dart';
import '../../state/data_providers.dart';
import '../../state/messenger_controller.dart';
import '../../state/providers.dart';

/// One person as a portrait card, in the style of the suggestion cards of a social app: a big picture with the role and
/// country laid over it, a heart in the corner, the name and handle underneath, and the Follow and Message buttons.
/// Tapping the card opens the profile, where reviews are written.
class PersonTile extends ConsumerStatefulWidget {
  const PersonTile({
    super.key,
    required this.id,
    required this.name,
    required this.initials,
    this.picture,
    this.username,
    this.role,
    this.country,
  });

  factory PersonTile.fromUser(UserModel u) => PersonTile(
        id: u.id,
        name: u.displayName,
        initials: u.initials,
        picture: u.profilePictureUrl,
        username: u.username,
        role: u.role.label,
        country: u.country,
      );

  factory PersonTile.fromEntry(DirectoryEntry e) => PersonTile(
        id: e.id,
        name: e.name,
        initials: e.initials,
        picture: e.picture,
        username: e.username,
        role: e.role == null || e.role!.isEmpty ? null : Role.parse(e.role).label,
        country: e.country,
      );

  final String id;
  final String name;
  final String initials;
  final String? picture;
  final String? username;
  final String? role;
  final String? country;

  /// Height of one card in the grid. The picture takes whatever the text and buttons leave.
  static const double cardHeight = 322;

  @override
  ConsumerState<PersonTile> createState() => _PersonTileState();
}

class _PersonTileState extends ConsumerState<PersonTile> {
  // Set the moment a button is pressed, so the card answers at once; the lists reload behind it.
  bool? _following;
  bool? _liked;
  bool _followBusy = false;
  bool _likeBusy = false;
  bool _chatBusy = false;

  void _refreshLists() {
    ref.invalidate(followingProvider);
    ref.invalidate(myLikesProvider);
    ref.invalidate(myStatsProvider);
    ref.invalidate(publicProfileProvider(widget.id));
  }

  Future<void> _toggleFollow(bool nowFollowing) async {
    if (_followBusy) return;
    setState(() {
      _followBusy = true;
      _following = !nowFollowing;
    });
    try {
      final social = ref.read(socialRepositoryProvider);
      await (nowFollowing ? social.unfollow(widget.id) : social.follow(widget.id));
      _refreshLists();
      if (mounted) showToast(context, nowFollowing ? 'Unfollowed ${widget.name}' : 'Following ${widget.name}');
    } catch (e) {
      if (mounted) {
        setState(() => _following = nowFollowing);
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  Future<void> _toggleLike(bool nowLiked) async {
    if (_likeBusy) return;
    setState(() {
      _likeBusy = true;
      _liked = !nowLiked;
    });
    try {
      final social = ref.read(socialRepositoryProvider);
      await (nowLiked ? social.unlike(widget.id) : social.like(widget.id));
      _refreshLists();
    } catch (e) {
      if (mounted) {
        setState(() => _liked = nowLiked);
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  Future<void> _message() async {
    if (_chatBusy) return;
    setState(() => _chatBusy = true);
    try {
      final chatId = await ref.read(messengerProvider.notifier).startPrivateChat(widget.id);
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
    final followed = ref.watch(followingProvider.select((v) => v.valueOrNull?.any((u) => u.id == w.id) ?? false));
    final likedByMe = ref.watch(myLikesProvider.select((v) => v.valueOrNull?.any((u) => u.id == w.id) ?? false));
    final following = _following ?? followed;
    final liked = _liked ?? likedByMe;
    final hasRole = w.role != null && w.role!.isNotEmpty;
    final hasCountry = w.country != null && w.country!.isNotEmpty;
    final hasHandle = w.username != null && w.username!.isNotEmpty;

    return PCard(
      radius: 24,
      padding: EdgeInsets.zero,
      onTap: w.id.isEmpty ? null : () => context.push('/people/${w.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                _Picture(initials: w.initials, seed: w.id.isEmpty ? w.name : w.id, url: w.picture),
                if (hasRole) Positioned(left: 10, top: 10, child: _OverlayChip(text: w.role!)),
                if (w.id.isNotEmpty)
                  Positioned(right: 8, top: 8, child: _HeartButton(liked: liked, busy: _likeBusy, onTap: () => _toggleLike(liked))),
                if (hasCountry) Positioned(left: 10, bottom: 10, right: 10, child: Align(alignment: Alignment.bottomLeft, child: _OverlayChip(text: w.country!, icon: Icons.location_on_rounded))),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(w.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, letterSpacing: -0.2)),
                if (hasHandle) Text('@${w.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                if (w.id.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(child: _FollowButton(following: following, busy: _followBusy, onTap: () => _toggleFollow(following))),
                      const SizedBox(width: 8),
                      _MessageButton(busy: _chatBusy, onTap: _message),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The big picture of a card. Without a photo it is a flat block of colour with the initials, a colour that stays the
/// same for the same person.
class _Picture extends StatelessWidget {
  const _Picture({required this.initials, required this.seed, this.url});

  final String initials;
  final String seed;
  final String? url;

  static const List<Color> _tones = <Color>[
    Brand.green,
    Brand.info,
    Brand.goldDeep,
    Brand.success,
    Color(0xFF6D4AA8),
    Color(0xFFB4492F),
  ];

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
    final resolved = AppConfig.mediaUrl(url);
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

/// A small dark label laid on the picture, readable on any photo.
class _OverlayChip extends StatelessWidget {
  const _OverlayChip({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Colors.black.op(0.55), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 12, color: Colors.white), const SizedBox(width: 3)],
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }
}

/// The heart in the corner of the picture. It pops when it fills.
class _HeartButton extends StatelessWidget {
  const _HeartButton({required this.liked, required this.busy, required this.onTap});

  final bool liked;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: liked ? 'Remove your like' : 'Like',
      child: Material(
        color: Colors.white.op(0.92),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
                child: Icon(
                  liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  key: ValueKey<bool>(liked),
                  size: 20,
                  color: liked ? Brand.danger : Brand.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Follow when you do not, Following (outlined) when you do.
class _FollowButton extends StatelessWidget {
  const _FollowButton({required this.following, required this.busy, required this.onTap});

  final bool following;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fg = following ? context.inkColor : pal.accentInk;
    return Material(
      color: following ? Colors.transparent : pal.accent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(context.radius(12)),
        side: following ? BorderSide(color: context.borderColor) : BorderSide.none,
      ),
      child: InkWell(
        onTap: busy ? null : onTap,
        child: SizedBox(
          height: 36,
          child: Center(
            child: busy
                ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(following ? Icons.check_rounded : Icons.person_add_alt_1_rounded, size: 16, color: fg),
                      const SizedBox(width: 5),
                      Flexible(child: Text(following ? 'Following' : 'Follow', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13))),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _MessageButton extends StatelessWidget {
  const _MessageButton({required this.busy, required this.onTap});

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

/// The grid the people lists use: as many columns as fit, every card the same height.
class PeopleGrid extends StatelessWidget {
  const PeopleGrid({super.key, required this.tiles, this.onRefresh});

  final List<Widget> tiles;
  final Future<void> Function()? onRefresh;

  static const SliverGridDelegate delegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 220,
    mainAxisExtent: PersonTile.cardHeight,
    crossAxisSpacing: 14,
    mainAxisSpacing: 14,
  );

  @override
  Widget build(BuildContext context) {
    final grid = ContentWidth(
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 6, bottom: 28),
        gridDelegate: delegate,
        itemCount: tiles.length,
        itemBuilder: (_, i) => tiles[i],
      ),
    );
    return onRefresh == null ? grid : RefreshIndicator(onRefresh: onRefresh!, child: grid);
  }
}

/// Grey placeholders in the same grid while the people load.
class PeopleGridSkeleton extends StatelessWidget {
  const PeopleGridSkeleton({super.key, this.count = 8});

  final int count;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ContentWidth(
      child: Shimmer.fromColors(
        baseColor: pal.panel2,
        highlightColor: pal.line,
        child: GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 6, bottom: 28),
          gridDelegate: PeopleGrid.delegate,
          itemCount: count,
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(context.radius(24))),
          ),
        ),
      ),
    );
  }
}

/// Star row for showing or choosing a rating.
class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.rating, this.size = 18, this.onChanged});

  final int rating;
  final double size;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            onTap: onChanged == null ? null : () => onChanged!(i),
            child: Padding(
              padding: EdgeInsets.only(right: onChanged == null ? 1 : 4),
              child: Icon(
                i <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: i <= rating ? Brand.gold : context.mutedColor.op(0.5),
              ),
            ),
          ),
      ],
    );
  }
}

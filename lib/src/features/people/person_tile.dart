import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:shimmer/shimmer.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/social_models.dart';
import '../../data/models/user_model.dart';
import '../../roles/role.dart';

/// One person as a rounded square profile card, built to sit in a grid like the member cards of a social app:
/// a large rounded picture with a soft ring, the name, the role and the country.
class PersonTile extends StatelessWidget {
  const PersonTile({
    super.key,
    required this.id,
    required this.name,
    required this.initials,
    this.picture,
    this.role,
    this.country,
  });

  factory PersonTile.fromUser(UserModel u) => PersonTile(
        id: u.id,
        name: u.displayName,
        initials: u.initials,
        picture: u.profilePictureUrl,
        role: u.role.label,
        country: u.country,
      );

  factory PersonTile.fromEntry(DirectoryEntry e) => PersonTile(
        id: e.id,
        name: e.name,
        initials: e.initials,
        picture: e.picture,
        role: e.role == null ? null : Role.parse(e.role).label,
        country: e.country,
      );

  final String id;
  final String name;
  final String initials;
  final String? picture;
  final String? role;
  final String? country;

  /// Height of one card in the grid, with room for two lines of name at a larger text size.
  static const double cardHeight = 232;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final corner = context.radius(26);
    final hasRole = role != null && role!.isNotEmpty;
    final hasCountry = country != null && country!.isNotEmpty;
    return PCard(
      radius: 28,
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
      onTap: id.isEmpty ? null : () => context.push('/people/$id'),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(corner + 5),
              border: Border.all(color: pal.accent.op(0.35), width: 2),
            ),
            child: UserAvatar(initials: initials, imageUrl: picture, size: 80, cornerRadius: corner),
          ),
          const SizedBox(height: 12),
          Flexible(
            child: Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, height: 1.2),
            ),
          ),
          if (hasRole) ...<Widget>[const SizedBox(height: 7), StatusPill(role!, color: pal.accent, dense: true)],
          if (hasCountry) ...<Widget>[
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.location_on_outlined, size: 13, color: context.mutedColor),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(country!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: context.mutedColor)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The grid the people lists use: as many columns as fit, every card the same rounded square.
class PeopleGrid extends StatelessWidget {
  const PeopleGrid({super.key, required this.tiles, this.onRefresh});

  final List<Widget> tiles;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final grid = ContentWidth(
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 6, bottom: 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 210,
          mainAxisExtent: PersonTile.cardHeight,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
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
          padding: const EdgeInsets.only(top: 6, bottom: 24),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 210,
            mainAxisExtent: PersonTile.cardHeight,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: count,
          itemBuilder: (_, __) => Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(context.radius(28))),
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

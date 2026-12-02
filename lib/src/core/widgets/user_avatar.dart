import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../theme/palette.dart';

/// Round profile picture that falls back to initials. Give [cornerRadius] for a rounded square instead of a circle.
class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.initials, this.imageUrl, this.size = 44, this.ring = false, this.cornerRadius});

  final String initials;
  final String? imageUrl;
  final double size;
  final bool ring;
  final double? cornerRadius;

  @override
  Widget build(BuildContext context) {
    final url = AppConfig.mediaUrl(imageUrl);
    final fallback = _Initials(initials: initials, size: size);
    final picture = SizedBox(
      width: size,
      height: size,
      child: url == null
          ? fallback
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => fallback,
              loadingBuilder: (context, child, progress) => progress == null ? child : fallback,
            ),
    );
    final corner = cornerRadius;
    final avatar = corner == null ? ClipOval(child: picture) : ClipRRect(borderRadius: BorderRadius.circular(corner), child: picture);
    if (!ring) return avatar;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: corner == null
          ? BoxDecoration(shape: BoxShape.circle, color: context.pal.accent)
          : BoxDecoration(borderRadius: BorderRadius.circular(corner + 2.5), color: context.pal.accent),
      child: avatar,
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.initials, required this.size});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: context.pal.hero,
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: context.pal.dark ? context.pal.accent : context.pal.accentInk,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

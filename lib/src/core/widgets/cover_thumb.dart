import 'package:material_ui/material_ui.dart';

import '../theme/brand.dart';
import '../theme/palette.dart';

/// A property or unit picture at any size, rounded, cropped to fill, with a quiet placeholder when there is no picture
/// or it cannot be loaded. Lists and cards use it for the cover.
class CoverThumb extends StatelessWidget {
  const CoverThumb({super.key, required this.url, this.width, this.height = 64, this.icon = Icons.apartment_rounded, this.radius = 12});

  /// The picture's address, or null or empty for none.
  final String? url;
  final double? width;
  final double height;
  final IconData icon;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final box = BorderRadius.circular(context.radius(radius));
    final placeholder = Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: context.pal.accent.op(0.10), borderRadius: box),
      child: Icon(icon, size: (height * 0.4).clamp(18.0, 40.0), color: context.pal.accent.op(0.7)),
    );
    final address = url;
    if (address == null || address.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: box,
      child: SizedBox(
        width: width,
        height: height,
        child: Image.network(
          address,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
          errorBuilder: (_, __, ___) => placeholder,
        ),
      ),
    );
  }
}

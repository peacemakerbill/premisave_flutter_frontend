import 'package:material_ui/material_ui.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/property_models.dart';
import '../shared/picture_card.dart';

/// One property as a picture card: its cover with how full it is laid on it, the name, and a bar showing how many of its
/// units are let. The same look as the people and listing cards.
class PropertyTile extends StatelessWidget {
  const PropertyTile({super.key, required this.item, this.onTap});

  final PropertyOccupancy item;
  final VoidCallback? onTap;

  static const double _pictureHeight = 150;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final total = item.totalUnits;
    final full = total > 0 && item.occupiedUnits >= total;
    final empty = item.occupiedUnits == 0;
    final color = total == 0 ? pal.ink3 : (full ? pal.good : (empty ? pal.warn : pal.accent));
    final fraction = total == 0 ? 0.0 : (item.occupiedUnits / total).clamp(0.0, 1.0);
    final label = total == 0 ? 'No units' : (full ? 'Full' : (empty ? 'Vacant' : 'Partly let'));
    final url = item.coverThumbUrl;
    final placeholder = Container(
      color: pal.accent.op(0.12),
      alignment: Alignment.center,
      child: Icon(Icons.apartment_rounded, size: 40, color: pal.accent.op(0.75)),
    );
    return PCard(
      radius: 22,
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            height: _pictureHeight,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (url == null || url.isEmpty)
                  placeholder
                else
                  Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder, loadingBuilder: (c, child, progress) => progress == null ? child : placeholder),
                Positioned(left: 10, top: 10, child: PhotoChip(text: label, strong: full)),
                if (total > 0) Positioned(left: 10, bottom: 10, child: PhotoChip(text: plural(total, 'unit'), icon: Icons.meeting_room_outlined)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(value: fraction, minHeight: 7, color: color, backgroundColor: color.op(0.15)),
                ),
                const SizedBox(height: 8),
                Text('${item.occupiedUnits} of ${plural(total, 'unit')} let', style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/repositories/messenger_repository.dart' show LocalFile;

/// Largest picture the services accept as a cover.
const int maxCoverBytes = 8 * 1024 * 1024;

/// Lets the person choose one picture from their gallery. Returns null when they back out or the picture is too large,
/// in which case they have already been told why.
Future<LocalFile?> pickCoverFile(BuildContext context, {double maxWidth = 2400}) async {
  try {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 88, maxWidth: maxWidth);
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    if (bytes.length > maxCoverBytes) {
      if (context.mounted) showToast(context, 'That picture is larger than 8 MB. Choose a smaller one.', error: true);
      return null;
    }
    return LocalFile(name: x.name, bytes: bytes, size: bytes.length);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return null;
  }
}

/// A small label laid on a picture. It is a flat translucent block, so it reads on any photo.
class PhotoChip extends StatelessWidget {
  const PhotoChip({super.key, required this.text, this.icon, this.strong = false, this.warning = false});

  final String text;
  final IconData? icon;

  /// Bold white text on the accent colour instead of the dark block, for the one label that matters most.
  final bool strong;

  /// A red block, for something that went wrong such as a rejected listing.
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fill = warning ? Brand.danger : (strong ? pal.accent : Colors.black.op(0.58));
    final ink = warning ? Colors.white : (strong ? pal.accentInk : Colors.white);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[Icon(icon, size: 12, color: ink), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: ink, fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// The round button in a corner of a picture, white with a dark icon.
class PhotoButton extends StatelessWidget {
  const PhotoButton({super.key, required this.icon, required this.tooltip, required this.onTap, this.busy = false, this.size = 36});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool busy;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.op(0.93),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Brand.ink))
                  : Icon(icon, size: size * 0.5, color: Brand.ink),
            ),
          ),
        ),
      ),
    );
  }
}

/// One record as a picture card, in the style of the people cards: a large picture with the status and the price laid on
/// it, the name and a line of detail underneath. When [onChangeCover] is given, a camera button in the corner picks a new
/// cover from the gallery.
class PictureCard extends StatefulWidget {
  const PictureCard({
    super.key,
    required this.title,
    this.subtitle,
    this.imageUrl,
    this.status,
    this.price,
    this.icon = Icons.home_work_outlined,
    this.onTap,
    this.onChangeCover,
  });

  final String title;
  final String? subtitle;
  final String? imageUrl;
  final String? status;
  final String? price;
  final IconData icon;
  final VoidCallback? onTap;

  /// Called after a picture was chosen. The card shows a spinner until it finishes.
  final Future<void> Function()? onChangeCover;

  /// Height of one card in a [PictureGrid]. The picture takes what the text leaves.
  static const double cardHeight = 300;
  static const double _infoHeight = 78;

  @override
  State<PictureCard> createState() => _PictureCardState();
}

class _PictureCardState extends State<PictureCard> {
  bool _busy = false;

  Future<void> _change() async {
    final run = widget.onChangeCover;
    if (run == null || _busy) return;
    setState(() => _busy = true);
    try {
      await run();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final pal = context.pal;
    final status = w.status;
    final price = w.price;
    final subtitle = w.subtitle;
    final hasPicture = w.imageUrl != null && w.imageUrl!.isNotEmpty;
    final placeholder = Container(
      color: pal.accent.op(0.12),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(w.icon, size: 44, color: pal.accent.op(0.75)),
          if (w.onChangeCover != null) ...<Widget>[
            const SizedBox(height: 6),
            Text('Add a cover picture', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
          ],
        ],
      ),
    );
    return PCard(
      radius: 22,
      padding: EdgeInsets.zero,
      onTap: w.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (hasPicture)
                  Image.network(
                    w.imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => placeholder,
                    loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
                  )
                else if (w.onChangeCover != null)
                  GestureDetector(behavior: HitTestBehavior.opaque, onTap: _change, child: placeholder)
                else
                  placeholder,
                if (status != null && status.isNotEmpty) Positioned(left: 10, top: 10, child: PhotoChip(text: _label(status), strong: _isLive(status), warning: _isBad(status))),
                if (w.onChangeCover != null)
                  Positioned(right: 8, top: 8, child: PhotoButton(icon: Icons.photo_camera_outlined, tooltip: 'Change cover', busy: _busy, onTap: _change)),
                if (price != null && price.isNotEmpty) Positioned(left: 10, bottom: 10, child: PhotoChip(text: price)),
                if (_busy) Positioned.fill(child: IgnorePointer(child: Container(color: Colors.black.op(0.28)))),
              ],
            ),
          ),
          SizedBox(
            height: PictureCard._infoHeight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(w.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, letterSpacing: -0.2)),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.3, color: context.mutedColor)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static bool _isLive(String status) {
    final s = status.toUpperCase();
    return s == 'ACTIVE' || s == 'AVAILABLE' || s == 'APPROVED' || s == 'RUNNING';
  }

  static bool _isBad(String status) {
    final s = status.toUpperCase();
    return s == 'REJECTED' || s == 'FAILED' || s == 'DECLINED' || s == 'CANCELLED' || s == 'OVERDUE' || s == 'INACTIVE';
  }

  static String _label(String status) {
    final words = status.replaceAll('_', ' ').toLowerCase().split(' ').where((e) => e.isNotEmpty).toList();
    if (words.isEmpty) return status;
    final text = words.join(' ');
    return '${text[0].toUpperCase()}${text.substring(1)}';
  }
}

/// The grid the picture cards sit in: as many columns as fit, every card the same height. It sits inside a list that
/// already scrolls, so it takes the height it needs.
class PictureGrid extends StatelessWidget {
  const PictureGrid({super.key, required this.cards}) : portrait = false;

  const PictureGrid.portraits({super.key, required this.cards}) : portrait = true;

  final List<Widget> cards;

  /// Taller cards with narrower columns, for the portrait cards of people.
  final bool portrait;

  static const SliverGridDelegate portraitDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 230,
    mainAxisExtent: 352,
    crossAxisSpacing: 14,
    mainAxisSpacing: 14,
  );

  static const SliverGridDelegate delegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 320,
    mainAxisExtent: PictureCard.cardHeight,
    crossAxisSpacing: 14,
    mainAxisSpacing: 14,
  );

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 8),
      gridDelegate: portrait ? portraitDelegate : delegate,
      itemCount: cards.length,
      itemBuilder: (_, i) => cards[i],
    );
  }
}

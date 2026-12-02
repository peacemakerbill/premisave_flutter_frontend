import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker;

import '../../core/network/api_exception.dart';
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/json_utils.dart';
import '../../data/repositories/messenger_repository.dart' show LocalFile;
import '../shared/resource_view.dart' show Json;

/// Fields the property service adds for pictures. They are shown by the gallery, so the plain detail list skips them.
const Set<String> pictureKeys = <String>{'images', 'coverUrl', 'coverThumbUrl'};

/// Most pictures one property or unit can have. The service enforces the same limit (PROPERTY_IMAGES_MAX_PER_RECORD).
const int maxPropertyPictures = 15;

const int _maxPictureBytes = 8 * 1024 * 1024;

/// Adds one picture to a property or a unit and makes it the cover. [before] gives the pictures it has now, [add] uploads
/// the new one and [makeCover] moves a picture to the front. The new picture is the one that was not there before.
Future<void> newCover({
  required Future<List<Json>> Function() before,
  required Future<List<Json>> Function() add,
  required Future<List<Json>> Function(String imageId) makeCover,
}) async {
  final old = <Json>[...await before()];
  if (old.length >= maxPropertyPictures) {
    throw ApiException('There are already $maxPropertyPictures pictures. Open the pictures, remove one, then change the cover.');
  }
  final known = <String>{for (final i in old) strOr(i['id'])};
  final all = await add();
  final fresh = all.where((i) => !known.contains(strOr(i['id']))).toList();
  if (fresh.isEmpty) return;
  await makeCover(strOr(fresh.last['id']));
}

/// The pictures of a property or a unit: add several at once, tap one to see it large and swipe through the rest, choose
/// the cover, remove one. The first picture is the cover and is the one shown in lists.
///
/// [images] is the `images` list of the record as the service sends it. Each call to [add], [remove] and [makeCover]
/// must return the whole current list, which is what the service does.
class PictureGallery extends StatefulWidget {
  const PictureGallery({
    super.key,
    required this.images,
    required this.title,
    required this.add,
    required this.remove,
    required this.makeCover,
    this.canManage = true,
  });

  final List<dynamic> images;

  /// Shown at the top of the full screen view, for example the name of the property.
  final String title;
  final bool canManage;
  final Future<List<Json>> Function(List<LocalFile> files) add;
  final Future<List<Json>> Function(String imageId) remove;
  final Future<List<Json>> Function(String imageId) makeCover;

  @override
  State<PictureGallery> createState() => _PictureGalleryState();
}

class _PictureGalleryState extends State<PictureGallery> {
  late List<Json> _images = mapList(widget.images);
  bool _busy = false;

  @override
  void didUpdateWidget(PictureGallery old) {
    super.didUpdateWidget(old);
    // The record was loaded again, so its list is the newest word.
    if (!identical(old.images, widget.images)) _images = mapList(widget.images);
  }

  String _url(Json image) => strOr(image['url'], strOr(image['thumbUrl']));

  String _thumb(Json image) => strOr(image['thumbUrl'], _url(image));

  Future<void> _run(Future<List<Json>> Function() call, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final next = await call();
      if (!mounted) return;
      setState(() => _images = next);
      if (done != null) showToast(context, done);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addPictures() async {
    final room = maxPropertyPictures - _images.length;
    if (room <= 0) {
      showToast(context, 'There are already $maxPropertyPictures pictures. Remove one to add another.', error: true);
      return;
    }
    try {
      final picked = await ImagePicker().pickMultiImage(imageQuality: 88, maxWidth: 2400);
      if (picked.isEmpty) return;
      final files = <LocalFile>[];
      var skipped = 0;
      for (final x in picked) {
        if (files.length >= room) {
          skipped++;
          continue;
        }
        final bytes = await x.readAsBytes();
        if (bytes.length > _maxPictureBytes) {
          skipped++;
          continue;
        }
        files.add(LocalFile(name: x.name, bytes: bytes, size: bytes.length));
      }
      if (!mounted) return;
      if (skipped > 0) {
        showToast(
          context,
          '$skipped ${skipped == 1 ? 'picture was' : 'pictures were'} skipped. Each must be under 8 MB, and at most $maxPropertyPictures are kept.',
          error: true,
        );
      }
      if (files.isEmpty) return;
      await _run(() => widget.add(files), done: files.length == 1 ? 'Picture added' : '${files.length} pictures added');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _remove(Json image) async {
    final id = strOr(image['id']);
    if (id.isEmpty) return;
    final yes = await confirmDialog(
      context,
      title: 'Remove this picture?',
      message: 'The picture is deleted and cannot be brought back.',
      confirmLabel: 'Remove',
      danger: true,
    );
    if (yes && mounted) await _run(() => widget.remove(id), done: 'Picture removed');
  }

  void _open(int index) {
    final urls = <String>[for (final i in _images) _url(i)];
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => PictureViewer(urls: urls, initial: index, title: widget.title)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final count = _images.length;
    final canAdd = widget.canManage && count < maxPropertyPictures;
    return PCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  count == 0 ? 'Pictures' : 'Pictures ($count)',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              if (canAdd)
                PButton(label: 'Add pictures', icon: Icons.add_photo_alternate_outlined, kind: PButtonKind.outline, small: true, loading: _busy, onPressed: _addPictures),
            ],
          ),
          const SizedBox(height: 12),
          if (count == 0)
            Text(
              widget.canManage ? 'No pictures yet. Add some so people can see what this looks like.' : 'No pictures have been added.',
              style: TextStyle(fontSize: 13.5, height: 1.4, color: pal.ink3),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (var i = 0; i < count; i++)
                  _Tile(
                    url: _thumb(_images[i]),
                    cover: i == 0,
                    busy: _busy,
                    canManage: widget.canManage,
                    onOpen: () => _open(i),
                    onRemove: () => _remove(_images[i]),
                    onMakeCover: i == 0 ? null : () => _run(() => widget.makeCover(strOr(_images[i]['id'])), done: 'Cover changed'),
                  ),
              ],
            ),
          if (count > 0) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              widget.canManage ? 'Tap a picture to see it large. The first one is the cover shown in lists.' : 'Tap a picture to see it large.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: pal.ink3),
            ),
          ],
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.url, required this.cover, required this.busy, required this.canManage, required this.onOpen, required this.onRemove, required this.onMakeCover});

  final String url;
  final bool cover;
  final bool busy;
  final bool canManage;
  final VoidCallback onOpen;
  final VoidCallback onRemove;
  final VoidCallback? onMakeCover;

  Widget _chip(IconData icon, String tip, VoidCallback? onTap) => Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
            child: Icon(icon, size: 14, color: Colors.white),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SizedBox(
      width: 104,
      height: 104,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onOpen,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(context.radius(10)),
                child: Image.network(
                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(color: pal.accentSoft, child: Icon(Icons.broken_image_outlined, color: pal.accent)),
                  loadingBuilder: (context, child, progress) => progress == null ? child : Container(color: pal.accentSoft),
                ),
              ),
            ),
          ),
          if (cover)
            Positioned(
              left: 5,
              bottom: 5,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                child: const Text('Cover', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
            ),
          if (canManage)
            Positioned(
              top: 4,
              right: 4,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _chip(Icons.close_rounded, 'Remove', busy ? null : onRemove),
                  if (onMakeCover != null) ...<Widget>[const SizedBox(height: 4), _chip(Icons.star_outline_rounded, 'Make cover', busy ? null : onMakeCover)],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Full screen view of the pictures of one property or unit. Pinch or scroll to zoom, swipe, use the arrows or the
/// left and right keys to go to the next one.
class PictureViewer extends StatefulWidget {
  const PictureViewer({super.key, required this.urls, this.initial = 0, this.title = ''});

  final List<String> urls;
  final int initial;
  final String title;

  @override
  State<PictureViewer> createState() => _PictureViewerState();
}

class _PictureViewerState extends State<PictureViewer> {
  late final PageController _pages = PageController(initialPage: widget.initial.clamp(0, widget.urls.isEmpty ? 0 : widget.urls.length - 1));
  late int _index = widget.initial.clamp(0, widget.urls.isEmpty ? 0 : widget.urls.length - 1);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int step) {
    final target = _index + step;
    if (target < 0 || target >= widget.urls.length) return;
    _pages.animateToPage(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.urls.length;
    final label = widget.title.trim().isEmpty ? 'Picture' : widget.title.trim();
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
          _go(1);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _go(-1);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: Text(
            total > 1 ? '$label  ${_index + 1} of $total' : label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        body: SafeArea(
          child: Stack(
            children: <Widget>[
              PageView.builder(
                controller: _pages,
                itemCount: total,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: Image.network(
                      widget.urls[i],
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, progress) => progress == null ? child : const Center(child: CircularProgressIndicator(color: Colors.white)),
                      errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
                    ),
                  ),
                ),
              ),
              if (_index > 0) Align(alignment: Alignment.centerLeft, child: _Arrow(Icons.chevron_left_rounded, 'Previous', () => _go(-1))),
              if (_index < total - 1) Align(alignment: Alignment.centerRight, child: _Arrow(Icons.chevron_right_rounded, 'Next', () => _go(1))),
            ],
          ),
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.icon, this.tip, this.onTap);

  final IconData icon;
  final String tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Material(
          color: Colors.black54,
          shape: const CircleBorder(),
          child: IconButton(tooltip: tip, icon: Icon(icon, color: Colors.white, size: 28), onPressed: onTap),
        ),
      );
}

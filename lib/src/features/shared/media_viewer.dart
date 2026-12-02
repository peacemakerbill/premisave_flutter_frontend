import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/files/file_fetch.dart' show PreviewCache;
import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/file_ref.dart';
import '../messenger/file_viewer_screen.dart';

final RegExp _imagePath = RegExp(r'\.(jpe?g|png|gif|webp|bmp|heic|heif|avif)$');

/// Whether [value] is the web address of a photo. Cloudinary addresses carry no extension on some transforms, so
/// `/image/upload/` counts too.
bool looksLikeImageUrl(String value) {
  if (!value.startsWith('http://') && !value.startsWith('https://')) return false;
  final path = value.split('?').first.toLowerCase();
  return _imagePath.hasMatch(path) || path.contains('/image/upload/');
}

/// Whether [value] is the web address of a PDF.
bool looksLikePdfUrl(String value) {
  if (!value.startsWith('http://') && !value.startsWith('https://')) return false;
  return value.split('?').first.toLowerCase().endsWith('.pdf');
}

String _fileName(String url, String fallback) {
  final parts = url.split('?').first.split('/').where((p) => p.isNotEmpty).toList();
  final last = parts.isEmpty ? '' : parts.last;
  return last.contains('.') ? last : fallback;
}

/// Opens a photo full screen, where it zooms and pans.
Future<void> openImageUrl(BuildContext context, String url, {String? title}) {
  final name = _fileName(url, '${title == null || title.trim().isEmpty ? 'Photo' : title.trim()}.jpg');
  return openFileViewer(context, FileRef(key: 'url:$url', name: name, mime: 'image/jpeg', url: url));
}

/// Opens any file by its web address: photos zoom, PDFs scroll, and other files say what they are.
Future<void> openFileUrl(BuildContext context, String url, {String? name}) {
  return openFileViewer(context, FileRef(key: 'url:$url', name: name ?? _fileName(url, 'file'), url: url));
}

/// Opens a file the server only gives to a signed in person. [load] fetches its bytes, which are then shown in the same
/// viewer as every other file: photos zoom, PDFs scroll page by page.
Future<void> openProtectedFile(
  BuildContext context, {
  required String key,
  required String name,
  String? mime,
  required Future<Uint8List> Function() load,
}) async {
  var bytes = PreviewCache.get(key);
  if (bytes == null) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      bytes = await load();
      PreviewCache.put(key, bytes);
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        showApiError(context, e);
      }
      return;
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
  }
  if (!context.mounted) return;
  await openFileViewer(context, FileRef(key: key, name: name, mime: mime, size: bytes.length));
}

/// A photo that opens full size when it is tapped.
class TapPhoto extends StatelessWidget {
  const TapPhoto(this.url, {super.key, this.width, this.height = 120, this.title, this.circle = false});

  final String url;
  final double? width;
  final double height;
  final String? title;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final broken = Container(
      width: width,
      height: height,
      color: pal.accentSoft,
      alignment: Alignment.center,
      child: Icon(Icons.broken_image_outlined, color: pal.accent),
    );
    final image = Image.network(
      url,
      width: width,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => broken,
      loadingBuilder: (context, child, progress) => progress == null ? child : Container(width: width, height: height, color: pal.accentSoft),
    );
    final shaped = circle ? ClipOval(child: image) : ClipRRect(borderRadius: BorderRadius.circular(context.radius(12)), child: image);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => openImageUrl(context, url, title: title),
        child: Stack(
          children: <Widget>[
            shaped,
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(Icons.zoom_out_map_rounded, size: 13, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'file_fetch.dart';
import 'file_kinds.dart';

/// A browser saves into its own Downloads folder and does not let a page pick subfolders.
const bool fileStoreCanChooseFolders = false;

/// What a saved file's "path" is in the browser, since there is no real one.
const String browserSavedMarker = 'browser';

Future<String?> fileStoreDownloadsRoot() async => null;

Future<String?> fileStorePickFolder() async => null;

/// Fetches the file and hands it to the browser as a download, so it saves instead of opening in a tab.
Future<String> fileStoreDownload({
  required String url,
  required String fileName,
  required String folder,
  String? mimeType,
  void Function(double progress)? onProgress,
}) async {
  final bytes = await fetchBytes(url, onProgress: onProgress);
  final blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType ?? 'application/octet-stream'));
  final objectUrl = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = objectUrl
    ..download = safeFileName(fileName);
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(objectUrl);
  return browserSavedMarker;
}

/// Hands the bytes to the browser as a download.
Future<String> fileStoreSaveBytes({
  required Uint8List bytes,
  required String fileName,
  required String folder,
  String? mimeType,
}) async {
  final blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType ?? 'application/octet-stream'));
  final objectUrl = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = objectUrl
    ..download = safeFileName(fileName);
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(objectUrl);
  return browserSavedMarker;
}

/// Asks the browser for a place to save with the name filled in, so the person picks the folder and can rename it. Browsers
/// without that window (Firefox, Safari) get the usual download instead, which goes to their Downloads folder, or asks
/// where to save when the browser is set to. Null when the person cancels.
Future<String?> fileStoreSaveAs({required Uint8List bytes, required String fileName, String? mimeType}) async {
  final name = safeFileName(fileName);
  final window = web.window as JSObject;
  if (window.has('showSaveFilePicker')) {
    try {
      final ext = extensionOf(name);
      final options = <String, Object?>{
        'suggestedName': name,
        if (ext.isNotEmpty && mimeType != null)
          'types': <Object?>[
            <String, Object?>{
              'description': ext.toUpperCase(),
              'accept': <String, Object?>{
                mimeType: <Object?>['.$ext'],
              },
            },
          ],
      }.jsify();
      final handle = await window.callMethod<JSPromise<JSObject>>('showSaveFilePicker'.toJS, options).toDart;
      final writable = await handle.callMethod<JSPromise<JSObject>>('createWritable'.toJS).toDart;
      final blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType ?? 'application/octet-stream'));
      await writable.callMethod<JSPromise<JSAny?>>('write'.toJS, blob).toDart;
      await writable.callMethod<JSPromise<JSAny?>>('close'.toJS).toDart;
      final chosen = handle.getProperty<JSAny?>('name'.toJS);
      return chosen is JSString ? chosen.toDart : name;
    } catch (e) {
      // Closing the window is the person saying no. Anything else falls back to a plain download.
      if ('$e'.contains('AbortError')) return null;
    }
  }
  return fileStoreSaveBytes(bytes: bytes, fileName: name, folder: '', mimeType: mimeType);
}

Future<bool> fileStoreExists(String path) async => false;

Future<Uint8List?> fileStoreRead(String path, {int? maxBytes}) async => null;

Future<bool> fileStoreOpen(String path) async => false;

Future<void> fileStoreDelete(String path) async {}

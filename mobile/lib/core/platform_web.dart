import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Browser side of [platform.dart] (Jhamgat Web): blob URLs stand in for file paths, downloads stand in for sharing.
Future<String> writeTemp(Uint8List bytes, String name, String mime) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  return web.URL.createObjectURL(blob);
}

Future<void> shareBytes(Uint8List bytes, String name, String mime, {String? text, String? subject}) async {
  final url = await writeTemp(bytes, name, mime);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body?.append(a);
  a.click();
  a.remove();
  Future.delayed(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
}

/// The browser has no gallery: the file is downloaded instead.
Future<bool> saveImageToGallery(Uint8List bytes, String name) async {
  await shareBytes(bytes, name, name.endsWith('.png') ? 'image/png' : 'image/jpeg');
  return true;
}

/// The browser's session ended: back to the QR code page (served by the Jhamgat Web server).
void goToWebLogin() => web.window.location.href = '/';

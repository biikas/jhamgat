import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Phone side of [platform.dart]: real files in the temp folder, the share sheet.
Future<String> writeTemp(Uint8List bytes, String name, String mime) async {
  final f = File('${(await getTemporaryDirectory()).path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  return f.path;
}

Future<void> shareBytes(Uint8List bytes, String name, String mime, {String? text, String? subject}) async {
  final path = await writeTemp(bytes, name, mime);
  await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: mime)], text: text, subject: subject));
}

/// Saves an image into the phone's Photos/Gallery (album "Jhamgat"). Asks for access first where Android needs it.
/// Returns false if the person said no.
Future<bool> saveImageToGallery(Uint8List bytes, String name) async {
  if (!await Gal.hasPermission(toAlbum: true) && !await Gal.requestPermission(toAlbum: true)) return false;
  await Gal.putImageBytes(bytes, album: 'Jhamgat', name: name.replaceAll(RegExp(r'\.[a-z]+$'), ''));
  return true;
}

void goToWebLogin() {}

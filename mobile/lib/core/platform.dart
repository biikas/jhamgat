import 'dart:io' show File;
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart' as impl;

/// One place for what differs between the phone app and Jhamgat Web (the same app in a browser).
/// On the web a "path" is a blob: URL from the photo picker or [writeTemp].
const isWeb = kIsWeb;

Future<Uint8List> readPath(String path) => XFile(path).readAsBytes();

/// Saves bytes somewhere [readPath], [localImage] and uploads can use; returns that path.
Future<String> writeTemp(Uint8List bytes, String name, {String mime = 'application/octet-stream'}) => impl.writeTemp(bytes, name, mime);

/// Phone: the share sheet. Web: downloads the file.
Future<void> shareBytes(Uint8List bytes, String name, {String mime = 'application/octet-stream', String? text, String? subject}) =>
    impl.shareBytes(bytes, name, mime, text: text, subject: subject);

/// Phone: into Photos/Gallery (album "Jhamgat"). Web: a download. False if the person refused access.
Future<bool> saveImageToGallery(Uint8List bytes, String name) => impl.saveImageToGallery(bytes, name);

/// A picked or generated image, shown from its path.
ImageProvider localImageProvider(String path) => isWeb ? NetworkImage(path) : FileImage(File(path)) as ImageProvider;

Widget localImage(String path, {double? width, double? height, BoxFit? fit, int? cacheWidth}) => isWeb
    ? Image.network(path, width: width, height: height, fit: fit, cacheWidth: cacheWidth)
    : Image.file(File(path), width: width, height: height, fit: fit, cacheWidth: cacheWidth);

Future<int> pathLength(String path) => XFile(path).length();

/// Jhamgat Web: the session lives in a cookie; when it ends, go back to the QR page.
void goToWebLogin() => impl.goToWebLogin();

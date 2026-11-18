import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/platform.dart' as platform;
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Picks an image (camera or gallery), then crop/rotate. Camera permission is requested only here,
/// when the person chooses to take a photo; denial offers the gallery instead.
Future<String?> pickAndCropImage(BuildContext context, {required bool camera, String title = 'Crop receipt', bool square = false}) async {
  if (camera && !platform.isWeb) {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (!context.mounted) return null;
      final openSettings = await confirmDialog(
        context,
        title: 'Camera access is off',
        body: 'You can choose a photo from your gallery instead, or allow the camera in Settings.',
        confirm: 'Open Settings',
        cancel: 'Use gallery',
      );
      if (openSettings) {
        await openAppSettings();
        return null;
      }
      if (!context.mounted) return null;
      return pickAndCropImage(context, camera: false, title: title, square: square);
    }
  }
  final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 2400, imageQuality: 85);
  if (x == null) return null;
  // Jhamgat Web: the browser's file picker; no crop step (the cropper is a phone screen).
  if (platform.isWeb) return x.path;
  final cropped = await ImageCropper().cropImage(
    sourcePath: x.path,
    compressQuality: 85,
    aspectRatio: square ? const CropAspectRatio(ratioX: 1, ratioY: 1) : null,
    maxWidth: square ? 800 : null,
    maxHeight: square ? 800 : null,
    uiSettings: [
      AndroidUiSettings(
        toolbarTitle: title,
        toolbarColor: C.accent,
        toolbarWidgetColor: Colors.white,
        activeControlsWidgetColor: C.accent,
        lockAspectRatio: square,
        cropStyle: square ? CropStyle.circle : CropStyle.rectangle,
      ),
    ],
  );
  return cropped?.path ?? x.path;
}

/// Lets the person black out parts of an image (card numbers, other people's details) before upload.
class RedactScreen extends StatefulWidget {
  const RedactScreen({super.key, required this.path});
  final String path;

  @override
  State<RedactScreen> createState() => _RedactScreenState();
}

class _RedactScreenState extends State<RedactScreen> {
  ui.Image? image;
  final rects = <Rect>[]; // in image coordinates
  Offset? dragStart;
  Rect? current;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await platform.readPath(widget.path);
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    setState(() => image = frame.image);
  }

  Future<void> _save() async {
    if (rects.isEmpty) {
      Navigator.pop(context, widget.path);
      return;
    }
    setState(() => saving = true);
    final img = image!;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.drawImage(img, Offset.zero, Paint());
    final black = Paint()..color = Colors.black;
    for (final r in rects) {
      canvas.drawRect(r, black);
    }
    final out = await rec.endRecording().toImage(img.width, img.height);
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    final path = await platform.writeTemp(png!.buffer.asUint8List(), 'redacted_${DateTime.now().millisecondsSinceEpoch}.png', mime: 'image/png');
    if (mounted) Navigator.pop(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final img = image;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hide details'),
        actions: [
          if (rects.isNotEmpty) IconButton(tooltip: 'Undo last box', icon: const Icon(Icons.undo), onPressed: () => setState(() => rects.removeLast())),
        ],
      ),
      body: img == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Note(text: 'Drag over anything you want hidden, like card numbers or other people\'s details. The boxes are burned into the uploaded image.'),
              ),
              Expanded(
                child: LayoutBuilder(builder: (c, box) {
                  final scale = [box.maxWidth / img.width, box.maxHeight / img.height].reduce((a, b) => a < b ? a : b);
                  final w = img.width * scale, h = img.height * scale;
                  Rect toImg(Rect r) => Rect.fromLTRB(r.left / scale, r.top / scale, r.right / scale, r.bottom / scale);
                  return Center(
                    child: SizedBox(
                      width: w,
                      height: h,
                      child: GestureDetector(
                        onPanStart: (d) => setState(() => dragStart = d.localPosition),
                        onPanUpdate: (d) => setState(() => current = Rect.fromPoints(dragStart!, d.localPosition)),
                        onPanEnd: (_) => setState(() {
                          if (current != null && current!.width > 4 && current!.height > 4) rects.add(toImg(current!));
                          current = null;
                        }),
                        child: CustomPaint(painter: _RedactPainter(img, rects, current, scale)),
                      ),
                    ),
                  );
                }),
              ),
            ]),
      bottomNavigationBar: Footer(children: [Btn(rects.isEmpty ? 'Continue without hiding' : 'Use this image', busy: saving, onPressed: img == null ? null : _save)]),
    );
  }
}

class _RedactPainter extends CustomPainter {
  _RedactPainter(this.image, this.rects, this.current, this.scale);
  final ui.Image image;
  final List<Rect> rects;
  final Rect? current;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    canvas.drawImage(image, Offset.zero, Paint());
    final black = Paint()..color = Colors.black;
    for (final r in rects) {
      canvas.drawRect(r, black);
    }
    canvas.restore();
    if (current != null) canvas.drawRect(current!, Paint()..color = Colors.black54);
  }

  @override
  bool shouldRepaint(covariant _RedactPainter old) => true;
}

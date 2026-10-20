import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Opens a photo full screen, like WhatsApp: black background, pinch or double-tap to zoom, tap to hide the top bar.
Future<void> openPhoto(BuildContext context, String url, {Map<String, String>? headers, String? title, String? subtitle}) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, _, _) => PhotoViewer(url: url, headers: headers, title: title, subtitle: subtitle),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.url, this.headers, this.title, this.subtitle});
  final String url;
  final Map<String, String>? headers;
  final String? title;
  final String? subtitle;

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> with SingleTickerProviderStateMixin {
  final zoom = TransformationController();
  late final AnimationController anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Animation<Matrix4>? zoomAnim;
  TapDownDetails? lastTap;
  bool chrome = true;

  bool get zoomed => zoom.value.getMaxScaleOnAxis() > 1.01;

  @override
  void initState() {
    super.initState();
    anim.addListener(() {
      if (zoomAnim != null) zoom.value = zoomAnim!.value;
    });
  }

  @override
  void dispose() {
    anim.dispose();
    zoom.dispose();
    super.dispose();
  }

  void _doubleTap() {
    final end = zoomed
        ? Matrix4.identity()
        : (() {
            final p = lastTap?.localPosition ?? Offset.zero;
            const s = 2.5;
            return Matrix4.identity()
              ..translateByDouble(-p.dx * (s - 1), -p.dy * (s - 1), 0, 1)
              ..scaleByDouble(s, s, 1, 1);
          })();
    zoomAnim = Matrix4Tween(begin: zoom.value, end: end).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut));
    anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.network(
      widget.url,
      headers: widget.headers,
      fit: BoxFit.contain,
      loadingBuilder: (c, child, p) => p == null
          ? child
          : Center(
              child: CircularProgressIndicator(
                color: Colors.white,
                value: p.expectedTotalBytes == null ? null : p.cumulativeBytesLoaded / p.expectedTotalBytes!,
              ),
            ),
      errorBuilder: (c, e, s) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48),
            const SizedBox(height: 8),
            Text('Photo unavailable', style: T.body.copyWith(color: Colors.white70)),
          ],
        ),
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => chrome = !chrome),
                onDoubleTapDown: (d) => lastTap = d,
                onDoubleTap: _doubleTap,
                child: InteractiveViewer(
                  transformationController: zoom,
                  minScale: 1,
                  maxScale: 6,
                  onInteractionEnd: (_) => setState(() {}),
                  child: SizedBox.expand(child: Center(child: image)),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedOpacity(
                opacity: chrome ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xAA000000), Color(0x00000000)]),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 16, 16),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (widget.title != null)
                                  Text(
                                    widget.title!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.t2.copyWith(color: Colors.white),
                                  ),
                                if (widget.subtitle != null)
                                  Text(
                                    widget.subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.cap.copyWith(color: Colors.white70),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

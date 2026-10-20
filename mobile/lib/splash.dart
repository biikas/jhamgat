import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Brand tokens for the launch experience (see brand/README.md).
class Brand {
  static const teal = Color(0xFF08685D);
  static const cream = Color(0xFFFCF7EF);
  static const mint = Color(0xFF8BEAC4);
  static const arc = Color(0xFF1C7B73);

  /// Same height as the native splash icon (android res drawable/splash_icon.xml, splash_symbol.xml),
  /// so the hand-off from the system splash to Flutter is pixel-identical.
  static const symbolHeight = 140.0;
  static const symbolAspect = 818.97 / 1000.0;

  static const _window = MethodChannel('jhamgat/window');

  /// Loads the symbol before runApp so it is already decoded on Flutter's first frame (no blank frame).
  static Future<ui.Image> loadSymbol() async {
    final data = await rootBundle.load('assets/brand/symbol.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static const splashSystemUi = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: teal,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static const appSystemUi = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.white,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  /// Called once the splash is gone: app status bar style and the light window background behind Flutter.
  static Future<void> enterApp() async {
    SystemChrome.setSystemUIOverlayStyle(appSystemUi);
    try {
      await _window.invokeMethod('setBackgroundColor', 0xFFF4F6FB);
    } on MissingPluginException {
      // Non-Android platforms: nothing to do.
    }
  }
}

/// Flutter half of the launch screen (first screen of the approved mockup).
///
/// Frame one matches the native splash exactly (teal + symbol centred at the same size). The wordmark,
/// tagline and background arcs then fade in below while the app initialises. As soon as [ready] is true
/// the overlay fades out over the app; there is no minimum display time.
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.symbol, required this.ready, required this.onFinished});

  final ui.Image symbol;
  final bool ready;
  final VoidCallback onFinished;

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 240))..forward();

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const h = Brand.symbolHeight;
    final text = CurvedAnimation(parent: _intro, curve: Curves.easeOut);
    return IgnorePointer(
      ignoring: widget.ready,
      child: AnimatedOpacity(
        opacity: widget.ready ? 0 : 1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        onEnd: () {
          if (widget.ready) widget.onFinished();
        },
        child: Semantics(
          label: 'Jhamgat. Split Bills and Plan. Loading',
          container: true,
          child: ColoredBox(
            color: Brand.teal,
            child: LayoutBuilder(builder: (context, box) {
              final cx = box.maxWidth / 2;
              final cy = box.maxHeight / 2;
              return Stack(children: [
                Positioned.fill(
                  child: FadeTransition(opacity: text, child: const CustomPaint(painter: _ArcsPainter())),
                ),
                // Exactly where Android draws its splash icon: centred in the window, 140dp high.
                Positioned(
                  left: cx - h * Brand.symbolAspect / 2,
                  top: cy - h / 2,
                  width: h * Brand.symbolAspect,
                  height: h,
                  child: RawImage(image: widget.symbol, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: cy + h / 2 + 0.11 * h,
                  child: FadeTransition(
                    opacity: text,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(text),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          width: 1.58 * h,
                          child: const FittedBox(
                            child: Text('Jhamgat',
                                style: TextStyle(fontFamily: 'JhamgatWordmark', fontSize: 100, height: 1.15, color: Brand.cream)),
                          ),
                        ),
                        SizedBox(height: 0.03 * h),
                        SizedBox(
                          width: 1.07 * h,
                          child: const FittedBox(
                            child: Text('Split Bills & Plan',
                                style: TextStyle(fontFamily: 'JhamgatTagline', fontSize: 40, height: 1.2, color: Brand.mint)),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// The two soft arcs at the bottom of the approved splash.
class _ArcsPainter extends CustomPainter {
  const _ArcsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.16
      ..color = Brand.arc.withValues(alpha: 0.55);
    canvas.drawArc(Rect.fromCircle(center: Offset(w * 0.30, h + w * 0.20), radius: w * 0.62), math.pi, math.pi, false, paint);
    canvas.drawArc(Rect.fromCircle(center: Offset(w * 1.02, h + w * 0.28), radius: w * 0.58), math.pi, math.pi, false, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

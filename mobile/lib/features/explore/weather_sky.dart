import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The Explore header's painting with the weather outside on top of it, like a live weather wallpaper:
/// rain falls when it rains where you are, snow drifts, clouds and fog slide past, lightning flickers, the sun
/// glares, stars twinkle on a clear night. Without a weather report it's the painting toned for the time of day.
///
/// condition: CLEAR, PARTLY, CLOUDY, FOG, RAIN, SNOW, THUNDER (from the server's /api/explore/weather).
class WeatherSky extends StatefulWidget {
  const WeatherSky({super.key, required this.image, this.condition, this.day, required this.phase});
  final Widget image;
  final String? condition;
  final bool? day;
  /// 0 morning, 1 day, 2 evening, 3 night: used when there's no weather.
  final int phase;

  /// Whether the words on top should be light (dark sky) or dark (bright sky).
  static bool darkSky(String? condition, bool? day, int phase) {
    if (condition == null) return phase == 3;
    if (day == false) return true;
    return condition == 'RAIN' || condition == 'THUNDER';
  }

  @override
  State<WeatherSky> createState() => _WeatherSkyState();
}

class _WeatherSkyState extends State<WeatherSky> with SingleTickerProviderStateMixin {
  late final AnimationController clock = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations;
    if (still || widget.condition == null) {
      clock.stop();
    } else if (!clock.isAnimating) {
      clock.repeat();
    }
  }

  @override
  void didUpdateWidget(WeatherSky old) {
    super.didUpdateWidget(old);
    if (widget.condition != null && !clock.isAnimating && !MediaQuery.of(context).disableAnimations) clock.repeat();
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.condition;
    return Stack(fit: StackFit.expand, children: [
      _tone(c, widget.day, widget.phase, widget.image),
      if (c != null)
        RepaintBoundary(
          child: CustomPaint(painter: _WeatherPainter(c, widget.day ?? true, clock)),
        ),
    ]);
  }

  /// The painting's mood: the weather when we know it, otherwise the time of day.
  static Widget _tone(String? c, bool? day, int phase, Widget img) {
    ColorFilter? f;
    final night = day == false;
    switch (c) {
      case null:
        f = switch (phase) {
          0 => const ColorFilter.mode(Color(0x26FFC48A), BlendMode.softLight),
          1 => _matrix(1.05, 1.06, 1.12, 6, 8, 16, sat: 1),
          2 => null,
          _ => const ColorFilter.mode(Color(0xFF5566A8), BlendMode.multiply),
        };
      case 'CLEAR':
        f = night ? const ColorFilter.mode(Color(0xFF5566A8), BlendMode.multiply) : _matrix(1.06, 1.07, 1.1, 8, 8, 12, sat: 1.1);
      case 'PARTLY':
        f = night ? const ColorFilter.mode(Color(0xFF5A6599), BlendMode.multiply) : _matrix(1.02, 1.03, 1.06, 4, 5, 10, sat: 0.9);
      case 'CLOUDY':
        f = night ? const ColorFilter.mode(Color(0xFF545B78), BlendMode.multiply) : _matrix(0.98, 1.0, 1.04, 6, 6, 10, sat: 0.55);
      case 'FOG':
        f = _matrix(0.85, 0.86, 0.88, night ? 10 : 40, night ? 11 : 42, night ? 14 : 46, sat: 0.35);
      case 'SNOW':
        f = night ? const ColorFilter.mode(Color(0xFF6C7BB0), BlendMode.multiply) : _matrix(1.02, 1.06, 1.14, 18, 22, 30, sat: 0.5);
      case 'RAIN':
        f = night ? const ColorFilter.mode(Color(0xFF3E4766), BlendMode.multiply) : const ColorFilter.mode(Color(0xFFA9B1C2), BlendMode.multiply);
      case 'THUNDER':
        f = const ColorFilter.mode(Color(0xFF3A3F5C), BlendMode.multiply);
    }
    return f == null ? img : ColorFiltered(colorFilter: f, child: img);
  }

  /// Per-channel gain and lift with a saturation control (1 = as is, 0 = grey).
  static ColorFilter _matrix(double r, double g, double b, double lr, double lg, double lb, {double sat = 1}) {
    const wr = 0.2126, wg = 0.7152, wb = 0.0722;
    final s = sat, i = 1 - s;
    return ColorFilter.matrix([
      r * (i * wr + s), r * (i * wg), r * (i * wb), 0, lr, //
      g * (i * wr), g * (i * wg + s), g * (i * wb), 0, lg,
      b * (i * wr), b * (i * wg), b * (i * wb + s), 0, lb,
      0, 0, 0, 1, 0,
    ]);
  }
}

class _WeatherPainter extends CustomPainter {
  _WeatherPainter(this.condition, this.day, this.clock) : super(repaint: clock);
  final String condition;
  final bool day;
  final AnimationController clock;

  // Fixed per-run randomness so drops and stars don't jump between frames.
  static final _rnd = math.Random(11);
  static final _drops = List.generate(90, (_) => (_rnd.nextDouble(), _rnd.nextDouble(), 0.6 + _rnd.nextDouble() * 0.8));
  static final _flakes = List.generate(60, (_) => (_rnd.nextDouble(), _rnd.nextDouble(), 1.2 + _rnd.nextDouble() * 2.2, _rnd.nextDouble()));
  static final _stars = List.generate(34, (_) => (_rnd.nextDouble(), _rnd.nextDouble() * 0.5, 0.4 + _rnd.nextDouble() * 1.1, _rnd.nextDouble()));

  /// Seconds since the loop began (the controller runs a 60 s loop).
  double get t => clock.value * 60;

  @override
  void paint(Canvas canvas, Size s) {
    switch (condition) {
      case 'CLEAR':
        day ? _sun(canvas, s) : _starsLayer(canvas, s);
      case 'PARTLY':
        if (!day) _starsLayer(canvas, s, dim: 0.6);
        _clouds(canvas, s, count: 3, alpha: day ? 0.55 : 0.28);
      case 'CLOUDY':
        _clouds(canvas, s, count: 6, alpha: day ? 0.6 : 0.3);
      case 'FOG':
        _fog(canvas, s);
      case 'SNOW':
        _clouds(canvas, s, count: 4, alpha: day ? 0.45 : 0.22);
        _snow(canvas, s);
      case 'RAIN':
        _clouds(canvas, s, count: 5, alpha: day ? 0.35 : 0.2, dark: true);
        _rain(canvas, s, heavy: false);
      case 'THUNDER':
        _clouds(canvas, s, count: 6, alpha: 0.3, dark: true);
        _rain(canvas, s, heavy: true);
        _lightning(canvas, s);
    }
  }

  void _sun(Canvas canvas, Size s) {
    final c = Offset(s.width * 0.82, s.height * 0.16);
    final pulse = 0.85 + 0.15 * math.sin(t * 0.8);
    canvas.drawCircle(c, s.width * 0.5, Paint()
      ..shader = RadialGradient(colors: [const Color(0xFFFFF3D1).withValues(alpha: 0.55 * pulse), const Color(0x00FFF3D1)])
          .createShader(Rect.fromCircle(center: c, radius: s.width * 0.5)));
    // Slow light rays.
    final ray = Paint()..color = const Color(0xFFFFF7E0).withValues(alpha: 0.1);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * 0.02);
    for (var i = 0; i < 8; i++) {
      canvas.rotate(math.pi / 4);
      canvas.drawPath(Path()
        ..moveTo(0, 0)
        ..lineTo(s.width * 0.9, -10)
        ..lineTo(s.width * 0.9, 10)
        ..close(), ray);
    }
    canvas.restore();
  }

  void _starsLayer(Canvas canvas, Size s, {double dim = 1}) {
    for (final (x, y, r, ph) in _stars) {
      final tw = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(t * (1.2 + ph * 2) + ph * 20));
      canvas.drawCircle(Offset(x * s.width, y * s.height), r, Paint()..color = Colors.white.withValues(alpha: 0.85 * tw * dim));
    }
  }

  void _clouds(Canvas canvas, Size s, {required int count, required double alpha, bool dark = false}) {
    final base = dark ? const Color(0xFF4A5068) : Colors.white;
    for (var i = 0; i < count; i++) {
      final speed = 4.0 + i * 1.7; // px per second
      final w = s.width * (0.45 + (i % 3) * 0.15);
      final x = ((i * 0.37 * s.width + t * speed) % (s.width + w)) - w;
      final y = s.height * (0.06 + (i % 4) * 0.09);
      final p = Paint()
        ..color = base.withValues(alpha: alpha * (0.6 + 0.4 * ((i % 2) == 0 ? 1 : 0.7)))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
      // A cloud: three soft lobes.
      canvas.drawOval(Rect.fromLTWH(x, y + w * 0.08, w, w * 0.22), p);
      canvas.drawOval(Rect.fromLTWH(x + w * 0.18, y, w * 0.4, w * 0.24), p);
      canvas.drawOval(Rect.fromLTWH(x + w * 0.45, y + w * 0.03, w * 0.35, w * 0.2), p);
    }
  }

  void _fog(Canvas canvas, Size s) {
    for (var i = 0; i < 5; i++) {
      final y = s.height * (0.35 + i * 0.13);
      final drift = math.sin(t * 0.15 + i) * 30 + t * (3 + i);
      final x = (drift % (s.width * 1.6)) - s.width * 0.8;
      canvas.drawRect(
        Rect.fromLTWH(x, y, s.width * 1.6, s.height * 0.16),
        Paint()
          ..color = Colors.white.withValues(alpha: day ? 0.32 : 0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
      );
    }
  }

  void _rain(Canvas canvas, Size s, {required bool heavy}) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: heavy ? 0.5 : 0.38)
      ..strokeWidth = heavy ? 1.4 : 1.1
      ..strokeCap = StrokeCap.round;
    final n = heavy ? _drops.length : (_drops.length * 0.6).round();
    final len = heavy ? 22.0 : 16.0;
    for (var i = 0; i < n; i++) {
      final (x0, y0, v) = _drops[i];
      final fall = (y0 * s.height + t * 520 * v) % (s.height + len);
      final x = (x0 * (s.width + 60) - fall * 0.18) % (s.width + 60) - 30;
      canvas.drawLine(Offset(x, fall - len), Offset(x - len * 0.18, fall), p);
    }
  }

  void _snow(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.9);
    for (final (x0, y0, r, ph) in _flakes) {
      final fall = (y0 * s.height + t * (14 + r * 9)) % (s.height + 6);
      final x = (x0 * s.width + math.sin(t * 0.9 + ph * 6) * 10) % s.width;
      canvas.drawCircle(Offset(x, fall - 3), r, p);
    }
  }

  void _lightning(Canvas canvas, Size s) {
    // A flash about every 7 s: two quick flickers.
    final k = t % 7;
    final a = k < 0.08 ? 0.55 : k > 0.18 && k < 0.24 ? 0.35 : 0.0;
    if (a > 0) canvas.drawRect(Offset.zero & s, Paint()..color = Colors.white.withValues(alpha: a));
  }

  @override
  bool shouldRepaint(_WeatherPainter old) => old.condition != condition || old.day != day;
}

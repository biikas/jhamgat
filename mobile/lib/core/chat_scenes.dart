import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Moving chat backgrounds: each scene is painted in code (no images), animated slowly so it never fights the
/// messages. With "reduce motion" on, the scene is drawn once, still.
class LiveScene extends StatefulWidget {
  const LiveScene({super.key, required this.scene, this.speed = 1});
  final String scene;

  /// The picker's tiny previews run a little faster so the movement reads.
  final double speed;

  @override
  State<LiveScene> createState() => _LiveSceneState();
}

class _LiveSceneState extends State<LiveScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _t = ValueNotifier<double>(8);

  /// The scene is painted into a small picture about 15 times a second, and the screen just shows that picture.
  /// Painting the whole GPU scene on every frame made scrolling a chat slow on ordinary phones.
  final _frame = ValueNotifier<ui.Image?>(null);
  Size _size = Size.zero;
  double _ratio = 1;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) {
      if (_frame.value != null && (d - _last).inMilliseconds < 66) return;
      _last = d;
      _t.value = 8 + d.inMicroseconds / 1e6 * widget.speed;
      _render();
    });
    if (_program == null) {
      _loadProgram().then((_) {
        if (mounted) _render();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context);
    final still = MediaQuery.of(context).disableAnimations;
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
    if (still) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _render();
      });
    }
  }

  void _render() {
    if (_size.isEmpty) return;
    // Half the screen's sharpness is plenty for soft, slowly moving scenery (and a quarter of the work).
    final scale = (_ratio * 0.5).clamp(0.75, 1.5);
    final w = (_size.width * scale).ceil(), h = (_size.height * scale).ceil();
    if (w <= 0 || h <= 0) return;
    final px = Size(w.toDouble(), h.toDouble());
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final prog = _program;
    final kind = _sceneKinds.indexOf(widget.scene);
    if (prog != null && kind >= 0) {
      final sh = prog.fragmentShader()
        ..setFloat(0, px.width)
        ..setFloat(1, px.height)
        ..setFloat(2, _t.value)
        ..setFloat(3, kind.toDouble());
      c.drawRect(Offset.zero & px, Paint()..shader = sh);
      sh.dispose();
    } else {
      c.scale(scale);
      _ScenePainter(widget.scene, _t).paint(c, _size);
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(w, h);
    pic.dispose();
    final old = _frame.value;
    _frame.value = img;
    old?.dispose();
  }

  @override
  void didUpdateWidget(covariant LiveScene old) {
    super.didUpdateWidget(old);
    if (old.scene != widget.scene) _render();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    _frame.value?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      var size = box.biggest;
      // When the keyboard opens the chat gets shorter: keep the scene's full height (cropped at the bottom) so it
      // isn't redrawn on every frame of the keyboard sliding up.
      if (size.width == _size.width && size.height < _size.height) size = _size;
      if (size != _size && size.isFinite) {
        _size = size;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _render();
        });
      }
      return ClipRect(child: RepaintBoundary(child: CustomPaint(painter: _FramePainter(_frame, _size), size: Size.infinite)));
    });
  }
}

/// Shows the latest painted frame of a scene, stretched to fill.
class _FramePainter extends CustomPainter {
  _FramePainter(this.frame, this.area) : super(repaint: frame);
  final ValueNotifier<ui.Image?> frame;
  final Size area;

  @override
  void paint(Canvas canvas, Size size) {
    final img = frame.value;
    if (img == null || size.isEmpty) return;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Offset.zero & (area.isEmpty ? size : area),
        Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_FramePainter o) => o.frame != frame || o.area != area;
}

const _sceneKinds = ['himal', 'diyo', 'stars', 'aurora', 'monsoon', 'gurans', 'holi', 'snow', 'lake', 'flags', 'kites', 'fireflies'];
ui.FragmentProgram? _program;
Future<void>? _programLoading;

Future<void> _loadProgram() => _programLoading ??= () async {
      try {
        _program = await ui.FragmentProgram.fromAsset('shaders/scene.frag');
      } catch (e) {
        debugPrint('Scene shader failed: $e');
      }
    }();

/// A repeatable "random" number in [0, 1) for particle i, channel k.
double _r(int i, int k) {
  final x = math.sin(i * 12.9898 + k * 78.233) * 43758.5453;
  return x - x.floorToDouble();
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.t) : super(repaint: t);
  final String scene;
  final ValueNotifier<double> t;

  @override
  void paint(Canvas c, Size s) {
    if (s.isEmpty) return;
    final time = t.value;
    switch (scene) {
      case 'himal':
        _himal(c, s, time);
      case 'diyo':
        _diyo(c, s, time);
      case 'stars':
        _stars(c, s, time);
      case 'aurora':
        _aurora(c, s, time);
      case 'monsoon':
        _monsoon(c, s, time);
      case 'gurans':
        _gurans(c, s, time);
      case 'holi':
        _holi(c, s, time);
      case 'snow':
        _snow(c, s, time);
      case 'lake':
        _lake(c, s, time);
      case 'flags':
        _flags(c, s, time);
      case 'kites':
        _kites(c, s, time);
      case 'fireflies':
        _fireflies(c, s, time);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene;

  // ---------- helpers ----------

  void _sky(Canvas c, Size s, List<Color> colors, [List<double>? stops]) {
    c.drawRect(
      Offset.zero & s,
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, s.height), colors, stops),
    );
  }

  void _glow(Canvas c, Offset o, double r, Color color) {
    c.drawCircle(o, r, Paint()..shader = ui.Gradient.radial(o, r, [color, color.withValues(alpha: 0)]));
  }

  /// A soft cloud: a few overlapping blurred ovals.
  void _cloud(Canvas c, Offset o, double w, Color color) {
    final p = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.08);
    c.drawOval(Rect.fromCenter(center: o, width: w, height: w * 0.32), p);
    c.drawOval(Rect.fromCenter(center: o + Offset(-w * 0.18, -w * 0.1), width: w * 0.5, height: w * 0.3), p);
    c.drawOval(Rect.fromCenter(center: o + Offset(w * 0.14, -w * 0.13), width: w * 0.45, height: w * 0.32), p);
  }

  /// A mountain ridge across the width: layered waves give natural peaks and saddles; snow clings above a
  /// wavy snowline, following the slopes.
  void _ridge(Canvas c, Size s, double base, double height, int seed, Color color, {Color? snow}) {
    final a1 = 2.2 + _r(seed, 1) * 1.6, a2 = 5.5 + _r(seed, 2) * 3, a3 = 13 + _r(seed, 3) * 6;
    final p1 = _r(seed, 4) * 6, p2 = _r(seed, 5) * 6, p3 = _r(seed, 6) * 6;
    double f(double u) {
      final v = 0.55 * math.sin(u * a1 + p1) + 0.3 * math.sin(u * a2 + p2) + 0.12 * math.sin(u * a3 + p3);
      // Sharpen the tops a little, soften the valleys.
      final n = ((v + 0.97) / 1.94).clamp(0.0, 1.0);
      return math.pow(n, 1.6).toDouble();
    }

    const steps = 64;
    final path = Path()..moveTo(0, s.height);
    for (var i = 0; i <= steps; i++) {
      final u = i / steps;
      path.lineTo(s.width * u, base - height * (0.25 + 0.75 * f(u)));
    }
    path
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(path, Paint()..color = color);
    if (snow != null) {
      c.save();
      c.clipPath(path);
      final line = Path()..moveTo(0, 0);
      for (var i = 0; i <= steps; i++) {
        final u = i / steps;
        line.lineTo(s.width * u, base - height * (0.7 + 0.06 * math.sin(u * 37 + seed)));
      }
      line
        ..lineTo(s.width, 0)
        ..close();
      c.drawPath(line, Paint()..color = snow);
      c.restore();
    }
  }

  // ---------- scenes ----------

  void _himal(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFFAFC0EE), Color(0xFFF3C7C6), Color(0xFFFBE4CF)], const [0, 0.55, 1]);
    final sun = Offset(s.width * 0.7, s.height * 0.5);
    final pulse = 1 + math.sin(t * 0.6) * 0.04;
    _glow(c, sun, s.width * 0.42 * pulse, const Color(0x55FFE9C7));
    c.drawCircle(sun, s.width * 0.075, Paint()..color = const Color(0xFFFFF4DE));
    for (var i = 0; i < 4; i++) {
      final speed = 6 + _r(i, 1) * 8;
      final x = ((t * speed + _r(i, 2) * s.width * 1.6) % (s.width * 1.6)) - s.width * 0.3;
      _cloud(c, Offset(x, s.height * (0.12 + _r(i, 3) * 0.3)), s.width * (0.3 + _r(i, 4) * 0.2), const Color(0x8CFFFFFF));
    }
    // A few birds crossing.
    final bird = Paint()
      ..color = const Color(0x664A4A6A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final x = ((t * 14 + i * 26) % (s.width + 120)) - 60;
      final y = s.height * 0.3 + i * 10 + math.sin(t * 2 + i) * 4;
      final f = math.sin(t * 6 + i) * 3;
      c.drawPath(Path()
        ..moveTo(x - 6, y - f)
        ..quadraticBezierTo(x - 3, y - 3, x, y)
        ..quadraticBezierTo(x + 3, y - 3, x + 6, y - f), bird);
    }
    _ridge(c, s, s.height * 0.78, s.height * 0.3, 3, const Color(0xFFB4ACDA), snow: const Color(0xFFF6F3FF));
    _ridge(c, s, s.height * 0.88, s.height * 0.22, 11, const Color(0xFF9A90C8));
    _ridge(c, s, s.height * 0.98, s.height * 0.14, 23, const Color(0xFF7E76B2));
  }

  void _diyo(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFF170D2B), Color(0xFF34113D), Color(0xFF4A1828)], const [0, 0.6, 1]);
    const warm = [Color(0xFFFFB547), Color(0xFFFF7A59), Color(0xFFFFD27F)];
    for (var i = 0; i < 42; i++) {
      final speed = 8 + _r(i, 1) * 18;
      final y = s.height + 30 - ((t * speed + _r(i, 2) * (s.height + 60)) % (s.height + 60));
      final x = _r(i, 3) * s.width + math.sin(t * 0.5 + i) * 12;
      final rad = 3 + _r(i, 4) * 14;
      final a = (0.08 + _r(i, 5) * 0.22) * (0.7 + 0.3 * math.sin(t * (1 + _r(i, 6) * 2) + i));
      c.drawCircle(
        Offset(x, y),
        rad,
        Paint()
          ..color = warm[i % 3].withValues(alpha: a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, rad * 0.7),
      );
    }
    // A row of diyos along the bottom.
    final n = (s.width / 64).floor().clamp(3, 9);
    for (var i = 0; i < n; i++) {
      final x = s.width * (i + 0.5) / n;
      final y = s.height - 18;
      final flick = 1 + math.sin(t * 9 + i * 1.7) * 0.12 + math.sin(t * 13 + i) * 0.06;
      _glow(c, Offset(x, y - 14), 34 * flick, const Color(0x66FFB547));
      final bowl = Path()
        ..moveTo(x - 14, y - 6)
        ..quadraticBezierTo(x, y + 10, x + 14, y - 6)
        ..close();
      c.drawPath(bowl, Paint()..color = const Color(0xFFB4532A));
      c.drawLine(Offset(x - 14, y - 6), Offset(x + 14, y - 6), Paint()
        ..color = const Color(0xFFE0874B)
        ..strokeWidth = 2);
      final h = 13 * flick;
      final flame = Path()
        ..moveTo(x, y - 8 - h)
        ..quadraticBezierTo(x + 5, y - 10, x, y - 6)
        ..quadraticBezierTo(x - 5, y - 10, x, y - 8 - h);
      c.drawPath(flame, Paint()..color = const Color(0xFFFFD27F));
      c.drawCircle(Offset(x, y - 9), 2.2, Paint()..color = const Color(0xFFFFF6DA));
    }
  }

  void _stars(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFF060A18), Color(0xFF111938), Color(0xFF24204A)], const [0, 0.6, 1]);
    // The milky way: a faint diagonal band.
    c.save();
    c.translate(s.width / 2, s.height * 0.4);
    c.rotate(-0.5);
    c.drawOval(
      Rect.fromCenter(center: Offset.zero, width: s.width * 2, height: s.width * 0.35),
      Paint()
        ..color = const Color(0x12C9D4FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40),
    );
    c.restore();
    for (var i = 0; i < 140; i++) {
      final o = Offset(_r(i, 1) * s.width, _r(i, 2) * s.height);
      final tw = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * (0.6 + _r(i, 3) * 2.4) + i * 3.1));
      final rad = 0.5 + _r(i, 4) * (i % 17 == 0 ? 2.2 : 1.2);
      c.drawCircle(o, rad, Paint()..color = Colors.white.withValues(alpha: tw * (0.5 + _r(i, 5) * 0.5)));
      if (i % 17 == 0) _glow(c, o, rad * 6, Colors.white.withValues(alpha: 0.12 * tw));
    }
    // A shooting star every few seconds.
    const every = 6.0;
    final k = (t / every).floor();
    final p = (t % every) / 1.1;
    if (p < 1) {
      final start = Offset(s.width * (0.2 + _r(k, 1) * 0.7), s.height * (0.05 + _r(k, 2) * 0.35));
      final dir = const Offset(-1, 0.55);
      final head = start + dir * (s.width * 0.55 * p);
      final tail = head - dir * (s.width * 0.18);
      c.drawLine(
        tail,
        head,
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(tail, head, [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.9 * (1 - p))]),
      );
    }
  }

  void _aurora(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFF03111A), Color(0xFF0A2133), Color(0xFF151A3A)], const [0, 0.5, 1]);
    for (var i = 0; i < 50; i++) {
      c.drawCircle(Offset(_r(i, 7) * s.width, _r(i, 8) * s.height * 0.7), 0.6 + _r(i, 9),
          Paint()..color = Colors.white.withValues(alpha: 0.3 + 0.4 * (0.5 + 0.5 * math.sin(t + i))));
    }
    const colors = [Color(0xFF3DF5B0), Color(0xFF39C6F5), Color(0xFF9B6BFF)];
    for (var k = 0; k < 3; k++) {
      final base = s.height * (0.22 + k * 0.12);
      final path = Path();
      const steps = 40;
      for (var j = 0; j <= steps; j++) {
        final x = s.width * j / steps;
        final y = base +
            math.sin(x / s.width * math.pi * (1.6 + k * 0.4) + t * (0.35 + k * 0.12) + k) * s.height * 0.06 +
            math.sin(x / s.width * math.pi * 4 + t * 0.7 + k * 2) * s.height * 0.015;
        j == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      final band = Path.from(path)
        ..lineTo(s.width, base + s.height * 0.28)
        ..lineTo(0, base + s.height * 0.28)
        ..close();
      c.drawPath(
        band,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, base - s.height * 0.05), Offset(0, base + s.height * 0.26),
              [colors[k].withValues(alpha: 0.42), colors[k].withValues(alpha: 0)])
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = colors[k].withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
  }

  void _monsoon(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFF5B6E86), Color(0xFF8B9DB2), Color(0xFFB4C1CE)], const [0, 0.55, 1]);
    // Far, blurred city lights behind the glass.
    for (var i = 0; i < 18; i++) {
      final o = Offset(_r(i, 11) * s.width, s.height * (0.55 + _r(i, 12) * 0.4));
      c.drawCircle(o, 10 + _r(i, 13) * 18, Paint()
        ..color = (i.isEven ? const Color(0xFFFFE0A3) : const Color(0xFFBFD8FF)).withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    }
    final rain = Paint()
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 80; i++) {
      final speed = 380 + _r(i, 1) * 260;
      final len = 10 + _r(i, 2) * 14;
      final y = ((t * speed + _r(i, 3) * s.height * 2) % (s.height + 40)) - 20;
      final x = _r(i, 4) * s.width + y * 0.08;
      rain.color = Colors.white.withValues(alpha: 0.18 + _r(i, 5) * 0.2);
      c.drawLine(Offset(x, y), Offset(x - len * 0.08, y - len), rain);
    }
    // Drops on the window, sliding down now and then.
    for (var i = 0; i < 26; i++) {
      final cycle = 6 + _r(i, 6) * 8;
      final ph = ((t + _r(i, 7) * cycle) % cycle) / cycle;
      final slide = ph > 0.7 ? (ph - 0.7) / 0.3 : 0.0;
      final x = _r(i, 8) * s.width;
      final y0 = _r(i, 9) * s.height * 0.85;
      final y = y0 + slide * s.height * 0.25;
      final rad = 2.5 + _r(i, 10) * 4;
      if (slide > 0) {
        c.drawLine(Offset(x, y0), Offset(x, y), Paint()
          ..color = const Color(0x22FFFFFF)
          ..strokeWidth = rad * 0.8
          ..strokeCap = StrokeCap.round);
      }
      c.drawCircle(Offset(x, y), rad, Paint()..color = const Color(0x33FFFFFF));
      c.drawCircle(Offset(x - rad * 0.3, y - rad * 0.3), rad * 0.35, Paint()..color = const Color(0x88FFFFFF));
    }
    // Faraway lightning now and then.
    final f = t % 11;
    if (f < 0.25) c.drawRect(Offset.zero & s, Paint()..color = Colors.white.withValues(alpha: (0.25 - f) * 0.5));
  }

  void _gurans(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFFFFF4EF), Color(0xFFFDE4E4), Color(0xFFF7EEE4)], const [0, 0.6, 1]);
    // Blossom clusters in the top corners.
    void blossom(Offset o, double r, double turn) {
      for (var k = 0; k < 6; k++) {
        final a = turn + k * math.pi / 3;
        c.drawCircle(o + Offset(math.cos(a), math.sin(a)) * r * 0.55, r * 0.5, Paint()..color = const Color(0xCCD9314B));
      }
      c.drawCircle(o, r * 0.35, Paint()..color = const Color(0xFFB3172F));
      for (var k = 0; k < 5; k++) {
        final a = turn + k * 1.25;
        c.drawCircle(o + Offset(math.cos(a), math.sin(a)) * r * 0.32, 1.6, Paint()..color = const Color(0xFFFFE08A));
      }
    }

    final leaf = Paint()..color = const Color(0x8C3E7B4A);
    c.drawOval(Rect.fromCenter(center: Offset(s.width * 0.08, 30), width: 60, height: 18), leaf);
    c.drawOval(Rect.fromCenter(center: Offset(s.width * 0.92, 40), width: 64, height: 18), leaf);
    blossom(Offset(s.width * 0.05, 14), 30, 0.3);
    blossom(Offset(s.width * 0.18, 4), 20, 1.1);
    blossom(Offset(s.width * 0.95, 18), 28, 0.8);
    const petal = [Color(0xFFE0314B), Color(0xFFF0566A), Color(0xFFC81D3A), Color(0xFFF7A1AE)];
    for (var i = 0; i < 28; i++) {
      final speed = 22 + _r(i, 1) * 30;
      final y = ((t * speed + _r(i, 2) * (s.height + 60)) % (s.height + 60)) - 30;
      final x = _r(i, 3) * s.width + math.sin(t * (0.6 + _r(i, 4)) + i) * 28;
      c.save();
      c.translate(x, y);
      c.rotate(t * (0.6 + _r(i, 5) * 1.4) + i);
      c.scale(math.cos(t * (1 + _r(i, 6)) + i).abs() * 0.7 + 0.3, 1);
      final w = 9 + _r(i, 7) * 7;
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.62), Paint()..color = petal[i % 4].withValues(alpha: 0.8));
      c.restore();
    }
  }

  void _holi(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFFFFFFFF), Color(0xFFFFF8F2)]);
    const colors = [Color(0xFFFF5FA2), Color(0xFFFFC93C), Color(0xFF3ED6F2), Color(0xFF9B6BFF), Color(0xFF5BE37D)];
    for (var i = 0; i < 5; i++) {
      final cx = s.width * (0.5 + 0.42 * math.sin(t * (0.07 + i * 0.013) + i * 1.3));
      final cy = s.height * (0.5 + 0.42 * math.cos(t * (0.05 + i * 0.011) + i * 2.1));
      final r = s.width * (0.45 + 0.1 * math.sin(t * 0.2 + i));
      c.drawCircle(Offset(cx, cy), r, Paint()..shader = ui.Gradient.radial(Offset(cx, cy), r, [colors[i].withValues(alpha: 0.32), colors[i].withValues(alpha: 0)]));
    }
    for (var i = 0; i < 70; i++) {
      final x = (_r(i, 1) * s.width + t * (4 + _r(i, 2) * 8)) % s.width;
      final y = (_r(i, 3) * s.height - t * (3 + _r(i, 4) * 6)) % s.height;
      c.drawCircle(Offset(x, y < 0 ? y + s.height : y), 1 + _r(i, 5) * 2.2, Paint()..color = colors[i % 5].withValues(alpha: 0.45));
    }
  }

  void _snow(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFFD7E6F6), Color(0xFFEFF5FC), Color(0xFFFFFFFF)], const [0, 0.6, 1]);
    _ridge(c, s, s.height * 0.9, s.height * 0.18, 5, const Color(0x33A9BFD9));
    for (var layer = 0; layer < 3; layer++) {
      final n = 30 + layer * 14;
      for (var i = 0; i < n; i++) {
        final id = i + layer * 100;
        final depth = 0.5 + layer * 0.35;
        final speed = (18 + _r(id, 1) * 16) * depth;
        final y = ((t * speed + _r(id, 2) * (s.height + 20)) % (s.height + 20)) - 10;
        final x = (_r(id, 3) * s.width + math.sin(t * 0.8 + id) * 14 * depth) % s.width;
        c.drawCircle(Offset(x, y), (0.9 + _r(id, 4) * 1.6) * depth, Paint()..color = Color.fromRGBO(255, 255, 255, 0.55 + layer * 0.15));
      }
    }
    // Soft drift at the bottom.
    final drift = Path()
      ..moveTo(0, s.height)
      ..lineTo(0, s.height - 18)
      ..quadraticBezierTo(s.width * 0.25, s.height - 32, s.width * 0.5, s.height - 18)
      ..quadraticBezierTo(s.width * 0.75, s.height - 6, s.width, s.height - 24)
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(drift, Paint()..color = Colors.white);
  }

  void _lake(Canvas c, Size s, double t) {
    final horizon = s.height * 0.5;
    c.drawRect(Rect.fromLTWH(0, 0, s.width, horizon),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, horizon), const [Color(0xFF2C376A), Color(0xFFB4607A), Color(0xFFF6A46C), Color(0xFFFFD49A)], const [0, 0.45, 0.8, 1]));
    final sun = Offset(s.width * 0.5, horizon);
    _glow(c, sun, s.width * 0.5, const Color(0x66FFD49A));
    c.save();
    c.clipRect(Rect.fromLTWH(0, 0, s.width, horizon));
    c.drawCircle(sun, s.width * 0.11, Paint()..color = const Color(0xFFFFE7C0));
    c.restore();
    // Hills on the far shore.
    _ridge(c, s, horizon + 2, s.height * 0.09, 17, const Color(0xFF3B2F55));
    c.drawRect(Rect.fromLTWH(0, horizon, s.width, s.height - horizon),
        Paint()..shader = ui.Gradient.linear(Offset(0, horizon), Offset(0, s.height), const [Color(0xFF4A3A66), Color(0xFF1E2448)]));
    // The sun's path on the water, shimmering.
    final line = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 46; i++) {
      final y = horizon + 6 + (s.height - horizon) * (i / 46);
      final spread = 0.06 + (i / 46) * 0.22;
      final w = s.width * spread * (0.4 + 0.6 * (0.5 + 0.5 * math.sin(t * 1.6 + i * 1.7)));
      final x = s.width * 0.5 + math.sin(t * 0.9 + i) * 6;
      line
        ..strokeWidth = 1.5 + i / 30
        ..color = const Color(0xFFFFD49A).withValues(alpha: 0.5 * (1 - i / 50));
      c.drawLine(Offset(x - w / 2, y), Offset(x + w / 2, y), line);
    }
    for (var i = 0; i < 30; i++) {
      final y = horizon + 10 + _r(i, 1) * (s.height - horizon - 20);
      final x = (_r(i, 2) * s.width + t * (6 + _r(i, 3) * 10)) % s.width;
      final w = 10 + _r(i, 4) * 26;
      c.drawLine(Offset(x, y), Offset(x + w, y), Paint()
        ..color = Colors.white.withValues(alpha: 0.08 + 0.06 * math.sin(t * 2 + i))
        ..strokeWidth = 1);
    }
    // A small boat drifting across.
    final bx = ((t * 9) % (s.width + 80)) - 40;
    final by = horizon + (s.height - horizon) * 0.32 + math.sin(t * 1.3) * 2;
    c.drawPath(Path()
      ..moveTo(bx - 20, by)
      ..quadraticBezierTo(bx, by + 8, bx + 20, by)
      ..close(), Paint()..color = const Color(0xFF15122A));
    c.drawLine(Offset(bx + 4, by - 1), Offset(bx + 10, by - 12), Paint()
      ..color = const Color(0xFF15122A)
      ..strokeWidth = 1.5);
  }

  void _flags(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFFBFDDF8), Color(0xFFE7F2FC), Color(0xFFF6FAFE)], const [0, 0.5, 1]);
    for (var i = 0; i < 3; i++) {
      final x = ((t * (5 + i * 2) + i * s.width * 0.6) % (s.width * 1.6)) - s.width * 0.3;
      _cloud(c, Offset(x, s.height * (0.35 + i * 0.18)), s.width * 0.4, const Color(0xB3FFFFFF));
    }
    _ridge(c, s, s.height, s.height * 0.16, 31, const Color(0x40A0B8D0), snow: const Color(0x80FFFFFF));
    const colors = [Color(0xFF1E5BC6), Color(0xFFF4F4F4), Color(0xFFD7263D), Color(0xFF2E9E4F), Color(0xFFF4C430)];
    for (var row = 0; row < 2; row++) {
      final y0 = s.height * (row == 0 ? 0.05 : 0.14), y1 = s.height * (row == 0 ? 0.12 : 0.07);
      final sag = s.height * 0.05;
      Offset at(double u) => Offset(s.width * u, y0 + (y1 - y0) * u + math.sin(u * math.pi) * sag + math.sin(t * 0.9 + row) * 2);
      final string = Path()..moveTo(at(0).dx, at(0).dy);
      for (var j = 1; j <= 30; j++) {
        final p = at(j / 30);
        string.lineTo(p.dx, p.dy);
      }
      c.drawPath(string, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x664A4A4A));
      final n = (s.width / 30).floor();
      for (var i = 0; i < n; i++) {
        final u0 = (i + 0.15) / n, u1 = (i + 0.85) / n;
        final a = at(u0), b = at(u1);
        final wave = math.sin(t * 3.2 + i * 0.8 + row * 2);
        final h = 22.0 + row * 2;
        final flag = Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..quadraticBezierTo(b.dx + wave * 3, b.dy + h * 0.55, b.dx + wave * 5, b.dy + h)
          ..quadraticBezierTo((a.dx + b.dx) / 2 + wave * 4, (a.dy + b.dy) / 2 + h + wave * 3, a.dx + wave * 5, a.dy + h)
          ..quadraticBezierTo(a.dx + wave * 2, a.dy + h * 0.5, a.dx, a.dy)
          ..close();
        c.drawPath(flag, Paint()..color = colors[(i + row * 2) % 5].withValues(alpha: 0.9));
      }
    }
  }

  void _kites(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFF9FD0F5), Color(0xFFCFE8F7), Color(0xFFFFE6C7)], const [0, 0.55, 1]);
    for (var i = 0; i < 3; i++) {
      final x = ((t * (4 + i * 3) + i * s.width * 0.5) % (s.width * 1.6)) - s.width * 0.3;
      _cloud(c, Offset(x, s.height * (0.18 + i * 0.22)), s.width * 0.36, const Color(0xB3FFFFFF));
    }
    const kites = [
      (0.22, 0.2, Color(0xFFE63946), Color(0xFFFFD166)),
      (0.7, 0.14, Color(0xFF2A9D8F), Color(0xFFF4F1DE)),
      (0.48, 0.34, Color(0xFF7B2CBF), Color(0xFFFFB4A2)),
      (0.85, 0.42, Color(0xFFF77F00), Color(0xFF003049)),
      (0.12, 0.5, Color(0xFF118AB2), Color(0xFFEF476F)),
    ];
    for (var i = 0; i < kites.length; i++) {
      final (kx, ky, a, b) = kites[i];
      final o = Offset(s.width * kx + math.sin(t * 0.7 + i) * 14, s.height * ky + math.cos(t * 0.9 + i * 2) * 10);
      final sz = 22.0 + (i % 3) * 5;
      // String down to the ground, slack.
      c.drawPath(
        Path()
          ..moveTo(o.dx, o.dy + sz)
          ..quadraticBezierTo(o.dx + 30 + i * 6, o.dy + s.height * 0.4, s.width * (0.3 + i * 0.12), s.height + 10),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = const Color(0x55333333),
      );
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(math.sin(t * 1.1 + i) * 0.18);
      final body = Path()
        ..moveTo(0, -sz)
        ..lineTo(sz * 0.8, 0)
        ..lineTo(0, sz)
        ..lineTo(-sz * 0.8, 0)
        ..close();
      c.drawPath(body, Paint()..color = a);
      c.drawPath(Path()
        ..moveTo(0, -sz)
        ..lineTo(sz * 0.8, 0)
        ..lineTo(0, 0)
        ..close(), Paint()..color = b.withValues(alpha: 0.85));
      c.drawLine(Offset(0, -sz), Offset(0, sz), Paint()
        ..color = const Color(0x66000000)
        ..strokeWidth = 0.8);
      // Tail with little bows, swinging.
      var p = Offset(0, sz);
      for (var k = 1; k <= 4; k++) {
        final q = Offset(math.sin(t * 2.4 + k + i) * 6 * k / 2, sz + k * 9.0);
        c.drawLine(p, q, Paint()
          ..color = const Color(0x88333333)
          ..strokeWidth = 0.8);
        c.drawOval(Rect.fromCenter(center: q, width: 7, height: 3.5), Paint()..color = k.isEven ? a : b);
        p = q;
      }
      c.restore();
    }
  }

  void _fireflies(Canvas c, Size s, double t) {
    _sky(c, s, const [Color(0xFF071512), Color(0xFF0C241B), Color(0xFF13321F)], const [0, 0.6, 1]);
    // Tree line and grass, dark against the sky.
    final trees = Path()..moveTo(0, s.height);
    for (var i = 0; i <= 14; i++) {
      final x = s.width * i / 14;
      trees.lineTo(x, s.height * (0.8 - _r(i, 1) * 0.12));
      trees.lineTo(x + s.width / 28, s.height * (0.86 - _r(i, 2) * 0.05));
    }
    trees
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(trees, Paint()..color = const Color(0xFF06100C));
    final grass = Paint()
      ..color = const Color(0xFF0A1A12)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 70; i++) {
      final x = _r(i, 3) * s.width;
      final h = 14 + _r(i, 4) * 26;
      final sway = math.sin(t * 1.2 + i) * 3;
      c.drawLine(Offset(x, s.height), Offset(x + sway, s.height - h), grass);
    }
    for (var i = 0; i < 38; i++) {
      final x = s.width * (0.5 + 0.48 * math.sin(t * (0.08 + _r(i, 5) * 0.12) + i * 2.3));
      final y = s.height * (0.45 + 0.4 * math.cos(t * (0.06 + _r(i, 6) * 0.1) + i * 1.7));
      final blink = (0.5 + 0.5 * math.sin(t * (1.2 + _r(i, 7) * 2) + i * 5)).clamp(0.0, 1.0);
      final a = blink * blink;
      _glow(c, Offset(x, y), 16, const Color(0xFFD9FF6B).withValues(alpha: 0.35 * a));
      c.drawCircle(Offset(x, y), 1.8, Paint()..color = const Color(0xFFF3FFC2).withValues(alpha: 0.4 + 0.6 * a));
    }
  }
}

// ======================================================================
// Screen effects: confetti, hearts, fireworks… when a message calls for it.
// ======================================================================

/// The effect a message calls for, if any: "happy birthday" → confetti, "love you" → hearts, and so on.
String? effectFor(String? text) {
  if (text == null) return null;
  final t = text.toLowerCase();
  bool has(List<String> w) => w.any(t.contains);
  if (has(['happy new year', 'naya barsha', 'nayabarsha', 'नयाँ वर्ष', 'नया वर्ष', '🎆', '🎇'])) return 'fireworks';
  if (has(['happy tihar', 'happy deepawali', 'happy diwali', 'shubha deepawali', 'शुभ दीपावली', 'तिहारको', '🪔'])) return 'diyo';
  if (has(['happy dashain', 'vijaya dashami', 'bijaya dashami', 'विजया दशमी', 'दशैंको', '🪁'])) return 'kites';
  if (has(['merry christmas', 'merry xmas', 'happy christmas', '🎄', '⛄'])) return 'snow';
  if (has(['love you', 'luv u', 'love u', 'miss you', 'maya garchu', 'माया', '❤️', '😍', '🥰', '💕', '💖'])) return 'hearts';
  if (has(['happy birthday', 'hbd', 'happy bday', 'janmadin', 'जन्मदिन', 'congrat', 'badhai', 'बधाई', '🎉', '🥳', '🎊'])) return 'confetti';
  if (has(['💸', '🤑', 'paisa aayo', 'paid you', 'payday'])) return 'money';
  return null;
}

/// Plays a full-screen effect over the chat whenever [trigger] changes to a new value ("kind#n").
class ChatEffectLayer extends StatefulWidget {
  const ChatEffectLayer({super.key, required this.trigger});
  final ValueNotifier<String?> trigger;

  @override
  State<ChatEffectLayer> createState() => _ChatEffectLayerState();
}

class _ChatEffectLayerState extends State<ChatEffectLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  String? _kind;
  int _seed = 0;

  @override
  void initState() {
    super.initState();
    widget.trigger.addListener(_play);
  }

  @override
  void dispose() {
    widget.trigger.removeListener(_play);
    _c.dispose();
    super.dispose();
  }

  void _play() {
    final v = widget.trigger.value;
    if (v == null || !mounted || MediaQuery.of(context).disableAnimations) return;
    setState(() {
      _kind = v.split('#').first;
      _seed++;
    });
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (_kind == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => _c.isAnimating || _c.value < 1
            ? CustomPaint(painter: _EffectPainter(_kind!, _c.value, _seed), size: Size.infinite)
            : const SizedBox.shrink(),
      ),
    );
  }
}

final _emojiCache = <String, TextPainter>{};
TextPainter _emoji(String e, double size) => _emojiCache.putIfAbsent('$e@${size.round()}', () {
      return TextPainter(text: TextSpan(text: e, style: TextStyle(fontSize: size)), textDirection: TextDirection.ltr)..layout();
    });

class _EffectPainter extends CustomPainter {
  _EffectPainter(this.kind, this.p, this.seed);
  final String kind;
  final double p; // 0 → 1
  final int seed;

  double r(int i, int k) => _r(i + seed * 997, k);

  @override
  void paint(Canvas c, Size s) {
    final fade = p > 0.8 ? (1 - p) / 0.2 : 1.0;
    switch (kind) {
      case 'confetti':
        _confetti(c, s, fade);
      case 'hearts':
        _rise(c, s, ['❤️', '💕', '💖', '😍', '💗'], 26, fade);
      case 'fireworks':
        _fireworks(c, s, fade);
      case 'kites':
        _rise(c, s, ['🪁'], 14, fade, drift: 1.2);
      case 'diyo':
        _sparks(c, s, fade);
        _rise(c, s, ['🪔', '✨'], 10, fade);
      case 'snow':
        _fall(c, s, ['❄️', '⭐', '❄️', '🎁'], 34, fade);
      case 'money':
        _fall(c, s, ['💸', '🪙', '💰'], 26, fade);
    }
  }

  void _confetti(Canvas c, Size s, double fade) {
    const colors = [Color(0xFFFF5FA2), Color(0xFFFFC93C), Color(0xFF3ED6F2), Color(0xFF9B6BFF), Color(0xFF5BE37D), Color(0xFFFF7A59)];
    for (var i = 0; i < 150; i++) {
      // Two cannons from the bottom corners, then gravity.
      final left = i.isEven;
      final angle = (left ? -1.05 : -2.09) + (r(i, 1) - 0.5) * 0.7;
      final v = s.height * (1.1 + r(i, 2) * 0.7);
      final tt = p * 1.6;
      final x = (left ? 0.0 : s.width) + math.cos(angle) * v * tt * 0.55 + math.sin(tt * 6 + i) * 10;
      final y = s.height + math.sin(angle) * v * tt + 0.5 * s.height * 2.4 * tt * tt;
      if (y > s.height + 20) continue;
      c.save();
      c.translate(x, y);
      c.rotate(tt * (4 + r(i, 3) * 8) + i);
      c.scale(math.cos(tt * (6 + r(i, 4) * 6) + i), 1);
      c.drawRect(Rect.fromCenter(center: Offset.zero, width: 7 + r(i, 5) * 5, height: 4 + r(i, 6) * 3),
          Paint()..color = colors[i % colors.length].withValues(alpha: fade));
      c.restore();
    }
  }

  void _rise(Canvas c, Size s, List<String> set, int n, double fade, {double drift = 0.4}) {
    for (var i = 0; i < n; i++) {
      final start = r(i, 1) * 0.35;
      final q = ((p - start) / 0.65).clamp(0.0, 1.0);
      if (q <= 0) continue;
      final size = 24 + r(i, 2) * 26;
      final x = r(i, 3) * s.width + math.sin(q * 6 + i) * 20 + q * s.width * 0.15 * drift * (r(i, 4) - 0.3);
      final y = s.height + 30 - q * (s.height * (0.7 + r(i, 5) * 0.5));
      final scale = q < 0.15 ? q / 0.15 : 1.0;
      final tp = _emoji(set[i % set.length], size);
      c.save();
      c.translate(x, y);
      c.scale(scale);
      c.rotate(math.sin(q * 4 + i) * 0.2);
      c.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: fade * (1 - q * 0.4)));
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
      c.restore();
    }
  }

  void _fall(Canvas c, Size s, List<String> set, int n, double fade) {
    for (var i = 0; i < n; i++) {
      final start = r(i, 1) * 0.4;
      final q = ((p - start) / 0.6).clamp(0.0, 1.0);
      if (q <= 0) continue;
      final size = 18 + r(i, 2) * 20;
      final x = r(i, 3) * s.width + math.sin(q * 5 + i) * 24;
      final y = -30 + q * (s.height + 60);
      final tp = _emoji(set[i % set.length], size);
      c.save();
      c.translate(x, y);
      c.rotate(q * (r(i, 4) - 0.5) * 6);
      c.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: fade));
      tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
      c.restore();
      c.restore();
    }
  }

  void _fireworks(Canvas c, Size s, double fade) {
    const colors = [Color(0xFFFFD166), Color(0xFFEF476F), Color(0xFF06D6A0), Color(0xFF118AB2), Color(0xFFB388FF)];
    for (var b = 0; b < 5; b++) {
      final start = b * 0.13;
      final q = ((p - start) / 0.55).clamp(0.0, 1.0);
      if (q <= 0) continue;
      final centre = Offset(s.width * (0.18 + r(b, 1) * 0.64), s.height * (0.15 + r(b, 2) * 0.4));
      final col = colors[b % colors.length];
      if (q < 0.18) {
        // The rocket going up.
        final k = q / 0.18;
        final from = Offset(centre.dx, s.height);
        final at = Offset.lerp(from, centre, Curves.easeOut.transform(k))!;
        c.drawLine(at, at + const Offset(0, 16), Paint()
          ..color = col.withValues(alpha: 0.8 * fade)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round);
        continue;
      }
      final k = (q - 0.18) / 0.82;
      final ease = Curves.easeOutCubic.transform(k);
      final radius = s.width * (0.22 + r(b, 3) * 0.12) * ease;
      final alpha = (1 - k) * fade;
      _glowAt(c, centre, radius * 0.8, col.withValues(alpha: 0.18 * alpha));
      for (var i = 0; i < 46; i++) {
        final a = i / 46 * math.pi * 2 + r(b, 4);
        final d = radius * (0.75 + r(i + b * 50, 5) * 0.25);
        final pt = centre + Offset(math.cos(a), math.sin(a)) * d + Offset(0, k * k * 40);
        final tail = centre + Offset(math.cos(a), math.sin(a)) * d * 0.82 + Offset(0, k * k * 34);
        c.drawLine(tail, pt, Paint()
          ..color = col.withValues(alpha: alpha)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
        if (i.isEven) c.drawCircle(pt, 1.6, Paint()..color = Colors.white.withValues(alpha: alpha * (0.5 + 0.5 * math.sin(k * 30 + i))));
      }
    }
  }

  void _sparks(Canvas c, Size s, double fade) {
    for (var i = 0; i < 60; i++) {
      final start = r(i, 1) * 0.4;
      final q = ((p - start) / 0.6).clamp(0.0, 1.0);
      if (q <= 0) continue;
      final x = r(i, 2) * s.width + math.sin(q * 8 + i) * 12;
      final y = s.height - q * s.height * (0.5 + r(i, 3) * 0.5);
      _glowAt(c, Offset(x, y), 10, const Color(0xFFFFB547).withValues(alpha: 0.5 * (1 - q) * fade));
      c.drawCircle(Offset(x, y), 1.8, Paint()..color = const Color(0xFFFFF1C1).withValues(alpha: (1 - q) * fade));
    }
  }

  void _glowAt(Canvas c, Offset o, double r, Color col) {
    if (r <= 0) return;
    c.drawCircle(o, r, Paint()..shader = ui.Gradient.radial(o, r, [col, col.withValues(alpha: 0)]));
  }

  @override
  bool shouldRepaint(_EffectPainter old) => old.p != p || old.kind != kind || old.seed != seed;
}

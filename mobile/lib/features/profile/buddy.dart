import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/platform.dart' as platform;
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Jhamgat Buddies: build your own little character for your profile picture.
/// A momo, yeti, mountain, sun, cloud or blob, with eyes, mouth, headwear (dhaka topi, prayer-flag bandana…), extras and a
/// background. Drawn in code so it is sharp at any size; saved as a PNG and uploaded like a photo, so every app and every
/// friend sees it without any server change.

class BuddyConfig {
  const BuddyConfig({this.body = 0, this.color = 0, this.eyes = 0, this.mouth = 0, this.head = 0, this.extra = 0, this.bg = 0});
  final int body, color, eyes, mouth, head, extra, bg;

  BuddyConfig copyWith({int? body, int? color, int? eyes, int? mouth, int? head, int? extra, int? bg}) => BuddyConfig(
        body: body ?? this.body,
        color: color ?? this.color,
        eyes: eyes ?? this.eyes,
        mouth: mouth ?? this.mouth,
        head: head ?? this.head,
        extra: extra ?? this.extra,
        bg: bg ?? this.bg,
      );

  static BuddyConfig random([math.Random? r]) {
    final x = r ?? math.Random();
    return BuddyConfig(
      body: x.nextInt(buddyBodies.length),
      color: x.nextInt(buddyColors.length),
      eyes: x.nextInt(buddyEyes.length),
      mouth: x.nextInt(buddyMouths.length),
      head: x.nextInt(buddyHeads.length),
      extra: x.nextInt(buddyExtras.length),
      bg: x.nextInt(buddyBackgrounds.length),
    );
  }
}

const buddyBodies = ['Momo', 'Yeti', 'Himal', 'Sun', 'Cloud', 'Blob'];
const buddyEyes = ['Dots', 'Happy', 'Sparkly', 'Wink', 'Sleepy', 'Hearts', 'Stars', 'Cool'];
const buddyMouths = ['Smile', 'Laugh', 'Tongue', 'Ooh', 'Cat', 'Grin'];
const buddyHeads = ['None', 'Dhaka topi', 'Beanie', 'Crown', 'Flower', 'Headphones', 'Prayer flags', 'Party hat'];
const buddyExtras = ['None', 'Blush', 'Glasses', 'Shades', 'Moustache', 'Freckles', 'Tika'];
final buddyColors = [
  C.lt(0xFFF7E8CB), // momo cream
  Color(0xFFFFB4C6), // pink
  C.lt(0xFF9EE6C8), // mint
  Color(0xFF9CCBFF), // sky
  Color(0xFFC9B6FF), // lavender
  C.lt(0xFFFFD45C), // sunshine
  Color(0xFFFF8F6B), // coral
  C.lt(0xFFFFFFFF), // snow
  Color(0xFFB98A6A), // chiya
  C.lt(0xFFC8EB6E), // lime
];
final buddyBackgrounds = [
  [Color(0xFF6C5CE7), Color(0xFFFF7EB3)],
  [Color(0xFF0BA5EC), Color(0xFF7CE0C3)],
  [Color(0xFFFF7A1A), Color(0xFFFFC53D)],
  [Color(0xFF0E6E6A), Color(0xFFE0915A)],
  [Color(0xFF101631), Color(0xFF3A2C7A)],
  [Color(0xFFDC143C), Color(0xFF003893)], // Nepal flag colours
  [Color(0xFF12B76A), C.lt(0xFFD3F36B)],
  [C.lt(0xFFF2F4F7), C.lt(0xFFD0D5DD)],
];

Color _shade(Color c, double amount) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness - amount).clamp(0.0, 1.0)).toColor();
}

/// Draws a Buddy into a square. Everything is laid out on a 100×100 grid and scaled.
class BuddyPainter extends CustomPainter {
  BuddyPainter(this.c, {this.bob = 0, this.blink = false, this.background = true});
  final BuddyConfig c;
  final double bob; // -1..1, a gentle up-and-down for the live preview
  final bool blink;
  final bool background;

  static const _ink = Color(0xFF1B1F3B);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    if (background) _background(canvas);
    canvas.translate(0, bob * 1.6);
    final body = buddyColors[c.color % buddyColors.length];
    final line = _shade(body, 0.38);
    // soft shadow on the ground
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 90), width: 56 - bob * 3, height: 7), Paint()..color = Colors.black.withValues(alpha: 0.16));
    final faceY = _body(canvas, body, line);
    _extraUnder(canvas, faceY);
    _eyes(canvas, faceY);
    _mouth(canvas, faceY, body);
    _extraOver(canvas, faceY);
    _head(canvas, body);
    canvas.restore();
  }

  void _background(Canvas canvas) {
    final g = buddyBackgrounds[c.bg % buddyBackgrounds.length];
    const r = Rect.fromLTWH(0, 0, 100, 100);
    canvas.drawRect(r, Paint()..shader = LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r));
    // A few soft circles for depth.
    final p = Paint()..color = Colors.white.withValues(alpha: 0.10);
    canvas.drawCircle(const Offset(84, 14), 18, p);
    canvas.drawCircle(const Offset(10, 80), 14, p);
  }

  /// Draws the body and returns the y of the face's centre.
  double _body(Canvas canvas, Color fill, Color line) {
    final f = Paint()..color = fill;
    final st = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final hi = Paint()..color = Colors.white.withValues(alpha: 0.35);
    switch (c.body % buddyBodies.length) {
      case 0: // Momo: a round dumpling with a pleated top
        final p = Path()
          ..moveTo(16, 70)
          ..cubicTo(14, 46, 34, 34, 46, 26)
          ..quadraticBezierTo(50, 18, 54, 26)
          ..cubicTo(66, 34, 86, 46, 84, 70)
          ..cubicTo(83, 86, 17, 86, 16, 70)
          ..close();
        canvas.drawPath(p, f);
        canvas.drawPath(p, st);
        for (final dx in [-12.0, -5.0, 5.0, 12.0]) {
          canvas.drawPath(Path()..moveTo(50 + dx * 1.7, 42 + dx.abs() * 0.4)..quadraticBezierTo(50 + dx * 0.6, 32, 50, 24), st..strokeWidth = 1.1);
        }
        st.strokeWidth = 1.6;
        canvas.drawOval(const Rect.fromLTWH(24, 50, 10, 6), hi);
        return 62;
      case 1: // Yeti: fluffy, with a face patch
        final p = Path();
        const n = 22;
        for (var i = 0; i <= n; i++) {
          final a = math.pi * 2 * i / n - math.pi / 2;
          final r = (i.isEven ? 35.0 : 31.5);
          final pt = Offset(50 + math.cos(a) * r, 56 + math.sin(a) * r * 0.95);
          i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
        p.close();
        canvas.drawPath(p, f);
        canvas.drawPath(p, st);
        canvas.drawOval(const Rect.fromLTWH(30, 42, 40, 32), Paint()..color = Color.lerp(fill, Colors.white, 0.55)!);
        return 58;
      case 2: // Himal: a mountain with a snow cap
        final p = Path()
          ..moveTo(12, 84)
          ..lineTo(44, 22)
          ..quadraticBezierTo(50, 13, 56, 22)
          ..lineTo(88, 84)
          ..quadraticBezierTo(50, 90, 12, 84)
          ..close();
        canvas.drawPath(p, f);
        final snow = Path()
          ..moveTo(36, 38)
          ..lineTo(44, 22)
          ..quadraticBezierTo(50, 13, 56, 22)
          ..lineTo(64, 38)
          ..lineTo(58, 34)
          ..lineTo(53, 40)
          ..lineTo(48, 33)
          ..lineTo(42, 40)
          ..close();
        canvas.drawPath(snow, Paint()..color = Colors.white);
        canvas.drawPath(p, st);
        return 62;
      case 3: // Sun: a round face with rays
        final ray = Paint()..color = _shade(fill, 0.08);
        for (var i = 0; i < 12; i++) {
          final a = math.pi * 2 * i / 12;
          final tip = Offset(50 + math.cos(a) * 44, 54 + math.sin(a) * 44);
          final l = Offset(50 + math.cos(a - 0.17) * 32, 54 + math.sin(a - 0.17) * 32);
          final r = Offset(50 + math.cos(a + 0.17) * 32, 54 + math.sin(a + 0.17) * 32);
          canvas.drawPath(Path()..moveTo(l.dx, l.dy)..lineTo(tip.dx, tip.dy)..lineTo(r.dx, r.dy)..close(), ray);
        }
        canvas.drawCircle(const Offset(50, 54), 31, f);
        canvas.drawCircle(const Offset(50, 54), 31, st);
        canvas.drawOval(const Rect.fromLTWH(30, 34, 10, 6), hi);
        return 56;
      case 4: // Cloud: three puffs on a rounded base
        Path oval(Offset o, double r) => Path()..addOval(Rect.fromCircle(center: o, radius: r));
        var cloud = Path.combine(PathOperation.union, oval(const Offset(34, 58), 20), oval(const Offset(52, 46), 24));
        cloud = Path.combine(PathOperation.union, cloud, oval(const Offset(70, 58), 19));
        cloud = Path.combine(PathOperation.union, cloud, Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(18, 54, 66, 28), const Radius.circular(14))));
        canvas.drawPath(cloud, f);
        canvas.drawPath(cloud, st);
        canvas.drawOval(const Rect.fromLTWH(36, 32, 12, 7), hi);
        return 60;
      default: // Blob
        final p = Path()
          ..moveTo(50, 20)
          ..cubicTo(76, 20, 88, 40, 86, 60)
          ..cubicTo(84, 82, 66, 88, 50, 88)
          ..cubicTo(30, 88, 13, 80, 14, 58)
          ..cubicTo(15, 36, 28, 20, 50, 20)
          ..close();
        canvas.drawPath(p, f);
        canvas.drawPath(p, st);
        canvas.drawOval(const Rect.fromLTWH(26, 32, 12, 7), hi);
        return 58;
    }
  }

  void _eyes(Canvas canvas, double y) {
    final ink = Paint()..color = _ink;
    final line = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    const dx = 11.0;
    final ey = y - 5;
    final kind = c.eyes % buddyEyes.length;
    if (blink && kind != 1 && kind != 4 && kind != 7) {
      for (final s in [-1, 1]) {
        canvas.drawLine(Offset(50 + s * dx - 3, ey), Offset(50 + s * dx + 3, ey), line);
      }
      return;
    }
    for (final s in [-1, 1]) {
      final o = Offset(50 + s * dx, ey);
      switch (kind) {
        case 0:
          canvas.drawCircle(o, 3, ink);
          canvas.drawCircle(o.translate(1, -1), 0.9, Paint()..color = Colors.white);
        case 1:
          canvas.drawArc(Rect.fromCenter(center: o.translate(0, 1.5), width: 8, height: 7), math.pi, math.pi, false, line);
        case 2:
          canvas.drawCircle(o, 4.6, ink);
          canvas.drawCircle(o.translate(1.4, -1.6), 1.6, Paint()..color = Colors.white);
          canvas.drawCircle(o.translate(-1.5, 1.4), 0.8, Paint()..color = Colors.white);
        case 3:
          if (s < 0) {
            canvas.drawCircle(o, 3.2, ink);
            canvas.drawCircle(o.translate(1, -1), 1, Paint()..color = Colors.white);
          } else {
            canvas.drawPath(Path()..moveTo(o.dx - 4, o.dy - 2)..lineTo(o.dx + 3, o.dy)..lineTo(o.dx - 4, o.dy + 2), line);
          }
        case 4:
          canvas.drawArc(Rect.fromCenter(center: o, width: 8, height: 6), 0, math.pi, false, line);
        case 5:
          _heart(canvas, o, 4.2, const Color(0xFFE5484D));
        case 6:
          _star(canvas, o, 4.6, const Color(0xFFFFB020));
        default: // cool: half-closed
          canvas.drawLine(o.translate(-4, -1), o.translate(4, -1), line);
          canvas.drawArc(Rect.fromCenter(center: o.translate(0, -1), width: 8, height: 6), 0, math.pi, true, ink);
      }
    }
  }

  void _mouth(Canvas canvas, double y, Color body) {
    final my = y + 6;
    final line = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final mouthFill = Paint()..color = const Color(0xFF7A1F2B);
    final tongue = Paint()..color = const Color(0xFFFF7A8A);
    switch (c.mouth % buddyMouths.length) {
      case 0:
        canvas.drawArc(Rect.fromCenter(center: Offset(50, my - 2), width: 12, height: 9), 0.2, math.pi - 0.4, false, line);
      case 1:
        final p = Path()
          ..moveTo(43, my - 1)
          ..quadraticBezierTo(50, my - 2, 57, my - 1)
          ..quadraticBezierTo(56, my + 9, 50, my + 9)
          ..quadraticBezierTo(44, my + 9, 43, my - 1)
          ..close();
        canvas.drawPath(p, mouthFill);
        canvas.save();
        canvas.clipPath(p);
        canvas.drawOval(Rect.fromCenter(center: Offset(50, my + 8), width: 10, height: 6), tongue);
        canvas.restore();
      case 2:
        canvas.drawArc(Rect.fromCenter(center: Offset(50, my - 2), width: 12, height: 8), 0.2, math.pi - 0.4, false, line);
        canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(47, my + 1, 6, 6), bottomLeft: const Radius.circular(3), bottomRight: const Radius.circular(3)), tongue);
      case 3:
        canvas.drawOval(Rect.fromCenter(center: Offset(50, my + 1), width: 6, height: 7), mouthFill);
      case 4:
        final p = Path()
          ..moveTo(44, my)
          ..quadraticBezierTo(47, my + 4, 50, my)
          ..quadraticBezierTo(53, my + 4, 56, my);
        canvas.drawPath(p, line);
      default: // grin with teeth
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(50, my + 1), width: 15, height: 7), const Radius.circular(3.5));
        canvas.drawRRect(r, Paint()..color = Colors.white);
        canvas.drawRRect(r, line..strokeWidth = 1.4);
        canvas.drawLine(Offset(50, my - 2.5), Offset(50, my + 4.5), line..strokeWidth = 1);
    }
  }

  void _extraUnder(Canvas canvas, double y) {
    final kind = c.extra % buddyExtras.length;
    if (kind == 1) {
      final p = Paint()..color = const Color(0xFFFF6B8A).withValues(alpha: 0.45);
      canvas.drawOval(Rect.fromCenter(center: Offset(34, y + 3), width: 9, height: 5), p);
      canvas.drawOval(Rect.fromCenter(center: Offset(66, y + 3), width: 9, height: 5), p);
    } else if (kind == 5) {
      final p = Paint()..color = const Color(0xFFB0643C).withValues(alpha: 0.7);
      for (final o in const [Offset(-17, 1), Offset(-14, 4), Offset(-19, 5), Offset(17, 1), Offset(14, 4), Offset(19, 5)]) {
        canvas.drawCircle(Offset(50 + o.dx, y + o.dy), 0.9, p);
      }
    }
  }

  void _extraOver(Canvas canvas, double y) {
    final kind = c.extra % buddyExtras.length;
    final ey = y - 5;
    final frame = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    switch (kind) {
      case 2: // round glasses
        canvas.drawCircle(Offset(39, ey), 6.5, frame);
        canvas.drawCircle(Offset(61, ey), 6.5, frame);
        canvas.drawLine(Offset(45.5, ey), Offset(54.5, ey), frame);
      case 3: // shades
        final g = Paint()..color = const Color(0xFF111322);
        final l = Path()
          ..addRRect(RRect.fromRectAndCorners(Rect.fromLTWH(30, ey - 5, 17, 9), bottomLeft: const Radius.circular(6), bottomRight: const Radius.circular(6), topLeft: const Radius.circular(2), topRight: const Radius.circular(2)))
          ..addRRect(RRect.fromRectAndCorners(Rect.fromLTWH(53, ey - 5, 17, 9), bottomLeft: const Radius.circular(6), bottomRight: const Radius.circular(6), topLeft: const Radius.circular(2), topRight: const Radius.circular(2)));
        canvas.drawPath(l, g);
        canvas.drawLine(Offset(47, ey - 3), Offset(53, ey - 3), frame..strokeWidth = 2);
        canvas.drawLine(Offset(33, ey - 3), Offset(38, ey - 1), Paint()..color = Colors.white.withValues(alpha: 0.6)..strokeWidth = 1.2);
      case 4: // moustache
        final p = Path()
          ..moveTo(50, y + 2.5)
          ..cubicTo(46, y, 40, y + 1, 37, y + 5)
          ..cubicTo(41, y + 4, 45, y + 6, 50, y + 4.5)
          ..cubicTo(55, y + 6, 59, y + 4, 63, y + 5)
          ..cubicTo(60, y + 1, 54, y, 50, y + 2.5)
          ..close();
        canvas.drawPath(p, Paint()..color = const Color(0xFF3B2A20));
      case 6: // tika
        canvas.drawOval(Rect.fromCenter(center: Offset(50, ey - 8), width: 3.4, height: 6), Paint()..color = const Color(0xFFE5202E));
    }
  }

  void _head(Canvas canvas, Color body) {
    final top = switch (c.body % buddyBodies.length) { 0 => 24.0, 2 => 19.0, 3 => 22.0, 4 => 24.0, _ => 22.0 };
    final ink = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    switch (c.head % buddyHeads.length) {
      case 1: // Dhaka topi: a tall, slanted cap with the dhaka pattern
        final p = Path()
          ..moveTo(36, top + 3)
          ..lineTo(39, top - 12)
          ..quadraticBezierTo(52, top - 16, 63, top - 9)
          ..lineTo(64, top + 3)
          ..quadraticBezierTo(50, top + 6, 36, top + 3)
          ..close();
        canvas.drawPath(p, Paint()..color = const Color(0xFFB4233C));
        canvas.save();
        canvas.clipPath(p);
        final colors = [const Color(0xFF1B1F3B), const Color(0xFFFFC53D), const Color(0xFF12B76A), Colors.white];
        var i = 0;
        for (var x = 30.0; x < 70; x += 4) {
          for (var yy = top - 18; yy < top + 6; yy += 4) {
            final o = Offset(x + ((yy / 4).floor().isEven ? 0 : 2), yy);
            canvas.drawPath(Path()..moveTo(o.dx, o.dy - 1.2)..lineTo(o.dx + 1.2, o.dy)..lineTo(o.dx, o.dy + 1.2)..lineTo(o.dx - 1.2, o.dy)..close(), Paint()..color = colors[i++ % colors.length]);
          }
        }
        canvas.restore();
        canvas.drawPath(p, ink);
      case 2: // Beanie with a pom-pom
        final r = Rect.fromCenter(center: Offset(50, top + 1), width: 36, height: 26);
        final dome = Path()..addArc(r, math.pi, math.pi)..close();
        canvas.drawPath(dome, Paint()..color = const Color(0xFF3B5BDB));
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(31, top - 1, 38, 7), const Radius.circular(3.5)), Paint()..color = const Color(0xFF2B44B0));
        canvas.drawCircle(Offset(50, top - 13), 4.5, Paint()..color = Colors.white);
      case 3: // Crown
        final p = Path()
          ..moveTo(37, top + 2)
          ..lineTo(36, top - 11)
          ..lineTo(43, top - 5)
          ..lineTo(50, top - 14)
          ..lineTo(57, top - 5)
          ..lineTo(64, top - 11)
          ..lineTo(63, top + 2)
          ..close();
        canvas.drawPath(p, Paint()..color = const Color(0xFFFFC53D));
        canvas.drawPath(p, ink..color = const Color(0xFFB7791F));
        for (final o in [Offset(43, top - 1), Offset(50, top - 2), Offset(57, top - 1)]) {
          canvas.drawCircle(o, 1.6, Paint()..color = const Color(0xFFE5484D));
        }
      case 4: // Flower (lali gurans, rhododendron red)
        final c0 = Offset(63, top - 2);
        for (var i = 0; i < 5; i++) {
          final a = math.pi * 2 * i / 5;
          canvas.drawCircle(c0 + Offset(math.cos(a) * 4.2, math.sin(a) * 4.2), 3.6, Paint()..color = const Color(0xFFE5202E));
        }
        canvas.drawCircle(c0, 2.4, Paint()..color = C.lt(0xFFFFD45C));
        canvas.drawPath(Path()..moveTo(c0.dx - 5, c0.dy + 4)..quadraticBezierTo(c0.dx - 10, c0.dy + 6, c0.dx - 12, c0.dy + 2)..quadraticBezierTo(c0.dx - 8, c0.dy, c0.dx - 5, c0.dy + 4), Paint()..color = const Color(0xFF12B76A));
      case 5: // Headphones
        final band = Paint()
          ..color = const Color(0xFF1B1F3B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(Rect.fromCenter(center: Offset(50, top + 22), width: 64, height: 56), math.pi * 1.08, math.pi * 0.84, false, band);
        for (final x in [18.0, 82.0]) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, top + 26), width: 9, height: 15), const Radius.circular(4)), Paint()..color = const Color(0xFFE5484D));
        }
      case 6: // Prayer-flag bandana
        const flags = [Color(0xFF2E6BE6), Colors.white, Color(0xFFE5202E), Color(0xFF12B76A), Color(0xFFFFC53D)];
        final y0 = top + 4;
        canvas.drawPath(Path()..moveTo(24, y0 + 6)..quadraticBezierTo(50, y0 - 4, 76, y0 + 6), Paint()..color = const Color(0xFF5B4636)..style = PaintingStyle.stroke..strokeWidth = 0.8);
        for (var i = 0; i < 5; i++) {
          final t = (i + 0.5) / 5;
          final x = 24 + 52 * t;
          final yy = y0 + 6 - 10 * 4 * t * (1 - t) * 0.5 * 2 + 1;
          canvas.drawRect(Rect.fromLTWH(x - 4.5, yy, 9, 9), Paint()..color = flags[i]);
          canvas.drawRect(Rect.fromLTWH(x - 4.5, yy, 9, 9), Paint()..color = Colors.black.withValues(alpha: 0.15)..style = PaintingStyle.stroke..strokeWidth = 0.5);
        }
      case 7: // Party hat
        final p = Path()
          ..moveTo(40, top + 3)
          ..lineTo(53, top - 20)
          ..lineTo(62, top + 2)
          ..close();
        canvas.drawPath(p, Paint()..color = const Color(0xFFE6399B));
        canvas.save();
        canvas.clipPath(p);
        for (var y = top - 20; y < top + 4; y += 6) {
          canvas.drawLine(Offset(30, y), Offset(70, y + 8), Paint()..color = const Color(0xFFFFC53D)..strokeWidth = 2);
        }
        canvas.restore();
        canvas.drawCircle(Offset(53, top - 21), 3, Paint()..color = const Color(0xFFFFC53D));
    }
  }

  void _heart(Canvas canvas, Offset o, double r, Color color) {
    final p = Path()
      ..moveTo(o.dx, o.dy + r)
      ..cubicTo(o.dx - r * 1.6, o.dy - r * 0.2, o.dx - r * 0.6, o.dy - r * 1.4, o.dx, o.dy - r * 0.4)
      ..cubicTo(o.dx + r * 0.6, o.dy - r * 1.4, o.dx + r * 1.6, o.dy - r * 0.2, o.dx, o.dy + r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  void _star(Canvas canvas, Offset o, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + math.pi * i / 5;
      final rr = i.isEven ? r : r * 0.45;
      final pt = o + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(p..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(BuddyPainter old) => old.c != c || old.bob != bob || old.blink != blink;
}

/// Renders a Buddy to PNG bytes ([px] square).
Future<Uint8List> buddyPng(BuddyConfig c, {int px = 512}) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  BuddyPainter(c).paint(canvas, Size(px.toDouble(), px.toDouble()));
  final img = await rec.endRecording().toImage(px, px);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// The Buddy maker. Pops with the path of a PNG to upload, or null.
class BuddyMakerScreen extends StatefulWidget {
  const BuddyMakerScreen({super.key});

  @override
  State<BuddyMakerScreen> createState() => _BuddyMakerScreenState();
}

class _BuddyMakerScreenState extends State<BuddyMakerScreen> with SingleTickerProviderStateMixin {
  BuddyConfig c = BuddyConfig.random();
  int tab = 0;
  bool saving = false;
  late final anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400), animationBehavior: AnimationBehavior.preserve)..repeat();

  static const tabs = ['Buddy', 'Colour', 'Eyes', 'Mouth', 'Hat', 'Extras', 'Background'];

  @override
  void dispose() {
    anim.dispose();
    super.dispose();
  }

  int _count(int t) => switch (t) {
        0 => buddyBodies.length,
        1 => buddyColors.length,
        2 => buddyEyes.length,
        3 => buddyMouths.length,
        4 => buddyHeads.length,
        5 => buddyExtras.length,
        _ => buddyBackgrounds.length,
      };

  int _value(int t) => switch (t) { 0 => c.body, 1 => c.color, 2 => c.eyes, 3 => c.mouth, 4 => c.head, 5 => c.extra, _ => c.bg };

  BuddyConfig _with(int t, int v) => switch (t) {
        0 => c.copyWith(body: v),
        1 => c.copyWith(color: v),
        2 => c.copyWith(eyes: v),
        3 => c.copyWith(mouth: v),
        4 => c.copyWith(head: v),
        5 => c.copyWith(extra: v),
        _ => c.copyWith(bg: v),
      };

  String? _label(int t, int v) => switch (t) {
        0 => buddyBodies[v],
        2 => buddyEyes[v],
        3 => buddyMouths[v],
        4 => buddyHeads[v],
        5 => buddyExtras[v],
        _ => null,
      };

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      final bytes = await buddyPng(c);
      final path = await platform.writeTemp(bytes, 'buddy-${DateTime.now().millisecondsSinceEpoch}.png', mime: 'image/png');
      if (mounted) Navigator.of(context).pop(path);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final big = math.min(w * 0.62, 280.0);
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        title: const Text('Make your Buddy'),
        actions: [
          TextButton.icon(
            onPressed: () {
              HapticFeedback.mediumImpact();
              setState(() => c = BuddyConfig.random());
            },
            icon: const Text('🎲', style: TextStyle(fontSize: 18)),
            label: const Text('Surprise me'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: 8),
          // Live preview: a gentle bob and the odd blink.
          AnimatedBuilder(
            animation: anim,
            builder: (_, _) {
              final t = anim.value;
              final blink = (t > 0.46 && t < 0.5);
              return Container(
                width: big,
                height: big,
                decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: buddyBackgrounds[c.bg][0].withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12))]),
                child: ClipOval(child: CustomPaint(painter: BuddyPainter(c, bob: math.sin(t * math.pi * 2), blink: blink))),
              );
            },
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text(tabs[i]),
                selected: tab == i,
                showCheckmark: false,
                onSelected: (_) => setState(() => tab = i),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: w < 360 ? 84 : 96, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: _label(tab, 0) == null ? 1 : 0.8),
              itemCount: _count(tab),
              itemBuilder: (_, i) {
                final sel = _value(tab) == i;
                final option = _with(tab, i);
                final label = _label(tab, i);
                return Semantics(
                  button: true,
                  selected: sel,
                  excludeSemantics: true,
                  label: label ?? '${tabs[tab]} ${i + 1}',
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => c = option);
                    },
                    child: Column(children: [
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: sel ? C.groups : Colors.transparent, width: 3),
                          ),
                          padding: const EdgeInsets.all(3),
                          child: ClipOval(
                            child: tab == 1
                                ? DecoratedBox(decoration: BoxDecoration(color: buddyColors[i], shape: BoxShape.circle, border: Border.all(color: Colors.black.withValues(alpha: 0.08), width: 1.5)), child: const SizedBox.expand())
                                : CustomPaint(painter: BuddyPainter(option), child: const SizedBox.expand()),
                          ),
                        ),
                      ),
                      if (label != null) ...[
                        const SizedBox(height: 4),
                        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? C.text : C.text2, fontSize: 12)),
                      ],
                    ]),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Btn(saving ? 'Saving…' : 'Use my Buddy', onPressed: saving ? null : _save),
          ),
        ]),
      ),
    );
  }
}

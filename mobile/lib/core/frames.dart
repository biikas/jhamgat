import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Avatar frames and name styles earned with game points. Drawn like jewellery: metal and gem rings with a bevel,
/// a few with slow light moving round them. They show wherever a person's avatar or name shows.
class FrameStyle {
  const FrameStyle(this.colors, {this.glow, this.spin = false, this.shimmer = false, this.badge, this.double = false});
  final List<Color> colors;
  final Color? glow;
  final bool spin;
  final bool shimmer;

  /// A small medallion at the bottom: 'star' or 'peak'.
  final String? badge;
  final bool double;
  bool get animated => spin || shimmer || glow != null;
}

const frameStyles = <String, FrameStyle>{
  'frame-silver': FrameStyle([Color(0xFF8E949C), Color(0xFFF4F6F8), Color(0xFFA9AFB7), Color(0xFFE3E6EA), Color(0xFF7D838B), Color(0xFFF4F6F8), Color(0xFF8E949C)]),
  'frame-gold': FrameStyle([Color(0xFF8A6516), Color(0xFFF7DE8A), Color(0xFFB8892A), Color(0xFFFFF3C4), Color(0xFF9C7420), Color(0xFFF2D27A), Color(0xFF8A6516)]),
  'frame-rose': FrameStyle([Color(0xFF9C5A4F), Color(0xFFF6C9B9), Color(0xFFB97563), Color(0xFFFBE2D8), Color(0xFFA0614F), Color(0xFFF1BBA8), Color(0xFF9C5A4F)]),
  'frame-emerald': FrameStyle([Color(0xFF05523F), Color(0xFF2FD39B), Color(0xFF0A7B5E), Color(0xFF9AF0CF), Color(0xFF064F3D), Color(0xFF22B985), Color(0xFF05523F)]),
  'frame-sapphire': FrameStyle([Color(0xFF0B2A6F), Color(0xFF4E86F2), Color(0xFF153E9C), Color(0xFFA9C6FF), Color(0xFF0B2A6F), Color(0xFF3A6FE0), Color(0xFF0B2A6F)]),
  'frame-obsidian': FrameStyle([Color(0xFF0B0D12), Color(0xFF3A3F4B), Color(0xFF111318), Color(0xFF5A606C), Color(0xFF0B0D12)], shimmer: true),
  'frame-aurora': FrameStyle([Color(0xFF14C79A), Color(0xFF2F6BFF), Color(0xFF7A5AF8), Color(0xFFE6399B), Color(0xFF14C79A)], spin: true, glow: Color(0xFF6B5CF6)),
  'frame-ember': FrameStyle([Color(0xFF7A1405), Color(0xFFE0401A), Color(0xFFFF8A1F), Color(0xFFFFC54D), Color(0xFFE0401A), Color(0xFF7A1405)], spin: true, glow: Color(0xFFFF6A1F)),
  'frame-glacier': FrameStyle([Color(0xFFA7CFF7), Color(0xFFFFFFFF), Color(0xFF8FC1F5), Color(0xFFF2F8FF), Color(0xFF9CC8F5), Color(0xFFA7CFF7)], shimmer: true),
  'frame-summit': FrameStyle([Color(0xFF2B3A55), Color(0xFFDCE6F2), Color(0xFF5D7394), Color(0xFFFFFFFF), Color(0xFF2B3A55)], badge: 'peak'),
  'frame-champion': FrameStyle([Color(0xFF8A6516), Color(0xFFF7DE8A), Color(0xFFB8892A), Color(0xFFFFF3C4), Color(0xFF8A6516)], shimmer: true, badge: 'star', double: true),
};

/// The ring's width for an avatar of [size].
double frameBand(double size) => math.max(2.2, size * 0.075);

/// Draws [frame] around [child] (which should be [size] minus the band on each side).
class AvatarFrame extends StatefulWidget {
  const AvatarFrame({super.key, required this.frame, required this.size, required this.child});
  final String frame;
  final double size;
  final Widget child;

  @override
  State<AvatarFrame> createState() => _AvatarFrameState();
}

class _AvatarFrameState extends State<AvatarFrame> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  FrameStyle? get _style => frameStyles[widget.frame];

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(AvatarFrame old) {
    super.didUpdateWidget(old);
    if (old.frame != widget.frame) _sync();
  }

  void _sync() {
    final s = _style;
    // Tiny avatars (lists) stay still: motion is for profiles, podiums and the studio.
    final animate = s != null && s.animated && widget.size >= 34;
    if (animate && _c == null) {
      _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
    } else if (!animate && _c != null) {
      _c!.dispose();
      _c = null;
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _style;
    if (s == null) return widget.child;
    Widget paint(double t) => CustomPaint(
          painter: _FramePainter(s, t),
          child: SizedBox(width: widget.size, height: widget.size, child: Center(child: widget.child)),
        );
    if (_c == null) return paint(0.12);
    return AnimatedBuilder(animation: _c!, builder: (_, __) => paint(_c!.value));
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.s, this.t);
  final FrameStyle s;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final band = frameBand(size.width);
    final r = size.width / 2 - band / 2;
    if (s.glow != null) {
      final pulse = 0.32 + 0.12 * math.sin(t * math.pi * 6);
      canvas.drawCircle(c, size.width / 2, Paint()
        ..color = s.glow!.withValues(alpha: pulse)
        ..maskFilter = MaskFilter.blur(BlurStyle.outer, band * 1.6));
    }
    final rect = Rect.fromCircle(center: c, radius: r);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = band
      ..shader = SweepGradient(colors: s.colors, transform: GradientRotation(s.spin ? t * 2 * math.pi : -0.6)).createShader(rect);
    canvas.drawCircle(c, r, ring);
    if (s.double) {
      canvas.drawCircle(c, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, band * 0.18)
        ..color = const Color(0xFF5E4410).withValues(alpha: 0.7));
    }
    // Bevel: a light inner edge and a dark outer edge, so it reads as a solid ring.
    canvas.drawCircle(c, r - band / 2 + 0.4, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.65));
    canvas.drawCircle(c, r + band / 2 - 0.4, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.black.withValues(alpha: 0.28));
    if (s.shimmer) {
      final a = t * 2 * math.pi;
      canvas.drawArc(rect, a, 0.9, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = band * 0.7
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.85), Colors.white.withValues(alpha: 0)],
          stops: const [0, 0.5, 1],
          startAngle: a,
          endAngle: a + 0.9,
        ).createShader(rect));
    }
    if (s.badge != null && size.width >= 30) {
      final br = math.max(5.5, size.width * 0.13);
      final bc = Offset(c.dx, c.dy + r);
      canvas.drawCircle(bc, br, Paint()..shader = LinearGradient(colors: [s.colors[1], s.colors[0]], begin: Alignment.topCenter, end: Alignment.bottomCenter).createShader(Rect.fromCircle(center: bc, radius: br)));
      canvas.drawCircle(bc, br, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.9));
      final p = Path();
      final k = br * 0.62;
      if (s.badge == 'star') {
        for (var i = 0; i < 10; i++) {
          final ang = -math.pi / 2 + i * math.pi / 5;
          final rr = i.isEven ? k : k * 0.45;
          final pt = bc + Offset(math.cos(ang) * rr, math.sin(ang) * rr);
          i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
        }
      } else {
        p
          ..moveTo(bc.dx - k, bc.dy + k * 0.55)
          ..lineTo(bc.dx - k * 0.25, bc.dy - k * 0.6)
          ..lineTo(bc.dx + 0.05 * k, bc.dy - k * 0.05)
          ..lineTo(bc.dx + k * 0.35, bc.dy - k * 0.4)
          ..lineTo(bc.dx + k, bc.dy + k * 0.55);
      }
      p.close();
      canvas.drawPath(p, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_FramePainter o) => o.t != t || o.s != s;
}

/// Name styles: metallic or jewel-toned gradients on the person's name.
const nameStyles = <String, List<Color>>{
  'name-gold': [Color(0xFF9A7410), Color(0xFFE2B84A), Color(0xFF9A7410)],
  'name-aurora': [Color(0xFF0A8F78), Color(0xFF2F6BFF), Color(0xFF7A5AF8)],
  'name-ember': [Color(0xFFB4310A), Color(0xFFF0701A), Color(0xFFC81E1E)],
  'name-summit': [Color(0xFF334155), Color(0xFF7189AA), Color(0xFF334155)],
};

/// Wraps a name [child] in the person's name style, if they have one.
Widget styledName(String? style, Widget child) {
  final base = nameStyles[style];
  if (base == null) return child;
  // Dark mode: lift the darker stops so the name still reads on a dark background.
  final colors = C.dark ? [for (final c in base) Color.lerp(c, Colors.white, 0.35)!] : base;
  return ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (b) => LinearGradient(colors: colors).createShader(Rect.fromLTWH(0, 0, b.width, b.height)),
    child: child,
  );
}

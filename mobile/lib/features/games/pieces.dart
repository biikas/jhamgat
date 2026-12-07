import 'package:flutter/material.dart';

/// Chess pieces drawn from vector outlines (45 × 45 units), so they're crisp at any size.

const _pieceSvg = {
  'P': ['M22.5 9a4 4 0 0 0-3.2 6.4A7 7 0 0 0 16 21.5c0 2 1 3.8 2.5 5-3 1-7.5 5.7-7.5 13.5h23c0-7.8-4.5-12.5-7.5-13.5 1.5-1.2 2.5-3 2.5-5a7 7 0 0 0-3.3-6.1A4 4 0 0 0 22.5 9z'],
  'R': ['M9 39h27v-3H9zm3-3v-4h21v4zm-1-22V9h4v2h5V9h5v2h5V9h4v5', 'M34 14l-3 3H14l-3-3', 'M31 17v12.5H14V17', 'M31 29.5l1.5 2.5h-20l1.5-2.5', 'M11 14h23'],
  'N': ['M22 10c10.5 1 16.5 8 16 29H15c0-9 10-6.5 8-21', 'M24 18c.4 2.9-5.6 7.4-8 9-3 2-2.8 4.3-5 4-1-.9 1.4-3 0-3-1 0 .2 1.2-1 2-1 0-4 1-4-4 0-2 6-12 6-12s1.9-1.9 2-3.5c-.7-1-.5-2-.5-3 1-1 3 2.5 3 2.5h2s.8-2 2.5-3c1 0 1 3 1 3'],
  'B': [
    'M9 36c3.4-1 10.1.4 13.5-2 3.4 2.4 10.1 1 13.5 2 0 0 1.6.5 3 2-.7 1-1.6 1-3 .5-3.4-1-10.1.5-13.5-1-3.4 1.5-10.1 0-13.5 1-1.4.5-2.3.5-3-.5 1.4-1.9 3-2 3-2z',
    'M15 32c2.5 2.5 12.5 2.5 15 0 .5-1.5 0-2 0-2 0-2.5-2.5-4-2.5-4 5.5-1.5 6-11.5-5-15.5-11 4-10.5 14-5 15.5 0 0-2.5 1.5-2.5 4 0 0-.5.5 0 2z',
    'M25 8a2.5 2.5 0 1 1-5 0 2.5 2.5 0 1 1 5 0z'
  ],
  'Q': [
    'M9 26c8.5-1.5 21-1.5 27 0l2.5-12.5L31 25l-.3-14.1-5.2 13.6-3-14.5-3 14.5-5.2-13.6L14 25 6.5 13.5z',
    'M9 26c0 2 1.5 2 2.5 4 1 1.5 1 1 .5 3.5-1.5 1-1 2.5-1 2.5-1.5 1.5 0 2.5 0 2.5 6.5 1 16.5 1 23 0 0 0 1.5-1 0-2.5 0 0 .5-1.5-1-2.5-.5-2.5-.5-2 .5-3.5 1-2 2.5-2 2.5-4-8.5-1.5-18.5-1.5-27 0z',
    'M8 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0z', 'M16 9a2 2 0 1 1-4 0 2 2 0 1 1 4 0z', 'M24.5 8a2 2 0 1 1-4 0 2 2 0 1 1 4 0z',
    'M33 9a2 2 0 1 1-4 0 2 2 0 1 1 4 0z', 'M41 12a2 2 0 1 1-4 0 2 2 0 1 1 4 0z'
  ],
  'K': [
    'M22.5 11.6V6M20 8h5',
    'M22.5 25s4.5-7.5 3-10.5c0 0-1-2.5-3-2.5s-3 2.5-3 2.5c-1.5 3 3 10.5 3 10.5',
    'M11.5 37c5.5 3.5 15.5 3.5 21 0v-7s9-4.5 6-10.5c-4-6.5-13.5-3.5-16 4V27v-3.5c-3.5-7.5-13-10.5-16-4-3 6 5 10 5 10z'
  ],
};

final Map<String, List<Path>> _paths = {};

List<Path> _piecePaths(String kind) => _paths.putIfAbsent(kind, () => [for (final d in _pieceSvg[kind]!) parseSvgPath(d)]);

class PieceView extends StatelessWidget {
  const PieceView(this.piece, {super.key, required this.size});

  /// 'P', 'n', … (uppercase = white).
  final String piece;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _PiecePainter(piece));
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(this.piece);
  final String piece;

  @override
  void paint(Canvas canvas, Size size) {
    final white = piece.toUpperCase() == piece;
    final k = size.width / 45;
    canvas.save();
    canvas.scale(k);
    final fill = Paint()..color = white ? const Color(0xFFFFFFFF) : const Color(0xFF26222E);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = white ? const Color(0xFF1F1A2B) : const Color(0xFF0B0812);
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    final paths = _piecePaths(piece.toUpperCase());
    for (final p in paths) {
      canvas.drawPath(p.shift(const Offset(0, 1.2)), shadow);
    }
    for (final p in paths) {
      canvas.drawPath(p, fill);
      canvas.drawPath(p, stroke);
    }
    if (!white) {
      // A soft highlight line on dark pieces so their shape reads on dark squares.
      final hl = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = Colors.white.withValues(alpha: 0.28);
      canvas.drawPath(paths.last.shift(const Offset(0, -0.6)), hl);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PiecePainter o) => o.piece != piece;
}

/// A small SVG path reader (M L H V C S Q T A Z, absolute and relative).
Path parseSvgPath(String d) {
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  var cmd = 'M';
  double x = 0, y = 0, sx = 0, sy = 0, cx = 0, cy = 0;
  String prev = '';
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (isCmd(tokens[i])) {
      cmd = tokens[i++];
    }
    final rel = cmd.toLowerCase() == cmd;
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + n();
        y = oy + n();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
        prev = 'M';
        continue;
      case 'L':
        x = ox + n();
        y = oy + n();
        path.lineTo(x, y);
      case 'H':
        x = ox + n();
        path.lineTo(x, y);
      case 'V':
        y = oy + n();
        path.lineTo(x, y);
      case 'C':
        final x1 = ox + n(), y1 = oy + n(), x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
      case 'S':
        final x1 = 'CS'.contains(prev) ? 2 * x - cx : x, y1 = 'CS'.contains(prev) ? 2 * y - cy : y;
        final x2 = ox + n(), y2 = oy + n();
        x = ox + n();
        y = oy + n();
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x2;
        cy = y2;
      case 'Q':
        final x1 = ox + n(), y1 = oy + n();
        x = ox + n();
        y = oy + n();
        path.quadraticBezierTo(x1, y1, x, y);
        cx = x1;
        cy = y1;
      case 'T':
        final x1 = 'QT'.contains(prev) ? 2 * x - cx : x, y1 = 'QT'.contains(prev) ? 2 * y - cy : y;
        x = ox + n();
        y = oy + n();
        path.quadraticBezierTo(x1, y1, x, y);
        cx = x1;
        cy = y1;
      case 'A':
        final rx = n(), ry = n(), rot = n();
        final large = tokens[i++] == '1';
        final sweep = tokens[i++] == '1';
        x = ox + n();
        y = oy + n();
        path.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rot, largeArc: large, clockwise: sweep);
      case 'Z':
        path.close();
        x = sx;
        y = sy;
    }
    prev = cmd.toUpperCase();
  }
  return path;
}

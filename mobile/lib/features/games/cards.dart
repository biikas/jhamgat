import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Real playing cards, drawn as vectors: corner indices at both ends, proper pip layouts for 2–10,
/// a single large ace, and framed court cards. Cards are 'AS', 'TD', '7C', 'QH' (rank then suit).

const cardRed = Color(0xFFB3261E);
const cardBlack = Color(0xFF16181D);
const _face = Color(0xFFFCFBF8);

String _rank(String c) => c[0] == 'T' ? '10' : c[0];
bool _red(String c) => c[1] == 'H' || c[1] == 'D';

/// A suit symbol as a path filling the unit square (0..1).
Path suitPath(String suit) {
  final p = Path();
  switch (suit) {
    case 'H':
      p.moveTo(0.5, 0.95);
      p.cubicTo(0.18, 0.70, 0.0, 0.50, 0.03, 0.30);
      p.cubicTo(0.06, 0.08, 0.38, 0.0, 0.5, 0.24);
      p.cubicTo(0.62, 0.0, 0.94, 0.08, 0.97, 0.30);
      p.cubicTo(1.0, 0.50, 0.82, 0.70, 0.5, 0.95);
    case 'D':
      p.moveTo(0.5, 0.0);
      p.quadraticBezierTo(0.70, 0.28, 0.90, 0.5);
      p.quadraticBezierTo(0.70, 0.72, 0.5, 1.0);
      p.quadraticBezierTo(0.30, 0.72, 0.10, 0.5);
      p.quadraticBezierTo(0.30, 0.28, 0.5, 0.0);
    case 'S':
      p.moveTo(0.5, 0.02);
      p.cubicTo(0.82, 0.28, 1.0, 0.44, 0.97, 0.62);
      p.cubicTo(0.94, 0.82, 0.66, 0.86, 0.54, 0.70);
      p.quadraticBezierTo(0.58, 0.88, 0.72, 0.98);
      p.lineTo(0.28, 0.98);
      p.quadraticBezierTo(0.42, 0.88, 0.46, 0.70);
      p.cubicTo(0.34, 0.86, 0.06, 0.82, 0.03, 0.62);
      p.cubicTo(0.0, 0.44, 0.18, 0.28, 0.5, 0.02);
    default: // clubs
      p.addOval(Rect.fromCircle(center: const Offset(0.5, 0.27), radius: 0.22));
      p.addOval(Rect.fromCircle(center: const Offset(0.25, 0.58), radius: 0.22));
      p.addOval(Rect.fromCircle(center: const Offset(0.75, 0.58), radius: 0.22));
      p.addRect(const Rect.fromLTWH(0.42, 0.35, 0.16, 0.3));
      p.moveTo(0.46, 0.6);
      p.quadraticBezierTo(0.44, 0.88, 0.28, 0.98);
      p.lineTo(0.72, 0.98);
      p.quadraticBezierTo(0.56, 0.88, 0.54, 0.6);
      p.close();
  }
  return p;
}

void drawSuit(Canvas canvas, String suit, Offset center, double size, Color color, {bool flip = false}) {
  canvas.save();
  canvas.translate(center.dx, center.dy);
  if (flip) canvas.rotate(math.pi);
  canvas.translate(-size / 2, -size / 2);
  canvas.scale(size);
  canvas.drawPath(suitPath(suit), Paint()..color = color..isAntiAlias = true);
  canvas.restore();
}

/// Pip positions (x, y in 0..1 of the pip area) for 2–10, standard layouts.
const _pips = <int, List<(double, double)>>{
  2: [(0.5, 0.0), (0.5, 1.0)],
  3: [(0.5, 0.0), (0.5, 0.5), (0.5, 1.0)],
  4: [(0, 0), (1, 0), (0, 1), (1, 1)],
  5: [(0, 0), (1, 0), (0.5, 0.5), (0, 1), (1, 1)],
  6: [(0, 0), (1, 0), (0, 0.5), (1, 0.5), (0, 1), (1, 1)],
  7: [(0, 0), (1, 0), (0.5, 0.25), (0, 0.5), (1, 0.5), (0, 1), (1, 1)],
  8: [(0, 0), (1, 0), (0.5, 0.25), (0, 0.5), (1, 0.5), (0.5, 0.75), (0, 1), (1, 1)],
  9: [(0, 0), (1, 0), (0, 1 / 3), (1, 1 / 3), (0.5, 0.5), (0, 2 / 3), (1, 2 / 3), (0, 1), (1, 1)],
  10: [(0, 0), (1, 0), (0.5, 1 / 6), (0, 1 / 3), (1, 1 / 3), (0, 2 / 3), (1, 2 / 3), (0.5, 5 / 6), (0, 1), (1, 1)],
};

class PlayingCard extends StatelessWidget {
  const PlayingCard(this.card, {super.key, this.width = 58, this.height = 82, this.dim = false});
  final String card;
  final double width, height;
  final bool dim;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, height), painter: _CardPainter(card, dim));
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.card, this.dim);
  final String card;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.08));
    canvas.drawRRect(rr.shift(const Offset(0, 1.5)), Paint()..color = Colors.black.withValues(alpha: 0.35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));
    canvas.drawRRect(rr, Paint()..color = _face);
    canvas.drawRRect(rr.deflate(0.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0xFFD8D3C8));

    final color = _red(card) ? cardRed : cardBlack;
    final suit = card[1];
    final rank = _rank(card);

    // corner index, top-left and (rotated) bottom-right
    void corner(bool flip) {
      canvas.save();
      if (flip) {
        canvas.translate(w, h);
        canvas.rotate(math.pi);
      }
      final tp = TextPainter(
        text: TextSpan(
          text: rank,
          style: TextStyle(color: color, fontSize: w * (rank == '10' ? 0.22 : 0.25), fontWeight: FontWeight.w700, fontFamily: 'serif', height: 1, letterSpacing: rank == '10' ? -1 : 0),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final cx = w * 0.14;
      tp.paint(canvas, Offset(cx - tp.width / 2, h * 0.045));
      drawSuit(canvas, suit, Offset(cx, h * 0.045 + tp.height + w * 0.09), w * 0.15, color);
      canvas.restore();
    }

    corner(false);
    corner(true);

    // centre
    final area = Rect.fromLTRB(w * 0.29, h * 0.15, w * 0.71, h * 0.85);
    final n = int.tryParse(rank);
    if (rank == 'A') {
      drawSuit(canvas, suit, rect.center, w * (suit == 'S' ? 0.5 : 0.4), color);
    } else if (n != null) {
      final pip = w * (n >= 9 ? 0.17 : 0.19);
      for (final (x, y) in _pips[n]!) {
        final c = Offset(area.left + x * area.width, area.top + pip * 0.5 + y * (area.height - pip));
        drawSuit(canvas, suit, c, pip, color, flip: y > 0.5);
      }
    } else {
      // court card: a framed panel with the letter and suit, in the card's colour
      final frame = RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.25, h * 0.14, w * 0.75, h * 0.86), Radius.circular(w * 0.04));
      canvas.drawRRect(frame, Paint()..color = color.withValues(alpha: 0.06));
      canvas.drawRRect(frame, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = color.withValues(alpha: 0.55));
      canvas.drawRRect(frame.deflate(2.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 0.6..color = color.withValues(alpha: 0.35));
      final tp = TextPainter(
        text: TextSpan(text: rank, style: TextStyle(color: color, fontSize: w * 0.36, fontWeight: FontWeight.w600, fontFamily: 'serif', height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(w / 2 - tp.width / 2, h * 0.5 - tp.height * 0.78));
      drawSuit(canvas, suit, Offset(w / 2, h * 0.64), w * 0.17, color);
    }
    if (dim) canvas.drawRRect(rr, Paint()..color = const Color(0xFF0B1512).withValues(alpha: 0.45));
  }

  @override
  bool shouldRepaint(covariant _CardPainter o) => o.card != card || o.dim != dim;
}

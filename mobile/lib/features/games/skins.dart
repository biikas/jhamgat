import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Chess boards and card backs (free ones, and ones unlocked with points). The choice is kept on this phone.

const boardColors = <String, (Color, Color, String)>{
  'board-jhamgat': (Color(0xFFEAF4F0), Color(0xFF6FA897), 'Jhamgat'),
  'board-classic': (Color(0xFFEEEED2), Color(0xFF769656), 'Tournament'),
  'board-wood': (Color(0xFFF0D9B5), Color(0xFFB58863), 'Walnut'),
  'board-marble': (Color(0xFFEDEDEF), Color(0xFF9EA3AD), 'Marble'),
  'board-slate': (Color(0xFFDCE3EA), Color(0xFF5B6B7D), 'Slate'),
};

const cardBacks = <String, (List<Color>, String)>{
  'cards-teal': ([Color(0xFF07705E), Color(0xFF14C79A)], 'Jhamgat teal'),
  'cards-navy': ([Color(0xFF15213D), Color(0xFF34507F)], 'Navy'),
  'cards-dhaka': ([Color(0xFF8F1D14), Color(0xFFD4372A)], 'Dhaka'),
  'cards-night': ([Color(0xFF070B18), Color(0xFF2A3157)], 'Midnight'),
  'cards-gold': ([Color(0xFF7A5A14), Color(0xFFE8C766)], 'Gold foil'),
};

class Skins {
  static String board = 'board-jhamgat';
  static String cards = 'cards-teal';

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    board = p.getString('games.board') ?? board;
    cards = p.getString('games.cards') ?? cards;
    if (!boardColors.containsKey(board)) board = 'board-jhamgat';
    if (!cardBacks.containsKey(cards)) cards = 'cards-teal';
  }

  static Future<void> setBoard(String id) async {
    board = id;
    (await SharedPreferences.getInstance()).setString('games.board', id);
  }

  static Future<void> setCards(String id) async {
    cards = id;
    (await SharedPreferences.getInstance()).setString('games.cards', id);
  }
}

/// The back of a playing card.
class CardBack extends StatelessWidget {
  const CardBack({super.key, required this.id, this.width = 44, this.height = 62});
  final String id;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final (colors, _) = cardBacks[id] ?? cardBacks['cards-teal']!;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(width * 0.12),
        border: Border.all(color: Colors.white, width: math.max(1.5, width * 0.05)),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(width * 0.08),
        child: CustomPaint(painter: _BackPainter(id, colors)),
      ),
    );
  }
}

class _BackPainter extends CustomPainter {
  _BackPainter(this.id, this.colors);
  final String id;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(rect));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: id == 'cards-gold' ? 0.45 : 0.22);
    if (id == 'cards-dhaka') {
      // Dhaka weave: small diamonds in rows.
      const s = 7.0;
      for (var y = -s; y < size.height + s; y += s) {
        for (var x = -s; x < size.width + s; x += s) {
          final o = ((y / s).round().isEven) ? 0.0 : s / 2;
          final p = Path()
            ..moveTo(x + o, y - s / 2)
            ..lineTo(x + o + s / 2, y)
            ..lineTo(x + o, y + s / 2)
            ..lineTo(x + o - s / 2, y)
            ..close();
          canvas.drawPath(p, line);
        }
      }
    } else if (id == 'cards-night') {
      final r = math.Random(7);
      for (var i = 0; i < 18; i++) {
        canvas.drawCircle(Offset(r.nextDouble() * size.width, r.nextDouble() * size.height), r.nextDouble() * 0.9 + 0.3, Paint()..color = Colors.white.withValues(alpha: 0.7));
      }
    } else {
      // Fine diagonal guilloché lines.
      for (var x = -size.height; x < size.width; x += 5) {
        canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), line);
      }
    }
    final inset = rect.deflate(size.width * 0.12);
    canvas.drawRRect(RRect.fromRectAndRadius(inset, Radius.circular(size.width * 0.06)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.55));
    // Jhamgat monogram in the middle.
    final tp = TextPainter(
      text: TextSpan(text: 'J', style: TextStyle(fontFamily: 'JhamgatWordmark', fontSize: size.width * 0.42, color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, size.center(Offset(-tp.width / 2, -tp.height / 2)));
  }

  @override
  bool shouldRepaint(_BackPainter o) => o.id != id;
}

/// A small 4 × 4 board preview for the studio and setup.
class BoardPreview extends StatelessWidget {
  const BoardPreview({super.key, required this.id, this.size = 52});
  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (light, dark, _) = boardColors[id] ?? boardColors['board-jhamgat']!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.16),
      child: SizedBox.square(
        dimension: size,
        child: Column(children: [
          for (var r = 0; r < 4; r++)
            Expanded(child: Row(children: [for (var c = 0; c < 4; c++) Expanded(child: Container(color: (r + c).isEven ? light : dark))])),
        ]),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'trek_data.dart';

/// Teer (तीर, "arrow"): every arrow is a line through the grid with a head. Tap one and it slides out the way
/// it points, following its own line, if nothing is in the way. A blocked arrow bumps back and costs a heart.
/// Clear the board to finish the level. Levels are built backwards from an empty board, so every one is solvable.

const _ink = Color(0xFF1B1F2A);
const _paper = Color(0xFFF7F6F2);
const _dot = Color(0xFFD9D6CE);
const _go = Color(0xFF0E9F7E);
const _bad = Color(0xFFE5484D);

const _dx = [0, 1, 0, -1];
const _dy = [-1, 0, 1, 0];

class _Arrow {
  _Arrow(this.id, this.cells, this.dir);
  final int id;
  final List<math.Point<int>> cells; // tail first, head last
  final int dir;
  bool gone = false;
  math.Point<int> get head => cells.last;
}

class _Motion {
  _Motion(this.arrow, this.start, this.dist, {required this.bounce, this.blocker});
  final _Arrow arrow;
  final Duration start;
  final double dist; // cells travelled forward (exit) or to the blocker (bounce)
  final bool bounce;
  final _Arrow? blocker;
}

class TeerLevel {
  TeerLevel(this.cols, this.rows, this.arrows);
  final int cols, rows;
  final List<_Arrow> arrows;

  static TeerLevel build(int level) {
    final r = math.Random(level * 7919 + 13);
    final cols = (6 + level * 0.3).clamp(6, 14).round();
    final rows = (cols * 1.45).round();
    final maxLen = (5 + level ~/ 4).clamp(5, 14);
    final occ = <math.Point<int>, int>{};
    final arrows = <_Arrow>[];
    bool inside(math.Point<int> p) => p.x >= 0 && p.y >= 0 && p.x < cols && p.y < rows;

    for (var tries = 0; tries < 6000; tries++) {
      final head = math.Point(r.nextInt(cols), r.nextInt(rows));
      if (occ.containsKey(head)) continue;
      final dir = r.nextInt(4);
      // The way out must be clear of every arrow already placed (those leave after this one).
      final ray = <math.Point<int>>{};
      var q = math.Point(head.x + _dx[dir], head.y + _dy[dir]);
      var clear = true;
      while (inside(q)) {
        if (occ.containsKey(q)) {
          clear = false;
          break;
        }
        ray.add(q);
        q = math.Point(q.x + _dx[dir], q.y + _dy[dir]);
      }
      if (!clear) continue;
      // Grow the body backwards from the head with a few turns.
      final body = <math.Point<int>>[head];
      var cur = head;
      var d = (dir + 2) % 4; // first step goes straight back
      final want = 3 + r.nextInt(maxLen - 2);
      while (body.length < want) {
        final opts = <int>[d, d, (d + 1) % 4, (d + 3) % 4]..shuffle(r);
        var moved = false;
        for (final nd in opts) {
          if (body.length == 1 && nd != (dir + 2) % 4) continue;
          final n = math.Point(cur.x + _dx[nd], cur.y + _dy[nd]);
          if (!inside(n) || occ.containsKey(n) || ray.contains(n) || body.contains(n)) continue;
          body.add(n);
          cur = n;
          d = nd;
          moved = true;
          break;
        }
        if (!moved) break;
      }
      if (body.length < 2) continue;
      final a = _Arrow(arrows.length, body.reversed.toList(), dir);
      for (final c in a.cells) {
        occ[c] = a.id;
      }
      arrows.add(a);
    }
    return TeerLevel(cols, rows, arrows);
  }
}

class TeerScreen extends StatefulWidget {
  const TeerScreen({super.key, this.level});
  final int? level;

  @override
  State<TeerScreen> createState() => _TeerScreenState();
}

class _TeerScreenState extends State<TeerScreen> with SingleTickerProviderStateMixin {
  late int level;
  late TeerLevel board;
  int hearts = 3, mistakes = 0, hintsLeft = 2;
  bool over = false;
  int? hintId;
  final motions = <_Motion>[];
  late final Ticker ticker = createTicker(_tick);
  Duration now = Duration.zero;
  final flash = <int, Duration>{}; // arrow id -> when it was hit

  static const speed = 15.0; // cells per second

  @override
  void initState() {
    super.initState();
    level = widget.level ?? ((Points.me?['trekLevel'] as num?)?.toInt() ?? 1);
    _start();
    ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    super.dispose();
  }

  void _tick(Duration t) {
    now = t;
    motions.removeWhere((m) => (t - m.start).inMilliseconds > _duration(m) + 40);
    flash.removeWhere((_, at) => (t - at).inMilliseconds > 500);
    if (motions.isNotEmpty || flash.isNotEmpty || hintId != null) setState(() {});
  }

  int _duration(_Motion m) => m.bounce
      ? (2 * (m.dist / speed * 1000).clamp(60.0, 2000.0) + 160).round()
      : ((m.dist + m.arrow.cells.length + 3) / speed * 1000 + 300).round();

  void _start([int? lv]) {
    setState(() {
      if (lv != null) level = lv;
      board = TeerLevel.build(level);
      hearts = 3;
      mistakes = 0;
      hintsLeft = 2;
      over = false;
      hintId = null;
      motions.clear();
    });
  }

  int get left => board.arrows.where((a) => !a.gone).length;

  /// Distance to the first arrow in the way (null if the way out is clear) and that arrow.
  (int?, _Arrow?) _blocked(_Arrow a) {
    final at = <math.Point<int>, _Arrow>{
      for (final o in board.arrows)
        if (!o.gone && o != a)
          for (final c in o.cells) c: o,
    };
    var q = a.head;
    var n = 0;
    while (true) {
      q = math.Point(q.x + _dx[a.dir], q.y + _dy[a.dir]);
      n++;
      if (q.x < 0 || q.y < 0 || q.x >= board.cols || q.y >= board.rows) return (null, null);
      final o = at[q];
      if (o != null) return (n, o);
    }
  }

  void _tapCell(math.Point<int> p) {
    if (over) return;
    final a = board.arrows.where((x) => !x.gone && x.cells.contains(p)).firstOrNull;
    if (a == null || motions.any((m) => m.arrow == a)) return;
    final (dist, blocker) = _blocked(a);
    if (hintId == a.id) hintId = null;
    if (dist == null) {
      HapticFeedback.lightImpact();
      a.gone = true;
      final toEdge = switch (a.dir) { 0 => a.head.y + 1, 1 => board.cols - a.head.x, 2 => board.rows - a.head.y, _ => a.head.x + 1 };
      motions.add(_Motion(a, now, toEdge + 1.0, bounce: false));
      setState(() {});
      if (left == 0) Future.delayed(const Duration(milliseconds: 650), _win);
    } else {
      HapticFeedback.heavyImpact();
      motions.add(_Motion(a, now, dist - 0.55, bounce: true, blocker: blocker));
      flash[a.id] = now;
      if (blocker != null) flash[blocker.id] = now;
      setState(() {
        hearts--;
        mistakes++;
      });
      if (hearts <= 0) Future.delayed(const Duration(milliseconds: 450), _lose);
    }
  }

  void _hint() {
    if (hintsLeft == 0 || over) return;
    final free = board.arrows.where((a) => !a.gone && _blocked(a).$1 == null).toList();
    if (free.isEmpty) return;
    setState(() {
      hintsLeft--;
      hintId = free.first.id;
    });
  }

  // ------------------------------------------------------------ end states

  Future<void> _lose() async {
    if (!mounted) return;
    over = true;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Out of hearts'),
        content: Text('$left arrows to go. Get 3 more hearts for 100 points and carry on?'),
        actions: [
          TextButton(
              onPressed: () {
                Navigator.pop(c);
                _start();
              },
              child: const Text('Start again')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _ink),
            onPressed: Points.balance < 100
                ? null
                : () async {
                    Navigator.pop(c);
                    try {
                      Points.set(await apiOf(context).post('/api/games/me/rescue'));
                      setState(() {
                        hearts = 3;
                        over = false;
                      });
                    } catch (e) {
                      if (mounted) toast(context, e.toString());
                    }
                  },
            child: Text(Points.balance < 100 ? 'Need 100 points' : '3 hearts · 100 points'),
          ),
        ],
      ),
    );
  }

  Future<void> _win() async {
    if (!mounted || over) return;
    over = true;
    final stars = mistakes == 0 ? 3 : mistakes == 1 ? 2 : 1;
    var pts = 0;
    var newLevel = level + 1;
    try {
      final r = await apiOf(context).post('/api/games/me/level', {'level': level, 'stars': stars});
      pts = (r['points'] as num).toInt();
      newLevel = (r['trekLevel'] as num).toInt();
      Points.set(r['me']);
    } catch (_) {}
    if (!mounted) return;
    final reached = stopIndex(newLevel) > stopIndex(level) ? trekStops[stopIndex(newLevel)] : null;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 26, 22, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('LEVEL $level', style: T.lab.copyWith(color: C.text2, letterSpacing: 2)),
            const SizedBox(height: 4),
            Text(stars == 3 ? 'Perfect' : 'Cleared', style: T.t1.copyWith(fontSize: 30, color: _ink)),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 3; i++)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 350 + i * 170),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Icon(Icons.star_rounded, size: 50, color: i < stars ? const Color(0xFFF5B300) : const Color(0xFFE6E3DC)),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            Text(mistakes == 0 ? 'No mistakes' : '$mistakes mistake${mistakes == 1 ? '' : 's'}', style: T.cap),
            if (reached != null) ...[
              const SizedBox(height: 12),
              Note(tone: Tone.ok, text: 'You reached ${reached.$1}.${reached.$3 != null ? ' Unlocked: ${reached.$3}.' : ''}'),
            ],
            if (pts > 0) ...[
              const SizedBox(height: 10),
              Text('+$pts points', style: T.body.copyWith(fontWeight: FontWeight.w800, color: const Color(0xFFB54708))),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _ink, padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () {
                  Navigator.pop(c);
                  _start(level + 1);
                },
                child: const Text('Next level', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: _ink),
              onPressed: () => SharePlus.instance.share(ShareParams(
                text: 'Level $level of Teer on Jhamgat ${'★' * stars}. I\'m at ${stopName(newLevel)} on the Everest trek. Can you beat me? https://jhamgat.com',
              )),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: const Text('Share'),
            ),
          ]),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final total = board.arrows.length;
    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
            child: Row(children: [
              const BackButton(color: _ink),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Level $level', style: T.t2.copyWith(color: _ink, fontSize: 19)),
                  Text('Teer · ${stopName(level)}', style: T.cap.copyWith(fontSize: 12)),
                ]),
              ),
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: AnimatedScale(
                    scale: i < hearts ? 1 : 0.8,
                    duration: const Duration(milliseconds: 250),
                    child: Icon(i < hearts ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: i < hearts ? _bad : _dot, size: 26),
                  ),
                ),
              const SizedBox(width: 6),
              IconButton(tooltip: 'Start again', onPressed: () => _start(), icon: const Icon(Icons.refresh_rounded, color: _ink)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : (total - left) / total,
                minHeight: 5,
                backgroundColor: const Color(0xFFE9E6DF),
                valueColor: const AlwaysStoppedAnimation(_go),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
              child: LayoutBuilder(builder: (context, box) {
                final cell = math.min(box.maxWidth / board.cols, box.maxHeight / board.rows);
                final size = Size(cell * board.cols, cell * board.rows);
                return Center(
                  child: GestureDetector(
                    onTapUp: (d) => _tapCell(math.Point((d.localPosition.dx / cell).floor(), (d.localPosition.dy / cell).floor())),
                    child: CustomPaint(
                      size: size,
                      painter: _TeerPainter(board, motions, now, flash, hintId, cell),
                    ),
                  ),
                );
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(children: [
              Expanded(
                child: Text('$left arrow${left == 1 ? '' : 's'} left', style: T.body.copyWith(color: C.text2, fontWeight: FontWeight.w700)),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ink,
                  side: const BorderSide(color: Color(0xFFDAD6CC)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: hintsLeft > 0 && !over ? _hint : null,
                icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
                label: Text('Hint · $hintsLeft'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _TeerPainter extends CustomPainter {
  _TeerPainter(this.board, this.motions, this.now, this.flash, this.hintId, this.cell);
  final TeerLevel board;
  final List<_Motion> motions;
  final Duration now;
  final Map<int, Duration> flash;
  final int? hintId;
  final double cell;

  Offset _c(num x, num y) => Offset((x + 0.5) * cell, (y + 0.5) * cell);

  @override
  void paint(Canvas canvas, Size size) {
    // dot grid
    final dot = Paint()..color = _dot;
    final busy = <math.Point<int>>{
      for (final a in board.arrows)
        if (!a.gone) ...a.cells,
    };
    for (var y = 0; y < board.rows; y++) {
      for (var x = 0; x < board.cols; x++) {
        if (!busy.contains(math.Point(x, y))) canvas.drawCircle(_c(x, y), cell * 0.06, dot);
      }
    }
    final moving = {for (final m in motions) m.arrow.id: m};
    for (final a in board.arrows) {
      final m = moving[a.id];
      if (a.gone && m == null) continue;
      var s = 0.0;
      var opacity = 1.0;
      if (m != null) {
        final ms = (now - m.start).inMilliseconds.toDouble();
        if (m.bounce) {
          final half = m.dist / 15.0 * 1000; // time to reach the blocker
          final tHalf = half.clamp(60.0, 2000.0);
          s = ms < tHalf ? m.dist * Curves.easeOut.transform((ms / tHalf).clamp(0, 1)) : m.dist * (1 - Curves.easeInOut.transform(((ms - tHalf) / (tHalf + 160)).clamp(0, 1)));
        } else {
          final t = ms / 1000 * 15.0;
          s = t * t / (t + 1.2); // eases in, then runs
          s = s.clamp(0, m.dist + a.cells.length + 1);
          opacity = (1 - (s - m.dist) / (a.cells.length + 1)).clamp(0.0, 1.0);
        }
      }
      final f = flash[a.id];
      final hit = f != null && (now - f).inMilliseconds < 500;
      var color = _ink;
      if (m != null && !m.bounce) color = _go;
      if (hit) color = _bad;
      if (hintId == a.id) {
        final pulse = 0.5 + 0.5 * math.sin(now.inMilliseconds / 180);
        color = Color.lerp(_ink, _go, pulse)!;
      }
      _drawArrow(canvas, a, s, color.withValues(alpha: opacity));
    }
  }

  /// The arrow covers its own line shifted forward by [s] cells along its track (its line, then straight out).
  void _drawArrow(Canvas canvas, _Arrow a, double s, Color color) {
    final track = <Offset>[for (final c in a.cells) _c(c.x, c.y)];
    var last = a.head;
    for (var i = 0; i < 40; i++) {
      last = math.Point(last.x + _dx[a.dir], last.y + _dy[a.dir]);
      track.add(_c(last.x, last.y));
    }
    Offset at(double u) {
      final i = u.floor().clamp(0, track.length - 2);
      final f = u - i;
      return Offset.lerp(track[i], track[i + 1], f)!;
    }

    final len = (a.cells.length - 1).toDouble();
    final path = Path();
    final p0 = at(s);
    path.moveTo(p0.dx, p0.dy);
    for (var i = s.floor() + 1; i < s + len; i++) {
      path.lineTo(track[i].dx, track[i].dy);
    }
    final tip = at(s + len);
    path.lineTo(tip.dx, tip.dy);
    final w = cell * 0.13;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    // head
    final dir = Offset(_dx[a.dir].toDouble(), _dy[a.dir].toDouble());
    final perp = Offset(-dir.dy, dir.dx);
    final front = tip + dir * cell * 0.3;
    final back = tip - dir * cell * 0.04;
    final head = Path()
      ..moveTo(front.dx, front.dy)
      ..lineTo((back + perp * cell * 0.22).dx, (back + perp * cell * 0.22).dy)
      ..lineTo((back - perp * cell * 0.22).dx, (back - perp * cell * 0.22).dy)
      ..close();
    canvas.drawPath(head, Paint()..color = color..strokeJoin = StrokeJoin.round..style = PaintingStyle.fill);
    canvas.drawPath(head, Paint()..color = color..strokeJoin = StrokeJoin.round..style = PaintingStyle.stroke..strokeWidth = cell * 0.05);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

/// A still of an early level, for the trek card.
class TeerPreview extends StatelessWidget {
  const TeerPreview({super.key, this.size = 84});
  final double size;

  @override
  Widget build(BuildContext context) {
    final b = TeerLevel.build(3);
    final cell = math.min(size / b.cols, size / b.rows);
    return Container(
      width: size + 12,
      height: size + 12,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: _paper, borderRadius: BorderRadius.circular(14)),
      child: Center(child: CustomPaint(size: Size(cell * b.cols, cell * b.rows), painter: _TeerPainter(b, const [], Duration.zero, const {}, null, cell))),
    );
  }
}

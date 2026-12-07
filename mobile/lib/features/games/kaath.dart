import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'trek_data.dart';

/// Kaath (काठ, "wood"): a 9×9 wooden block puzzle. Drag blocks onto the board; a full row, column or 3×3
/// square clears. Each trek level is a score to reach. No timer, no luck boxes: calm and skill-based.

// ---------------------------------------------------------------- palette

const _bgTop = Color(0xFF2A1D14);
const _bgBottom = Color(0xFF120B07);
const _ivory = Color(0xFFF3E6D3);
const _ivoryDim = Color(0xB3F3E6D3);
const _brass = Color(0xFFD9A55B);

// ---------------------------------------------------------------- pieces

const _shapes = <List<String>>[
  ['#'],
  ['##'], ['#', '#'],
  ['#.', '.#'], ['.#', '#.'],
  ['###'], ['#', '#', '#'],
  ['##', '#.'], ['##', '.#'], ['#.', '##'], ['.#', '##'],
  ['##', '##'],
  ['####'], ['#', '#', '#', '#'],
  ['###', '.#.'], ['.#.', '###'], ['#.', '##', '#.'], ['.#', '##', '.#'],
  ['##.', '.##'], ['.##', '##.'], ['#.', '##', '.#'], ['.#', '##', '#.'],
  ['#..', '###'], ['..#', '###'], ['###', '#..'], ['###', '..#'],
  ['##', '#.', '#.'], ['##', '.#', '.#'], ['#.', '#.', '##'], ['.#', '.#', '##'],
  ['#####'], ['#', '#', '#', '#', '#'],
  ['###', '#..', '#..'], ['###', '..#', '..#'], ['#..', '#..', '###'], ['..#', '..#', '###'],
  ['.#.', '###', '.#.'],
];

class _Piece {
  _Piece(List<String> rows, this.seed)
      : cells = [
          for (var r = 0; r < rows.length; r++)
            for (var c = 0; c < rows[r].length; c++)
              if (rows[r][c] == '#') (r, c),
        ],
        h = rows.length,
        w = rows.map((r) => r.length).reduce(math.max);
  final List<(int, int)> cells;
  final int h, w, seed;
}

// ---------------------------------------------------------------- levels

int kaathTarget(int level) => 200 + 40 * level;

// ---------------------------------------------------------------- screen

class KaathScreen extends StatefulWidget {
  const KaathScreen({super.key, this.level});
  final int? level;

  @override
  State<KaathScreen> createState() => _KaathScreenState();
}

class _Snapshot {
  _Snapshot(this.grid, this.tray, this.score, this.placed, this.streak);
  final List<int?> grid;
  final List<_Piece?> tray;
  final int score, placed, streak;
}

class _KaathScreenState extends State<KaathScreen> with TickerProviderStateMixin {
  final rng = math.Random();
  late int level;
  List<int?> grid = List.filled(81, null);
  List<_Piece?> tray = [null, null, null];
  int score = 0, placed = 0, streak = 0, bestMove = 0;
  bool over = false, undoUsed = false;
  _Snapshot? last;

  // dragging
  int? dragIndex;
  Offset? dragPos; // in stack coordinates
  int? ghostR, ghostC;
  Set<int> willClear = {};
  final boardKey = GlobalKey();
  final stackKey = GlobalKey();

  // clear animation
  late final AnimationController clearCtl = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  Map<int, int> clearing = {};

  // floating text
  String? popText;
  int popId = 0;

  @override
  void initState() {
    super.initState();
    level = widget.level ?? ((Points.me?['trekLevel'] as num?)?.toInt() ?? 1);
    _start();
  }

  @override
  void dispose() {
    clearCtl.dispose();
    super.dispose();
  }

  int get target => kaathTarget(level);

  void _start([int? lv]) {
    setState(() {
      if (lv != null) level = lv;
      grid = List.filled(81, null);
      score = 0;
      placed = 0;
      streak = 0;
      bestMove = 0;
      over = false;
      undoUsed = false;
      last = null;
      clearing = {};
      tray = _newTray();
    });
  }

  _Piece _randomPiece() {
    // Early levels lean on small pieces; the big five-block pieces come in as the trek climbs.
    final big = level < 4 ? 0.25 : level < 12 ? 0.6 : 1.0;
    final weights = [for (final s in _shapes) _weight(s, big)];
    final total = weights.reduce((a, b) => a + b);
    var x = rng.nextDouble() * total;
    for (var i = 0; i < _shapes.length; i++) {
      x -= weights[i];
      if (x <= 0) return _Piece(_shapes[i], rng.nextInt(1 << 30));
    }
    return _Piece(_shapes.first, rng.nextInt(1 << 30));
  }

  double _weight(List<String> s, double big) {
    final n = s.join().replaceAll('.', '').length;
    if (n <= 2) return 1.6;
    if (n == 3) return 2.4;
    if (n == 4) return 2.0;
    return 1.1 * big;
  }

  List<_Piece?> _newTray() {
    List<_Piece?> best = [_randomPiece(), _randomPiece(), _randomPiece()];
    for (var tries = 0; tries < 30; tries++) {
      if (best.any((p) => p != null && _fitsAnywhere(p))) break;
      best = [_randomPiece(), _randomPiece(), _randomPiece()];
    }
    return best;
  }

  bool _fits(_Piece p, int r, int c, [List<int?>? g]) {
    final b = g ?? grid;
    for (final (dr, dc) in p.cells) {
      final rr = r + dr, cc = c + dc;
      if (rr < 0 || cc < 0 || rr > 8 || cc > 8) return false;
      if (b[rr * 9 + cc] != null) return false;
    }
    return true;
  }

  bool _fitsAnywhere(_Piece p) {
    for (var r = 0; r <= 9 - p.h; r++) {
      for (var c = 0; c <= 9 - p.w; c++) {
        if (_fits(p, r, c)) return true;
      }
    }
    return false;
  }

  /// Cells in rows, columns and 3×3 squares that are full on the given board.
  (Set<int>, int) _fullLines(List<int?> g) {
    final out = <int>{};
    var lines = 0;
    for (var i = 0; i < 9; i++) {
      final row = [for (var c = 0; c < 9; c++) i * 9 + c];
      final col = [for (var r = 0; r < 9; r++) r * 9 + i];
      final br = (i ~/ 3) * 3, bc = (i % 3) * 3;
      final box = [for (var r = 0; r < 3; r++) for (var c = 0; c < 3; c++) (br + r) * 9 + bc + c];
      for (final line in [row, col, box]) {
        if (line.every((k) => g[k] != null)) {
          out.addAll(line);
          lines++;
        }
      }
    }
    return (out, lines);
  }

  // ------------------------------------------------------------ dragging

  double get _cell {
    final box = boardKey.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? 36 : box.size.width / 9;
  }

  static const _lift = 86.0;

  void _dragStart(int i, Offset global) {
    if (over || tray[i] == null || clearing.isNotEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      dragIndex = i;
      dragPos = _toStack(global);
    });
  }

  Offset _toStack(Offset global) {
    final sb = stackKey.currentContext!.findRenderObject() as RenderBox;
    return sb.globalToLocal(global);
  }

  void _dragUpdate(Offset global) {
    if (dragIndex == null) return;
    final p = tray[dragIndex!]!;
    final cell = _cell;
    final topLeftGlobal = global - Offset(p.w * cell / 2, p.h * cell + _lift - cell * 0.5);
    final bb = boardKey.currentContext!.findRenderObject() as RenderBox;
    final local = bb.globalToLocal(topLeftGlobal);
    final r = (local.dy / cell).round(), c = (local.dx / cell).round();
    int? gr, gc;
    var clear = <int>{};
    if (_fits(p, r, c)) {
      gr = r;
      gc = c;
      final g = List<int?>.from(grid);
      for (final (dr, dc) in p.cells) {
        g[(r + dr) * 9 + c + dc] = 0;
      }
      clear = _fullLines(g).$1;
    }
    setState(() {
      dragPos = _toStack(global);
      if (gr != ghostR || gc != ghostC) HapticFeedback.selectionClick();
      ghostR = gr;
      ghostC = gc;
      willClear = clear;
    });
  }

  void _dragEnd() {
    final i = dragIndex;
    if (i == null) return;
    final r = ghostR, c = ghostC;
    setState(() {
      dragIndex = null;
      dragPos = null;
      ghostR = null;
      ghostC = null;
      willClear = {};
    });
    if (r != null && c != null) _place(i, r, c);
  }

  // ------------------------------------------------------------ moves

  void _place(int i, int r, int c) {
    final p = tray[i]!;
    last = _Snapshot(List.of(grid), List.of(tray), score, placed, streak);
    final g = List<int?>.from(grid);
    var k = 0;
    for (final (dr, dc) in p.cells) {
      g[(r + dr) * 9 + c + dc] = p.seed + k++;
    }
    final (full, lines) = _fullLines(g);
    var gained = p.cells.length;
    String? text;
    if (lines > 0) {
      streak++;
      final lineScore = 18 * lines * lines + 10 * (streak - 1);
      gained += lineScore;
      text = lines >= 3
          ? 'Superb  +$lineScore'
          : lines == 2
              ? 'Double  +$lineScore'
              : streak > 1
                  ? 'Streak ×$streak  +$lineScore'
                  : 'Clear  +$lineScore';
      HapticFeedback.mediumImpact();
    } else {
      streak = 0;
      HapticFeedback.lightImpact();
    }
    final newTray = List<_Piece?>.from(tray)..[i] = null;
    setState(() {
      grid = g;
      tray = newTray.every((x) => x == null) ? _newTray() : newTray;
      score += gained;
      placed++;
      bestMove = math.max(bestMove, gained);
      if (text != null) {
        popText = text;
        popId++;
      }
      if (full.isNotEmpty) {
        clearing = {for (final k in full) k: g[k]!};
        for (final k in full) {
          grid[k] = null;
        }
      }
    });
    if (full.isNotEmpty) {
      clearCtl.forward(from: 0).then((_) {
        if (mounted) setState(() => clearing = {});
        _afterMove();
      });
    } else {
      _afterMove();
    }
  }

  void _afterMove() {
    if (!mounted || over) return;
    if (score >= target) {
      _win();
      return;
    }
    if (!tray.any((p) => p != null && _fitsAnywhere(p))) _lose();
  }

  void _undo() {
    final s = last;
    if (s == null || undoUsed || over) return;
    setState(() {
      grid = s.grid;
      tray = s.tray;
      score = s.score;
      placed = s.placed;
      streak = s.streak;
      undoUsed = true;
      last = null;
    });
  }

  /// For 100 points: clear the fullest 3×3 square and the fullest row, and deal a fresh set.
  Future<void> _rescue() async {
    try {
      Points.set(await apiOf(context).post('/api/games/me/rescue'));
    } catch (e) {
      if (mounted) toast(context, e.toString());
      return;
    }
    var bestBox = 0, bestBoxN = -1, bestRow = 0, bestRowN = -1;
    for (var b = 0; b < 9; b++) {
      final br = (b ~/ 3) * 3, bc = (b % 3) * 3;
      var n = 0;
      for (var r = 0; r < 3; r++) {
        for (var c = 0; c < 3; c++) {
          if (grid[(br + r) * 9 + bc + c] != null) n++;
        }
      }
      if (n > bestBoxN) (bestBox, bestBoxN) = (b, n);
    }
    for (var r = 0; r < 9; r++) {
      final n = [for (var c = 0; c < 9; c++) grid[r * 9 + c]].where((x) => x != null).length;
      if (n > bestRowN) (bestRow, bestRowN) = (r, n);
    }
    final ks = <int>{
      for (var r = 0; r < 3; r++)
        for (var c = 0; c < 3; c++) ((bestBox ~/ 3) * 3 + r) * 9 + (bestBox % 3) * 3 + c,
      for (var c = 0; c < 9; c++) bestRow * 9 + c,
    };
    setState(() {
      clearing = {for (final k in ks) if (grid[k] != null) k: grid[k]!};
      for (final k in ks) {
        grid[k] = null;
      }
      tray = _newTray();
      over = false;
      last = null;
    });
    clearCtl.forward(from: 0).then((_) {
      if (mounted) setState(() => clearing = {});
    });
  }

  // ------------------------------------------------------------ end of level

  Future<T?> _sheet<T>(Widget child) => showDialog<T>(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black54,
        builder: (c) => Dialog(
          backgroundColor: const Color(0xFF241810),
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Color(0x33D9A55B))),
          child: Padding(padding: const EdgeInsets.fromLTRB(22, 24, 22, 16), child: child),
        ),
      );

  Widget _darkBtn(String label, VoidCallback? on, {bool primary = false}) => SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: primary
              ? FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _brass,
                    foregroundColor: const Color(0xFF2A1A0E),
                    disabledBackgroundColor: Colors.white10,
                    disabledForegroundColor: Colors.white38,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: on,
                  child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                )
              : TextButton(
                  style: TextButton.styleFrom(foregroundColor: _ivory, padding: const EdgeInsets.symmetric(vertical: 12)),
                  onPressed: on,
                  child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
        ),
      );

  void _lose() {
    over = true;
    HapticFeedback.heavyImpact();
    _sheet(Builder(
      builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text('No room left', style: T.t1.copyWith(color: _ivory, fontSize: 24)),
        const SizedBox(height: 8),
        Text('$score of $target. Clear some space for 100 points and keep this board?',
            textAlign: TextAlign.center, style: T.body.copyWith(color: _ivoryDim)),
        const SizedBox(height: 14),
        _darkBtn(Points.balance < 100 ? 'Clear space · need 100 points' : 'Clear space · 100 points', Points.balance < 100 ? null : () {
          Navigator.pop(c);
          _rescue();
        }, primary: true),
        _darkBtn('Start the level again', () {
          Navigator.pop(c);
          _start();
        }),
      ]),
    ));
  }

  Future<void> _win() async {
    over = true;
    HapticFeedback.heavyImpact();
    final par = (target / 11).round();
    final stars = placed <= par ? 3 : placed <= (target / 8).round() ? 2 : 1;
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
    await _sheet(Builder(
      builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
        Text('LEVEL $level', style: T.lab.copyWith(color: _brass, letterSpacing: 2)),
        const SizedBox(height: 4),
        Text('Cleared', style: T.t1.copyWith(color: _ivory, fontSize: 28)),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < 3; i++)
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 380 + i * 180),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.scale(scale: 0.6 + 0.4 * v, child: child)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(Icons.star_rounded, size: 46, color: i < stars ? _brass : Colors.white12),
              ),
            ),
        ]),
        const SizedBox(height: 8),
        Text('$score points on the board · $placed blocks', style: T.cap.copyWith(color: _ivoryDim)),
        if (stars < 3) Text('3 stars: reach $target in $par blocks or fewer', style: T.cap.copyWith(color: Colors.white38, fontSize: 12)),
        if (reached != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(12)),
            child: Text('You reached ${reached.$1}.${reached.$3 != null ? ' Unlocked: ${reached.$3}.' : ''}',
                textAlign: TextAlign.center, style: T.body.copyWith(color: _ivory, fontWeight: FontWeight.w700)),
          ),
        ],
        if (pts > 0) ...[
          const SizedBox(height: 10),
          Text('+$pts Jhamgat points', style: T.body.copyWith(color: _brass, fontWeight: FontWeight.w800)),
        ],
        const SizedBox(height: 10),
        _darkBtn('Next level', () {
          Navigator.pop(c);
          _start(level + 1);
        }, primary: true),
        _darkBtn('Share', () {
          SharePlus.instance.share(ShareParams(
            text: 'Level $level of Kaath on Jhamgat ${'★' * stars}, $score points. '
                "I'm at ${stopName(newLevel)} on the Everest trek. Can you beat me? https://jhamgat.com",
          ));
        }),
      ]),
    ));
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final progress = (score / target).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: _bgBottom,
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -0.3), radius: 1.2, colors: [_bgTop, _bgBottom]),
        ),
        child: SafeArea(
          child: Stack(key: stackKey, children: [
            Column(children: [
              // top bar
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 0),
                child: Row(children: [
                  const BackButton(color: _ivory),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Kaath', style: T.t2.copyWith(color: _ivory, fontSize: 19)),
                      Text('Level $level · ${stopName(level)}', style: T.cap.copyWith(color: _ivoryDim, fontSize: 12)),
                    ]),
                  ),
                  const PointsChip(dark: true),
                  IconButton(
                    tooltip: 'Start again',
                    icon: const Icon(Icons.refresh_rounded, color: _ivoryDim),
                    onPressed: () => _start(),
                  ),
                ]),
              ),
              // score
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: score.toDouble()),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOut,
                    builder: (_, v, __) => Text(
                      '${v.round()}',
                      style: const TextStyle(color: _ivory, fontSize: 44, fontWeight: FontWeight.w800, height: 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text('/ $target', style: T.body.copyWith(color: _ivoryDim, fontWeight: FontWeight.w700)),
                  ),
                  const Spacer(),
                  if (streak > 1)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('Streak ×$streak', style: T.cap.copyWith(color: _brass, fontWeight: FontWeight.w800)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Stack(children: [
                    Container(height: 5, color: Colors.white10),
                    AnimatedFractionallySizedBox(
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.easeOut,
                      widthFactor: progress,
                      child: Container(height: 5, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFB9813F), _brass]))),
                    ),
                  ]),
                ),
              ),
              // board fills the width
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                    child: AspectRatio(aspectRatio: 1, child: _board()),
                  ),
                ),
              ),
              // tray
              SizedBox(
                height: 150,
                child: Row(children: [
                  for (var i = 0; i < 3; i++) Expanded(child: _traySlot(i)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: _ivory, disabledForegroundColor: Colors.white24),
                    onPressed: last != null && !undoUsed && !over && clearing.isEmpty ? _undo : null,
                    icon: const Icon(Icons.undo_rounded, size: 20),
                    label: Text(undoUsed ? 'Undo used' : 'Undo · 1 left'),
                  ),
                ]),
              ),
            ]),
            // floating piece under the finger
            if (dragIndex != null && dragPos != null) _floating(),
            // floating score text
            if (popText != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(popId),
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1100),
                      builder: (_, v, __) => Opacity(
                        opacity: v < 0.15 ? v / 0.15 : v > 0.7 ? (1 - v) / 0.3 : 1,
                        child: Transform.translate(
                          offset: Offset(0, -40 * v),
                          child: Text(
                            popText!,
                            style: const TextStyle(
                              color: _ivory,
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              shadows: [Shadow(color: Colors.black87, blurRadius: 18), Shadow(color: Color(0x88D9A55B), blurRadius: 30)],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _board() {
    final ghost = <int>{};
    final p = dragIndex == null ? null : tray[dragIndex!];
    if (p != null && ghostR != null) {
      for (final (dr, dc) in p.cells) {
        ghost.add((ghostR! + dr) * 9 + ghostC! + dc);
      }
    }
    return Container(
      key: const ValueKey('frame'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 30, offset: Offset(0, 14))],
      ),
      child: CustomPaint(
        painter: _FramePainter(),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: AnimatedBuilder(
            animation: clearCtl,
            builder: (_, __) => CustomPaint(
              key: boardKey,
              size: Size.infinite,
              painter: _BoardPainter(
                grid: grid,
                ghost: ghost,
                ghostSeed: p?.seed ?? 0,
                willClear: willClear,
                clearing: clearing,
                t: clearing.isEmpty ? 0 : clearCtl.value,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _traySlot(int i) {
    final p = tray[i];
    final fits = p != null && _fitsAnywhere(p);
    final cell = math.min(_cell * 0.7, 30.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (d) => _dragStart(i, d.globalPosition),
      onPanUpdate: (d) => _dragUpdate(d.globalPosition),
      onPanEnd: (_) => _dragEnd(),
      onPanCancel: _dragEnd,
      child: Center(
        child: p == null || dragIndex == i
            ? const SizedBox.shrink()
            : AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: fits ? 1 : 0.32,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(p.seed),
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 280 + i * 90),
                  curve: Curves.easeOutBack,
                  builder: (_, v, child) => Transform.scale(scale: 0.5 + 0.5 * v, child: Opacity(opacity: v.clamp(0, 1), child: child)),
                  child: CustomPaint(size: Size(p.w * cell, p.h * cell), painter: _PiecePainter(p, gap: 1.5)),
                ),
              ),
      ),
    );
  }

  Widget _floating() {
    final p = tray[dragIndex!]!;
    final cell = _cell;
    final size = Size(p.w * cell, p.h * cell);
    return Positioned(
      left: dragPos!.dx - size.width / 2,
      top: dragPos!.dy - size.height - _lift + cell * 0.5,
      child: IgnorePointer(
        child: Container(
          decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Colors.black45, blurRadius: 18, offset: Offset(0, 12))]),
          child: CustomPaint(size: size, painter: _PiecePainter(p, gap: 2)),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- wood painting

/// A maple block: warm gradient, wood grain that runs one way or the other, a soft bevel.
void paintWoodBlock(Canvas canvas, Rect rect, int seed, {double opacity = 1, double glow = 0}) {
  final r = math.Random(seed);
  final radius = Radius.circular(rect.width * 0.13);
  final rr = RRect.fromRectAndRadius(rect, radius);
  final tones = const [
    [Color(0xFFE9C38E), Color(0xFFC28C52)],
    [Color(0xFFE2B67C), Color(0xFFB98146)],
    [Color(0xFFEDCB98), Color(0xFFC99559)],
    [Color(0xFFDDAE73), Color(0xFFB07A41)],
  ][seed % 4];
  Color a(Color c, double o) => c.withValues(alpha: c.a * o * opacity);

  // shadow under the block
  canvas.drawRRect(rr.shift(Offset(0, rect.height * 0.05)), Paint()..color = a(Colors.black, 0.45)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
  canvas.drawRRect(
    rr,
    Paint()
      ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a(tones[0], 1), a(tones[1], 1)]).createShader(rect),
  );

  // grain
  canvas.save();
  canvas.clipRRect(rr);
  final vertical = seed % 3 == 0;
  final n = 6 + r.nextInt(4);
  final grain = Paint()..style = PaintingStyle.stroke;
  for (var i = 0; i < n; i++) {
    final base = (i + r.nextDouble()) / n;
    final amp = 0.03 + r.nextDouble() * 0.06;
    final ph = r.nextDouble() * math.pi * 2;
    final path = Path();
    for (var s = 0; s <= 12; s++) {
      final u = s / 12;
      final v = base + amp * math.sin(u * math.pi * 1.6 + ph);
      final pt = vertical
          ? Offset(rect.left + v * rect.width, rect.top + u * rect.height)
          : Offset(rect.left + u * rect.width, rect.top + v * rect.height);
      s == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    grain
      ..strokeWidth = rect.width * (0.012 + r.nextDouble() * 0.025)
      ..color = a(const Color(0xFF7A4A22), 0.10 + r.nextDouble() * 0.16);
    canvas.drawPath(path, grain);
  }
  if (seed % 9 == 0) {
    final c = Offset(rect.left + rect.width * (0.3 + r.nextDouble() * 0.4), rect.top + rect.height * (0.3 + r.nextDouble() * 0.4));
    for (var k = 1; k <= 3; k++) {
      canvas.drawOval(
        Rect.fromCenter(center: c, width: rect.width * 0.07 * k, height: rect.width * 0.045 * k),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = a(const Color(0xFF6B3E1B), 0.22),
      );
    }
  }
  canvas.restore();

  // bevel: light on the top-left edge, shade on the bottom-right
  final inner = rr.deflate(rect.width * 0.035);
  canvas.drawRRect(
    inner,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rect.width * 0.06
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [a(Colors.white, 0.45), a(Colors.white, 0.0), a(Colors.black, 0.0), a(Colors.black, 0.28)],
        stops: const [0, 0.35, 0.6, 1],
      ).createShader(rect),
  );
  if (glow > 0) {
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFE3A8).withValues(alpha: 0.45 * glow * opacity));
  }
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    canvas.drawRRect(
      rr,
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6A4529), Color(0xFF3F2716)]).createShader(rect),
    );
    // walnut grain across the frame
    canvas.save();
    canvas.clipRRect(rr);
    final r = math.Random(7);
    for (var i = 0; i < 46; i++) {
      final y = size.height * r.nextDouble();
      final amp = 2 + r.nextDouble() * 5;
      final ph = r.nextDouble() * 6;
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x <= size.width; x += size.width / 24) {
        path.lineTo(x, y + amp * math.sin(x / size.width * 5 + ph));
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6 + r.nextDouble() * 1.4
          ..color = const Color(0xFF2A170B).withValues(alpha: 0.10 + r.nextDouble() * 0.18),
      );
    }
    canvas.restore();
    // outer bevel
    canvas.drawRRect(
      rr.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x55FFE2BC), Color(0x00000000), Color(0x66000000)]).createShader(rect),
    );
    // recessed well for the playing area
    final well = RRect.fromRectAndRadius(rect.deflate(7), const Radius.circular(9));
    canvas.drawRRect(well, Paint()..color = const Color(0xFF1C120B));
    canvas.drawRRect(
      well,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99000000), Color(0x33FFE2BC)]).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _BoardPainter extends CustomPainter {
  _BoardPainter({required this.grid, required this.ghost, required this.ghostSeed, required this.willClear, required this.clearing, required this.t});
  final List<int?> grid;
  final Set<int> ghost;
  final int ghostSeed;
  final Set<int> willClear;
  final Map<int, int> clearing;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 9;
    const gap = 1.6;
    for (var k = 0; k < 81; k++) {
      final r = k ~/ 9, c = k % 9;
      final rect = Rect.fromLTWH(c * cell + gap, r * cell + gap, cell - gap * 2, cell - gap * 2);
      // empty well, the 3×3 squares in alternating tones
      final alt = ((r ~/ 3) + (c ~/ 3)).isOdd;
      final rr = RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.1));
      canvas.drawRRect(rr, Paint()..color = alt ? const Color(0xFF34241A) : const Color(0xFF2A1C13));
      canvas.drawLine(rect.topLeft + Offset(cell * 0.1, 0.6), rect.topRight + Offset(-cell * 0.1, 0.6), Paint()..color = Colors.black.withValues(alpha: 0.35)..strokeWidth = 1);

      final v = grid[k];
      if (v != null) {
        paintWoodBlock(canvas, rect, v, glow: willClear.contains(k) ? 1 : 0);
      } else if (ghost.contains(k)) {
        paintWoodBlock(canvas, rect, ghostSeed + k, opacity: 0.42);
      }
      final cl = clearing[k];
      if (cl != null) {
        final s = 1 - Curves.easeIn.transform(t);
        final grown = Rect.fromCenter(center: rect.center, width: rect.width * (0.4 + 0.6 * s), height: rect.height * (0.4 + 0.6 * s));
        paintWoodBlock(canvas, grown, cl, opacity: s, glow: 1 - s);
      }
    }
    // the 3×3 dividers, a fine brass inlay
    final inlay = Paint()
      ..color = const Color(0xFFD9A55B).withValues(alpha: 0.22)
      ..strokeWidth = 1.2;
    for (final i in [3, 6]) {
      canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, size.height), inlay);
      canvas.drawLine(Offset(0, i * cell), Offset(size.width, i * cell), inlay);
    }
    // where the piece lands also lights the lines it will clear
    if (willClear.isNotEmpty) {
      for (final k in willClear) {
        if (grid[k] != null) continue;
        final r = k ~/ 9, c = k % 9;
        final rect = Rect.fromLTWH(c * cell + gap, r * cell + gap, cell - gap * 2, cell - gap * 2);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(cell * 0.1)), Paint()..color = const Color(0x22FFE3A8));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter o) => true;
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(this.p, {this.gap = 1.5});
  final _Piece p;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / p.w;
    var k = 0;
    for (final (r, c) in p.cells) {
      paintWoodBlock(canvas, Rect.fromLTWH(c * cell + gap, r * cell + gap, cell - gap * 2, cell - gap * 2), p.seed + k++);
    }
  }

  @override
  bool shouldRepaint(covariant _PiecePainter o) => o.p != p;
}

/// A small static board for cards and the trek screen.
class KaathPreview extends StatelessWidget {
  const KaathPreview({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _PreviewPainter()),
      );
}

class _PreviewPainter extends CustomPainter {
  static const _filled = {0, 1, 2, 9, 11, 18, 19, 20, 4, 13, 22, 31, 40, 6, 7, 15, 24, 25, 26, 33, 42, 51, 60, 61, 62, 69, 54, 63, 72, 73, 46, 47, 56, 57, 77, 78, 79};

  @override
  void paint(Canvas canvas, Size size) {
    _FramePainter().paint(canvas, size);
    final inset = size.width * 0.1;
    final cell = (size.width - inset * 2) / 9;
    for (var k = 0; k < 81; k++) {
      final r = k ~/ 9, c = k % 9;
      final rect = Rect.fromLTWH(inset + c * cell + 0.6, inset + r * cell + 0.6, cell - 1.2, cell - 1.2);
      if (_filled.contains(k)) {
        paintWoodBlock(canvas, rect, k * 7919);
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1.5)), Paint()..color = ((r ~/ 3) + (c ~/ 3)).isOdd ? const Color(0xFF34241A) : const Color(0xFF2A1C13));
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

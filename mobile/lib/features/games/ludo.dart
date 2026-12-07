import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';

/// Ludo for 2–4: with friends in a chat or against the computer. House rules are set when the game starts.
///
/// Board: 15 × 15. The track is 52 squares clockwise from red's start; each colour starts 13 further on.
/// A token's progress is -1 in base, 0..50 on the track, 51..55 in its home column, 56 home.

const ludoColors = ['R', 'G', 'Y', 'B'];
const ludoPaint = {'R': Color(0xFFE5484D), 'G': Color(0xFF12A150), 'Y': Color(0xFFF5B300), 'B': Color(0xFF2F6BFF)};
const ludoName = {'R': 'Red', 'G': 'Green', 'Y': 'Yellow', 'B': 'Blue'};
const _startIdx = {'R': 0, 'G': 13, 'Y': 26, 'B': 39};
const _safeIdx = {0, 8, 13, 21, 26, 34, 39, 47};

/// (row, col) of each of the 52 track squares.
final List<(int, int)> track = () {
  final t = <(int, int)>[];
  for (var c = 1; c <= 5; c++) {
    t.add((6, c));
  }
  for (var r = 5; r >= 0; r--) {
    t.add((r, 6));
  }
  t.add((0, 7));
  for (var r = 0; r <= 5; r++) {
    t.add((r, 8));
  }
  for (var c = 9; c <= 14; c++) {
    t.add((6, c));
  }
  t.add((7, 14));
  for (var c = 14; c >= 9; c--) {
    t.add((8, c));
  }
  for (var r = 9; r <= 14; r++) {
    t.add((r, 8));
  }
  t.add((14, 7));
  for (var r = 14; r >= 9; r--) {
    t.add((r, 6));
  }
  for (var c = 5; c >= 0; c--) {
    t.add((8, c));
  }
  t.add((7, 0));
  t.add((6, 0));
  return t;
}();

(int, int) _homeCell(String col, int step) => switch (col) {
      'R' => (7, step),
      'G' => (step, 7),
      'Y' => (7, 14 - step),
      _ => (14 - step, 7),
    };

/// Where a token sits (in cell units, centre), for drawing.
Offset tokenSpot(String col, int progress, int token) {
  if (progress < 0) {
    final base = switch (col) { 'R' => const Offset(0, 0), 'G' => const Offset(9, 0), 'Y' => const Offset(9, 9), _ => const Offset(0, 9) };
    const spots = [Offset(1.9, 1.9), Offset(4.1, 1.9), Offset(1.9, 4.1), Offset(4.1, 4.1)];
    return base + spots[token];
  }
  if (progress >= 56) {
    final c = switch (col) { 'R' => const Offset(6.6, 7.5), 'G' => const Offset(7.5, 6.6), 'Y' => const Offset(8.4, 7.5), _ => const Offset(7.5, 8.4) };
    return c + Offset((token - 1.5) * 0.18, (token - 1.5) * 0.18);
  }
  final (r, c) = progress <= 50 ? track[(_startIdx[col]! + progress) % 52] : _homeCell(col, progress - 50);
  return Offset(c + 0.5, r + 0.5);
}

int? _trackIndex(String col, int progress) => progress >= 0 && progress <= 50 ? (_startIdx[col]! + progress) % 52 : null;

List<String> ludoColorsFor(int n) => switch (n) { 2 => ['R', 'Y'], 3 => ['R', 'G', 'Y'], _ => ['R', 'G', 'Y', 'B'] };

Map<String, dynamic> ludoInitial(int players) => {
      'cols': ludoColorsFor(players),
      'tok': [for (var i = 0; i < players; i++) [-1, -1, -1, -1]],
      'turn': 0,
      'dice': null,
      'sixes': 0,
      'killed': List.filled(players, false),
      'done': <int>[],
      'log': '',
      'turnAt': 0,
    };

class LudoRules {
  LudoRules(Map cfg)
      : needSix = cfg['six'] != false,
        mustCapture = cfg['cap'] == true,
        threeSixes = cfg['three'] != false,
        safe = cfg['safe'] != false,
        quick = cfg['mode'] == 'quick';
  final bool needSix, mustCapture, threeSixes, safe, quick;
  int get homeToWin => quick ? 2 : 4;
}

class LudoScreen extends StatefulWidget {
  const LudoScreen({super.key, required this.host});
  final GameHost host;

  @override
  State<LudoScreen> createState() => _LudoScreenState();
}

class _LudoScreenState extends State<LudoScreen> with SingleTickerProviderStateMixin {
  GameHost get h => widget.host;
  late final rules = LudoRules(h.config);
  late final AnimationController _roll = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _endShown = false;
  bool busy = false;
  Timer? _tick;
  int _shownFace = 1;

  Map<String, dynamic> get s => h.state;
  List<String> get cols => List<String>.from(s['cols']);
  int get turn => (s['turn'] as num).toInt();
  int? get dice => (s['dice'] as num?)?.toInt();
  List<List<int>> get tok => [for (final t in s['tok']) List<int>.from(t)];
  bool get myTurn => h.active && turn == h.mySeat && h.state['winner'] == null;
  int get turnSeconds => int.tryParse('${h.config['timer'] ?? '0'}') ?? 0;

  @override
  void initState() {
    super.initState();
    h.addListener(_changed);
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => _timerTick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
  }

  @override
  void dispose() {
    h.removeListener(_changed);
    _roll.dispose();
    _tick?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (dice != null) _shownFace = dice!;
    setState(() {});
    if (s['winner'] != null || h.over) {
      _showEnd();
      return;
    }
    if (h.active && h.seats[turn].isBot) _botTurn();
  }

  void _timerTick() {
    if (!mounted || turnSeconds == 0 || !h.active || s['winner'] != null) return;
    setState(() {});
    final at = (s['turnAt'] as num?)?.toInt() ?? 0;
    if (at > 0 && myTurn && !busy && h.now - at > turnSeconds * 1000) _autoPlay();
  }

  /// Out of time: roll if needed, then move the first token that can.
  Future<void> _autoPlay() async {
    if (dice == null) {
      await _rollDice();
      return;
    }
    final m = movable(tok[turn], dice!);
    if (m.isNotEmpty) await _move(m.first);
  }

  List<int> movable(List<int> t, int d) {
    final out = <int>[];
    final killed = (s['killed'] as List)[turn] == true;
    for (var i = 0; i < 4; i++) {
      final p = t[i];
      if (p >= 56) continue;
      if (p < 0) {
        if (!rules.needSix || d == 6) out.add(i);
        continue;
      }
      final np = p + d;
      if (np > 56) continue;
      if (rules.mustCapture && !killed && np > 50) continue;
      out.add(i);
    }
    return out;
  }

  Future<void> _rollDice() async {
    if (busy) return;
    busy = true;
    _roll.forward(from: 0);
    final anim = Timer.periodic(const Duration(milliseconds: 70), (_) => setState(() => _shownFace = rng.nextInt(6) + 1));
    await Future.delayed(const Duration(milliseconds: 520));
    anim.cancel();
    final d = rng.nextInt(6) + 1;
    _shownFace = d;
    var sixes = (s['sixes'] as num).toInt();
    sixes = d == 6 ? sixes + 1 : 0;
    final next = {...s, 'dice': d, 'sixes': sixes};
    if (rules.threeSixes && sixes >= 3) {
      busy = false;
      await h.commit(_passTurn(next, '${h.seatName(turn)} rolled three 6s and lost the turn'));
      return;
    }
    final m = movable(tok[turn], d);
    if (m.isEmpty) {
      await h.commit({...next, 'log': '${h.seatName(turn)} rolled $d, no move'});
      await Future.delayed(const Duration(milliseconds: 700));
      busy = false;
      await h.commit(_passTurn(Map<String, dynamic>.from(h.state), null));
      return;
    }
    busy = false;
    await h.commit(next);
    if (m.length == 1 && h.seats[turn].isHuman && (tok[turn][m.first] >= 0 || m.length == 1)) {
      // Only one possible move: make it, like most Ludo apps.
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted && dice != null) await _move(m.first);
    }
  }

  Map<String, dynamic> _passTurn(Map<String, dynamic> st, String? log) {
    final n = cols.length;
    final done = List<int>.from(st['done']);
    var t = (st['turn'] as num).toInt();
    for (var k = 0; k < n; k++) {
      t = (t + 1) % n;
      if (!done.contains(t)) break;
    }
    return {...st, 'turn': t, 'dice': null, 'sixes': 0, 'turnAt': h.now, if (log != null) 'log': log};
  }

  Future<void> _move(int token) async {
    final d = dice;
    if (d == null || busy) return;
    if (!movable(tok[turn], d).contains(token)) return;
    busy = true;
    final all = tok;
    final col = cols[turn];
    final from = all[turn][token];
    final to = from < 0 ? 0 : from + d;
    all[turn][token] = to;
    var extra = d == 6;
    var log = '';
    final killed = List<bool>.from((s['killed'] as List).map((e) => e == true));
    final idx = _trackIndex(col, to);
    if (idx != null && !(rules.safe && _safeIdx.contains(idx))) {
      for (var o = 0; o < cols.length; o++) {
        if (o == turn) continue;
        for (var k = 0; k < 4; k++) {
          if (_trackIndex(cols[o], all[o][k]) == idx) {
            all[o][k] = -1;
            extra = true;
            killed[turn] = true;
            log = '${h.seatName(turn)} sent ${h.seatName(o)} home!';
          }
        }
      }
    }
    if (to == 56) {
      extra = true;
      log = '${h.seatName(turn)} got a token home';
    }
    final done = List<int>.from(s['done']);
    var next = <String, dynamic>{...s, 'tok': all, 'killed': killed, 'last': [turn, token], 'log': log};
    final home = all[turn].where((p) => p >= 56).length;
    if (home >= rules.homeToWin && !done.contains(turn)) done.add(turn);
    next['done'] = done;
    busy = false;
    // The first player home wins (the others can see the board).
    if (done.isNotEmpty) {
      next['winner'] = done.first;
      await h.commit(next, done: true, winners: [done.first]);
      return;
    }
    if (extra) {
      next = {...next, 'dice': null, 'turnAt': h.now};
    } else {
      next = _passTurn(next, log.isEmpty ? null : log);
    }
    await h.commit(next);
  }

  void _botTurn() {
    h.scheduleBot(Duration(milliseconds: dice == null ? 700 : 600), () async {
      if (!h.seats[turn].isBot) return;
      if (dice == null) {
        await _rollDice();
        return;
      }
      final m = movable(tok[turn], dice!);
      if (m.isEmpty) return;
      await _move(_botPick(m, h.seats[turn].bot ?? 'medium'));
    });
  }

  int _botPick(List<int> options, String level) {
    if (level == 'easy') return options[rng.nextInt(options.length)];
    final col = cols[turn];
    final d = dice!;
    var best = options.first;
    var bestScore = -1e9;
    for (final i in options) {
      final from = tok[turn][i];
      final to = from < 0 ? 0 : from + d;
      var sc = 0.0;
      final idx = _trackIndex(col, to);
      if (idx != null && !(rules.safe && _safeIdx.contains(idx))) {
        for (var o = 0; o < cols.length; o++) {
          if (o != turn && tok[o].any((p) => _trackIndex(cols[o], p) == idx)) sc += 100;
        }
      }
      if (to == 56) sc += 80;
      if (from < 0) sc += 60;
      if (idx != null && _safeIdx.contains(idx)) sc += 25;
      if (to > 50) sc += 30;
      if (level == 'hard') {
        // Avoid stopping just in front of an opponent; leave danger behind.
        double danger(int? at) {
          if (at == null || (rules.safe && _safeIdx.contains(at))) return 0;
          var dd = 0.0;
          for (var o = 0; o < cols.length; o++) {
            if (o == turn) continue;
            for (final p in tok[o]) {
              final oi = _trackIndex(cols[o], p);
              if (oi == null) continue;
              final gap = (at - oi + 52) % 52;
              if (gap >= 1 && gap <= 6) dd += 40;
            }
          }
          return dd;
        }
        sc -= danger(idx);
        sc += danger(_trackIndex(col, from));
        sc += to * 0.6;
      } else {
        sc += to * 0.3 + rng.nextDouble() * 20;
      }
      if (sc > bestScore) {
        bestScore = sc;
        best = i;
      }
    }
    return best;
  }

  Future<void> _showEnd() async {
    if (_endShown) return;
    _endShown = true;
    final w = (s['winner'] as num?)?.toInt() ?? (h.winners.isEmpty ? null : h.winners.first);
    final iWon = w == h.mySeat;
    var pts = 0;
    if (iWon && !h.online) pts = await Points.aiWin(context, 'LUDO', h.seats.firstWhere((x) => x.isBot, orElse: () => h.seats[0]).bot ?? 'medium');
    if (iWon && h.online && h.seats.where((x) => x.userId != null).length >= 2) pts = 50;
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    showResult(context,
        won: iWon,
        title: iWon ? 'You won!' : w == null ? 'Game over' : '${h.seatName(w)} won',
        subtitle: iWon ? 'All your tokens made it home first.' : 'Better luck next game.',
        points: pts,
        onAgain: h.online
            ? null
            : () {
                _endShown = false;
                h.commit(ludoInitial(cols.length));
              });
  }

  @override
  Widget build(BuildContext context) {
    final me = meAsUser(context);
    final remaining = turnSeconds == 0 ? null : math.max(0, turnSeconds - ((h.now - ((s['turnAt'] as num?)?.toInt() ?? h.now)) / 1000).floor());
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Ludo', style: T.t2),
          Text('${cols.length} players · ${rules.quick ? 'Quick (2 tokens)' : 'Classic'}${h.online ? '' : ' · vs Computer'}', style: T.cap.copyWith(fontSize: 12)),
        ]),
      ),
      body: SafeArea(
        child: centredScroll(padding: const EdgeInsets.fromLTRB(6, 4, 6, 16), children: [
          if (h.error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Note(text: h.error!)),
          _players(me),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(builder: (context, box) {
              final cell = box.maxWidth / 15;
              final mov = myTurn && dice != null ? movable(tok[turn], dice!).toSet() : <int>{};
              final spots = <(int, int, Offset)>[];
              for (var p = 0; p < cols.length; p++) {
                for (var k = 0; k < 4; k++) {
                  spots.add((p, k, tokenSpot(cols[p], tok[p][k], k)));
                }
              }
              // Tokens on the same square sit side by side.
              final counts = <String, int>{};
              return ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: _LudoBoard(cols))),
                  for (final (p, k, at) in spots)
                    Builder(builder: (_) {
                      final key = '${at.dx.toStringAsFixed(1)},${at.dy.toStringAsFixed(1)}';
                      final n = counts[key] = (counts[key] ?? 0) + 1;
                      final shift = (n - 1) * 0.22;
                      final canMove = p == turn && mov.contains(k);
                      final size = cell * (tok[p][k] < 0 ? 0.95 : 0.78);
                      return AnimatedPositioned(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutBack,
                        left: (at.dx + shift) * cell - size / 2,
                        top: (at.dy - shift) * cell - size / 2,
                        width: size,
                        height: size,
                        child: GestureDetector(onTap: canMove ? () => _move(k) : null, child: _Token(color: ludoPaint[cols[p]]!, glow: canMove)),
                      );
                    }),
                ]),
              );
            }),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Text(
                s['winner'] != null
                    ? ''
                    : myTurn
                        ? (dice == null ? 'Your turn: roll the dice' : 'Tap a glowing token to move $dice')
                        : '${h.seatName(turn)}${h.seats[turn].isBot ? ' (computer)' : ''} is playing…',
                style: T.body.copyWith(fontWeight: FontWeight.w700, color: myTurn ? ludoPaint[cols[turn]] : C.text2),
              ),
            ),
            if (remaining != null && h.active) Text('${remaining}s', style: T.amt.copyWith(color: remaining < 5 ? C.err : C.text2)),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: myTurn && dice == null && !busy ? _rollDice : null,
              child: RotationTransition(
                turns: CurvedAnimation(parent: _roll, curve: Curves.easeOut),
                child: _Dice(value: _shownFace, color: ludoPaint[cols[turn]]!, active: myTurn && dice == null),
              ),
            ),
          ]),
          if ((s['log'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(s['log'], style: T.cap),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (on, t) in [(rules.needSix, 'Roll a 6 to start'), (rules.mustCapture, 'Capture to enter home'), (rules.threeSixes, 'Three 6s lose the turn'), (rules.safe, 'Safe stars')])
              if (on) Tag(t, tone: Tone.neutral),
          ]),
        ]),
      ),
    );
  }

  Widget _players(Map me) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < cols.length; i++)
          Container(
            padding: const EdgeInsets.fromLTRB(5, 5, 12, 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: i == turn && h.active ? ludoPaint[cols[i]]! : Colors.transparent, width: 2),
              boxShadow: S.card,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SeatAvatar(h.seats[i], size: 28, me: me),
              const SizedBox(width: 6),
              Container(width: 10, height: 10, decoration: BoxDecoration(color: ludoPaint[cols[i]], shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text(h.seatName(i), style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text)),
              const SizedBox(width: 6),
              Text('${tok[i].where((p) => p >= 56).length}/4', style: T.cap.copyWith(fontSize: 12)),
            ]),
          ),
      ]);
}

class _Token extends StatelessWidget {
  const _Token({required this.color, required this.glow});
  final Color color;
  final bool glow;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color.lerp(color, Colors.white, 0.35)!, color, Color.lerp(color, Colors.black, 0.3)!], stops: const [0, 0.6, 1], center: const Alignment(-0.3, -0.4)),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            const BoxShadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 2)),
            if (glow) BoxShadow(color: color.withValues(alpha: 0.9), blurRadius: 10, spreadRadius: 2),
          ],
        ),
      );
}

class _Dice extends StatelessWidget {
  const _Dice({required this.value, required this.color, required this.active});
  final int value;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    const pips = {
      1: [(1, 1)],
      2: [(0, 0), (2, 2)],
      3: [(0, 0), (1, 1), (2, 2)],
      4: [(0, 0), (0, 2), (2, 0), (2, 2)],
      5: [(0, 0), (0, 2), (1, 1), (2, 0), (2, 2)],
      6: [(0, 0), (0, 2), (1, 0), (1, 2), (2, 0), (2, 2)],
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 62,
      height: 62,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: active ? color : C.border, width: active ? 3 : 1.5),
        boxShadow: [BoxShadow(color: active ? color.withValues(alpha: 0.45) : const Color(0x22000000), blurRadius: active ? 14 : 6, offset: const Offset(0, 3))],
      ),
      child: LayoutBuilder(builder: (_, b) {
        final c = b.maxWidth / 3;
        return Stack(children: [
          for (final (r, k) in pips[value]!)
            Positioned(
              left: k * c + c * 0.18,
              top: r * c + c * 0.18,
              child: Container(width: c * 0.64, height: c * 0.64, decoration: const BoxDecoration(color: C.text, shape: BoxShape.circle)),
            ),
        ]);
      }),
    );
  }
}

class _LudoBoard extends CustomPainter {
  _LudoBoard(this.cols);
  final List<String> cols;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 15;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0xFFCDD3E0);
    Rect cell(int r, int col) => Rect.fromLTWH(col * c, r * c, c, c);
    // Bases.
    for (final (col, r0, c0) in [('R', 0, 0), ('G', 0, 9), ('Y', 9, 9), ('B', 9, 0)]) {
      final color = ludoPaint[col]!;
      final used = cols.contains(col);
      final outer = Rect.fromLTWH(c0 * c, r0 * c, 6 * c, 6 * c);
      canvas.drawRect(outer, Paint()..color = used ? color : color.withValues(alpha: 0.25));
      final inner = RRect.fromRectAndRadius(outer.deflate(c * 0.8), Radius.circular(c * 0.6));
      canvas.drawRRect(inner, Paint()..color = Colors.white);
      for (final s in const [Offset(1.9, 1.9), Offset(4.1, 1.9), Offset(1.9, 4.1), Offset(4.1, 4.1)]) {
        canvas.drawCircle(Offset((c0 + s.dx) * c, (r0 + s.dy) * c), c * 0.55, Paint()..color = color.withValues(alpha: used ? 0.18 : 0.08));
      }
    }
    // Track squares.
    for (var i = 0; i < 52; i++) {
      final (r, col) = track[i];
      final rect = cell(r, col);
      Color? fill;
      for (final e in _startIdx.entries) {
        if (e.value == i) fill = ludoPaint[e.key]!.withValues(alpha: 0.85);
      }
      if (fill != null) canvas.drawRect(rect, Paint()..color = fill);
      canvas.drawRect(rect, line);
      if (_safeIdx.contains(i) && fill == null) _star(canvas, rect.center, c * 0.32, const Color(0xFF9AA3B5));
    }
    // Home columns.
    for (final col in ludoColors) {
      for (var step = 1; step <= 5; step++) {
        final (r, cc) = _homeCell(col, step);
        final rect = cell(r, cc);
        canvas.drawRect(rect, Paint()..color = ludoPaint[col]!.withValues(alpha: cols.contains(col) ? 0.85 : 0.3));
        canvas.drawRect(rect, line);
      }
    }
    // Centre triangles.
    final centre = Offset(7.5 * c, 7.5 * c);
    for (final (col, a, b) in [
      ('R', Offset(6 * c, 6 * c), Offset(6 * c, 9 * c)),
      ('G', Offset(6 * c, 6 * c), Offset(9 * c, 6 * c)),
      ('Y', Offset(9 * c, 6 * c), Offset(9 * c, 9 * c)),
      ('B', Offset(6 * c, 9 * c), Offset(9 * c, 9 * c)),
    ]) {
      final p = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(centre.dx, centre.dy)
        ..close();
      canvas.drawPath(p, Paint()..color = ludoPaint[col]!.withValues(alpha: cols.contains(col) ? 1 : 0.3));
    }
    for (final s in _startIdx.entries) {
      final (r, col) = track[s.value];
      _star(canvas, cell(r, col).center, c * 0.3, Colors.white);
    }
  }

  void _star(Canvas canvas, Offset at, double r, Color color) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final pt = at + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(p..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LudoBoard o) => o.cols.join() != cols.join();
}

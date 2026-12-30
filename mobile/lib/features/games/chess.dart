import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'chess_engine.dart';
import 'common.dart';
import 'quick_match.dart';
import 'pieces.dart';
import 'skins.dart';

/// Chess: against the computer on this phone, or with a friend from a chat (live with clocks, or one move a day).

int? _clockTotal(String time) => switch (time) {
      '3' => 3 * 60000,
      '10' => 10 * 60000,
      '30' => 30 * 60000,
      '1d' => 86400000,
      '3d' => 3 * 86400000,
      '7d' => 7 * 86400000,
      _ => null,
    };

int _increment(String time) => time == '3' ? 2000 : 0;
bool _daily(String time) => time.endsWith('d');

/// The opening state: a fresh board and full clocks.
Map<String, dynamic> chessInitial(Map config) {
  final total = _clockTotal('${config['time'] ?? 'none'}');
  return {
    ...ChessPos.start().toState(),
    'moves': <String>[],
    if (total != null) 'clock': {'w': total, 'b': total},
    'turnAt': 0,
  };
}

class ChessScreen extends StatefulWidget {
  const ChessScreen({super.key, required this.host});
  final GameHost host;

  @override
  State<ChessScreen> createState() => _ChessScreenState();
}

class _ChessScreenState extends State<ChessScreen> {
  GameHost get h => widget.host;
  int? selected;
  bool thinking = false;
  bool flipped = false;
  bool _endShown = false;
  Timer? _tick;
  int _pointsWon = 0;

  ChessPos get pos => ChessPos.fromState(h.state);
  String get time => '${h.config['time'] ?? 'none'}';
  String? get level => h.config['level'] as String?;
  bool get hints => h.config['hints'] != false;
  bool get myWhite => h.mySeat == 0;
  bool get myTurn => h.active && h.mySeat >= 0 && pos.white == myWhite && h.state['end'] == null;

  @override
  void initState() {
    super.initState();
    h.addListener(_changed);
    _tick = Timer.periodic(const Duration(milliseconds: 300), (_) => _clockTick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
  }

  @override
  void dispose() {
    h.removeListener(_changed);
    _tick?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (h.state['end'] != null || h.over) {
      _showEnd();
      return;
    }
    final seat = pos.white ? 0 : 1;
    if (h.active && h.seats.length > seat && h.seats[seat].isBot && !thinking) _botMove();
  }

  int _remaining(String side) {
    final clock = h.state['clock'] as Map?;
    if (clock == null) return -1;
    var ms = (clock[side] as num).toInt();
    final turnAt = (h.state['turnAt'] as num?)?.toInt() ?? 0;
    final moving = pos.white ? 'w' : 'b';
    final started = (h.state['moves'] as List).length >= (h.online ? 2 : 1);
    if (side == moving && turnAt > 0 && started && h.state['end'] == null && h.active) ms -= h.now - turnAt;
    return ms;
  }

  void _clockTick() {
    if (!mounted || h.state['clock'] == null || h.state['end'] != null || !h.active) return;
    setState(() {});
    final side = pos.white ? 'w' : 'b';
    if (_remaining(side) <= 0 && (h.mySeat >= 0)) {
      _finish({'why': 'time', 'win': side == 'w' ? 'b' : 'w'});
    }
  }

  Future<void> _botMove() async {
    final seat = pos.white ? 0 : 1;
    thinking = true;
    h.scheduleBot(const Duration(milliseconds: 450), () async {
      final s = Map<String, dynamic>.from(h.state);
      final m = await compute(chessBestMove, {'s': s, 'level': h.seats[seat].bot ?? 'medium'});
      thinking = false;
      if (!mounted || m < 0 || h.state['b'] != s['b']) return;
      await _apply(m);
    });
  }

  Future<void> _apply(int m) async {
    final p = pos;
    final text = moveText(p, m);
    final n = play(p, m);
    final now = h.now;
    final next = <String, dynamic>{
      ...h.state,
      ...n.toState(),
      'moves': [...(h.state['moves'] as List), text],
      'last': [mvFrom(m), mvTo(m)],
      'turnAt': now,
    };
    // Against the computer, keep the history so take-backs can step back (never sent to the server).
    if (!h.online) next['prev'] = Map<String, dynamic>.from(h.state);
    final clock = h.state['clock'] as Map?;
    if (clock != null) {
      final side = p.white ? 'w' : 'b';
      final c = Map<String, dynamic>.from(clock);
      if (_daily(time)) {
        c[side] = _clockTotal(time);
        c[side == 'w' ? 'b' : 'w'] = _clockTotal(time);
      } else {
        c[side] = _remaining(side) + _increment(time);
      }
      next['clock'] = c;
    }
    final moves = legalMoves(n);
    Map? end;
    if (moves.isEmpty) {
      end = inCheck(n) ? {'why': 'mate', 'win': p.white ? 'w' : 'b'} : {'why': 'stalemate'};
    } else if (insufficient(n)) {
      end = {'why': 'material'};
    } else if (n.half >= 100) {
      end = {'why': 'fifty'};
    }
    selected = null;
    if (end != null) {
      next['end'] = end;
      await h.commit(next, done: true, winners: _winnersOf(end));
    } else {
      final opp = h.seats[n.white ? 0 : 1];
      await h.commit(next, notifyUserId: _daily(time) ? opp.userId : null, notifyText: 'Your move in Chess ($text)');
    }
  }

  List<int> _winnersOf(Map end) => end['win'] == 'w' ? [0] : end['win'] == 'b' ? [1] : [];

  Future<void> _finish(Map end) async {
    if (h.state['end'] != null) return;
    await h.commit({...h.state, 'end': end}, done: true, winners: _winnersOf(end));
  }

  Future<void> _tap(int sq) async {
    if (!myTurn || thinking) return;
    final p = pos;
    final piece = p.b[sq];
    if (selected != null) {
      final legal = legalMoves(p).where((m) => mvFrom(m) == selected && mvTo(m) == sq).toList();
      if (legal.isNotEmpty) {
        var m = legal.first;
        if (legal.length > 1) {
          final promo = await _askPromotion(p.white);
          if (promo == null) return;
          m = legal.firstWhere((x) => mvPromo(x) == promo);
        }
        await _apply(m);
        return;
      }
    }
    setState(() => selected = piece != '.' && isWhite(piece) == p.white ? sq : null);
  }

  Future<int?> _askPromotion(bool white) => showModalBottomSheet<int>(
        context: context,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Promote to', style: T.t2),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                for (final (code, k) in [(4, 'Q'), (3, 'R'), (2, 'B'), (1, 'N')])
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(c, code),
                    child: Padding(padding: const EdgeInsets.all(8), child: PieceView(white ? k : k.toLowerCase(), size: 56)),
                  ),
              ]),
            ]),
          ),
        ),
      );

  Future<void> _resign() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Resign this game?'),
        content: Text(h.online ? 'Your friend wins.' : 'The computer wins.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep playing')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Resign')),
        ],
      ),
    );
    if (ok == true) await _finish({'why': 'resign', 'win': myWhite ? 'b' : 'w'});
  }

  Future<void> _showEnd() async {
    if (_endShown) return;
    _endShown = true;
    final end = (h.state['end'] as Map?) ?? {};
    final win = end['win'];
    final iWon = h.mySeat >= 0 && win == (myWhite ? 'w' : 'b');
    final draw = win == null;
    final why = switch (end['why']) {
      'mate' => 'by checkmate',
      'time' => 'on time',
      'resign' => 'by resignation',
      'stalemate' => 'Stalemate',
      'material' => 'Not enough pieces to mate',
      'fifty' => '50 moves without a capture',
      _ => '',
    };
    if (iWon && !h.online && level != null) _pointsWon = await Points.aiWin(context, 'CHESS', level!);
    if (iWon && h.online) _pointsWon = 50;
    if (!mounted) return;
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    showResult(
      context,
      won: iWon,
      title: draw ? 'Draw' : iWon ? 'You won!' : h.mySeat < 0 ? '${h.seatName(win == 'w' ? 0 : 1)} won' : 'You lost',
      subtitle: draw ? why : '${iWon ? 'You won' : 'Lost'} $why',
      points: _pointsWon,
      again: h.publicMatch ? 'Find another player' : 'Play again',
      onAgain: h.publicMatch
          ? () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const QuickMatchScreen(kind: 'CHESS')))
          : h.online
          ? null
          : () {
              _endShown = false;
              _pointsWon = 0;
              h.commit(chessInitial(h.config));
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pos;
    final bottomWhite = flipped ? !myWhite : myWhite || h.mySeat < 0;
    final topSeat = bottomWhite ? 1 : 0, bottomSeat = bottomWhite ? 0 : 1;
    final moves = (h.state['moves'] as List?) ?? [];
    final me = meAsUser(context);
    final check = inCheck(p) && h.state['end'] == null;
    return Scaffold(
      backgroundColor: const Color(0xFF1B1A18),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B1A18),
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Chess', style: T.t2.copyWith(color: Colors.white)),
          Text(_subtitle(), style: T.cap.copyWith(fontSize: 12, color: Colors.white54)),
        ]),
        actions: [
          IconButton(tooltip: 'Turn the board', onPressed: () => setState(() => flipped = !flipped), icon: const Icon(Icons.swap_vert_rounded)),
          if (h.active && h.mySeat >= 0 && h.state['end'] == null)
            IconButton(tooltip: 'Resign', onPressed: _resign, icon: const Icon(Icons.flag_outlined)),
        ],
      ),
      body: SafeArea(
        child: centredScroll(padding: const EdgeInsets.fromLTRB(0, 4, 0, 16), children: [
          if (h.error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Note(text: h.error!)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _bar(topSeat, me)),
          const SizedBox(height: 10),
          AspectRatio(aspectRatio: 1, child: _board(p, bottomWhite, check)),
          const SizedBox(height: 10),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _bar(bottomSeat, me)),
          const SizedBox(height: 12),
          if (moves.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _moveStrip(moves)),
          if (!h.online && h.config['takeback'] != false && h.state['end'] == null) ...[
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
              Expanded(child: Btn('Take back', kind: BtnKind.secondary, icon: Icons.undo_rounded, onPressed: h.state['prev'] == null || thinking ? null : _takeback2)),
            ])),
          ],
          if (h.state['end'] == null && h.active) ...[
            const SizedBox(height: 10),
            Center(
              child: Text(
                thinking ? '${h.seatName(p.white ? 0 : 1)} is thinking…' : myTurn ? (check ? 'Check! Your move' : 'Your move') : 'Waiting for ${h.seatName(p.white ? 0 : 1)}…',
                style: T.cap.copyWith(fontWeight: FontWeight.w800, fontSize: 13.5, color: myTurn ? const Color(0xFFE7C27D) : Colors.white54),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  /// Takes back your last move (and the computer's reply after it).
  void _takeback2() {
    Map? s = h.state['prev'] as Map?;
    // Step back until it's your move again.
    while (s != null && ChessPos.fromState(s).white != myWhite) {
      s = s['prev'] as Map?;
    }
    if (s == null) return;
    h.cancelBot();
    thinking = false;
    selected = null;
    h.commit(Map<String, dynamic>.from(s));
  }

  String _subtitle() {
    final t = switch (time) { '3' => 'Blitz 3 + 2', '10' => 'Rapid 10 min', '30' => 'Classic 30 min', '1d' => '1 day a move', '3d' => '3 days a move', '7d' => '7 days a move', _ => 'No clock' };
    if (!h.online) return 'vs Computer · ${levelLabel[level] ?? ''} · $t';
    return t;
  }

  Widget _bar(int seat, Map me) {
    if (h.seats.length <= seat) return const SizedBox.shrink();
    final s = h.seats[seat];
    final side = seat == 0 ? 'w' : 'b';
    final rem = _remaining(side);
    final turn = pos.white == (seat == 0) && h.state['end'] == null && h.active;
    final captured = _captured(seat == 0);
    return PlayerBar(
      seat: s,
      me: me,
      label: h.seatName(seat),
      active: turn,
      detail: captured.isEmpty
          ? Text(seat == 0 ? 'White' : 'Black', style: T.cap.copyWith(fontSize: 12, color: Colors.white54))
          : SizedBox(
              height: 18,
              child: Row(children: [for (final c in captured) PieceView(c, size: 17)]),
            ),
      trailing: rem < 0
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: turn ? Colors.white : const Color(0xFF3A3834), borderRadius: BorderRadius.circular(10)),
              child: Text(fmtClock(rem),
                  style: T.amt.copyWith(fontSize: 18, color: turn ? const Color(0xFF1B1A18) : Colors.white54, fontWeight: FontWeight.w900)),
            ),
    );
  }

  /// Pieces this side has taken from the other.
  List<String> _captured(bool white) {
    const full = {'p': 8, 'n': 2, 'b': 2, 'r': 2, 'q': 1};
    final b = pos.b;
    final out = <String>[];
    for (final e in full.entries) {
      final k = white ? e.key : e.key.toUpperCase();
      final left = b.where((x) => x == k).length;
      for (var i = left; i < e.value; i++) {
        out.add(k);
      }
    }
    return out;
  }

  Widget _moveStrip(List moves) => SizedBox(
        height: 30,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          reverse: true,
          itemCount: (moves.length + 1) ~/ 2,
          itemBuilder: (_, i) {
            final n = (moves.length + 1) ~/ 2 - 1 - i;
            final w = moves[n * 2];
            final b = n * 2 + 1 < moves.length ? moves[n * 2 + 1] : '';
            return Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(color: i == 0 ? const Color(0xFF3A3834) : const Color(0xFF2A2825), borderRadius: BorderRadius.circular(8)),
                child: Text('${n + 1}. $w $b', style: T.cap.copyWith(fontSize: 12.5, color: i == 0 ? Colors.white : Colors.white60, fontWeight: FontWeight.w700)),
              ),
            );
          },
        ),
      );

  Widget _board(ChessPos p, bool bottomWhite, bool check) {
    final (light, dark, _) = boardColors[Skins.board] ?? boardColors['board-jhamgat']!;
    final last = (h.state['last'] as List?)?.map((e) => (e as num).toInt()).toList();
    final targets = selected == null || !hints ? <int>{} : legalMoves(p).where((m) => mvFrom(m) == selected).map(mvTo).toSet();
    final kingInCheck = check ? kingSq(p.b, p.white) : -1;
    // Edge to edge, like the big chess apps: the board is as wide as the phone.
    return ClipRRect(
      borderRadius: BorderRadius.zero,
      child: LayoutBuilder(builder: (context, box) {
        final cell = box.maxWidth / 8;
        return Stack(children: [
          for (var vr = 0; vr < 8; vr++)
            for (var vc = 0; vc < 8; vc++)
              Builder(builder: (_) {
                final sq = bottomWhite ? vr * 8 + vc : (7 - vr) * 8 + (7 - vc);
                final isLight = (sq ~/ 8 + sq % 8).isEven;
                var color = isLight ? light : dark;
                if (last != null && last.contains(sq)) color = Color.alphaBlend(const Color(0x66F6D365), color);
                if (sq == selected) color = Color.alphaBlend(const Color(0x8814C79A), color);
                if (sq == kingInCheck) color = Color.alphaBlend(const Color(0xAAE5484D), color);
                final piece = p.b[sq];
                return Positioned(
                  left: vc * cell,
                  top: vr * cell,
                  width: cell,
                  height: cell,
                  child: GestureDetector(
                    onTap: () => _tap(sq),
                    child: Container(
                      color: color,
                      child: Stack(children: [
                        if (vc == 0)
                          Positioned(left: 2, top: 1, child: Text('${8 - sq ~/ 8}', style: T.base.copyWith(fontSize: 9.5, fontWeight: FontWeight.w800, color: isLight ? dark : light))),
                        if (vr == 7)
                          Positioned(right: 3, bottom: 0, child: Text('abcdefgh'[sq % 8], style: T.base.copyWith(fontSize: 9.5, fontWeight: FontWeight.w800, color: isLight ? dark : light))),
                        if (piece != '.') Center(child: PieceView(piece, size: cell * 0.94)),
                        if (targets.contains(sq))
                          Center(
                            child: piece == '.'
                                ? Container(width: cell * 0.28, height: cell * 0.28, decoration: const BoxDecoration(color: Color(0x55111827), shape: BoxShape.circle))
                                : Container(
                                    width: cell * 0.92,
                                    height: cell * 0.92,
                                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x55111827), width: cell * 0.08)),
                                  ),
                          ),
                      ]),
                    ),
                  ),
                );
              }),
        ]);
      }),
    );
  }
}

import 'dart:math' as math;

/// Chess rules and the computer player. Squares 0..63, row 0 = rank 8 (black's back rank), so a1 = 56, h8 = 7.
/// Pieces: PNBRQK white, pnbrqk black, '.' empty. A move is f | t << 6 | promo << 12 (promo 1 N, 2 B, 3 R, 4 Q).

class ChessPos {
  ChessPos(this.b, this.white, this.castle, this.ep, this.half);
  final List<String> b;
  final bool white;
  final String castle;
  final int ep;
  final int half;

  static ChessPos start() => ChessPos('rnbqkbnrpppppppp................................PPPPPPPPRNBQKBNR'.split(''), true, 'KQkq', -1, 0);

  static ChessPos fromState(Map s) =>
      ChessPos((s['b'] as String).split(''), s['t'] != 'b', s['c'] as String? ?? '', (s['ep'] as num?)?.toInt() ?? -1, (s['h'] as num?)?.toInt() ?? 0);

  Map<String, dynamic> toState() => {'b': b.join(), 't': white ? 'w' : 'b', 'c': castle, 'ep': ep, 'h': half};

  String key() => '${b.join()}${white ? 'w' : 'b'}$castle$ep';
}

bool isWhite(String p) => p != '.' && p.toUpperCase() == p;
bool isBlack(String p) => p != '.' && p.toLowerCase() == p;
int mvFrom(int m) => m & 63;
int mvTo(int m) => (m >> 6) & 63;
int mvPromo(int m) => m >> 12;
int mv(int f, int t, [int promo = 0]) => f | (t << 6) | (promo << 12);

const _knight = [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)];
const _king = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)];
const _diag = [(-1, -1), (-1, 1), (1, -1), (1, 1)];
const _ortho = [(-1, 0), (1, 0), (0, -1), (0, 1)];

bool attacked(List<String> b, int sq, bool byWhite) {
  final r = sq ~/ 8, c = sq % 8;
  bool mine(String p) => byWhite ? isWhite(p) : isBlack(p);
  // Pawns
  final pr = byWhite ? r + 1 : r - 1;
  if (pr >= 0 && pr < 8) {
    for (final dc in [-1, 1]) {
      final cc = c + dc;
      if (cc >= 0 && cc < 8) {
        final p = b[pr * 8 + cc];
        if (mine(p) && p.toUpperCase() == 'P') return true;
      }
    }
  }
  for (final (dr, dc) in _knight) {
    final rr = r + dr, cc = c + dc;
    if (rr >= 0 && rr < 8 && cc >= 0 && cc < 8) {
      final p = b[rr * 8 + cc];
      if (mine(p) && p.toUpperCase() == 'N') return true;
    }
  }
  for (final (dr, dc) in _king) {
    final rr = r + dr, cc = c + dc;
    if (rr >= 0 && rr < 8 && cc >= 0 && cc < 8) {
      final p = b[rr * 8 + cc];
      if (mine(p) && p.toUpperCase() == 'K') return true;
    }
  }
  for (final (dirs, kinds) in [(_diag, 'BQ'), (_ortho, 'RQ')]) {
    for (final (dr, dc) in dirs) {
      var rr = r + dr, cc = c + dc;
      while (rr >= 0 && rr < 8 && cc >= 0 && cc < 8) {
        final p = b[rr * 8 + cc];
        if (p != '.') {
          if (mine(p) && kinds.contains(p.toUpperCase())) return true;
          break;
        }
        rr += dr;
        cc += dc;
      }
    }
  }
  return false;
}

int kingSq(List<String> b, bool white) => b.indexOf(white ? 'K' : 'k');

bool inCheck(ChessPos p) {
  final k = kingSq(p.b, p.white);
  return k >= 0 && attacked(p.b, k, !p.white);
}

List<int> pseudoMoves(ChessPos p) {
  final out = <int>[];
  final b = p.b;
  final w = p.white;
  bool own(String x) => w ? isWhite(x) : isBlack(x);
  bool enemy(String x) => w ? isBlack(x) : isWhite(x);
  for (var sq = 0; sq < 64; sq++) {
    final pc = b[sq];
    if (!own(pc)) continue;
    final r = sq ~/ 8, c = sq % 8;
    switch (pc.toUpperCase()) {
      case 'P':
        final dir = w ? -1 : 1;
        final startRow = w ? 6 : 1, lastRow = w ? 0 : 7;
        void add(int t) {
          if (t ~/ 8 == lastRow) {
            for (final pr in [4, 1, 3, 2]) {
              out.add(mv(sq, t, pr));
            }
          } else {
            out.add(mv(sq, t));
          }
        }
        final one = sq + dir * 8;
        if (one >= 0 && one < 64 && b[one] == '.') {
          add(one);
          final two = sq + dir * 16;
          if (r == startRow && b[two] == '.') out.add(mv(sq, two));
        }
        for (final dc in [-1, 1]) {
          final cc = c + dc, rr = r + dir;
          if (cc < 0 || cc > 7 || rr < 0 || rr > 7) continue;
          final t = rr * 8 + cc;
          if (enemy(b[t]) || t == p.ep) add(t);
        }
      case 'N':
        for (final (dr, dc) in _knight) {
          final rr = r + dr, cc = c + dc;
          if (rr < 0 || rr > 7 || cc < 0 || cc > 7) continue;
          final t = rr * 8 + cc;
          if (!own(b[t])) out.add(mv(sq, t));
        }
      case 'K':
        for (final (dr, dc) in _king) {
          final rr = r + dr, cc = c + dc;
          if (rr < 0 || rr > 7 || cc < 0 || cc > 7) continue;
          final t = rr * 8 + cc;
          if (!own(b[t])) out.add(mv(sq, t));
        }
        final home = w ? 60 : 4;
        if (sq == home && !attacked(b, home, !w)) {
          final ks = w ? 'K' : 'k', qs = w ? 'Q' : 'q';
          if (p.castle.contains(ks) && b[home + 1] == '.' && b[home + 2] == '.' && b[home + 3] == (w ? 'R' : 'r') &&
              !attacked(b, home + 1, !w) && !attacked(b, home + 2, !w)) {
            out.add(mv(home, home + 2));
          }
          if (p.castle.contains(qs) && b[home - 1] == '.' && b[home - 2] == '.' && b[home - 3] == '.' && b[home - 4] == (w ? 'R' : 'r') &&
              !attacked(b, home - 1, !w) && !attacked(b, home - 2, !w)) {
            out.add(mv(home, home - 2));
          }
        }
      default:
        final dirs = switch (pc.toUpperCase()) { 'B' => _diag, 'R' => _ortho, _ => [..._diag, ..._ortho] };
        for (final (dr, dc) in dirs) {
          var rr = r + dr, cc = c + dc;
          while (rr >= 0 && rr < 8 && cc >= 0 && cc < 8) {
            final t = rr * 8 + cc;
            if (own(b[t])) break;
            out.add(mv(sq, t));
            if (b[t] != '.') break;
            rr += dr;
            cc += dc;
          }
        }
    }
  }
  return out;
}

ChessPos play(ChessPos p, int m) {
  final b = List<String>.of(p.b);
  final f = mvFrom(m), t = mvTo(m), promo = mvPromo(m);
  final pc = b[f];
  final up = pc.toUpperCase();
  final captured = b[t] != '.';
  var ep = -1;
  if (up == 'P' && t == p.ep && b[t] == '.') b[p.white ? t + 8 : t - 8] = '.';
  if (up == 'P' && (t - f).abs() == 16) ep = (f + t) ~/ 2;
  b[t] = promo == 0 ? pc : (p.white ? ' NBRQ'[promo] : ' nbrq'[promo]);
  b[f] = '.';
  if (up == 'K' && (t - f).abs() == 2) {
    if (t > f) {
      b[f + 1] = b[f + 3];
      b[f + 3] = '.';
    } else {
      b[f - 1] = b[f - 4];
      b[f - 4] = '.';
    }
  }
  var c = p.castle;
  if (up == 'K') c = c.replaceAll(p.white ? RegExp('[KQ]') : RegExp('[kq]'), '');
  for (final (sq, flag) in [(63, 'K'), (56, 'Q'), (7, 'k'), (0, 'q')]) {
    if (f == sq || t == sq) c = c.replaceAll(flag, '');
  }
  return ChessPos(b, !p.white, c, ep, up == 'P' || captured ? 0 : p.half + 1);
}

List<int> legalMoves(ChessPos p) => [
      for (final m in pseudoMoves(p))
        if (!_leavesKing(p, m)) m
    ];

bool _leavesKing(ChessPos p, int m) {
  final n = play(p, m);
  final k = kingSq(n.b, p.white);
  return k < 0 || attacked(n.b, k, !p.white);
}

/// Only kings (or king and one minor piece each side or less): nobody can mate.
bool insufficient(ChessPos p) {
  final rest = p.b.where((x) => x != '.' && x.toUpperCase() != 'K').toList();
  if (rest.isEmpty) return true;
  return rest.length == 1 && 'NBnb'.contains(rest.first);
}

String sqName(int sq) => '${'abcdefgh'[sq % 8]}${8 - sq ~/ 8}';

/// Short move text, e.g. "Nf3", "exd5", "O-O", "e8=Q".
String moveText(ChessPos p, int m) {
  final f = mvFrom(m), t = mvTo(m);
  final pc = p.b[f].toUpperCase();
  if (pc == 'K' && (t - f).abs() == 2) return t > f ? 'O-O' : 'O-O-O';
  final cap = p.b[t] != '.' || (pc == 'P' && t == p.ep);
  final promo = mvPromo(m) == 0 ? '' : '=${' NBRQ'[mvPromo(m)]}';
  final base = pc == 'P' ? '${cap ? '${'abcdefgh'[f % 8]}x' : ''}${sqName(t)}$promo' : '$pc${cap ? 'x' : ''}${sqName(t)}';
  final n = play(p, m);
  if (inCheck(n)) return legalMoves(n).isEmpty ? '$base#' : '$base+';
  return base;
}

// ------------------------------------------------------------------ the computer

const _val = {'P': 100, 'N': 320, 'B': 330, 'R': 500, 'Q': 900, 'K': 0};

// Piece-square bonuses from white's side (row 0 = rank 8): pieces like the centre, pawns like to advance.
const _pawnPst = [
  0, 0, 0, 0, 0, 0, 0, 0, 50, 50, 50, 50, 50, 50, 50, 50, 10, 10, 20, 30, 30, 20, 10, 10, 5, 5, 10, 25, 25, 10, 5, 5, //
  0, 0, 0, 20, 20, 0, 0, 0, 5, -5, -10, 0, 0, -10, -5, 5, 5, 10, 10, -20, -20, 10, 10, 5, 0, 0, 0, 0, 0, 0, 0, 0
];
const _knightPst = [
  -50, -40, -30, -30, -30, -30, -40, -50, -40, -20, 0, 0, 0, 0, -20, -40, -30, 0, 10, 15, 15, 10, 0, -30, -30, 5, 15, 20, 20, 15, 5, -30, //
  -30, 0, 15, 20, 20, 15, 0, -30, -30, 5, 10, 15, 15, 10, 5, -30, -40, -20, 0, 5, 5, 0, -20, -40, -50, -40, -30, -30, -30, -30, -40, -50
];
const _centre = [
  -20, -10, -10, -10, -10, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 10, 10, 5, 0, -10, -10, 5, 5, 10, 10, 5, 5, -10, //
  -10, 0, 10, 10, 10, 10, 0, -10, -10, 10, 10, 10, 10, 10, 10, -10, -10, 5, 0, 0, 0, 0, 5, -10, -20, -10, -10, -10, -10, -10, -10, -20
];
const _kingPst = [
  -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, //
  -20, -30, -30, -40, -40, -30, -30, -20, -10, -20, -20, -20, -20, -20, -20, -10, 20, 20, 0, 0, 0, 0, 20, 20, 20, 30, 10, 0, 0, 10, 30, 20
];

int _pst(String up, int sq) => switch (up) { 'P' => _pawnPst[sq], 'N' => _knightPst[sq], 'K' => _kingPst[sq], 'Q' || 'B' => _centre[sq], _ => 0 };

/// Score for the side to move.
int evaluate(ChessPos p) {
  var s = 0;
  for (var sq = 0; sq < 64; sq++) {
    final pc = p.b[sq];
    if (pc == '.') continue;
    final up = pc.toUpperCase();
    if (isWhite(pc)) {
      s += _val[up]! + _pst(up, sq);
    } else {
      s -= _val[up]! + _pst(up, (7 - sq ~/ 8) * 8 + sq % 8);
    }
  }
  return p.white ? s : -s;
}

int _capValue(ChessPos p, int m) {
  final t = p.b[mvTo(m)];
  return t == '.' ? (mvPromo(m) == 4 ? 800 : 0) : _val[t.toUpperCase()]! * 10 - _val[p.b[mvFrom(m)].toUpperCase()]!;
}

int _quiesce(ChessPos p, int alpha, int beta, int depth) {
  final stand = evaluate(p);
  if (depth == 0) return stand;
  if (stand >= beta) return beta;
  if (stand > alpha) alpha = stand;
  final caps = pseudoMoves(p).where((m) => p.b[mvTo(m)] != '.').toList()..sort((a, b) => _capValue(p, b) - _capValue(p, a));
  for (final m in caps) {
    if (p.b[mvTo(m)].toUpperCase() == 'K') return 50000;
    final n = play(p, m);
    final k = kingSq(n.b, p.white);
    if (k < 0 || attacked(n.b, k, !p.white)) continue;
    final sc = -_quiesce(n, -beta, -alpha, depth - 1);
    if (sc >= beta) return beta;
    if (sc > alpha) alpha = sc;
  }
  return alpha;
}

int _search(ChessPos p, int depth, int alpha, int beta, int ply) {
  if (depth == 0) return _quiesce(p, alpha, beta, 3);
  final moves = pseudoMoves(p)..sort((a, b) => _capValue(p, b) - _capValue(p, a));
  var any = false;
  for (final m in moves) {
    final n = play(p, m);
    final k = kingSq(n.b, p.white);
    if (k < 0 || attacked(n.b, k, !p.white)) continue;
    any = true;
    final sc = -_search(n, depth - 1, -beta, -alpha, ply + 1);
    if (sc >= beta) return beta;
    if (sc > alpha) alpha = sc;
  }
  if (!any) return inCheck(p) ? -100000 + ply : 0;
  return alpha;
}

/// The computer's move for [args] = {'s': state, 'level': easy|medium|hard}. Runs in a background isolate.
int chessBestMove(Map args) {
  final p = ChessPos.fromState(args['s'] as Map);
  final level = args['level'] as String? ?? 'medium';
  final r = math.Random();
  final moves = legalMoves(p);
  if (moves.isEmpty) return -1;
  if (level == 'easy') {
    // A beginner: mostly random, sometimes grabs a piece, never misses a mate in one.
    for (final m in moves) {
      final n = play(p, m);
      if (inCheck(n) && legalMoves(n).isEmpty) return m;
    }
    final caps = moves.where((m) => p.b[mvTo(m)] != '.').toList();
    if (caps.isNotEmpty && r.nextDouble() < 0.4) return caps[r.nextInt(caps.length)];
    return moves[r.nextInt(moves.length)];
  }
  final depth = level == 'hard' ? 3 : 2;
  final scored = <(int, int)>[];
  for (final m in moves) {
    final n = play(p, m);
    scored.add((m, -_search(n, depth, -1000000, 1000000, 1)));
  }
  scored.sort((a, b) => b.$2 - a.$2);
  // Medium picks among moves close to the best, so it plays a bit differently every game.
  final margin = level == 'hard' ? 8 : 30;
  final good = scored.where((x) => x.$2 >= scored.first.$2 - margin).toList();
  return good[r.nextInt(good.length)].$1;
}

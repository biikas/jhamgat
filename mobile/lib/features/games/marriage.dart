import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'callbreak.dart' show CardFan;
import 'cards.dart';
import 'common.dart';
import 'skins.dart';

/// Marriage (Nepali rummy): three decks, 21 cards each. Make sets of three. Show three pure sets (pure runs or
/// tunnelas) to see the Maal; after that, the Maal's family is wild. Finish with seven sets and a last discard.
/// Points only: Maal is counted between players at the end of each round, the finisher gets a bonus.

const _ranks = '23456789TJQKA';
const _suits = 'SHCD';
int _r(String c) => _ranks.indexOf(c[0]);
String _s(String c) => c[1];
bool _red(String c) => c[1] == 'H' || c[1] == 'D';

// ---------------------------------------------------------------- rules

class Maal {
  Maal(this.card);
  final String? card; // null until seen

  int get _rm => _r(card!);
  String get _sm => _s(card!);
  String? get jhiplu => card == null ? null : '${_ranks[(_rm + 12) % 13]}$_sm';
  String? get poplu => card == null ? null : '${_ranks[(_rm + 1) % 13]}$_sm';

  bool isTiplu(String c) => card != null && c == card;
  bool isAlter(String c) => card != null && _r(c) == _rm && _s(c) != _sm && _red(c) == _red(card!);

  /// Wild: any card of the Maal's rank, and Jhiplu / Poplu.
  bool isWild(String c) => card != null && (_r(c) == _rm || c == jhiplu || c == poplu);

  int points(String c) {
    if (card == null) return 0;
    if (isTiplu(c)) return 3;
    if (isAlter(c)) return 5;
    if (c == jhiplu || c == poplu) return 2;
    return 0;
  }
}

bool _seq(List<int> rs) {
  final s = [...rs]..sort();
  if (s[0] + 1 == s[1] && s[1] + 1 == s[2]) return true;
  return s[0] == 0 && s[1] == 1 && s[2] == 12; // A-2-3
}

bool isTunnela(List<String> m) => m[0] == m[1] && m[1] == m[2];
bool isPureRun(List<String> m) => _s(m[0]) == _s(m[1]) && _s(m[1]) == _s(m[2]) && _seq(m.map(_r).toList());
bool isPure(List<String> m) => isTunnela(m) || isPureRun(m);
bool isTrial(List<String> m) => _r(m[0]) == _r(m[1]) && _r(m[1]) == _r(m[2]) && {_s(m[0]), _s(m[1]), _s(m[2])}.length == 3;

/// Any set that counts for finishing: pure, a trial, or (once the Maal is seen) one completed by wild cards.
bool isSet(List<String> m, Maal maal) {
  if (isPure(m) || isTrial(m)) return true;
  if (maal.card == null) return false;
  final plain = m.where((c) => !maal.isWild(c)).toList();
  if (plain.length <= 1) return true;
  if (plain.length == 3) return false;
  final a = plain[0], b = plain[1];
  if (_r(a) == _r(b)) return true;
  if (_s(a) != _s(b)) return false;
  final d = (_r(a) - _r(b)).abs();
  if (d == 1 || d == 2) return true;
  final lo = math.min(_r(a), _r(b)), hi = math.max(_r(a), _r(b));
  return hi == 12 && (lo == 0 || lo == 1); // A with 2 or 3
}

/// Splits [cards] (a multiple of 3) into sets, or returns null.
List<List<String>>? partition(List<String> cards, Maal maal, {bool pureOnly = false}) {
  final memo = <String, bool>{};
  List<List<String>>? go(List<String> left) {
    if (left.isEmpty) return [];
    final key = ([...left]..sort()).join(',');
    if (memo[key] == false) return null;
    final a = left.first;
    final rest = left.sublist(1);
    final tried = <String>{};
    for (var i = 0; i < rest.length; i++) {
      for (var j = i + 1; j < rest.length; j++) {
        final m = [a, rest[i], rest[j]];
        final k = ([rest[i], rest[j]]..sort()).join();
        if (!tried.add(k)) continue;
        if (!(pureOnly ? isPure(m) : isSet(m, maal))) continue;
        final next = [...rest]
          ..removeAt(j)
          ..removeAt(i);
        final sub = go(next);
        if (sub != null) return [m, ...sub];
      }
    }
    memo[key] = false;
    return null;
  }

  return go([...cards]);
}

/// Three disjoint pure sets in [hand] (to see the Maal), or null.
List<List<String>>? findShow(List<String> hand) {
  final melds = <List<String>>[];
  final seen = <String>{};
  for (var i = 0; i < hand.length; i++) {
    for (var j = i + 1; j < hand.length; j++) {
      for (var k = j + 1; k < hand.length; k++) {
        final m = [hand[i], hand[j], hand[k]];
        if (!isPure(m)) continue;
        final key = ([...m]..sort()).join();
        if (seen.add(key)) melds.add(m);
      }
    }
  }
  bool take(Map<String, int> bag, List<String> m) {
    final b = Map.of(bag);
    for (final c in m) {
      if ((b[c] ?? 0) == 0) return false;
      b[c] = b[c]! - 1;
    }
    bag
      ..clear()
      ..addAll(b);
    return true;
  }

  final bag = <String, int>{};
  for (final c in hand) {
    bag[c] = (bag[c] ?? 0) + 1;
  }
  List<List<String>>? go(int from, Map<String, int> b, List<List<String>> got) {
    if (got.length == 3) return got;
    for (var i = from; i < melds.length; i++) {
      final nb = Map.of(b);
      if (!take(nb, melds[i])) continue;
      final r = go(i + 1, nb, [...got, melds[i]]);
      if (r != null) return r;
    }
    return null;
  }

  return go(0, bag, []);
}

/// With the Maal seen and a card drawn: the card to throw that finishes the hand, or null.
String? findFinish(List<String> hand, Maal maal) {
  if (maal.card == null || hand.length % 3 != 1) return null;
  final tried = <String>{};
  // Prefer to throw a plain card over a wild one.
  final order = [...hand]..sort((a, b) => (maal.isWild(a) ? 1 : 0) - (maal.isWild(b) ? 1 : 0));
  for (final c in order) {
    if (!tried.add(c)) continue;
    final rest = [...hand]..remove(c);
    if (partition(rest, maal) != null) return c;
  }
  return null;
}

/// Can the top of the discard pile be taken? Only to complete a set straight away (pure before the Maal is seen).
bool canTake(List<String> hand, String card, Maal maal, bool seen) {
  for (var i = 0; i < hand.length; i++) {
    for (var j = i + 1; j < hand.length; j++) {
      final m = [card, hand[i], hand[j]];
      if (seen ? isSet(m, maal) : isPure(m)) return true;
    }
  }
  return false;
}

/// How useful a card is in [hand]: pairs and near-runs it belongs to. Lower = better to throw.
double usefulness(String c, List<String> hand, Maal maal) {
  if (maal.isWild(c)) return 100;
  var u = 0.0;
  var self = false;
  for (final o in hand) {
    if (identical(o, c) && !self) {
      self = true;
      continue;
    }
    if (o == c) u += 3; // towards a tunnela
    if (_s(o) == _s(c)) {
      final d = (_r(o) - _r(c)).abs();
      if (d == 1) u += 2.2;
      if (d == 2) u += 1.2;
      if ((_r(o) == 12 && _r(c) <= 1) || (_r(c) == 12 && _r(o) <= 1)) u += 1;
    } else if (_r(o) == _r(c)) {
      u += 1.4; // towards a trial
    }
  }
  return u + maal.points(c) * 2;
}

String botDiscard(List<String> hand, Maal maal, String level, {String? notThis}) {
  final cands = hand.where((c) => c != notThis).toList();
  if (level == 'easy') {
    final plain = cands.where((c) => !maal.isWild(c)).toList();
    final pool = plain.isEmpty ? cands : plain;
    return pool[rng.nextInt(pool.length)];
  }
  cands.sort((a, b) => usefulness(a, hand, maal).compareTo(usefulness(b, hand, maal)));
  return cands.first;
}

List<List<String>> _deal(int n) {
  final deck = [for (var d = 0; d < 3; d++) for (final s in _suits.split('')) for (final r in _ranks.split('')) '$r$s']..shuffle(rng);
  return [for (var i = 0; i < n; i++) deck.sublist(i * 21, i * 21 + 21), deck.sublist(n * 21)];
}

Map<String, dynamic> marriageRound(Map<String, dynamic>? prev, int n, int rounds) {
  final dealt = _deal(n);
  final stock = dealt.last;
  final maal = stock.removeLast();
  final first = stock.removeLast();
  final dealer = prev == null ? rng.nextInt(n) : ((prev['dealer'] as num).toInt() + 1) % n;
  return {
    'round': prev == null ? 1 : (prev['round'] as num).toInt() + 1,
    'rounds': rounds,
    'n': n,
    'dealer': dealer,
    'hands': [for (var i = 0; i < n; i++) _sortHand(dealt[i])],
    'stock': stock,
    'discard': [first],
    'maal': maal,
    'seen': List.filled(n, false),
    'shown': [for (var i = 0; i < n; i++) <List<String>>[]],
    'turn': (dealer + 1) % n,
    'phase': 'draw',
    'took': null,
    'scores': prev == null ? [for (var i = 0; i < n; i++) <int>[]] : prev['scores'],
    'result': null,
    'log': 'Round ${prev == null ? 1 : (prev['round'] as num).toInt() + 1}: show 3 pure sets to see the Maal',
    'turnAt': 0,
  };
}

List<String> _sortHand(List<String> h) => [...h]..sort((a, b) => _s(a) != _s(b) ? _suits.indexOf(_s(a)) - _suits.indexOf(_s(b)) : _r(a) - _r(b));

/// End of a round: Maal counted between everyone who saw it; the finisher gets 3 from those who saw, 10 from those who didn't.
Map<String, dynamic> settle(Map<String, dynamic> s, int winner) {
  final n = (s['n'] as num).toInt();
  final maal = Maal(s['maal'] as String);
  final seen = [for (final x in s['seen']) x == true];
  final pts = List.filled(n, 0);
  for (var i = 0; i < n; i++) {
    if (!seen[i]) continue;
    final all = [...List<String>.from((s['hands'] as List)[i]), for (final m in (s['shown'] as List)[i]) ...List<String>.from(m)];
    pts[i] = all.fold(0, (a, c) => a + maal.points(c));
    if (all.contains(maal.card) && all.contains(maal.jhiplu) && all.contains(maal.poplu)) pts[i] += 10; // Marriage
    for (final m in (s['shown'] as List)[i]) {
      if (isTunnela(List<String>.from(m))) pts[i] += 5;
    }
  }
  final total = pts.fold(0, (a, b) => a + b);
  final net = [for (var i = 0; i < n; i++) pts[i] * n - total];
  for (var i = 0; i < n; i++) {
    if (i == winner) continue;
    final fee = seen[i] ? 3 : 10;
    net[i] -= fee;
    net[winner] += fee;
  }
  return {'maal': pts, 'net': net, 'winner': winner};
}

// ---------------------------------------------------------------- screen

class MarriageScreen extends StatefulWidget {
  const MarriageScreen({super.key, required this.host});
  final GameHost host;

  @override
  State<MarriageScreen> createState() => _MarriageScreenState();
}

class _MarriageScreenState extends State<MarriageScreen> {
  GameHost get h => widget.host;
  Map<String, dynamic> get s => h.state;
  int get n => (s['n'] as num).toInt();
  int get turn => (s['turn'] as num).toInt();
  String get phase => s['phase'] as String;
  int get me => h.mySeat < 0 ? 0 : h.mySeat;
  List<String> hand(int i) => List<String>.from((s['hands'] as List)[i]);
  List<List<String>> shown(int i) => [for (final m in (s['shown'] as List)[i]) List<String>.from(m)];
  bool seen(int i) => (s['seen'] as List)[i] == true;
  List<String> get stock => List<String>.from(s['stock']);
  List<String> get discard => List<String>.from(s['discard']);
  Maal maalFor(int i) => Maal(seen(i) ? s['maal'] as String : null);
  bool get myTurn => h.active && h.mySeat >= 0 && turn == h.mySeat && (phase == 'draw' || phase == 'discard');

  String? selected;
  bool bySets = true;

  // The set searches are costly: work them out once per hand, not on every redraw.
  String? _key;
  String? _finishCache;
  bool _showCache = false;
  List<List<String>>? _groupsCache;
  void _analyse() {
    final hd = hand(me);
    final key = '${hd.join()}|${seen(me)}|$phase|$turn|$bySets';
    if (key == _key) return;
    _key = key;
    final maal = maalFor(me);
    final mine = h.active && h.mySeat >= 0 && turn == h.mySeat && phase == 'discard';
    _showCache = mine && !seen(me) && findShow(hd) != null;
    _finishCache = mine && seen(me) ? findFinish(hd, maal) : null;
    _groupsCache = _computeGroups();
  }
  bool busy = false;
  bool _endShown = false;

  @override
  void initState() {
    super.initState();
    h.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _changed());
  }

  @override
  void dispose() {
    h.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      if (selected != null && !hand(me).contains(selected)) selected = null;
    });
    if (phase == 'over' || h.over) {
      _showEnd();
      return;
    }
    if (!h.active) return;
    if (phase == 'scored') {
      h.scheduleBot(const Duration(milliseconds: 4500), _nextRound);
    } else if (h.seats[turn].isBot) {
      h.scheduleBot(Duration(milliseconds: phase == 'draw' ? 700 : 900), _botAct);
    }
  }

  // ---- moves ----

  Map<String, dynamic> _with(int seat, {List<String>? hd, List<String>? st, List<String>? dc}) {
    final hands = [for (var i = 0; i < n; i++) i == seat && hd != null ? hd : hand(i)];
    return {...s, 'hands': hands, if (st != null) 'stock': st, if (dc != null) 'discard': dc, 'turnAt': h.now};
  }

  Future<void> _draw({required bool fromDiscard}) async {
    if (busy || phase != 'draw') return;
    final seat = turn;
    var st = stock, dc = discard;
    final hd = hand(seat);
    String card;
    if (fromDiscard) {
      card = dc.removeLast();
      if (!canTake(hd, card, maalFor(seat), seen(seat))) return;
    } else {
      if (st.isEmpty) {
        // Shuffle the discards (all but the top) back in.
        final top = dc.removeLast();
        st = [...dc]..shuffle(rng);
        dc = [top];
      }
      card = st.removeLast();
    }
    busy = true;
    hd.add(card);
    if (seat == me) {
      HapticFeedback.selectionClick();
      selected = null;
    }
    final next = _with(seat, hd: hd, st: st, dc: dc)
      ..['phase'] = 'discard'
      ..['took'] = fromDiscard ? card : null
      ..['log'] = '${h.seatName(seat)} ${fromDiscard ? 'took the ${_name(card)}' : 'drew a card'}';
    busy = false;
    await h.commit(next);
  }

  Future<void> _show() async {
    if (busy || phase != 'discard' || seen(turn)) return;
    final seat = turn;
    final hd = hand(seat);
    final sets = findShow(hd);
    if (sets == null) return;
    busy = true;
    for (final m in sets) {
      for (final c in m) {
        hd.remove(c);
      }
    }
    final sh = [for (var i = 0; i < n; i++) i == seat ? sets : shown(i)];
    final sn = [for (var i = 0; i < n; i++) i == seat || seen(i)];
    final next = _with(seat, hd: hd)
      ..['shown'] = sh
      ..['seen'] = sn
      ..['log'] = '${h.seatName(seat)} showed 3 sets and saw the Maal';
    if (seat == me) HapticFeedback.mediumImpact();
    busy = false;
    await h.commit(next);
  }

  Future<void> _throw(String card) async {
    if (busy || phase != 'discard') return;
    final seat = turn;
    final hd = hand(seat);
    if (!hd.contains(card)) return;
    if (s['took'] == card && hd.where((c) => c == card).length == 1) {
      if (seat == me) toast(context, 'You can\'t throw the card you just took.');
      return;
    }
    busy = true;
    final maal = maalFor(seat);
    final finishing = seen(seat) && partition([...hd]..remove(card), maal) != null;
    hd.remove(card);
    final dc = [...discard, card];
    var next = _with(seat, hd: hd, dc: dc)
      ..['took'] = null
      ..['turn'] = (seat + 1) % n
      ..['phase'] = 'draw'
      ..['log'] = '${h.seatName(seat)} threw the ${_name(card)}';
    if (finishing) {
      final result = settle(next, seat);
      final scores = [for (var i = 0; i < n; i++) [...List<int>.from((s['scores'] as List)[i]), (result['net'] as List)[i] as int]];
      next = {...next, 'phase': 'scored', 'result': result, 'scores': scores, 'turn': seat, 'log': '${h.seatName(seat)} finished the round!'};
      if ((s['round'] as num).toInt() >= (s['rounds'] as num).toInt()) {
        final winners = _leaders(scores);
        next['phase'] = 'over';
        next['winners'] = winners;
        busy = false;
        await h.commit(next, done: true, winners: winners);
        return;
      }
    }
    busy = false;
    await h.commit(next);
  }

  List<int> _leaders(List<List<int>> scores) {
    final totals = [for (final x in scores) x.fold(0, (a, b) => a + b)];
    final top = totals.reduce(math.max);
    return [for (var i = 0; i < n; i++) if (totals[i] == top) i];
  }

  Future<void> _nextRound() async {
    if (phase != 'scored') return;
    await h.commit(marriageRound(s, n, (s['rounds'] as num).toInt()));
  }

  void _botAct() {
    final seat = turn;
    if (!h.seats[seat].isBot) return;
    final level = h.seats[seat].bot ?? 'medium';
    final maal = maalFor(seat);
    if (phase == 'draw') {
      final top = discard.isEmpty ? null : discard.last;
      final take = top != null && level != 'easy' && !maal.isWild(top) && canTake(hand(seat), top, maal, seen(seat));
      _draw(fromDiscard: take);
      return;
    }
    if (phase != 'discard') return;
    if (!seen(seat) && findShow(hand(seat)) != null) {
      _show();
      return;
    }
    final hd = hand(seat);
    final fin = findFinish(hd, maal);
    if (fin != null && (level != 'easy' || rng.nextDouble() < 0.7)) {
      _throw(fin);
      return;
    }
    _throw(botDiscard(hd, maal, level, notThis: s['took'] as String?));
  }

  // ---- end ----

  Future<void> _showEnd() async {
    if (_endShown) return;
    _endShown = true;
    final winners = [for (final w in (s['winners'] as List? ?? h.winners)) (w as num).toInt()];
    final iWon = winners.contains(h.mySeat);
    var pts = 0;
    if (iWon && !h.online) pts = await Points.aiWin(context, 'MARRIAGE', h.seats.firstWhere((x) => x.isBot).bot ?? 'medium');
    if (iWon && h.online && h.seats.where((x) => x.userId != null).length >= 2) pts = 50;
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    showResult(context,
        won: iWon,
        title: iWon ? 'You won the table!' : '${winners.map(h.seatName).join(' & ')} won',
        subtitle: 'After ${s['round']} round${s['round'] == 1 ? '' : 's'} of Marriage',
        points: pts,
        onAgain: h.online
            ? null
            : () {
                _endShown = false;
                h.commit(marriageRound(null, n, (s['rounds'] as num).toInt()));
              });
  }

  static String _name(String c) {
    final r = c[0] == 'T' ? '10' : c[0] == 'J' ? 'Jack' : c[0] == 'Q' ? 'Queen' : c[0] == 'K' ? 'King' : c[0] == 'A' ? 'Ace' : c[0];
    return '$r${suitGlyphs[c[1]]}';
  }

  static const suitGlyphs = {'S': '♠', 'H': '♥', 'D': '♦', 'C': '♣'};
  static const _felt1 = Color(0xFF5B1E3A), _felt2 = Color(0xFF240A18), _gold = Color(0xFFE7C27D), _ink = Color(0xFF12060D);

  // ---- UI ----

  /// My hand in display order: found sets first (each together), then the rest by suit.
  List<List<String>> _groups() {
    _analyse();
    return _groupsCache!;
  }

  List<List<String>> _computeGroups() {
    final hd = hand(me);
    if (!bySets) return [_sortHand(hd)];
    final maal = maalFor(me);
    final left = [...hd];
    final groups = <List<String>>[];
    // Greedy: pure sets first, then any set.
    for (final pure in [true, false]) {
      var found = true;
      while (found) {
        found = false;
        outer:
        for (var i = 0; i < left.length; i++) {
          for (var j = i + 1; j < left.length; j++) {
            for (var k = j + 1; k < left.length; k++) {
              final m = [left[i], left[j], left[k]];
              if (pure ? isPure(m) : isSet(m, maal)) {
                groups.add(_sortHand(m));
                left
                  ..removeAt(k)
                  ..removeAt(j)
                  ..removeAt(i);
                found = true;
                break outer;
              }
            }
          }
        }
      }
    }
    return [...groups, if (left.isNotEmpty) _sortHand(left)];
  }

  @override
  Widget build(BuildContext context) {
    final meUser = meAsUser(context);
    final maal = maalFor(me);
    final myHand = hand(me);
    _analyse();
    final canShow = _showCache;
    final finish = _finishCache;
    final top = discard.isEmpty ? null : discard.last;
    final canTakeTop = myTurn && phase == 'draw' && top != null && canTake(myHand, top, maal, seen(me));
    final others = [for (var k = 1; k < n; k++) (me + k) % n];
    return Scaffold(
      backgroundColor: _ink,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 8, 0),
            child: Row(children: [
              const BackButton(color: Colors.white),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Marriage', style: T.t2.copyWith(color: Colors.white, fontSize: 18)),
                  Text(h.online ? 'With friends' : 'Against the computer', style: T.cap.copyWith(fontSize: 12, color: Colors.white54)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(border: Border.all(color: _gold.withValues(alpha: 0.5)), borderRadius: BorderRadius.circular(20)),
                child: Text('ROUND ${s['round']} / ${s['rounds']}', style: T.lab.copyWith(color: _gold, fontSize: 11, letterSpacing: 1.2)),
              ),
              IconButton(tooltip: 'Scores', onPressed: _scoreboard, icon: const Icon(Icons.table_rows_rounded, color: Colors.white70)),
              IconButton(tooltip: 'How to play', onPressed: _rules, icon: const Icon(Icons.help_outline_rounded, color: Colors.white70)),
            ]),
          ),
          if (h.error != null) Padding(padding: const EdgeInsets.all(8), child: Note(text: h.error!)),
          // table
          Container(
            margin: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: const LinearGradient(colors: [Color(0xFF3A2A1E), Color(0xFF17100B)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
            ),
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const RadialGradient(colors: [_felt1, _felt2], radius: 1.0),
                border: Border.all(color: _gold.withValues(alpha: 0.35)),
              ),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [for (final i in others) _seat(i, meUser)]),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  _pile('Deck', '${stock.length}',
                      GestureDetector(
                        onTap: myTurn && phase == 'draw' ? () => _draw(fromDiscard: false) : null,
                        child: _glow(myTurn && phase == 'draw', Stack(children: [
                          Transform.translate(offset: const Offset(3, -3), child: CardBack(id: Skins.cards, width: 54, height: 76)),
                          CardBack(id: Skins.cards, width: 54, height: 76),
                        ])),
                      )),
                  const SizedBox(width: 18),
                  _pile(canTakeTop ? 'Tap to take' : 'Thrown', '',
                      GestureDetector(
                        onTap: canTakeTop ? () => _draw(fromDiscard: true) : null,
                        child: top == null
                            ? Container(width: 54, height: 76, decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white24)))
                            : AnimatedSwitcher(
                                duration: const Duration(milliseconds: 250),
                                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                                child: _glow(canTakeTop, PlayingCard(top, key: ValueKey('${discard.length}$top'), width: 54, height: 76)),
                              ),
                      )),
                  const SizedBox(width: 18),
                  _pile('Maal', seen(me) ? 'seen' : 'show 3 to see',
                      seen(me)
                          ? Container(
                              decoration: BoxDecoration(boxShadow: [BoxShadow(color: _gold.withValues(alpha: 0.6), blurRadius: 14)]),
                              child: PlayingCard(s['maal'] as String, width: 54, height: 76),
                            )
                          : Stack(alignment: Alignment.center, children: [
                              CardBack(id: Skins.cards, width: 54, height: 76),
                              const Icon(Icons.lock_rounded, color: Colors.white70, size: 22),
                            ])),
                ]),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Text('${s['log'] ?? ''}', key: ValueKey(s['log']), style: T.cap.copyWith(color: Colors.white70, fontSize: 12.5), textAlign: TextAlign.center),
                ),
                if (phase == 'scored' && s['result'] != null) ...[const SizedBox(height: 10), _roundSummary()],
              ]),
            ),
          ),
          const SizedBox(height: 8),
          if (shown(me).isNotEmpty)
            SizedBox(
              height: 56,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                Center(child: Text('Shown  ', style: T.lab.copyWith(color: _gold, fontSize: 10.5))),
                for (final m in shown(me))
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Row(children: [for (final c in m) Align(widthFactor: 0.62, child: PlayingCard(c, width: 38, height: 54))]),
                  ),
              ]),
            ),
          // status + actions
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  !h.active
                      ? ''
                      : myTurn
                          ? (phase == 'draw' ? 'Your turn: draw from the deck${canTakeTop ? ' or take the thrown card' : ''}' : 'Pick a card to throw${canShow ? ', or show your sets' : ''}')
                          : phase == 'scored'
                              ? 'Next round in a moment'
                              : '${h.seatName(turn)} is playing',
                  style: T.body.copyWith(color: myTurn ? _gold : Colors.white60, fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => bySets = !bySets),
                icon: Icon(bySets ? Icons.view_module_rounded : Icons.sort_rounded, size: 18, color: Colors.white70),
                label: Text(bySets ? 'Sets' : 'Suits', style: const TextStyle(color: Colors.white70)),
              ),
            ]),
          ),
          if (myTurn && phase == 'discard')
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(children: [
                if (canShow) Expanded(child: _action('Show 3 sets', Icons.visibility_rounded, const Color(0xFF8E5CF7), _show)),
                if (canShow) const SizedBox(width: 8),
                if (finish != null) ...[
                  Expanded(child: _action('Finish!', Icons.emoji_events_rounded, const Color(0xFF12B76A), () => _throw(finish))),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: _action(selected == null ? 'Throw…' : 'Throw ${_name(selected!)}', Icons.south_rounded, _gold,
                      selected == null ? null : () => _throw(selected!)),
                ),
              ]),
            ),
          if (h.mySeat >= 0) Expanded(child: _hand(maal)),
        ]),
      ),
    );
  }

  Widget _glow(bool on, Widget child) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          boxShadow: on ? [BoxShadow(color: _gold.withValues(alpha: 0.7), blurRadius: 16, spreadRadius: 1)] : const [],
        ),
        child: child,
      );

  Widget _pile(String label, String sub, Widget card) => Column(mainAxisSize: MainAxisSize.min, children: [
        card,
        const SizedBox(height: 5),
        Text(label, style: T.lab.copyWith(color: _gold, fontSize: 10.5, letterSpacing: 0.8)),
        if (sub.isNotEmpty) Text(sub, style: T.cap.copyWith(color: Colors.white54, fontSize: 10.5)),
      ]);

  Widget _action(String label, IconData icon, Color color, VoidCallback? onTap) => SizedBox(
        height: 42,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: color == _gold ? _ink : Colors.white,
            disabledBackgroundColor: Colors.white12,
            disabledForegroundColor: Colors.white38,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      );

  Widget _seat(int seat, Map meUser) {
    final active = turn == seat && h.active && (phase == 'draw' || phase == 'discard');
    final total = ((s['scores'] as List)[seat] as List).fold<int>(0, (a, b) => a + (b as num).toInt());
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Positioned(top: -4, child: CardFan(count: hand(seat).length)),
        Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: active ? _gold : Colors.transparent, width: 2.5)),
          child: SeatAvatar(h.seats[seat], size: 40, me: meUser),
        ),
        if (seen(seat))
          Positioned(
            right: -6,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Color(0xFF8E5CF7), shape: BoxShape.circle),
              child: const Icon(Icons.visibility_rounded, size: 11, color: Colors.white),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      Text(h.seatName(seat), style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      Text('$total pts', style: T.cap.copyWith(color: Colors.white54, fontSize: 10.5)),
    ]);
  }

  Widget _hand(Maal maal) {
    final groups = _groups();
    final interactive = myTurn && phase == 'discard';
    return LayoutBuilder(builder: (context, box) {
      final all = [for (final g in groups) ...g];
      // Two rows when the hand is long; each group keeps its cards together.
      const ch = 78.0, cw = 55.0;
      final rows = all.length > 11 ? 2 : 1;
      final perRow = (all.length / rows).ceil();
      // Each row gets its own spacing: a row can hold more group gaps than
      // the other, and must still fit the width (the last card was cut off).
      final rowCards = List.filled(rows, 0), rowGaps = List.filled(rows, 0);
      {
        var k = 0;
        for (var gi = 0; gi < groups.length; gi++) {
          for (var j = 0; j < groups[gi].length; j++) {
            final r = math.min(rows - 1, k ~/ perRow);
            if (j == 0 && rowCards[r] > 0) rowGaps[r]++;
            rowCards[r]++;
            k++;
          }
        }
      }
      double stepFor(int r) => math.min(cw * 0.72, (box.maxWidth - 24 - cw - rowGaps[r] * 8) / math.max(1, rowCards[r] - 1));
      final widgets = <Widget>[];
      var x = 0.0, y = 0.0, inRow = 0, row = 0;
      var step = stepFor(0);
      for (var gi = 0; gi < groups.length; gi++) {
        final g = groups[gi];
        final isSetGroup = bySets && g.length == 3 && isSet(g, maal);
        for (final c in g) {
          if (inRow >= perRow) {
            inRow = 0;
            x = 0;
            y += ch * 0.86;
            row++;
            step = stepFor(row);
          }
          final idx = widgets.length;
          final sel = selected == c && interactive;
          final wild = maal.isWild(c);
          widgets.add(AnimatedPositioned(
            key: ValueKey('$c#$idx'),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            left: 12 + x,
            top: 8 + y - (sel ? 14 : 0),
            child: GestureDetector(
              onTap: interactive
                  ? () {
                      HapticFeedback.selectionClick();
                      setState(() => selected = sel ? null : c);
                    }
                  : null,
              onDoubleTap: interactive ? () => _throw(c) : null,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    if (sel) BoxShadow(color: _gold.withValues(alpha: 0.9), blurRadius: 10, spreadRadius: 1),
                    if (wild) BoxShadow(color: const Color(0xFF8E5CF7).withValues(alpha: 0.8), blurRadius: 8),
                    if (isSetGroup && !sel && !wild) BoxShadow(color: const Color(0xFF12B76A).withValues(alpha: 0.45), blurRadius: 6),
                  ],
                ),
                child: PlayingCard(c, width: cw, height: ch),
              ),
            ),
          ));
          x += step;
          inRow++;
        }
        if (inRow > 0) x += 8;
      }
      return SingleChildScrollView(
        child: SizedBox(height: 16 + y + ch + 8, width: box.maxWidth, child: Stack(clipBehavior: Clip.none, children: widgets)),
      );
    });
  }

  Widget _roundSummary() {
    final r = s['result'] as Map;
    final net = [for (final x in r['net']) (x as num).toInt()];
    final maal = [for (final x in r['maal']) (x as num).toInt()];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(14), border: Border.all(color: _gold.withValues(alpha: 0.4))),
      child: Column(children: [
        Text('${h.seatName((r['winner'] as num).toInt())} finished · Maal ${s['maal'] == null ? '' : _name(s['maal'] as String)}',
            style: T.lab.copyWith(color: _gold, letterSpacing: 0.6)),
        const SizedBox(height: 6),
        for (var i = 0; i < n; i++)
          Row(children: [
            Expanded(child: Text(h.seatName(i), style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w700))),
            Text(seen(i) ? 'Maal ${maal[i]}   ' : 'not seen   ', style: T.cap.copyWith(color: Colors.white54, fontSize: 11.5)),
            SizedBox(
              width: 44,
              child: Text('${net[i] > 0 ? '+' : ''}${net[i]}',
                  textAlign: TextAlign.right,
                  style: T.amt.copyWith(color: net[i] < 0 ? const Color(0xFFE5735E) : const Color(0xFF8FD3A8), fontWeight: FontWeight.w800)),
            ),
          ]),
      ]),
    );
  }

  Future<void> _scoreboard() => showModalBottomSheet(
        context: context,
        builder: (c) {
          final scores = [for (final x in s['scores']) List<int>.from(x)];
          final rounds = scores.isEmpty ? 0 : scores.first.length;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Scores', style: T.t2),
                const SizedBox(height: 12),
                Table(children: [
                  TableRow(children: [Text('Round', style: T.lab), for (var i = 0; i < n; i++) Text(h.seatName(i), style: T.lab, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis)]),
                  for (var r = 0; r < rounds; r++)
                    TableRow(children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${r + 1}', style: T.cap)),
                      for (var i = 0; i < n; i++) Text('${scores[i][r]}', textAlign: TextAlign.right, style: T.amt.copyWith(color: scores[i][r] < 0 ? C.err : C.text)),
                    ]),
                  TableRow(children: [
                    Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Total', style: T.body.copyWith(fontWeight: FontWeight.w800))),
                    for (var i = 0; i < n; i++) Text('${scores[i].fold(0, (a, b) => a + b)}', textAlign: TextAlign.right, style: T.amt.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                ]),
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, child: Btn('Close', onPressed: () => Navigator.pop(c))),
              ]),
            ),
          );
        },
      );

  void _rules() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('How to play Marriage', style: T.t2),
              const SizedBox(height: 10),
              for (final line in const [
                'Three decks, 21 cards each. On your turn draw a card, then throw one.',
                'Sets are three cards: a pure run (same suit, in order), a tunnela (three identical cards) or a trial (same rank, three suits).',
                'Show 3 pure runs or tunnelas to see the Maal. You can only take the thrown card if it completes a set straight away.',
                'Once you\'ve seen the Maal, every card of its rank, and the cards just below and above it in its suit (Jhiplu and Poplu), are wild.',
                'Make seven sets in all and throw your last card to finish the round.',
                'Maal points: Tiplu 3, Jhiplu 2, Poplu 2, Alter (same rank and colour) 5, Marriage (all three) 10, shown tunnela 5. The finisher gets 3 from everyone who saw the Maal and 10 from anyone who didn\'t.',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Padding(padding: EdgeInsets.only(top: 6), child: Icon(Icons.circle, size: 6, color: C.text2)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(line, style: T.body.copyWith(fontSize: 14))),
                  ]),
                ),
              const SizedBox(height: 6),
              SizedBox(width: double.infinity, child: Btn('Got it', onPressed: () => Navigator.pop(c))),
            ]),
          ),
        ),
      );
}

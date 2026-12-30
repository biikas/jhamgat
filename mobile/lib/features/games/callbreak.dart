import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'cards.dart';
import 'common.dart';
import 'skins.dart';

/// Callbreak: four seats, 13 tricks a round, spades are trumps. Bid how many tricks you'll take; make it to score.

const _ranks = '23456789TJQKA';
const _suitOrder = 'SHCD';
const suitGlyph = {'S': '♠︎', 'H': '♥︎', 'D': '♦︎', 'C': '♣︎'};
int rankOf(String c) => _ranks.indexOf(c[0]);
String suitOf(String c) => c[1];
String rankText(String c) => c[0] == 'T' ? '10' : c[0];
bool redSuit(String c) => c[1] == 'H' || c[1] == 'D';

List<List<String>> _deal() {
  final deck = [for (final s in _suitOrder.split('')) for (final r in _ranks.split('')) '$r$s']..shuffle(rng);
  final hands = [for (var i = 0; i < 4; i++) deck.sublist(i * 13, i * 13 + 13)];
  for (final h in hands) {
    h.sort((a, b) => _suitOrder.indexOf(suitOf(a)) != _suitOrder.indexOf(suitOf(b)) ? _suitOrder.indexOf(suitOf(a)) - _suitOrder.indexOf(suitOf(b)) : rankOf(b) - rankOf(a));
  }
  // Redeal a hand with no spade and no face card, as most tables do.
  if (hands.any((h) => !h.any((c) => suitOf(c) == 'S') && !h.any((c) => rankOf(c) >= 9))) return _deal();
  return hands;
}

Map<String, dynamic> callbreakRound(Map<String, dynamic>? prev, int rounds) {
  final dealer = prev == null ? rng.nextInt(4) : ((prev['dealer'] as num).toInt() + 1) % 4;
  final round = prev == null ? 1 : (prev['round'] as num).toInt() + 1;
  return {
    'round': round,
    'rounds': rounds,
    'dealer': dealer,
    'phase': 'bid',
    'hands': _deal(),
    'bids': List<int?>.filled(4, null),
    'won': List.filled(4, 0),
    'turn': (dealer + 1) % 4,
    'leader': (dealer + 1) % 4,
    'trick': <List>[],
    'scores': prev == null ? [for (var i = 0; i < 4; i++) <int>[]] : prev['scores'],
    'last': null,
    'turnAt': 0,
  };
}

/// The cards [hand] may play on [trick] (list of [seat, card]).
List<String> legalCards(List<String> hand, List trick, bool overtake) {
  if (trick.isEmpty) return hand;
  final led = suitOf(trick.first[1] as String);
  final cards = trick.map((t) => t[1] as String).toList();
  final follow = hand.where((c) => suitOf(c) == led).toList();
  final trumped = led != 'S' && cards.any((c) => suitOf(c) == 'S');
  if (follow.isNotEmpty) {
    if (!overtake || trumped) return follow;
    final top = cards.where((c) => suitOf(c) == led).map(rankOf).reduce(math.max);
    final higher = follow.where((c) => rankOf(c) > top).toList();
    return higher.isEmpty ? follow : higher;
  }
  final spades = hand.where((c) => suitOf(c) == 'S').toList();
  if (spades.isNotEmpty) {
    if (!overtake) return spades;
    final topS = cards.where((c) => suitOf(c) == 'S').map(rankOf).fold(-1, math.max);
    final higher = spades.where((c) => rankOf(c) > topS).toList();
    return higher.isNotEmpty ? higher : hand;
  }
  return hand;
}

int trickWinner(List trick) {
  final led = suitOf(trick.first[1] as String);
  var best = 0;
  for (var i = 1; i < trick.length; i++) {
    final c = trick[i][1] as String, b = trick[best][1] as String;
    final cs = suitOf(c), bs = suitOf(b);
    if ((cs == bs && rankOf(c) > rankOf(b)) || (cs == 'S' && bs != 'S') || (cs == led && bs != led && bs != 'S')) best = i;
  }
  return (trick[best][0] as num).toInt();
}

/// Round score in tenths: made it = bid + 0.1 for each extra trick; missed = minus the bid.
int roundScore(int bid, int won) => won >= bid ? bid * 10 + (won - bid) : -bid * 10;
String fmtScore(int tenths) => (tenths / 10).toStringAsFixed(1);

int botBid(List<String> hand, String level) {
  var est = 0.0;
  final bySuit = {for (final s in _suitOrder.split('')) s: hand.where((c) => suitOf(c) == s).toList()};
  for (final e in bySuit.entries) {
    final n = e.value.length;
    for (final c in e.value) {
      final r = rankOf(c);
      if (e.key == 'S') {
        if (r >= 11) {
          est += 1;
        } else if (r == 10 && n >= 3) {
          est += 0.7;
        }
      } else {
        if (r == 12) est += n <= 5 ? 1 : 0.6;
        if (r == 11 && n >= 2 && n <= 5) est += 0.7;
        if (r == 10 && n >= 3 && n <= 4) est += 0.3;
      }
    }
    if (e.key == 'S' && n > 3) est += (n - 3) * 0.8;
    if (e.key != 'S' && n <= 1 && bySuit['S']!.length >= 3) est += 0.5;
  }
  var bid = est.round();
  if (level == 'easy') bid += rng.nextInt(3) - 1;
  return bid.clamp(1, 8);
}

String botCard(List<String> hand, List trick, bool overtake, int bid, int won, String level) {
  final legal = legalCards(hand, trick, overtake);
  if (level == 'easy') return legal[rng.nextInt(legal.length)];
  final need = won < bid;
  int value(String c) => (suitOf(c) == 'S' ? 20 : 0) + rankOf(c);
  final sorted = [...legal]..sort((a, b) => value(a) - value(b));
  if (trick.isEmpty) {
    if (need) {
      // Lead a sure winner if there is one (an ace outside spades), else a small card from the longest side suit.
      final aces = sorted.where((c) => rankOf(c) == 12 && suitOf(c) != 'S').toList();
      if (aces.isNotEmpty) return aces.first;
      if (level == 'hard') {
        final kings = sorted.where((c) => rankOf(c) == 11 && suitOf(c) != 'S' && hand.where((x) => suitOf(x) == suitOf(c)).length <= 3).toList();
        if (kings.isNotEmpty && rng.nextBool()) return kings.first;
      }
    }
    final side = sorted.where((c) => suitOf(c) != 'S').toList();
    return side.isNotEmpty ? side.first : sorted.first;
  }
  final winning = <String>[];
  for (final c in sorted) {
    if (trickWinner([...trick, [-1, c]]) == -1) winning.add(c);
  }
  final last = trick.length == 3;
  if (need && winning.isNotEmpty) {
    // Last to play: win as cheaply as possible. Otherwise win with something strong enough to hold.
    return last || level != 'hard' ? winning.first : winning.last;
  }
  final losing = sorted.where((c) => !winning.contains(c)).toList();
  // Can't (or needn't) win: throw the smallest card, or once the bid is made, get rid of high ones safely.
  return losing.isNotEmpty ? (need ? losing.first : losing.last) : sorted.first;
}

class CallbreakScreen extends StatefulWidget {
  const CallbreakScreen({super.key, required this.host});
  final GameHost host;

  @override
  State<CallbreakScreen> createState() => _CallbreakScreenState();
}

class _CallbreakScreenState extends State<CallbreakScreen> {
  GameHost get h => widget.host;
  Map<String, dynamic> get s => h.state;
  bool get overtake => h.config['over'] != false;
  bool get eightWins => h.config['eight'] == true;
  int get turn => (s['turn'] as num).toInt();
  String get phase => s['phase'] as String;
  int get me => h.mySeat < 0 ? 0 : h.mySeat;
  List<String> hand(int seat) => List<String>.from((s['hands'] as List)[seat]);
  List<int?> get bids => [for (final b in s['bids']) (b as num?)?.toInt()];
  List<int> get won => [for (final w in s['won']) (w as num).toInt()];
  bool get myTurn => h.active && h.mySeat >= 0 && turn == h.mySeat && (phase == 'bid' || phase == 'play');
  int get _baseTurnSeconds => int.tryParse('${h.config['timer'] ?? '0'}') ?? 0;

  /// Seconds for the player whose turn it is (the same for everyone).
  int get turnSeconds => _baseTurnSeconds;
  bool _endShown = false;
  bool busy = false;
  Timer? _tick;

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
    _tick?.cancel();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (phase == 'over' || h.over) {
      _showEnd();
      return;
    }
    if (!h.active) return;
    if (phase == 'trickDone') {
      h.scheduleBot(const Duration(milliseconds: 1100), _collectTrick);
    } else if (phase == 'scored') {
      h.scheduleBot(const Duration(milliseconds: 3200), _nextRound);
    } else if (h.seats[turn].isBot) {
      h.scheduleBot(Duration(milliseconds: phase == 'bid' ? 650 : 700), _botAct);
    }
  }

  void _timerTick() {
    if (!mounted || turnSeconds == 0 || !myTurn || busy) return;
    setState(() {});
    final at = (s['turnAt'] as num?)?.toInt() ?? 0;
    if (at > 0 && h.now - at > turnSeconds * 1000) {
      if (phase == 'bid') {
        _bid(botBid(hand(me), 'medium'));
      } else {
        _play(botCard(hand(me), s['trick'] as List, overtake, bids[me] ?? 1, won[me], 'medium'));
      }
    }
  }

  void _botAct() {
    final seat = turn;
    if (!h.seats[seat].isBot) return;
    final level = h.seats[seat].bot ?? 'medium';
    if (phase == 'bid') {
      _bid(botBid(hand(seat), level));
    } else if (phase == 'play') {
      _play(botCard(hand(seat), s['trick'] as List, overtake, bids[seat] ?? 1, won[seat], level));
    }
  }

  Future<void> _bid(int n) async {
    if (busy) return;
    busy = true;
    final b = [...bids];
    b[turn] = n;
    final allIn = b.every((x) => x != null);
    final next = {...s, 'bids': b, 'turn': allIn ? (s['leader'] as num).toInt() : (turn + 1) % 4, 'phase': allIn ? 'play' : 'bid', 'turnAt': h.now};
    busy = false;
    await h.commit(next);
  }

  Future<void> _play(String card) async {
    if (busy) return;
    final seat = turn;
    final hd = hand(seat);
    if (!legalCards(hd, s['trick'] as List, overtake).contains(card)) return;
    busy = true;
    hd.remove(card);
    final hands = [for (var i = 0; i < 4; i++) i == seat ? hd : hand(i)];
    final trick = [...(s['trick'] as List), [seat, card]];
    final next = <String, dynamic>{...s, 'hands': hands, 'trick': trick, 'turnAt': h.now};
    if (trick.length == 4) {
      next['phase'] = 'trickDone';
      next['turn'] = trickWinner(trick);
    } else {
      next['turn'] = (seat + 1) % 4;
    }
    busy = false;
    await h.commit(next);
  }

  /// After a full trick is shown for a moment: the winner takes it and leads; after 13, the round is scored.
  Future<void> _collectTrick() async {
    if (phase != 'trickDone') return;
    final trick = s['trick'] as List;
    final w = trickWinner(trick);
    final wn = [...won];
    wn[w]++;
    final next = <String, dynamic>{...s, 'won': wn, 'trick': <List>[], 'last': {'cards': trick, 'winner': w}, 'turn': w, 'leader': w, 'phase': 'play', 'turnAt': h.now};
    if (hand(0).isEmpty) {
      final scores = [for (var i = 0; i < 4; i++) [...List<int>.from((s['scores'] as List)[i]), roundScore(bids[i]!, wn[i])]];
      next['scores'] = scores;
      next['phase'] = 'scored';
      final rounds = (s['rounds'] as num).toInt();
      final eight = [for (var i = 0; i < 4; i++) if (eightWins && bids[i]! >= 8 && wn[i] >= bids[i]!) i];
      if (eight.isNotEmpty || (s['round'] as num).toInt() >= rounds) {
        final winners = eight.isNotEmpty ? eight : _leaders(scores);
        next['phase'] = 'over';
        next['winners'] = winners;
        await h.commit(next, done: true, winners: winners);
        return;
      }
    }
    await h.commit(next);
  }

  List<int> _leaders(List<List<int>> scores) {
    final totals = [for (final s in scores) s.fold(0, (a, b) => a + b)];
    final top = totals.reduce(math.max);
    return [for (var i = 0; i < 4; i++) if (totals[i] == top) i];
  }

  Future<void> _nextRound() async {
    if (phase != 'scored') return;
    await h.commit(callbreakRound(s, (s['rounds'] as num).toInt()));
  }

  Future<void> _showEnd() async {
    if (_endShown) return;
    _endShown = true;
    final winners = [for (final w in (s['winners'] as List? ?? h.winners)) (w as num).toInt()];
    final iWon = winners.contains(h.mySeat);
    var pts = 0;
    if (iWon && !h.online) pts = await Points.aiWin(context, 'CALLBREAK', h.seats.firstWhere((x) => x.isBot).bot ?? 'medium');
    if (iWon && h.online && h.seats.where((x) => x.userId != null).length >= 2) pts = 60;
    await Future.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    await _scoreboard(final_: true);
    if (!mounted) return;
    showResult(context,
        won: iWon,
        title: iWon ? 'You won the table!' : '${winners.map(h.seatName).join(' & ')} won',
        subtitle: 'After ${s['round']} round${s['round'] == 1 ? '' : 's'}',
        points: pts,
        onAgain: h.online
            ? null
            : () {
                _endShown = false;
                h.commit(callbreakRound(null, (s['rounds'] as num).toInt()));
              });
  }

  Future<void> _scoreboard({bool final_ = false}) => showModalBottomSheet(
        context: context,
        builder: (c) {
          final scores = [for (final x in s['scores']) List<int>.from(x)];
          final rounds = scores.isEmpty ? 0 : scores.first.length;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(final_ ? 'Final scores' : 'Scores', style: T.t2),
                const SizedBox(height: 12),
                Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(children: [
                      Text('Round', style: T.lab),
                      for (var i = 0; i < 4; i++) Text(h.seatName(i), style: T.lab, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis),
                    ]),
                    for (var r = 0; r < rounds; r++)
                      TableRow(children: [
                        Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${r + 1}', style: T.cap)),
                        for (var i = 0; i < 4; i++)
                          Text(fmtScore(scores[i][r]), textAlign: TextAlign.right, style: T.amt.copyWith(color: scores[i][r] < 0 ? C.err : C.text)),
                      ]),
                    TableRow(children: [
                      Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Total', style: T.body.copyWith(fontWeight: FontWeight.w800))),
                      for (var i = 0; i < 4; i++)
                        Text(fmtScore(scores[i].fold(0, (a, b) => a + b)), textAlign: TextAlign.right, style: T.amt.copyWith(fontWeight: FontWeight.w800)),
                    ]),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, child: Btn(final_ ? 'Continue' : 'Close', onPressed: () => Navigator.pop(c))),
              ]),
            ),
          );
        },
      );

  static const _felt1 = Color(0xFF1D4A3E), _felt2 = Color(0xFF0D241E), _brass = Color(0xFFCFA968), _ink = Color(0xFF0A1613);

  @override
  Widget build(BuildContext context) {
    final meUser = meAsUser(context);
    final left = (me + 1) % 4, top = (me + 2) % 4, right = (me + 3) % 4;
    final remaining = turnSeconds == 0 || !h.active ? null : math.max(0, turnSeconds - ((h.now - ((s['turnAt'] as num?)?.toInt() ?? h.now)) / 1000).floor());
    final timeFrac = remaining == null ? null : remaining / turnSeconds;
    return Scaffold(
      backgroundColor: _ink,
      body: SafeArea(
        child: Column(children: [
          // header
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 8, 0),
            child: Row(children: [
              const BackButton(color: Colors.white),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Callbreak', style: T.t2.copyWith(color: Colors.white, fontSize: 18)),
                  Text(h.online ? 'With friends' : 'Against the computer', style: T.cap.copyWith(fontSize: 12, color: Colors.white54)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(border: Border.all(color: _brass.withValues(alpha: 0.5)), borderRadius: BorderRadius.circular(20)),
                child: Text('ROUND ${s['round']} / ${s['rounds']}', style: T.lab.copyWith(color: _brass, fontSize: 11, letterSpacing: 1.2)),
              ),
              IconButton(tooltip: 'Scores', onPressed: _scoreboard, icon: const Icon(Icons.table_rows_rounded, color: Colors.white70)),
            ]),
          ),
          if (h.error != null) Padding(padding: const EdgeInsets.all(8), child: Note(text: h.error!)),
          // the table: a leather rail around green baize
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(40),
                gradient: const LinearGradient(colors: [Color(0xFF3A2A1E), Color(0xFF17100B)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
              ),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  gradient: const RadialGradient(colors: [_felt1, _felt2], radius: 0.95),
                  border: Border.all(color: _brass.withValues(alpha: 0.35), width: 1),
                ),
                child: LayoutBuilder(builder: (context, box) {
                  final w = box.maxWidth, ht = box.maxHeight;
                  return Stack(children: [
                    Center(
                      child: Text('♠  ♥  ♣  ♦', style: TextStyle(color: Colors.white.withValues(alpha: 0.06), fontSize: 22, letterSpacing: 4)),
                    ),
                    Positioned(top: 14, left: 0, right: 0, child: Center(child: _seat(top, meUser, timeFrac))),
                    Positioned(left: 10, top: ht / 2 - 62, child: _seat(left, meUser, timeFrac)),
                    Positioned(right: 10, top: ht / 2 - 62, child: _seat(right, meUser, timeFrac)),
                    Positioned(bottom: 12, left: 0, right: 0, child: Center(child: _seat(me, meUser, timeFrac, mine: true))),
                    ..._trickCards(w, ht),
                    if (phase == 'scored') Center(child: _roundSummary()),
                  ]);
                }),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (myTurn && phase == 'bid') _bidPanel(),
          if (!(myTurn && phase == 'bid'))
            SizedBox(
              height: 24,
              child: Text(
                phase == 'bid'
                    ? '${h.seatName(turn)} is bidding'
                    : phase == 'play'
                        ? (myTurn ? 'Your turn${remaining != null ? ' · ${remaining}s' : ''}' : '${h.seatName(turn)} to play')
                        : '',
                style: T.body.copyWith(color: myTurn ? _brass : Colors.white60, fontWeight: FontWeight.w700, letterSpacing: 0.2),
              ),
            ),
          if (h.mySeat >= 0) SizedBox(height: 136, child: _hand()),
        ]),
      ),
    );
  }

  Widget _seat(int seat, Map meUser, double? timeFrac, {bool mine = false}) {
    final active = turn == seat && (phase == 'bid' || phase == 'play') && h.active;
    final bid = bids[seat];
    final line = bid == null ? (phase == 'bid' ? (active ? 'Bidding' : 'Waiting') : '') : 'Bid $bid · Won ${won[seat]}';
    const size = 46.0;
    final avatar = SizedBox(
      width: size + 8,
      height: size + 8,
      child: Stack(alignment: Alignment.center, children: [
        if (active)
          SizedBox(
            width: size + 8,
            height: size + 8,
            child: CircularProgressIndicator(
              value: timeFrac ?? 1,
              strokeWidth: 2.5,
              backgroundColor: Colors.white12,
              valueColor: AlwaysStoppedAnimation(timeFrac != null && timeFrac < 0.3 ? const Color(0xFFE5735E) : _brass),
            ),
          ),
        SeatAvatar(h.seats[seat], size: size, me: meUser),
      ]),
    );
    final made = bid != null && won[seat] >= bid;
    final plate = Column(mainAxisSize: MainAxisSize.min, children: [
      Text(mine ? 'You' : h.seatName(seat),
          style: T.cap.copyWith(color: active ? _brass : Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5, shadows: const [Shadow(color: Colors.black54, blurRadius: 6)])),
      if (line.isNotEmpty) ...[
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: bid == null ? Colors.transparent : made ? const Color(0x338FD3A8) : Colors.black.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            bid == null ? line : '${won[seat]} of $bid',
            style: T.cap.copyWith(color: made ? const Color(0xFFA8E2BE) : Colors.white70, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ]);
    if (mine) return Row(mainAxisSize: MainAxisSize.min, children: [avatar, const SizedBox(width: 6), plate]);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        if (phase != 'over' && hand(seat).isNotEmpty) Positioned(top: -16, child: Opacity(opacity: 0.85, child: Transform.scale(scale: 0.8, child: CardFan(count: hand(seat).length)))),
        avatar,
      ]),
      const SizedBox(height: 4),
      plate,
    ]);
  }

  List<Widget> _trickCards(double w, double ht) {
    final trick = s['trick'] as List;
    final out = <Widget>[];
    const cw = 68.0, ch = 96.0;
    final cx = w / 2 - cw / 2, cy = ht / 2 - ch / 2;
    for (final t in trick) {
      final seat = (t[0] as num).toInt();
      final rel = (seat - me + 4) % 4;
      final off = switch (rel) { 0 => const Offset(0, 50), 1 => const Offset(-46, 0), 2 => const Offset(0, -50), _ => const Offset(46, 0) };
      final card = t[1] as String;
      final tilt = ((card.codeUnitAt(0) * 7 + card.codeUnitAt(1) * 13) % 11 - 5) * 0.012;
      out.add(TweenAnimationBuilder<Offset>(
        key: ValueKey(card),
        tween: Tween(begin: off * 3.4, end: off),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        builder: (_, o, child) => Positioned(left: cx + o.dx, top: cy + o.dy, child: child!),
        child: Transform.rotate(angle: tilt, child: PlayingCard(card, width: cw, height: ch)),
      ));
    }
    return out;
  }

  Widget _roundSummary() {
    final scores = [for (final x in s['scores']) List<int>.from(x)];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 36),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: const Color(0xF20E1C18),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _brass.withValues(alpha: 0.4)),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 20)],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('ROUND ${s['round']}', style: T.lab.copyWith(color: _brass, letterSpacing: 1.5)),
        const SizedBox(height: 10),
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(i == me ? 'You' : h.seatName(i), style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700))),
              Text('${won[i]} of ${bids[i]}   ', style: T.cap.copyWith(color: Colors.white54)),
              SizedBox(
                width: 48,
                child: Text(fmtScore(scores[i].last),
                    textAlign: TextAlign.right,
                    style: T.amt.copyWith(color: scores[i].last < 0 ? const Color(0xFFE5735E) : const Color(0xFF8FD3A8), fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        const SizedBox(height: 8),
        Text('Next round in a moment', style: T.cap.copyWith(color: Colors.white38)),
      ]),
    );
  }

  Widget _bidPanel() {
    final hint = botBid(hand(me), 'hard');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Text('Your bid', style: T.t2.copyWith(color: Colors.white, fontSize: 17)),
          const SizedBox(width: 10),
          Text('How many tricks will you take?', style: T.cap.copyWith(color: Colors.white54, fontSize: 12.5)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var n = 1; n <= 8; n++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: Material(
                      color: n == hint ? _brass : Colors.white.withValues(alpha: 0.06),
                      shape: CircleBorder(side: BorderSide(color: n == hint ? _brass : Colors.white24)),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => _bid(n),
                        child: Center(
                          child: Text('$n', style: T.t2.copyWith(color: n == hint ? const Color(0xFF14110C) : Colors.white, fontSize: 17)),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 16,
                    child: n == hint ? Text('tip', style: T.cap.copyWith(color: _brass, fontSize: 10.5, fontWeight: FontWeight.w700)) : null,
                  ),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  /// Your hand as a real fan: cards on a gentle arc, the ones you can play lifted, the rest shaded.
  Widget _hand() {
    final cards = hand(me);
    final playing = myTurn && phase == 'play';
    final legal = playing ? legalCards(cards, s['trick'] as List, overtake).toSet() : <String>{};
    return LayoutBuilder(builder: (context, box) {
      const cw = 66.0, ch = 94.0;
      final n = cards.length;
      // keep the rotated outer cards on screen
      final step = n <= 1 ? 0.0 : math.min(cw * 0.62, (box.maxWidth - 56 - cw) / (n - 1));
      final start = (box.maxWidth - (step * (n - 1) + cw)) / 2;
      return Stack(clipBehavior: Clip.none, children: [
        for (var i = 0; i < n; i++)
          () {
            final d = n <= 1 ? 0.0 : (i - (n - 1) / 2) / ((n - 1) / 2);
            final lift = legal.contains(cards[i]) ? 16.0 : 0.0;
            return AnimatedPositioned(
              key: ValueKey(cards[i]),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: start + i * step,
              top: 26 + d * d * 10 - lift,
              child: Transform.rotate(
                angle: d * 0.12,
                alignment: Alignment.bottomCenter,
                child: GestureDetector(
                  onTap: legal.contains(cards[i]) ? () => _play(cards[i]) : null,
                  child: PlayingCard(cards[i], width: cw, height: ch, dim: playing && !legal.contains(cards[i])),
                ),
              ),
            );
          }(),
      ]);
    });
  }
}

/// A small fan of card backs behind an opponent, showing how many cards they hold.
class CardFan extends StatelessWidget {
  const CardFan({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final n = math.min(count, 7);
    return SizedBox(
      width: 64,
      height: 40,
      child: Stack(alignment: Alignment.bottomCenter, children: [
        for (var i = 0; i < n; i++)
          Transform.rotate(
            angle: (i - (n - 1) / 2) * 0.14,
            alignment: Alignment.bottomCenter,
            child: Transform.translate(offset: const Offset(0, -10), child: CardBack(id: Skins.cards, width: 26, height: 37)),
          ),
      ]),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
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
  int get turnSeconds => int.tryParse('${h.config['timer'] ?? '0'}') ?? 0;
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

  @override
  Widget build(BuildContext context) {
    final meUser = meAsUser(context);
    final left = (me + 1) % 4, top = (me + 2) % 4, right = (me + 3) % 4;
    final remaining = turnSeconds == 0 || !h.active ? null : math.max(0, turnSeconds - ((h.now - ((s['turnAt'] as num?)?.toInt() ?? h.now)) / 1000).floor());
    return Scaffold(
      backgroundColor: const Color(0xFF0E3B33),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0E3B33),
        foregroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Callbreak', style: T.t2.copyWith(color: Colors.white)),
          Text('Round ${s['round']} of ${s['rounds']}${h.online ? '' : ' · vs Computer'}', style: T.cap.copyWith(fontSize: 12, color: Colors.white70)),
        ]),
        actions: [IconButton(tooltip: 'Scores', onPressed: _scoreboard, icon: const Icon(Icons.leaderboard_rounded))],
      ),
      body: SafeArea(
        child: Column(children: [
          if (h.error != null) Padding(padding: const EdgeInsets.all(8), child: Note(text: h.error!)),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const RadialGradient(colors: [Color(0xFF1E7A66), Color(0xFF125244)], radius: 0.9),
                border: Border.all(color: const Color(0xFF2E9A80), width: 2),
              ),
              child: LayoutBuilder(builder: (context, box) {
                final w = box.maxWidth, ht = box.maxHeight;
                return Stack(children: [
                  Positioned(top: 10, left: 0, right: 0, child: Center(child: _seatBadge(top, meUser))),
                  Positioned(left: 8, top: ht / 2 - 50, child: _seatBadge(left, meUser)),
                  Positioned(right: 8, top: ht / 2 - 50, child: _seatBadge(right, meUser)),
                  Positioned(bottom: 10, left: 0, right: 0, child: Center(child: _seatBadge(me, meUser, mine: true))),
                  ..._trickCards(w, ht),
                  if (phase == 'scored') Center(child: _roundSummary()),
                ]);
              }),
            ),
          ),
          const SizedBox(height: 8),
          if (myTurn && phase == 'bid') _bidPanel(),
          if (!(myTurn && phase == 'bid'))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Expanded(
                  child: Text(
                    phase == 'bid'
                        ? '${h.seatName(turn)} is bidding…'
                        : phase == 'play'
                            ? (myTurn ? 'Your turn: play a card' : '${h.seatName(turn)} to play')
                            : '',
                    style: T.body.copyWith(color: myTurn ? const Color(0xFFFFD66B) : Colors.white70, fontWeight: FontWeight.w700),
                  ),
                ),
                if (remaining != null && myTurn) Text('${remaining}s', style: T.amt.copyWith(color: remaining < 5 ? const Color(0xFFFF8A80) : Colors.white70)),
              ]),
            ),
          const SizedBox(height: 6),
          if (h.mySeat >= 0) SizedBox(height: 118, child: _hand()),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Widget _seatBadge(int seat, Map meUser, {bool mine = false}) {
    final active = turn == seat && (phase == 'bid' || phase == 'play') && h.active;
    final bid = bids[seat];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: active ? const Color(0xFFFFD66B) : Colors.transparent, width: 2.5)),
        child: SeatAvatar(h.seats[seat], size: mine ? 34 : 40, me: meUser),
      ),
      if (!mine && phase != 'over') ...[const SizedBox(height: 3), CardFan(count: hand(seat).length)],
      const SizedBox(height: 3),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(10)),
        child: Text(
          '${h.seatName(seat)}  ${bid == null ? (phase == 'bid' ? '…' : '') : '${won[seat]}/$bid'}',
          style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
        ),
      ),
    ]);
  }

  List<Widget> _trickCards(double w, double ht) {
    final trick = s['trick'] as List;
    final out = <Widget>[];
    const cw = 54.0, ch = 76.0;
    final cx = w / 2 - cw / 2, cy = ht / 2 - ch / 2;
    for (final t in trick) {
      final seat = (t[0] as num).toInt();
      final rel = (seat - me + 4) % 4;
      final off = switch (rel) { 0 => const Offset(0, 46), 1 => const Offset(-52, 0), 2 => const Offset(0, -46), _ => const Offset(52, 0) };
      out.add(TweenAnimationBuilder<Offset>(
        key: ValueKey('${t[1]}'),
        tween: Tween(begin: off * 3.2, end: off),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        builder: (_, o, child) => Positioned(left: cx + o.dx, top: cy + o.dy, child: child!),
        child: PlayingCard(t[1] as String, width: cw, height: ch),
      ));
    }
    return out;
  }

  Widget _roundSummary() {
    final scores = [for (final x in s['scores']) List<int>.from(x)];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 40),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: S.card),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Round ${s['round']} done', style: T.t2),
        const SizedBox(height: 8),
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              Expanded(child: Text(h.seatName(i), style: T.body.copyWith(fontWeight: FontWeight.w700))),
              Text('${won[i]}/${bids[i]}  ', style: T.cap),
              Text(fmtScore(scores[i].last), style: T.amt.copyWith(color: scores[i].last < 0 ? C.err : C.owedInk, fontWeight: FontWeight.w800)),
            ]),
          ),
        const SizedBox(height: 6),
        Text('Next round starting…', style: T.cap),
      ]),
    );
  }

  Widget _bidPanel() {
    final hint = botBid(hand(me), 'hard');
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('How many tricks will you take?', style: T.body.copyWith(fontWeight: FontWeight.w800)),
        Text('Your hand looks like about $hint', style: T.cap),
        const SizedBox(height: 10),
        Row(children: [
          for (var n = 1; n <= 8; n++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.5),
                child: Material(
                  color: n == hint ? C.accent : C.neutralBg,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _bid(n),
                    child: SizedBox(
                      height: 44,
                      child: Center(child: Text('$n', style: T.t2.copyWith(color: n == hint ? Colors.white : C.text))),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }

  Widget _hand() {
    final cards = hand(me);
    final legal = myTurn && phase == 'play' ? legalCards(cards, s['trick'] as List, overtake).toSet() : <String>{};
    return LayoutBuilder(builder: (context, box) {
      const cw = 62.0, ch = 88.0;
      final n = cards.length;
      final step = n <= 1 ? 0.0 : math.min(cw * 0.9, (box.maxWidth - 24 - cw) / (n - 1));
      final start = (box.maxWidth - (step * (n - 1) + cw)) / 2;
      return Stack(clipBehavior: Clip.none, children: [
        for (var i = 0; i < n; i++)
          AnimatedPositioned(
            key: ValueKey(cards[i]),
            duration: const Duration(milliseconds: 200),
            left: start + i * step,
            top: legal.contains(cards[i]) ? 6 : 22,
            child: GestureDetector(
              onTap: legal.contains(cards[i]) ? () => _play(cards[i]) : null,
              child: Opacity(
                opacity: myTurn && phase == 'play' && !legal.contains(cards[i]) ? 0.45 : 1,
                child: PlayingCard(cards[i], width: cw, height: ch),
              ),
            ),
          ),
      ]);
    });
  }
}

class PlayingCard extends StatelessWidget {
  const PlayingCard(this.card, {super.key, this.width = 58, this.height = 82});
  final String card;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final color = redSuit(card) ? const Color(0xFFD92D20) : const Color(0xFF111827);
    final g = suitGlyph[suitOf(card)]!;
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(width * 0.07),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(width * 0.12),
        border: Border.all(color: const Color(0xFFE2E5EC)),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 5, offset: Offset(0, 2))],
      ),
      child: Stack(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(rankText(card), style: T.base.copyWith(fontSize: width * 0.3, fontWeight: FontWeight.w800, color: color, height: 1)),
          Text(g, style: TextStyle(fontSize: width * 0.24, color: color, height: 1.05)),
        ]),
        Align(alignment: const Alignment(0.35, 0.45), child: Text(g, style: TextStyle(fontSize: width * 0.52, color: color, height: 1))),
      ]),
    );
  }
}

/// A fan of card backs for the table edge (unused seats show none).
class CardFan extends StatelessWidget {
  const CardFan({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 30 + count * 3.0,
        height: 40,
        child: Stack(children: [for (var i = 0; i < count; i++) Positioned(left: i * 3.0, child: CardBack(id: Skins.cards, width: 28, height: 40))]),
      );
}

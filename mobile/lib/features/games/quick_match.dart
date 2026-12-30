import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'chess.dart';
import 'common.dart';
import 'ludo.dart';
import 'online.dart';
import 'pieces.dart';
import 'setup.dart';

/// Quick match: "Play someone now". Pairs you with another person looking for the same game, anywhere on Jhamgat.
/// Strangers see only first names and avatars, and can only send preset phrases and reactions. If nobody turns up
/// in about 20 seconds, the computer is offered instead (so there's never a dead end).
const quickMatchConfigs = <String, Map<String, dynamic>>{
  'CHESS': {'level': 'medium', 'side': 'random', 'time': '10', 'hints': false, 'takeback': false, 'quick': true},
  'LUDO': {'level': 'medium', 'n': 2, 'mode': 'classic', 'six': true, 'cap': false, 'three': true, 'safe': true, 'timer': '30', 'quick': true},
};

Future<void> openQuickMatch(BuildContext context, {String kind = 'CHESS'}) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => QuickMatchScreen(kind: kind)));

class QuickMatchScreen extends StatefulWidget {
  const QuickMatchScreen({super.key, this.kind = 'CHESS'});
  final String kind;

  @override
  State<QuickMatchScreen> createState() => _QuickMatchScreenState();
}

class _QuickMatchScreenState extends State<QuickMatchScreen> with SingleTickerProviderStateMixin {
  late String kind = widget.kind;
  String phase = 'pick'; // pick | looking | none
  int looking = 0; // others looking right now
  Map<String, dynamic> stats = {};
  DateTime? startedAt;
  bool _alive = true;
  int _run = 0;
  late final pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800), animationBehavior: AnimationBehavior.preserve)..repeat();
  Timer? _tick;

  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    _stats();
  }

  @override
  void dispose() {
    _alive = false;
    pulse.dispose();
    _tick?.cancel();
    if (phase == 'looking') api.delete('/api/match').catchError((_) => null);
    super.dispose();
  }

  Future<void> _stats() async {
    try {
      final s = await api.get('/api/match/stats') as Map;
      if (mounted) setState(() => stats = Map<String, dynamic>.from(s));
    } catch (_) {}
  }

  Map<String, dynamic> _state() => kind == 'CHESS' ? chessInitial(quickMatchConfigs['CHESS']!) : ludoInitial(2);

  Future<void> _find() async {
    final run = ++_run;
    HapticFeedback.mediumImpact();
    setState(() {
      phase = 'looking';
      startedAt = DateTime.now();
    });
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    try {
      var r = await api.post('/api/match', {'kind': kind, 'config': quickMatchConfigs[kind], 'state': _state()}) as Map;
      looking = (r['waiting'] as num?)?.toInt() ?? 0;
      while (_alive && run == _run && r['matched'] != true) {
        // The server's wait can hold for ~30 s: race it against our own deadline, so the computer is offered on time.
        final remaining = const Duration(seconds: 22) - DateTime.now().difference(startedAt!);
        if (remaining <= Duration.zero) break;
        final next = await Future.any<Map?>([
          api.longGet('/api/match/wait', {}).then((v) => v as Map),
          Future<Map?>.delayed(remaining, () => null),
        ]);
        if (next == null) break;
        r = next;
        if (r['queued'] == false && r['matched'] != true) {
          // The server lost our place (restart): ask again.
          r = await api.post('/api/match', {'kind': kind, 'config': quickMatchConfigs[kind], 'state': _state()}) as Map;
        }
      }
      if (!_alive || run != _run || !mounted) return;
      if (r['matched'] == true) {
        _tick?.cancel();
        phase = 'matched';
        HapticFeedback.heavyImpact();
        final g = r['game'] as Map;
        await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OnlineGameScreen(gameId: (g['id'] as num).toInt(), initial: g)));
        return;
      }
      // Nobody came: stop looking and offer the computer.
      final left = await api.delete('/api/match') as Map?;
      if (left != null && left['matched'] == true && mounted) {
        final g = left['game'] as Map;
        await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OnlineGameScreen(gameId: (g['id'] as num).toInt(), initial: g)));
        return;
      }
      _tick?.cancel();
      if (mounted) setState(() => phase = 'none');
    } catch (e) {
      _tick?.cancel();
      if (!mounted || run != _run) return;
      setState(() => phase = 'pick');
      showErr(context, e);
    }
  }

  Future<void> _cancel() async {
    _run++;
    _tick?.cancel();
    setState(() => phase = 'pick');
    try {
      final left = await api.delete('/api/match') as Map?;
      if (left != null && left['matched'] == true && mounted) {
        final g = left['game'] as Map;
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OnlineGameScreen(gameId: (g['id'] as num).toInt(), initial: g)));
      }
    } catch (_) {}
  }

  void _computer() => startLocalGame(context, kind, {...quickMatchConfigs[kind]!, 'n': kind == 'LUDO' ? 4 : 2}..remove('quick'), replace: true);

  @override
  Widget build(BuildContext context) {
    final secs = startedAt == null ? 0 : DateTime.now().difference(startedAt!).inSeconds;
    final me = meAsUser(context);
    final busy = phase == 'looking';
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (did, _) {
        if (!did) _cancel();
      },
      child: Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(backgroundColor: C.bg, surfaceTintColor: Colors.transparent, title: const Text('Play someone now')),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(children: [
              // Which game: a plain two-way switch, locked while looking.
              IgnorePointer(
                ignoring: busy,
                child: AnimatedOpacity(
                  opacity: busy ? 0.45 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.border)),
                    child: Row(children: [
                      for (final (k, name) in const [('CHESS', 'Chess'), ('LUDO', 'Ludo')])
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() {
                              kind = k;
                              phase = 'pick';
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(color: kind == k ? C.text : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                              child: Column(children: [
                                Text(name, style: T.body.copyWith(fontWeight: FontWeight.w800, color: kind == k ? Colors.white : C.text)),
                                Text(
                                  (stats[k] as num? ?? 0) > 0 ? '${stats[k]} looking now' : k == 'CHESS' ? '10-minute game' : '2 players',
                                  style: T.cap.copyWith(fontSize: 11.5, color: kind == k ? Colors.white70 : C.text3),
                                ),
                              ]),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
              // The table: you, the game, and the empty seat across.
              Expanded(
                child: Center(
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _seat(Avatar.of(me, size: 72), 'You'),
                    const SizedBox(width: 14),
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: Center(
                        child: kind == 'CHESS'
                            ? PieceView('N', size: 56)
                            : Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(color: C.raised, borderRadius: BorderRadius.circular(10), border: Border.all(color: C.border, width: 1.5)),
                                child: GridView.count(
                                  crossAxisCount: 3,
                                  padding: const EdgeInsets.all(6),
                                  physics: const NeverScrollableScrollPhysics(),
                                  children: [
                                    for (var i = 0; i < 9; i++)
                                      Center(child: [0, 2, 4, 6, 8].contains(i) ? Container(width: 6, height: 6, decoration: BoxDecoration(color: C.text, shape: BoxShape.circle)) : null),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    _seat(
                      AnimatedBuilder(
                        animation: pulse,
                        builder: (c, _) => CustomPaint(
                          painter: _Radar(pulse.value, active: busy),
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: C.border, width: 1.5)),
                            alignment: Alignment.center,
                            child: Text('?', style: T.t1.copyWith(color: C.text3, fontSize: 30)),
                          ),
                        ),
                      ),
                      busy ? 'Looking…' : 'Someone',
                    ),
                  ]),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: switch (phase) {
                  'looking' => Column(key: const ValueKey('l'), children: [
                      Text(secs < 10 ? 'Finding someone to play' : 'Still looking · ${math.max(1, 22 - secs)} s', style: T.t2),
                      const SizedBox(height: 6),
                      Text('If nobody turns up, you can play the computer.', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 13)),
                      const SizedBox(height: 18),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: C.text, side: BorderSide(color: C.border), minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        onPressed: _cancel,
                        child: const Text('Cancel'),
                      ),
                    ]),
                  'none' => Column(key: const ValueKey('n'), children: [
                      Text('Nobody\'s free right now', style: T.t2),
                      const SizedBox(height: 6),
                      Text('Play the computer, or look again in a minute.', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 13)),
                      const SizedBox(height: 18),
                      _bigButton('Play the computer', _computer),
                      const SizedBox(height: 6),
                      TextButton(onPressed: _find, child: Text('Look again', style: T.body.copyWith(fontWeight: FontWeight.w800))),
                    ]),
                  _ => Column(key: const ValueKey('p'), children: [
                      Text('Play another Jhamgat player', style: T.t2),
                      const SizedBox(height: 6),
                      Text('They see only your first name and avatar. Chat is friendly phrases and reactions, nothing typed.',
                          textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 13, height: 1.4)),
                      const SizedBox(height: 18),
                      _bigButton('Find a player', _find),
                    ]),
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _seat(Widget face, String label) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 96, height: 96, child: Center(child: face)),
        const SizedBox(height: 6),
        Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w700, color: C.text2)),
      ]);

  Widget _bigButton(String label, VoidCallback onTap) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: C.text,
            foregroundColor: C.onText,
            minimumSize: const Size.fromHeight(54),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: onTap,
          child: Text(label, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16, color: C.onText)),
        ),
      );
}

/// Soft expanding rings while looking.
class _Radar extends CustomPainter {
  _Radar(this.t, {required this.active});
  final double t;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.width / 2;
    for (var i = 0; i < 3; i++) {
      final p = active ? (t + i / 3) % 1.0 : 0.35 + i * 0.2;
      final r = 36 + (maxR + 12 - 36) * p;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = C.text.withValues(alpha: active ? (1 - p) * 0.35 : 0),
      );
    }
  }

  @override
  bool shouldRepaint(_Radar old) => old.t != t || old.active != active;
}

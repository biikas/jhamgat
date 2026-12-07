import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'trek_data.dart';

/// Mela Match: a layered tile puzzle. Tap an uncovered tile and it goes to the tray; three of a kind clear.
/// Seven tiles in the tray with no match and the level is lost. Played alone, one level at a time, up the trek.

const tileTypes = ['🥟', '🏔️', '🪁', '🛕', '🪔', '🥁', '🍵', '🌺', '🦏', '🐅', '🌶️', '🐘'];

class _Tile {
  _Tile(this.id, this.x, this.y, this.z, this.t);
  final int id;
  final int x, y, z;
  String t;
  bool gone = false; // left the board (in the tray or cleared)
  bool cleared = false;
}

List<_Tile> _layout(int level) {
  final p = <(int, int, int)>[];
  final v = level % 3;
  // Early levels use a smaller table, so the first minutes are easy; the full table comes at level 9.
  const w0 = 6;
  final h0 = level <= 3 ? 5 : level <= 8 ? 6 : 7;
  for (var r = 0; r < h0; r++) {
    for (var c = 0; c < w0; c++) {
      if ((r == 0 || r == h0 - 1) && (c == 0 || c == w0 - 1)) continue;
      p.add((c * 2, r * 2, 0));
    }
  }
  for (var r = 0; r < h0 - 1; r++) {
    for (var c = 0; c < w0 - 1; c++) {
      final on = v == 0 ? (r + c).isEven : v == 1 ? (r > 0 && r < h0 - 2 && c != 2) : (c > 0 && c < w0 - 2 && r.isEven);
      if (on) p.add((c * 2 + 1, r * 2 + 1, 1));
    }
  }
  for (var r = 1; r < h0 - 1; r++) {
    for (var c = 1; c < w0 - 1; c++) {
      if ((r + c + v).isEven) p.add((c * 2, r * 2, 2));
    }
  }
  if (level >= 10) {
    for (var r = 2; r < h0 - 3; r++) {
      for (var c = 1; c < w0 - 2; c++) {
        if ((r + c).isOdd) p.add((c * 2 + 1, r * 2 + 1, 3));
      }
    }
  }
  // Whole triples only: drop tiles from the top layer first.
  while (p.length % 3 != 0) {
    p.removeLast();
  }
  final kinds = math.min(tileTypes.length, 6 + level ~/ 4);
  final types = <String>[];
  for (var t = 0; t < p.length ~/ 3; t++) {
    final e = tileTypes[t % kinds];
    types.addAll([e, e, e]);
  }
  types.shuffle(rng);
  return [for (var i = 0; i < p.length; i++) _Tile(i, p[i].$1, p[i].$2, p[i].$3, types[i])];
}

class MelaScreen extends StatefulWidget {
  const MelaScreen({super.key, this.level});
  final int? level;

  @override
  State<MelaScreen> createState() => _MelaScreenState();
}

class _MelaScreenState extends State<MelaScreen> {
  late int level;
  late List<_Tile> tiles;
  List<int> tray = [];
  List<int> history = [];
  final Set<int> popping = {};
  final Set<int> hinted = {};
  int undo = 2, hint = 3, shuf = 1;
  DateTime? started;
  int seconds = 0;
  bool over = false;
  bool busy = false;
  int combo = 0, maxCombo = 0;
  DateTime lastMatch = DateTime(2000);
  String? comboText;
  Timer? _timer;
  int _deal = 0;

  @override
  void initState() {
    super.initState();
    level = widget.level ?? ((Points.me?['trekLevel'] as num?)?.toInt() ?? 1);
    _start();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (started != null && !over && mounted) setState(() => seconds = DateTime.now().difference(started!).inSeconds);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start([int? l]) {
    level = l ?? level;
    tiles = _layout(level);
    tray = [];
    history = [];
    popping.clear();
    hinted.clear();
    undo = 2;
    hint = 3;
    shuf = 1;
    started = null;
    seconds = 0;
    over = false;
    busy = false;
    combo = maxCombo = 0;
    _deal++;
    if (mounted) setState(() {});
  }

  bool blocked(_Tile t) => tiles.any((o) => !o.gone && o.z > t.z && (o.x - t.x).abs() < 2 && (o.y - t.y).abs() < 2);

  _Tile byId(int id) => tiles[id];

  void _tap(_Tile t) {
    if (over || busy || t.gone || blocked(t) || tray.length >= 7) return;
    started ??= DateTime.now();
    hinted.clear();
    t.gone = true;
    history.add(t.id);
    var idx = tray.length;
    for (var i = tray.length - 1; i >= 0; i--) {
      if (byId(tray[i]).t == t.t) {
        idx = i + 1;
        break;
      }
    }
    tray.insert(idx, t.id);
    busy = true;
    setState(() {});
    Future.delayed(const Duration(milliseconds: 280), () {
      busy = false;
      _check();
    });
  }

  void _check() {
    if (!mounted) return;
    final counts = <String, int>{};
    for (final id in tray) {
      counts[byId(id).t] = (counts[byId(id).t] ?? 0) + 1;
    }
    final hit = counts.entries.where((e) => e.value >= 3).map((e) => e.key).firstOrNull;
    if (hit != null) {
      final ids = tray.where((id) => byId(id).t == hit).take(3).toList();
      final now = DateTime.now();
      combo = now.difference(lastMatch).inMilliseconds < 3500 ? combo + 1 : 1;
      lastMatch = now;
      maxCombo = math.max(maxCombo, combo);
      comboText = combo > 1 ? 'Combo ×$combo' : null;
      setState(() => popping.addAll(ids));
      busy = true;
      Future.delayed(const Duration(milliseconds: 260), () {
        if (!mounted) return;
        for (final id in ids) {
          byId(id).cleared = true;
        }
        tray.removeWhere(ids.contains);
        history.removeWhere(ids.contains);
        popping.removeAll(ids);
        busy = false;
        setState(() {});
        if (tiles.every((t) => t.gone) && tray.isEmpty) _win();
      });
      if (comboText != null) {
        Future.delayed(const Duration(milliseconds: 1000), () {
          if (mounted) setState(() => comboText = null);
        });
      }
      return;
    }
    if (tray.length >= 7) _lose();
  }

  bool _undoOne() {
    if (history.isEmpty) return false;
    final id = history.removeLast();
    tray.remove(id);
    byId(id).gone = false;
    return true;
  }

  void _useUndo() {
    if (over || busy || undo == 0) return;
    if (_undoOne()) setState(() => undo--);
  }

  void _useHint() {
    if (over || busy || hint == 0) return;
    final free = tiles.where((t) => !t.gone && !blocked(t)).toList();
    final counts = <String, int>{};
    for (final id in tray) {
      counts[byId(id).t] = (counts[byId(id).t] ?? 0) + 1;
    }
    List<_Tile> pick = [];
    for (final need in [1, 2]) {
      final ty = counts.entries.where((e) => e.value == 3 - need && free.where((f) => f.t == e.key).length >= need).map((e) => e.key).firstOrNull;
      if (ty != null) {
        pick = free.where((f) => f.t == ty).take(need).toList();
        break;
      }
    }
    if (pick.isEmpty) {
      final by = <String, List<_Tile>>{};
      for (final f in free) {
        by.putIfAbsent(f.t, () => []).add(f);
      }
      final g = by.values.toList()..sort((a, b) => b.length - a.length);
      if (g.isNotEmpty) pick = g.first.take(3).toList();
    }
    if (pick.isEmpty) return;
    setState(() {
      hint--;
      hinted
        ..clear()
        ..addAll(pick.map((t) => t.id));
    });
  }

  void _useShuffle() {
    if (over || busy || shuf == 0) return;
    final live = tiles.where((t) => !t.gone).toList();
    final types = live.map((t) => t.t).toList()..shuffle(rng);
    for (var i = 0; i < live.length; i++) {
      live[i].t = types[i];
    }
    setState(() {
      shuf--;
      _deal++;
    });
  }

  Future<bool> _rescue() async {
    if (history.isEmpty) return false;
    try {
      Points.set(await apiOf(context).post('/api/games/me/rescue'));
    } catch (e) {
      if (mounted) toast(context, e.toString());
      return false;
    }
    for (var i = 0; i < 3; i++) {
      _undoOne();
    }
    setState(() => over = false);
    return true;
  }

  void _lose() {
    over = true;
    final left = tiles.where((t) => !t.gone).length;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Tray full'),
        content: Text('So close: $left tiles left. Take your last 3 tiles back for 100 points and keep going?'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(c);
              _start();
            },
            child: const Text('Try again'),
          ),
          FilledButton(
            onPressed: Points.balance < 100
                ? null
                : () async {
                    Navigator.pop(c);
                    await _rescue();
                  },
            child: Text(Points.balance < 100 ? 'Need 100 points' : 'Take back 3 · 100 pts'),
          ),
        ],
      ),
    );
  }

  Future<void> _win() async {
    over = true;
    final t = seconds;
    final stars = t < 90 ? 3 : t < 150 ? 2 : 1;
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Level $level cleared', style: T.t1.copyWith(fontSize: 24)),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 3; i++)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 420 + i * 160),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Icon(Icons.star_rounded, size: 52, color: i < stars ? const Color(0xFFF5B300) : C.border),
                ),
            ]),
            Text('${fmtClock(t * 1000)} · ${stopName(level)}', style: T.cap),
            if (reached != null) ...[
              const SizedBox(height: 10),
              Note(tone: Tone.ok, text: 'You reached ${reached.$1}!${reached.$3 != null ? ' Unlocked: ${reached.$3}.' : ''}'),
            ],
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              if (pts > 0) Tag('+$pts points', color: const Color(0xFFB54708)),
              if (maxCombo >= 3) Tag('Best combo ×$maxCombo', color: C.community),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: Btn('Next: level ${level + 1}', onPressed: () {
                Navigator.pop(c);
                _start(level + 1);
              }),
            ),
            SizedBox(
              width: double.infinity,
              child: Btn('Show my friends', kind: BtnKind.text, icon: Icons.ios_share_rounded, onPressed: () {
                SharePlus.instance.share(ShareParams(
                  text: 'I cleared level $level of Mela Match on Jhamgat ${'⭐' * stars} in ${fmtClock(t * 1000)}. '
                      "I'm at ${stopName(level)} on the Everest trek. Can you beat me? https://jhamgat.com",
                ));
              }),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = tiles.length;
    final left = tiles.where((t) => !t.gone).length;
    return Scaffold(
      backgroundColor: const Color(0xFFF7EBD6),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7EBD6),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Mela Match', style: T.t2),
          Text('Level $level · ${stopName(level)}', style: T.cap.copyWith(fontSize: 12)),
        ]),
        actions: [
          const Padding(padding: EdgeInsets.only(right: 4), child: Center(child: PointsChip())),
          IconButton(tooltip: 'Restart', onPressed: () => _start(), icon: const Icon(Icons.restart_alt_rounded)),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(children: [
            Row(children: [
              Text('$left tiles left', style: T.cap.copyWith(fontWeight: FontWeight.w700, color: const Color(0xFF7A5A2E))),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
                child: Text('3 stars under 1:30', style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: const Color(0xFF7A5A2E))),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), boxShadow: S.card),
                child: Row(children: [
                  const Icon(Icons.timer_outlined, size: 16),
                  const SizedBox(width: 4),
                  Text(fmtClock(seconds * 1000), style: T.amt.copyWith(fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : (total - left) / total,
                minHeight: 7,
                backgroundColor: const Color(0x267A5A2E),
                valueColor: const AlwaysStoppedAnimation(Color(0xFFE0582B)),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: LayoutBuilder(builder: _area)),
            const SizedBox(height: 10),
            Row(children: [
              _booster(Icons.undo_rounded, 'Undo', '$undo', undo > 0, _useUndo),
              _booster(Icons.lightbulb_outline_rounded, 'Hint', '$hint', hint > 0, _useHint),
              _booster(Icons.shuffle_rounded, 'Shuffle', '$shuf', shuf > 0, _useShuffle),
              _booster(Icons.keyboard_double_arrow_up_rounded, 'Take back 3', '100', Points.balance >= 100 && history.isNotEmpty && !busy, () async {
                await _rescue();
              }, points: true),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _booster(IconData icon, String label, String badge, bool on, VoidCallback onTap, {bool points = false}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Opacity(
            opacity: on ? 1 : 0.45,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: on ? onTap : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(children: [
                    Badge(
                      label: Text(badge),
                      backgroundColor: points ? const Color(0xFFF5A300) : C.plans,
                      child: Icon(icon, color: const Color(0xFFB4531B), size: 24),
                    ),
                    const SizedBox(height: 2),
                    Text(label, style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _area(BuildContext context, BoxConstraints box) {
    final w = box.maxWidth, h = box.maxHeight;
    const trayH = 74.0;
    final boardH = h - trayH - 10;
    final mx = tiles.map((t) => t.x).fold(0, math.max), my = tiles.map((t) => t.y).fold(0, math.max);
    final s = math.min(1.15, math.min(w / ((mx + 2) * 25 + 8), boardH / ((my + 2) * 29 + 14)));
    final ox = (w - (mx + 2) * 25 * s) / 2 + 4, oy = (boardH - (my + 2) * 29 * s) / 2 + 8;
    final tw = 50 * s, th = 58 * s;
    final slotW = (w - 14 - 6 * 4) / 7, slotH = 58.0;
    Rect trayRect(int i) => Rect.fromLTWH(7 + i * (slotW + 4), boardH + 10 + (trayH - slotH) / 2, slotW, slotH);
    final ordered = [...tiles.where((t) => !t.cleared)]..sort((a, b) => a.z != b.z ? a.z - b.z : a.y - b.y);
    // Tiles in the tray draw above the board.
    ordered.sort((a, b) => (tray.contains(a.id) ? 1 : 0) - (tray.contains(b.id) ? 1 : 0));
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(
        left: 0,
        right: 0,
        top: boardH + 10,
        height: trayH,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(colors: [Color(0xFF6B4423), Color(0xFF45290F)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            border: Border.all(color: tray.length >= 5 ? C.err : Colors.transparent, width: 2.5),
          ),
        ),
      ),
      for (var i = 0; i < 7; i++)
        Positioned.fromRect(
          rect: trayRect(i),
          child: Container(decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(11))),
        ),
      for (final t in ordered)
        Builder(builder: (_) {
          final inTray = tray.indexOf(t.id);
          final rect = inTray >= 0
              ? trayRect(inTray)
              : Rect.fromLTWH(ox + t.x * 25 * s - t.z * 3, oy + t.y * 29 * s - t.z * 4, tw, th);
          final blk = inTray < 0 && blocked(t);
          return AnimatedPositioned(
            key: ValueKey('tile-${t.id}'),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            left: rect.left,
            top: rect.top,
            width: rect.width,
            height: rect.height,
            child: GestureDetector(
              onTap: inTray >= 0 ? null : () => _tap(t),
              child: AnimatedScale(
                scale: popping.contains(t.id) ? 0.2 : hinted.contains(t.id) ? 1.08 : 1,
                duration: const Duration(milliseconds: 240),
                child: AnimatedOpacity(
                  opacity: popping.contains(t.id) ? 0 : 1,
                  duration: const Duration(milliseconds: 240),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('drop-${t.id}-$_deal'),
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 380 + t.z * 120 + t.y * 6),
                    curve: Curves.easeOutBack,
                    builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.translate(offset: Offset(0, (1 - v) * -30), child: child)),
                    child: _TileFace(emoji: t.t, blocked: blk, glow: hinted.contains(t.id)),
                  ),
                ),
              ),
            ),
          );
        }),
      if (comboText != null)
        Positioned.fill(
          child: IgnorePointer(
            child: Center(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(comboText),
                tween: Tween(begin: 0.6, end: 1),
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(color: C.text.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(20)),
                  child: Text(comboText!, style: T.t1.copyWith(color: Colors.white, fontSize: 26)),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

class _TileFace extends StatelessWidget {
  const _TileFace({required this.emoji, required this.blocked, this.glow = false});
  final String emoji;
  final bool blocked;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final face = LayoutBuilder(builder: (_, b) {
      final bevel = b.maxHeight * 0.09;
      return Stack(children: [
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFD9C29A),
              borderRadius: BorderRadius.circular(b.maxWidth * 0.22),
              boxShadow: [
                const BoxShadow(color: Color(0x55462D0A), blurRadius: 7, offset: Offset(0, 4)),
                if (glow) const BoxShadow(color: Color(0xFFFFC83D), blurRadius: 10, spreadRadius: 2),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: bevel,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(b.maxWidth * 0.22),
              gradient: const LinearGradient(colors: [Color(0xFFFFFFFF), Color(0xFFF6EEDC)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              border: Border.all(color: Colors.white, width: 1.2),
            ),
            alignment: Alignment.center,
            child: Text(emoji, style: TextStyle(fontSize: b.maxWidth * 0.56, height: 1.1)),
          ),
        ),
      ]);
    });
    if (!blocked) return face;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.5, 0.06, 0.03, 0, 0, //
        0.04, 0.48, 0.03, 0, 0,
        0.03, 0.04, 0.42, 0, 0,
        0, 0, 0, 1, 0,
      ]),
      child: face,
    );
  }
}

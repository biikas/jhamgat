import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// Bhanchha (भान्छा, "kitchen"): a fast co-op kitchen. Phase 1 prototype: one kitchen, two recipes,
/// one player switching between two cooks. Placeholder art drawn in code; real art comes later.
///
/// Momo:  dough → roll on a board → wrapper;  cabbage → chop on a board → filling;
///        wrapper + filling → raw momo → steamer → momo → onto a plate → serve.
/// Chiya: milk + tea leaves into the pot → boils → pour into a cup → serve.

// ---------------------------------------------------------------- the kitchen

// # counter   D dough   V cabbage   M milk   T tea leaves   P plates   C cups
// B board     S steamer O stove     W serving window       X bin
const _map = [
  '#D#V##BB###O#SS#',
  '#..............#',
  '#..............#',
  '#....######....#',
  'P....######....W',
  '#....######....#',
  '#..............#',
  '#..............X',
  '#M#T##C#####O###',
];
const _cols = 16, _rows = 9;

enum K { dough, wrapper, veg, filling, rawMomo, momo, burnt, milk, tea, plate, cup }

class Item {
  Item(this.k, {this.full = false});
  final K k;
  bool full; // plate with momo, cup with chiya
  String get label => switch (k) {
        K.dough => 'Dough',
        K.wrapper => 'Wrapper',
        K.veg => 'Cabbage',
        K.filling => 'Filling',
        K.rawMomo => 'Raw momo',
        K.momo => 'Momo',
        K.burnt => 'Burnt',
        K.milk => 'Milk',
        K.tea => 'Tea leaves',
        K.plate => full ? 'Plate of momo' : 'Plate',
        K.cup => full ? 'Chiya' : 'Cup',
      };
}

class _Steam {
  Item? item;
  double t = 0;
}

class _Pot {
  bool milk = false, tea = false;
  double t = 0;
  bool get boiling => milk && tea;
  bool get done => boiling && t >= _Bhanchha.potTime;
}

class _Cook {
  _Cook(this.x, this.y, this.color, this.name);
  double x, y;
  double fx = 0, fy = 1; // facing
  final Color color;
  final String name;
  Item? hand;
  int? chopping; // board tile index
  double walk = 0; // for the little bob
}

class _Order {
  _Order(this.momo, this.created, this.limit);
  final bool momo; // else chiya
  final double created, limit;
}

class _Bhanchha {
  static const steamTime = 7.0, burnAfter = 9.0, potTime = 6.0, chopTime = 1.8, shift = 180.0;
}

// ---------------------------------------------------------------- screen

class BhanchhaScreen extends StatefulWidget {
  const BhanchhaScreen({super.key});

  @override
  State<BhanchhaScreen> createState() => _BhanchhaScreenState();
}

class _BhanchhaScreenState extends State<BhanchhaScreen> with SingleTickerProviderStateMixin {
  late final Ticker ticker = createTicker(_tick);
  Duration? lastTick;
  final rng = math.Random();

  // world
  late List<_Cook> cooks;
  int active = 0;
  final items = <int, Item>{}; // things on counters and boards
  final chop = <int, double>{};
  final steam = <int, _Steam>{};
  final pots = <int, _Pot>{};
  final orders = <_Order>[];
  double time = 0, nextOrder = 0;
  int score = 0, served = 0, missed = 0;
  bool running = false, finished = false;
  String? note;
  double noteUntil = 0;
  final floats = <(String, Offset, double)>[]; // +points text, where, when

  // input
  Offset stick = Offset.zero;
  Offset? stickOrigin, stickNow;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _reset();
    ticker.start();
  }

  @override
  void dispose() {
    ticker.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String tile(int i) => _map[i ~/ _cols][i % _cols];
  String tileAt(int x, int y) => (x < 0 || y < 0 || x >= _cols || y >= _rows) ? '#' : _map[y][x];

  void _reset() {
    cooks = [_Cook(3.5, 2.5, const Color(0xFF0E9F7E), 'Asha'), _Cook(11.5, 6.5, const Color(0xFFE8833A), 'Bir')];
    active = 0;
    items.clear();
    chop.clear();
    steam.clear();
    pots.clear();
    for (var i = 0; i < _cols * _rows; i++) {
      if (tile(i) == 'S') steam[i] = _Steam();
      if (tile(i) == 'O') pots[i] = _Pot();
    }
    orders.clear();
    time = 0;
    nextOrder = 0;
    score = 0;
    served = 0;
    missed = 0;
    finished = false;
    running = false;
  }

  // ------------------------------------------------------------ loop

  void _tick(Duration now) {
    final dt = lastTick == null ? 0.0 : math.min(0.05, (now - lastTick!).inMicroseconds / 1e6);
    lastTick = now;
    if (running && !finished) _step(dt);
    setState(() {});
  }

  void _step(double dt) {
    time += dt;
    // orders
    if (time >= nextOrder && orders.length < 4) {
      final momo = orders.where((o) => o.momo).length <= orders.where((o) => !o.momo).length ? rng.nextDouble() < 0.6 : rng.nextDouble() < 0.3;
      orders.add(_Order(momo, time, momo ? 60 : 45));
      nextOrder = time + (orders.length <= 1 ? 6 : 17 + rng.nextDouble() * 6);
    }
    for (final o in List.of(orders)) {
      if (time - o.created > o.limit) {
        orders.remove(o);
        missed++;
        score = math.max(0, score - 10);
        _say('An order walked out (−10)');
      }
    }
    // cooking
    for (final s in steam.values) {
      if (s.item == null) continue;
      s.t += dt;
      if (s.item!.k == K.rawMomo && s.t >= _Bhanchha.steamTime) s.item = Item(K.momo);
      if (s.item!.k == K.momo && s.t >= _Bhanchha.steamTime + _Bhanchha.burnAfter) s.item = Item(K.burnt);
    }
    for (final p in pots.values) {
      if (p.boiling) p.t += dt;
    }
    // cooks
    final c = cooks[active];
    final v = stick;
    if (v.distance > 0.15) {
      c.chopping = null;
      const speed = 4.2;
      _move(c, v.dx * speed * dt, 0);
      _move(c, 0, v.dy * speed * dt);
      final d = v.distance;
      c.fx = v.dx / d;
      c.fy = v.dy / d;
      c.walk += dt * 12;
    }
    for (final k in cooks) {
      final b = k.chopping;
      if (b == null) continue;
      final it = items[b];
      if (it == null || (it.k != K.veg && it.k != K.dough)) {
        k.chopping = null;
        continue;
      }
      chop[b] = (chop[b] ?? 0) + dt;
      if (chop[b]! >= _Bhanchha.chopTime) {
        items[b] = Item(it.k == K.veg ? K.filling : K.wrapper);
        chop.remove(b);
        k.chopping = null;
        HapticFeedback.selectionClick();
      }
    }
    floats.removeWhere((f) => time - f.$3 > 1.2);
    if (time >= _Bhanchha.shift) {
      finished = true;
      running = false;
      HapticFeedback.heavyImpact();
    }
  }

  void _move(_Cook c, double dx, double dy) {
    const r = 0.32;
    final nx = c.x + dx, ny = c.y + dy;
    bool free(double x, double y) {
      for (final (ox, oy) in [(-r, -r), (r, -r), (-r, r), (r, r)]) {
        if (tileAt((x + ox).floor(), (y + oy).floor()) != '.') return false;
      }
      for (final o in cooks) {
        if (o != c && (Offset(o.x, o.y) - Offset(x, y)).distance < 0.7) return false;
      }
      return true;
    }

    if (free(nx, ny)) {
      c.x = nx;
      c.y = ny;
    }
  }

  int? _target(_Cook c) {
    final tx = (c.x + c.fx * 0.8).floor(), ty = (c.y + c.fy * 0.8).floor();
    final t = tileAt(tx, ty);
    if (t == '.' || tx < 0 || ty < 0 || tx >= _cols || ty >= _rows) return null;
    return ty * _cols + tx;
  }

  void _say(String s) {
    note = s;
    noteUntil = time + 2.2;
  }

  // ------------------------------------------------------------ actions

  void _grab() {
    if (!running) return;
    final c = cooks[active];
    final t = _target(c);
    if (t == null) return;
    final kind = tile(t);
    HapticFeedback.lightImpact();
    switch (kind) {
      case 'D' || 'V' || 'M' || 'T' || 'P' || 'C':
        if (c.hand == null) {
          c.hand = Item(switch (kind) { 'D' => K.dough, 'V' => K.veg, 'M' => K.milk, 'T' => K.tea, 'P' => K.plate, _ => K.cup });
        }
      case 'S':
        final s = steam[t]!;
        if (c.hand?.k == K.rawMomo && s.item == null) {
          s.item = c.hand;
          s.t = 0;
          c.hand = null;
        } else if (c.hand == null && s.item != null) {
          c.hand = s.item;
          s.item = null;
        } else if (c.hand?.k == K.plate && !c.hand!.full && s.item?.k == K.momo) {
          c.hand!.full = true;
          s.item = null;
        } else if (c.hand != null && s.item == null) {
          _say('Only raw momo goes in the steamer');
        }
      case 'O':
        final p = pots[t]!;
        if (c.hand?.k == K.milk && !p.milk) {
          p.milk = true;
          c.hand = null;
        } else if (c.hand?.k == K.tea && !p.tea) {
          p.tea = true;
          c.hand = null;
        } else if (c.hand?.k == K.cup && !c.hand!.full) {
          if (p.done) {
            c.hand!.full = true;
            pots[t] = _Pot();
          } else {
            _say(p.boiling ? 'Still boiling…' : 'Needs milk and tea leaves first');
          }
        } else if (c.hand != null) {
          _say('The pot takes milk and tea leaves');
        }
      case 'W':
        final h = c.hand;
        if (h == null) return;
        final isMomo = h.k == K.plate && h.full, isChiya = h.k == K.cup && h.full;
        if (!isMomo && !isChiya) {
          _say(h.k == K.momo ? 'Put the momo on a plate first' : 'Nobody ordered that');
          return;
        }
        final o = orders.where((o) => o.momo == isMomo).firstOrNull;
        if (o == null) {
          _say('Nobody ordered that');
          return;
        }
        orders.remove(o);
        final left = 1 - (time - o.created) / o.limit;
        final tip = (left * 10).round();
        final pts = 20 + tip;
        score += pts;
        served++;
        c.hand = null;
        floats.add(('+$pts', Offset(t % _cols + 0.5, t ~/ _cols + 0.5), time));
        HapticFeedback.mediumImpact();
      case 'X':
        if (c.hand != null) {
          c.hand = (c.hand!.k == K.plate || c.hand!.k == K.cup) ? Item(c.hand!.k) : null;
        }
      default: // counters and boards
        final on = items[t];
        if (c.hand == null && on != null) {
          c.hand = on;
          items.remove(t);
          chop.remove(t);
        } else if (c.hand != null && on == null) {
          items[t] = c.hand!;
          c.hand = null;
        } else if (c.hand != null && on != null) {
          final r = _combine(c.hand!, on);
          if (r != null) {
            items[t] = r;
            c.hand = null;
          } else {
            _say("Those don't go together");
          }
        }
    }
  }

  Item? _combine(Item a, Item b) {
    final ks = {a.k, b.k};
    if (ks.containsAll([K.wrapper, K.filling])) return Item(K.rawMomo);
    if (a.k == K.momo && b.k == K.plate && !b.full) return b..full = true;
    if (b.k == K.momo && a.k == K.plate && !a.full) return a..full = true;
    return null;
  }

  void _use() {
    if (!running) return;
    final c = cooks[active];
    final t = _target(c);
    if (t == null) return;
    if (tile(t) == 'B' && c.hand == null && (items[t]?.k == K.veg || items[t]?.k == K.dough)) {
      c.chopping = t;
    } else if (tile(t) == 'B' && c.hand != null) {
      _say('Put it on the board, then chop');
    } else {
      _say('Use works at a chopping board');
    }
  }

  void _swap() {
    if (!running) return;
    setState(() => active = 1 - active);
    HapticFeedback.selectionClick();
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E1A17),
      body: LayoutBuilder(builder: (context, box) {
        const top = 50.0, leftW = 150.0, rightW = 196.0;
        final cell = math.min((box.maxWidth - leftW - rightW) / _cols, (box.maxHeight - top - 6) / _rows);
        final kw = cell * _cols, kh = cell * _rows;
        final side = leftW + (box.maxWidth - leftW - rightW - kw) / 2;
        return Stack(children: [
          // kitchen
          Positioned(
            left: side,
            top: top,
            width: kw,
            height: kh,
            child: CustomPaint(painter: _KitchenPainter(this, cell)),
          ),
          // orders + timer + score
          Positioned(left: 0, right: 0, top: 0, height: top, child: _topBar()),
          // joystick area
          Positioned(
            left: 0,
            top: top,
            bottom: 0,
            width: side + kw * 0.35,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (d) => setState(() {
                stickOrigin = d.localPosition;
                stickNow = d.localPosition;
              }),
              onPanUpdate: (d) => setState(() {
                stickNow = d.localPosition;
                final v = (stickNow! - stickOrigin!) / 52;
                stick = v.distance > 1 ? v / v.distance : v;
              }),
              onPanEnd: (_) => setState(() {
                stickOrigin = null;
                stick = Offset.zero;
              }),
              child: CustomPaint(painter: _StickPainter(stickOrigin, stickNow, side)),
            ),
          ),
          // buttons
          Positioned(
            right: 14,
            bottom: 18,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              _roundBtn(Icons.swap_horiz_rounded, 'Switch', _swap, size: 52, color: const Color(0xFF3B4250)),
              const SizedBox(height: 12),
              Row(mainAxisSize: MainAxisSize.min, children: [
                _roundBtn(Icons.content_cut_rounded, 'Use', _use, size: 64, color: const Color(0xFF3F6FD8)),
                const SizedBox(width: 12),
                _roundBtn(Icons.back_hand_rounded, 'Pick / Drop', _grab, size: 84, color: const Color(0xFF0E9F7E)),
              ]),
            ]),
          ),
          if (note != null && time < noteUntil && running)
            Positioned(
              top: top + 8,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(20)),
                  child: Text(note!, style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          if (!running) Positioned.fill(child: finished ? _results() : _intro()),
        ]);
      }),
    );
  }

  Widget _roundBtn(IconData icon, String label, VoidCallback on, {required double size, required Color color}) => Column(mainAxisSize: MainAxisSize.min, children: [
        Material(
          color: color,
          shape: const CircleBorder(),
          elevation: 4,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTapDown: (_) => on(),
            child: SizedBox(width: size, height: size, child: Icon(icon, color: Colors.white, size: size * 0.42)),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: T.cap.copyWith(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
      ]);

  Widget _topBar() {
    final left = math.max(0, _Bhanchha.shift - time);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
      child: Row(children: [
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white70)),
        Expanded(
          child: Row(children: [
            for (final o in orders) Padding(padding: const EdgeInsets.only(right: 8), child: _ticket(o)),
          ]),
        ),
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$score', style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 22, fontWeight: FontWeight.w800, height: 1)),
          Text('${served} served', style: T.cap.copyWith(color: Colors.white54, fontSize: 11)),
        ]),
        const SizedBox(width: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: left < 30 ? const Color(0xFFB42318) : Colors.white12, borderRadius: BorderRadius.circular(12)),
          child: Text('${left ~/ 60}:${(left % 60).floor().toString().padLeft(2, '0')}',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }

  Widget _ticket(_Order o) {
    final f = (1 - (time - o.created) / o.limit).clamp(0.0, 1.0);
    final color = f > 0.5 ? const Color(0xFF3CCB8F) : f > 0.25 ? const Color(0xFFF5B300) : const Color(0xFFE5484D);
    return Container(
      width: 92,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 5),
      decoration: BoxDecoration(color: const Color(0xFFFFF8EC), borderRadius: BorderRadius.circular(10)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          SizedBox(width: 22, height: 22, child: CustomPaint(painter: _ItemIcon(o.momo ? (Item(K.plate)..full = true) : (Item(K.cup)..full = true)))),
          const SizedBox(width: 6),
          Text(o.momo ? 'Momo' : 'Chiya', style: T.cap.copyWith(color: const Color(0xFF3A2E28), fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: f, minHeight: 4, backgroundColor: const Color(0xFFEADFCC), valueColor: AlwaysStoppedAnimation(color)),
        ),
      ]),
    );
  }

  Widget _panel(List<Widget> children) => Container(
        color: Colors.black.withValues(alpha: 0.6),
        alignment: Alignment.center,
        child: Container(
          width: 460,
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          decoration: BoxDecoration(color: const Color(0xFFFFF8EC), borderRadius: BorderRadius.circular(22)),
          child: Column(mainAxisSize: MainAxisSize.min, children: children),
        ),
      );

  Widget _intro() => _panel([
        Text('BHANCHHA · PROTOTYPE', style: T.lab.copyWith(color: const Color(0xFFB54708), letterSpacing: 1.5)),
        const SizedBox(height: 4),
        Text('Thamel momo stall', style: T.t1.copyWith(fontSize: 24, color: const Color(0xFF3A2E28))),
        const SizedBox(height: 10),
        Text(
          'Momo: roll dough and chop cabbage on a board, put them together, steam, plate, serve.\n'
          'Chiya: milk and tea leaves into the pot, wait for the boil, pour into a cup, serve.\n'
          'Left thumb moves. Pick / Drop grabs and places. Use chops. Switch changes cook.',
          textAlign: TextAlign.center,
          style: T.cap.copyWith(color: const Color(0xFF5C4D42), height: 1.45),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0E9F7E), padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () => setState(() {
              _reset();
              running = true;
            }),
            child: const Text('Open the kitchen · 3:00', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ),
      ]);

  Widget _results() {
    final stars = score >= 240 ? 3 : score >= 150 ? 2 : score >= 70 ? 1 : 0;
    return _panel([
      Text("TIME'S UP", style: T.lab.copyWith(color: const Color(0xFFB54708), letterSpacing: 1.5)),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 3; i++) Icon(Icons.star_rounded, size: 44, color: i < stars ? const Color(0xFFF5B300) : const Color(0xFFE6DCCB)),
      ]),
      Text('$score', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: Color(0xFF3A2E28), height: 1.1)),
      Text('$served served · $missed missed', style: T.cap.copyWith(color: const Color(0xFF5C4D42))),
      Text('Stars at 70 · 150 · 240', style: T.cap.copyWith(color: const Color(0xFF9A8B7E), fontSize: 11.5)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.pop(context),
            child: const Text('Leave'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0E9F7E), minimumSize: const Size(0, 48)),
            onPressed: () => setState(() {
              _reset();
              running = true;
            }),
            child: const Text('Play again', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- painting

class _StickPainter extends CustomPainter {
  _StickPainter(this.origin, this.now, this.side);
  final Offset? origin, now;
  final double side;

  @override
  void paint(Canvas canvas, Size size) {
    final o = origin ?? Offset(math.max(70, side / 2), size.height - 90);
    canvas.drawCircle(o, 56, Paint()..color = Colors.white.withValues(alpha: origin == null ? 0.08 : 0.14));
    canvas.drawCircle(o, 56, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white24);
    var k = now == null || origin == null ? o : now!;
    if ((k - o).distance > 52) k = o + (k - o) / (k - o).distance * 52;
    canvas.drawCircle(k, 24, Paint()..color = Colors.white.withValues(alpha: 0.55));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class _KitchenPainter extends CustomPainter {
  _KitchenPainter(this.g, this.cell);
  final _BhanchhaScreenState g;
  final double cell;

  Rect _r(int x, int y) => Rect.fromLTWH(x * cell, y * cell, cell, cell);

  @override
  void paint(Canvas canvas, Size size) {
    // floor
    for (var y = 0; y < _rows; y++) {
      for (var x = 0; x < _cols; x++) {
        canvas.drawRect(_r(x, y), Paint()..color = (x + y).isEven ? const Color(0xFFEDE3D1) : const Color(0xFFE3D6BF));
      }
    }
    final target = g._target(g.cooks[g.active]);
    // counters and stations
    for (var y = 0; y < _rows; y++) {
      for (var x = 0; x < _cols; x++) {
        final t = g.tileAt(x, y);
        if (t == '.') continue;
        final i = y * _cols + x;
        final r = _r(x, y).deflate(1);
        // counter body with a front lip
        canvas.drawRRect(RRect.fromRectAndRadius(r.shift(Offset(0, cell * 0.06)), Radius.circular(cell * 0.12)), Paint()..color = const Color(0xFF8A6B4E));
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(cell * 0.12)), Paint()..color = const Color(0xFFD2BB96));
        _station(canvas, t, i, r);
        if (i == target) {
          canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(1), Radius.circular(cell * 0.12)),
              Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white);
        }
      }
    }
    // items on counters
    g.items.forEach((i, it) {
      final r = _r(i % _cols, i ~/ _cols);
      drawItem(canvas, it, r.center, cell * 0.85);
      final c = g.chop[i];
      if (c != null) _progress(canvas, r, c / _Bhanchha.chopTime, const Color(0xFF3F6FD8));
    });
    // cooks
    for (var k = 0; k < g.cooks.length; k++) {
      _cook(canvas, g.cooks[k], k == g.active);
    }
    // floating points
    for (final (s, at, born) in g.floats) {
      final a = ((g.time - born) / 1.2).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: const Color(0xFF0B7A5F).withValues(alpha: 1 - a), fontSize: cell * 0.5, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(at.dx * cell - tp.width / 2 - cell, at.dy * cell - cell * 0.6 - a * cell));
    }
  }

  void _station(Canvas canvas, String t, int i, Rect r) {
    final c = r.center;
    switch (t) {
      case 'D' || 'V' || 'M' || 'T' || 'P' || 'C':
        // a crate with what's inside on top
        final crate = RRect.fromRectAndRadius(r.deflate(cell * 0.08), Radius.circular(cell * 0.08));
        canvas.drawRRect(crate, Paint()..color = const Color(0xFFA77B4F));
        for (var k = 1; k < 3; k++) {
          final y = crate.top + crate.height * k / 3;
          canvas.drawLine(Offset(crate.left, y), Offset(crate.right, y), Paint()..color = const Color(0xFF7D5836)..strokeWidth = 1.2);
        }
        final k = switch (t) { 'D' => K.dough, 'V' => K.veg, 'M' => K.milk, 'T' => K.tea, 'P' => K.plate, _ => K.cup };
        drawItem(canvas, Item(k), c, cell * 0.8);
      case 'B':
        final b = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: cell * 0.78, height: cell * 0.62), Radius.circular(cell * 0.1));
        canvas.drawRRect(b, Paint()..color = const Color(0xFFE9C98F));
        canvas.drawRRect(b, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFFB8925A));
      case 'S':
        canvas.drawCircle(c, cell * 0.4, Paint()..color = const Color(0xFFC59A5A));
        canvas.drawCircle(c, cell * 0.4, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xFF8E6A33));
        canvas.drawCircle(c, cell * 0.29, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFF8E6A33));
        final s = g.steam[i]!;
        if (s.item != null) {
          drawItem(canvas, s.item!, c, cell * 0.62);
          if (s.item!.k == K.rawMomo) _progress(canvas, r, s.t / _Bhanchha.steamTime, const Color(0xFF3CCB8F));
          if (s.item!.k == K.momo) {
            final warn = s.t > _Bhanchha.steamTime + _Bhanchha.burnAfter * 0.5;
            _steamPuffs(canvas, c, warn);
            if (warn) _progress(canvas, r, (s.t - _Bhanchha.steamTime) / _Bhanchha.burnAfter, const Color(0xFFE5484D));
          }
        }
      case 'O':
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(cell * 0.06), Radius.circular(cell * 0.08)), Paint()..color = const Color(0xFF3A3A3F));
        canvas.drawCircle(c, cell * 0.3, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFF6A6A72));
        final p = g.pots[i]!;
        if (p.boiling) canvas.drawCircle(c, cell * 0.36, Paint()..color = const Color(0x55FF7A2F)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
        canvas.drawCircle(c, cell * 0.3, Paint()..color = const Color(0xFF9AA0A8));
        canvas.drawCircle(c, cell * 0.24, Paint()..color = p.done ? const Color(0xFFB07A45) : p.milk ? const Color(0xFFF4EFE6) : const Color(0xFF5E636B));
        if (p.tea && !p.done) {
          for (var k = 0; k < 5; k++) {
            final a = k * 1.3;
            canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * cell * 0.12, cell * 0.035, Paint()..color = const Color(0xFF5B3A1E));
          }
        }
        if (p.boiling && !p.done) _progress(canvas, r, p.t / _Bhanchha.potTime, const Color(0xFF3CCB8F));
        if (p.done) _steamPuffs(canvas, c, false);
      case 'W':
        canvas.drawRRect(RRect.fromRectAndRadius(r.deflate(cell * 0.06), Radius.circular(cell * 0.08)), Paint()..color = const Color(0xFF2E5E4E));
        final tp = TextPainter(
          text: TextSpan(text: 'SERVE', style: TextStyle(color: Colors.white, fontSize: cell * 0.18, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
      case 'X':
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: cell * 0.6, height: cell * 0.66), Radius.circular(cell * 0.1)), Paint()..color = const Color(0xFF6B7280));
        canvas.drawRect(Rect.fromCenter(center: c - Offset(0, cell * 0.3), width: cell * 0.7, height: cell * 0.1), Paint()..color = const Color(0xFF4B5563));
    }
  }

  void _steamPuffs(Canvas canvas, Offset c, bool warn) {
    final t = g.time;
    for (var k = 0; k < 3; k++) {
      final ph = (t * 0.9 + k / 3) % 1.0;
      canvas.drawCircle(
        c + Offset((k - 1) * cell * 0.16, -cell * (0.25 + ph * 0.45)),
        cell * (0.07 + ph * 0.06),
        Paint()..color = (warn ? const Color(0xFF555555) : Colors.white).withValues(alpha: 0.7 * (1 - ph)),
      );
    }
  }

  void _progress(Canvas canvas, Rect r, double f, Color color) {
    final bar = Rect.fromLTWH(r.left + cell * 0.1, r.top - cell * 0.16, cell * 0.8, cell * 0.11);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(3)), Paint()..color = Colors.black54);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(bar.left + 1, bar.top + 1, (bar.width - 2) * f.clamp(0.0, 1.0), bar.height - 2), const Radius.circular(2)),
      Paint()..color = color,
    );
  }

  void _cook(Canvas canvas, _Cook k, bool active) {
    final c = Offset(k.x * cell, k.y * cell);
    final bob = math.sin(k.walk) * cell * 0.02;
    final r = cell * 0.4;
    // shadow and selection ring
    canvas.drawOval(Rect.fromCenter(center: c + Offset(0, r * 0.75), width: r * 2, height: r * 0.7), Paint()..color = Colors.black26);
    if (active) {
      canvas.drawCircle(c, r * 1.3, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = k.color.withValues(alpha: 0.9));
    }
    // body (apron colour) and head
    canvas.drawCircle(c + Offset(0, bob), r, Paint()..color = k.color);
    canvas.drawCircle(c + Offset(0, bob), r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = Colors.black26);
    final head = c + Offset(k.fx * r * 0.25, k.fy * r * 0.25 - r * 0.15 + bob);
    canvas.drawCircle(head, r * 0.55, Paint()..color = const Color(0xFFE0B48A));
    // chef's cap
    canvas.drawCircle(head - Offset(0, r * 0.28), r * 0.42, Paint()..color = Colors.white);
    // eyes look where the cook faces
    final eye = Offset(k.fx, k.fy) * r * 0.22;
    for (final s in [-1.0, 1.0]) {
      canvas.drawCircle(head + eye + Offset(s * r * 0.17, r * 0.05), r * 0.06, Paint()..color = const Color(0xFF2A1E16));
    }
    // what they hold sits in front of them
    if (k.hand != null) drawItem(canvas, k.hand!, c + Offset(k.fx, k.fy) * r * 0.95 + Offset(0, bob), cell * 0.7);
    if (k.chopping != null) {
      final a = math.sin(g.time * 22) * 0.6;
      canvas.save();
      canvas.translate(c.dx + k.fx * r, c.dy + k.fy * r);
      canvas.rotate(a);
      canvas.drawRect(Rect.fromLTWH(-2, -r * 0.7, 4, r * 0.7), Paint()..color = const Color(0xFFCFD4DA));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class _ItemIcon extends CustomPainter {
  _ItemIcon(this.item);
  final Item item;
  @override
  void paint(Canvas canvas, Size size) => drawItem(canvas, item, size.center(Offset.zero), size.width);
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Placeholder food art, drawn in a box of [s] around [c].
void drawItem(Canvas canvas, Item it, Offset c, double s) {
  final p = Paint();
  void momo(Offset at, double w, Color body, {bool shine = false}) {
    final path = Path()
      ..moveTo(at.dx - w / 2, at.dy + w * 0.18)
      ..quadraticBezierTo(at.dx - w / 2, at.dy - w * 0.45, at.dx, at.dy - w * 0.42)
      ..quadraticBezierTo(at.dx + w / 2, at.dy - w * 0.45, at.dx + w / 2, at.dy + w * 0.18)
      ..close();
    canvas.drawPath(path, Paint()..color = body);
    for (var k = -1; k <= 1; k++) {
      canvas.drawLine(at + Offset(k * w * 0.14, -w * 0.38), at + Offset(k * w * 0.1, -w * 0.18), Paint()..color = Colors.black.withValues(alpha: 0.18)..strokeWidth = 1);
    }
    if (shine) canvas.drawCircle(at + Offset(-w * 0.15, -w * 0.15), w * 0.07, Paint()..color = Colors.white70);
  }

  switch (it.k) {
    case K.dough:
      canvas.drawCircle(c, s * 0.3, p..color = const Color(0xFFF1DFB8));
      canvas.drawCircle(c + Offset(-s * 0.08, -s * 0.08), s * 0.1, Paint()..color = Colors.white54);
    case K.wrapper:
      canvas.drawOval(Rect.fromCenter(center: c, width: s * 0.7, height: s * 0.5), p..color = const Color(0xFFF7EBD0));
      canvas.drawOval(Rect.fromCenter(center: c, width: s * 0.7, height: s * 0.5), Paint()..style = PaintingStyle.stroke..color = const Color(0xFFD9C29A));
    case K.veg:
      canvas.drawCircle(c, s * 0.3, p..color = const Color(0xFF6DBB4F));
      canvas.drawCircle(c, s * 0.2, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFFB7E29C));
    case K.filling:
      for (var k = 0; k < 9; k++) {
        final a = k * 0.7;
        canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * s * (0.05 + (k % 3) * 0.08), s * 0.07, Paint()..color = k.isEven ? const Color(0xFF6DBB4F) : const Color(0xFFB0643A));
      }
    case K.rawMomo:
      momo(c + Offset(0, s * 0.1), s * 0.55, const Color(0xFFF5EBD6));
    case K.momo:
      momo(c + Offset(0, s * 0.1), s * 0.55, const Color(0xFFEFD3A0), shine: true);
    case K.burnt:
      momo(c + Offset(0, s * 0.1), s * 0.55, const Color(0xFF3B2F2A));
    case K.milk:
      final r = Rect.fromCenter(center: c, width: s * 0.36, height: s * 0.56);
      canvas.drawRect(r, p..color = Colors.white);
      canvas.drawRect(Rect.fromLTWH(r.left, r.center.dy - s * 0.06, r.width, s * 0.12), Paint()..color = const Color(0xFF3F6FD8));
    case K.tea:
      for (var k = 0; k < 6; k++) {
        final a = k * 1.05;
        canvas.drawOval(Rect.fromCenter(center: c + Offset(math.cos(a), math.sin(a)) * s * 0.12, width: s * 0.2, height: s * 0.11), Paint()..color = const Color(0xFF3F6B2E));
      }
    case K.plate:
      canvas.drawCircle(c, s * 0.38, p..color = Colors.white);
      canvas.drawCircle(c, s * 0.38, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0xFFCFC6B8));
      if (it.full) {
        for (final o in [Offset(-s * 0.13, s * 0.05), Offset(s * 0.13, s * 0.05), Offset(0, -s * 0.1)]) {
          momo(c + o + Offset(0, s * 0.05), s * 0.26, const Color(0xFFEFD3A0), shine: true);
        }
        canvas.drawCircle(c + Offset(s * 0.2, -s * 0.18), s * 0.06, Paint()..color = const Color(0xFFD9452B));
      }
    case K.cup:
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: s * 0.42, height: s * 0.42), Radius.circular(s * 0.08));
      canvas.drawCircle(c + Offset(s * 0.24, 0), s * 0.1, Paint()..style = PaintingStyle.stroke..strokeWidth = s * 0.05..color = Colors.white);
      canvas.drawRRect(r, p..color = Colors.white);
      canvas.drawOval(Rect.fromCenter(center: c - Offset(0, s * 0.12), width: s * 0.36, height: s * 0.12), Paint()..color = it.full ? const Color(0xFFB07A45) : const Color(0xFFE8E3DA));
  }
}

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// Bhanchha (भान्छा, "kitchen"): a fast co-op kitchen game. One player switches between two cooks.
///
/// Momo:  dough → roll on a board → wrapper;  cabbage → chop on a board → filling;
///        wrapper + filling → raw momo → steamer → momo → onto a plate → serve.
/// Chiya: milk + tea leaves into the pot → boils → pour into a cup → serve.
///
/// Art is pre-rendered in Blender from CC0 kits (KayKit Restaurant Bits + Adventurers, Kenney Food Kit)
/// plus our own momo, dough and tea models: assets/bhanchha. The kitchen is drawn as a base image plus
/// one cut-out layer per row, so cooks walk behind the counters in front of them.

// ---------------------------------------------------------------- the kitchen

// # counter   D dough   V cabbage   M milk   T tea leaves   P plates   C cups
// B board     S steamer O stove     W serving window       X bin
const _map = [
  '#DV#BB#OO#SS#',
  '#...........#',
  'P...........W',
  '#...#####...#',
  'C...#####...#',
  '#...........X',
  '#...........#',
  '#M#T##B##S###',
];
const _cols = 13, _rows = 8;

enum K { dough, wrapper, veg, filling, rawMomo, momo, burnt, milk, tea, plate, cup }

class Item {
  Item(this.k, {this.full = false});
  final K k;
  bool full; // plate with momo, cup with chiya
  String get sprite => switch (k) {
        K.plate => full ? 'plateFull' : 'plate',
        K.cup => full ? 'cupFull' : 'cup',
        _ => k.name,
      };
}

class _Steam {
  Item? item;
  double t = 0;
  bool warned = false;
}

class _Pot {
  bool milk = false, tea = false;
  double t = 0;
  bool get boiling => milk && tea;
  bool get done => boiling && t >= _Rules.potTime;
}

class _Cook {
  _Cook(this.x, this.y, this.color, this.name, this.art);
  double x, y;
  double fx = 0, fy = 1; // facing
  final Color color;
  final String name, art;
  Item? hand;
  int? chopping; // board tile index
  bool moving = false;
  double dust = 0, chopTick = 0;
}

class _Order {
  _Order(this.momo, this.created, this.limit);
  final bool momo; // else chiya
  final double created, limit;
}

class _Rules {
  static const steamTime = 7.0, burnAfter = 12.0, potTime = 6.0, chopTime = 1.8, shift = 180.0;
}

/// A short-lived puff, spark or crumb, in kitchen image pixels.
class _P {
  _P(this.pos, this.vel, this.life, this.size, this.grow, this.color, {this.star = false, this.fall = false});
  Offset pos, vel;
  double age = 0;
  final double life, size, grow;
  final Color color;
  final bool star, fall;
}

enum _Phase { loading, intro, countdown, play, paused, over }

// ---------------------------------------------------------------- art

class _Sprite {
  const _Sprite(this.src, this.anchor);
  final Rect src;
  final Offset anchor;
}

class _CookArt {
  _CookArt(this.w, this.h, this.anchor, this.frames);
  final double w, h;
  final Offset anchor;
  final Map<String, int> frames;
  final sheets = <String, ui.Image>{};
}

class _Art {
  _Art._();
  static Future<_Art>? _loading;
  static Future<_Art> load() => _loading ??= _load().catchError((Object e) {
        _loading = null;
        throw e;
      });

  late ui.Image kitchen, items;
  late double w, h;
  late Offset o, ex, ey, ez;
  final layers = <int, (ui.Image, Offset)>{};
  final sprites = <String, _Sprite>{};
  final cooks = <String, _CookArt>{};

  /// Game tile coordinates (x right, y down, z in model units: a counter top is 1) → kitchen image pixels.
  Offset p(double x, double y, [double z = 0]) => o + ex * x + ey * y + ez * z;

  static Future<ui.Image> _img(String f) async {
    final data = await rootBundle.load('assets/bhanchha/$f');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static Offset _o(dynamic v) => Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());

  static Future<_Art> _load() async {
    final a = _Art._();
    final j = jsonDecode(await rootBundle.loadString('assets/bhanchha/art.json')) as Map<String, dynamic>;
    final k = j['kitchen'] as Map<String, dynamic>;
    a.w = (k['w'] as num).toDouble();
    a.h = (k['h'] as num).toDouble();
    a.o = _o(k['o']);
    a.ex = _o(k['ex']);
    a.ey = _o(k['ey']);
    a.ez = _o(k['ez']);
    final jobs = <Future<void>>[
      _img('kitchen.webp').then((i) => a.kitchen = i),
      _img('items.webp').then((i) => a.items = i),
    ];
    for (final l in (k['layers'] as List).cast<Map<String, dynamic>>()) {
      jobs.add(_img(l['file'] as String).then((i) => a.layers[l['row'] as int] = (i, Offset((l['x'] as num).toDouble(), (l['y'] as num).toDouble()))));
    }
    (j['items'] as Map<String, dynamic>).forEach((n, v) {
      final l = (v as List).map((e) => (e as num).toDouble()).toList();
      a.sprites[n] = _Sprite(Rect.fromLTWH(l[0], l[1], l[2], l[3]), Offset(l[4], l[5]));
    });
    (j['cooks'] as Map<String, dynamic>).forEach((n, v) {
      final m = v as Map<String, dynamic>;
      final frames = (m['anims'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
      final c = _CookArt((m['w'] as num).toDouble(), (m['h'] as num).toDouble(), Offset((m['ax'] as num).toDouble(), (m['ay'] as num).toDouble()), frames);
      a.cooks[n] = c;
      for (final an in frames.keys) {
        jobs.add(_img('${n}_$an.webp').then((i) => c.sheets[an] = i));
      }
    });
    await Future.wait(jobs);
    return a;
  }

  /// Draws a sprite with its anchor (the point it stands on) at [at].
  void sprite(Canvas c, String name, Offset at, {double scale = 1, double opacity = 1}) {
    final s = sprites[name];
    if (s == null) return;
    final dst = Rect.fromLTWH(at.dx - s.anchor.dx * scale, at.dy - s.anchor.dy * scale, s.src.width * scale, s.src.height * scale);
    c.drawImageRect(items, s.src, dst, Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, opacity));
  }

  /// Draws a sprite fitted and centred in [box] (for icons and badges).
  void icon(Canvas c, String name, Rect box) {
    final s = sprites[name];
    if (s == null) return;
    final k = math.min(box.width / s.src.width, box.height / s.src.height);
    final dst = Rect.fromCenter(center: box.center, width: s.src.width * k, height: s.src.height * k);
    c.drawImageRect(items, s.src, dst, Paint()..filterQuality = FilterQuality.medium);
  }
}

// ---------------------------------------------------------------- sound

class _Sfx {
  _Sfx() {
    final ctx = AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build();
    for (final p in _players) {
      p.setAudioContext(ctx).catchError((_) {});
      p.setReleaseMode(ReleaseMode.stop).catchError((_) {});
    }
  }
  final _players = List.generate(6, (i) => AudioPlayer(playerId: 'bhanchha$i'));
  int _i = 0;
  bool muted = false;

  void play(String n, {double volume = 1}) {
    if (muted) return;
    final p = _players[_i++ % _players.length];
    p.play(AssetSource('bhanchha/sfx/$n.wav'), volume: volume, mode: PlayerMode.lowLatency).catchError((_) {});
  }

  void dispose() {
    for (final p in _players) {
      p.dispose();
    }
  }
}

// ---------------------------------------------------------------- screen

class BhanchhaScreen extends StatefulWidget {
  const BhanchhaScreen({super.key});

  @override
  State<BhanchhaScreen> createState() => _BhanchhaScreenState();
}

class _BhanchhaScreenState extends State<BhanchhaScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker ticker = createTicker(_tick);
  Duration? lastTick;
  final rng = math.Random();
  final sfx = _Sfx();
  _Art? art;
  String? loadError;

  // world
  late List<_Cook> cooks;
  int active = 0;
  final items = <int, Item>{}; // things on counters and boards
  final chop = <int, double>{};
  final steam = <int, _Steam>{};
  final pots = <int, _Pot>{};
  final orders = <_Order>[];
  final particles = <_P>[];
  double time = 0, nextOrder = 0, clock = 0, phaseAt = 0, puff = 0;
  int score = 0, served = 0, missed = 0;
  _Phase phase = _Phase.loading;
  String? note;
  double noteUntil = 0;
  final floats = <(String, Offset, double)>[]; // +points text, where (image px), when

  // input
  Offset stick = Offset.zero;
  Offset? stickOrigin, stickNow;
  int? stickPointer;
  final keys = <LogicalKeyboardKey>{};
  final focus = FocusNode();
  final pressed = <String>{};

  // view: kitchen image → screen
  double sc = 1;
  Offset off = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _reset();
    ticker.start();
    _Art.load().then((a) {
      if (!mounted) return;
      setState(() {
        art = a;
        phase = _Phase.intro;
      });
    }, onError: (Object e) {
      if (mounted) setState(() => loadError = '$e');
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    sfx.dispose();
    focus.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed && phase == _Phase.play) setState(() => phase = _Phase.paused);
  }

  String tile(int i) => _map[i ~/ _cols][i % _cols];
  String tileAt(int x, int y) => (x < 0 || y < 0 || x >= _cols || y >= _rows) ? '#' : _map[y][x];

  void _reset() {
    cooks = [
      _Cook(2.5, 2.5, const Color(0xFFE5484D), 'Asha', 'asha'),
      _Cook(10.5, 5.5, const Color(0xFF8B5CF6), 'Bir', 'bir'),
    ];
    active = 0;
    items.clear();
    chop.clear();
    steam.clear();
    pots.clear();
    particles.clear();
    floats.clear();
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
  }

  void _start() {
    _reset();
    setState(() {
      phase = _Phase.countdown;
      phaseAt = clock;
    });
    sfx.play('tick');
  }

  // ------------------------------------------------------------ loop

  void _tick(Duration now) {
    final dt = lastTick == null ? 0.0 : math.min(0.05, (now - lastTick!).inMicroseconds / 1e6);
    lastTick = now;
    clock += dt;
    if (phase == _Phase.countdown) {
      final before = (3 - (clock - dt - phaseAt)).ceil(), after = (3 - (clock - phaseAt)).ceil();
      if (after != before && after > 0) sfx.play('tick');
      if (clock - phaseAt >= 3) {
        phase = _Phase.play;
        phaseAt = clock;
        sfx.play('go');
        HapticFeedback.mediumImpact();
      }
    }
    if (phase == _Phase.play) _step(dt);
    _particles(dt);
    setState(() {});
  }

  void _step(double dt) {
    time += dt;
    final a = art!;
    // orders
    if (time >= nextOrder && orders.length < 4) {
      final momos = orders.where((o) => o.momo).length, chiyas = orders.length - momos;
      final momo = momos <= chiyas ? rng.nextDouble() < 0.6 : rng.nextDouble() < 0.3;
      orders.add(_Order(momo, time, momo ? 60 : 45));
      nextOrder = time + (orders.length <= 1 ? 6 : 17 + rng.nextDouble() * 6);
      sfx.play('order', volume: 0.7);
    }
    for (final o in List.of(orders)) {
      if (time - o.created > o.limit) {
        orders.remove(o);
        missed++;
        score = math.max(0, score - 10);
        _say('An order walked out  −10');
        sfx.play('miss');
        HapticFeedback.heavyImpact();
      }
    }
    // cooking
    steam.forEach((i, s) {
      if (s.item == null) return;
      s.t += dt;
      if (s.item!.k == K.rawMomo && s.t >= _Rules.steamTime) {
        s.item = Item(K.momo);
        sfx.play('done');
      }
      if (s.item!.k == K.momo && !s.warned && s.t >= _Rules.steamTime + _Rules.burnAfter * 0.5) {
        s.warned = true;
        sfx.play('alarm');
      }
      if (s.item!.k == K.momo && s.t >= _Rules.steamTime + _Rules.burnAfter) {
        s.item = Item(K.burnt);
        sfx.play('wrong');
      }
    });
    pots.forEach((i, p) {
      if (!p.boiling) return;
      final was = p.done;
      p.t += dt;
      if (!was && p.done) sfx.play('done');
    });
    // puffs from the stoves
    puff += dt;
    if (puff > 0.11) {
      puff = 0;
      steam.forEach((i, s) {
        if (s.item == null) return;
        final burnt = s.item!.k == K.burnt;
        final c = a.p(i % _cols + 0.5 + (rng.nextDouble() - 0.5) * 0.4, i ~/ _cols + 0.45, 2.55);
        particles.add(_P(c, Offset((rng.nextDouble() - 0.5) * 30, -70 - rng.nextDouble() * 40), 1.3, 18, 34,
            burnt ? const Color(0xFF2A2522) : Colors.white));
      });
      pots.forEach((i, p) {
        if (!p.boiling) return;
        final c = a.p(i % _cols + 0.5 + (rng.nextDouble() - 0.5) * 0.4, i ~/ _cols + 0.5, 1.9);
        particles.add(_P(c, Offset((rng.nextDouble() - 0.5) * 26, -64 - rng.nextDouble() * 30), p.done ? 1.4 : 1.0, 16, 30, Colors.white));
      });
    }
    // cooks
    final c = cooks[active];
    var v = stick;
    if (keys.isNotEmpty) {
      final kx = (keys.contains(LogicalKeyboardKey.arrowRight) || keys.contains(LogicalKeyboardKey.keyD) ? 1.0 : 0.0) -
          (keys.contains(LogicalKeyboardKey.arrowLeft) || keys.contains(LogicalKeyboardKey.keyA) ? 1.0 : 0.0);
      final ky = (keys.contains(LogicalKeyboardKey.arrowDown) || keys.contains(LogicalKeyboardKey.keyS) ? 1.0 : 0.0) -
          (keys.contains(LogicalKeyboardKey.arrowUp) || keys.contains(LogicalKeyboardKey.keyW) ? 1.0 : 0.0);
      final kv = Offset(kx, ky);
      if (kv.distance > 0) v = kv / kv.distance;
    }
    for (final k in cooks) {
      k.moving = false;
    }
    if (v.distance > 0.15) {
      c.chopping = null;
      const speed = 4.2;
      final sp = math.min(1.0, v.distance);
      final x0 = c.x, y0 = c.y;
      _move(c, v.dx / v.distance * sp * speed * dt, 0);
      _move(c, 0, v.dy / v.distance * sp * speed * dt);
      c.fx = v.dx / v.distance;
      c.fy = v.dy / v.distance;
      c.moving = (c.x - x0).abs() + (c.y - y0).abs() > 0.0005;
      if (c.moving) {
        c.dust += dt;
        if (c.dust > 0.09) {
          c.dust = 0;
          particles.add(_P(a.p(c.x - c.fx * 0.25 + (rng.nextDouble() - 0.5) * 0.2, c.y - c.fy * 0.2, 0.1), Offset((rng.nextDouble() - 0.5) * 40, -20), 0.5, 11, 24,
              const Color(0xFFCDB592)));
        }
      }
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
      k.chopTick += dt;
      if (k.chopTick > 0.3) {
        k.chopTick = 0;
        sfx.play('chop', volume: 0.8);
        final at = a.p(b % _cols + 0.5, b ~/ _cols + 0.5, 1.3);
        for (var n = 0; n < 4; n++) {
          particles.add(_P(at, Offset((rng.nextDouble() - 0.5) * 260, -200 - rng.nextDouble() * 160), 0.5, 7, 0,
              it.k == K.veg ? const Color(0xFF9BCB4E) : const Color(0xFFF3E4C6),
              fall: true));
        }
      }
      if (chop[b]! >= _Rules.chopTime) {
        items[b] = Item(it.k == K.veg ? K.filling : K.wrapper);
        chop.remove(b);
        k.chopping = null;
        sfx.play('pick');
        HapticFeedback.selectionClick();
      }
    }
    floats.removeWhere((f) => time - f.$3 > 1.4);
    if (time >= _Rules.shift) {
      phase = _Phase.over;
      phaseAt = clock;
      sfx.play('end');
      HapticFeedback.heavyImpact();
    }
  }

  void _particles(double dt) {
    for (final p in particles) {
      p.age += dt;
      p.pos += p.vel * dt;
      p.vel = p.star ? p.vel * 0.94 + const Offset(0, 6) : (p.fall ? p.vel + Offset(0, 900 * dt) : p.vel * 0.985);
    }
    particles.removeWhere((p) => p.age >= p.life);
  }

  bool _freeTile(double x, double y) {
    const r = 0.32;
    for (final (ox, oy) in [(-r, -r), (r, -r), (-r, r), (r, r)]) {
      if (tileAt((x + ox).floor(), (y + oy).floor()) != '.') return false;
    }
    return true;
  }

  /// Moves a cook; walking into the other cook pushes them along if they have room.
  void _move(_Cook c, double dx, double dy) {
    final nx = c.x + dx, ny = c.y + dy;
    if (!_freeTile(nx, ny)) return;
    for (final o in cooks) {
      if (o == c) continue;
      final d = Offset(o.x - nx, o.y - ny);
      if (d.distance >= 0.7) continue;
      final push = d.distance < 1e-6 ? Offset(dx, dy) : d / d.distance * (0.7 - d.distance);
      if (_freeTile(o.x + push.dx, o.y + push.dy)) {
        o.x += push.dx;
        o.y += push.dy;
      } else {
        return;
      }
    }
    c.x = nx;
    c.y = ny;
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

  void _nope(String s) {
    _say(s);
    sfx.play('wrong', volume: 0.6);
  }

  // ------------------------------------------------------------ actions

  void _grab() {
    if (phase != _Phase.play) return;
    final c = cooks[active];
    final t = _target(c);
    if (t == null) return;
    final kind = tile(t);
    HapticFeedback.lightImpact();
    switch (kind) {
      case 'D' || 'V' || 'M' || 'T' || 'P' || 'C':
        if (c.hand == null) {
          c.hand = Item(switch (kind) { 'D' => K.dough, 'V' => K.veg, 'M' => K.milk, 'T' => K.tea, 'P' => K.plate, _ => K.cup });
          sfx.play('pick');
        }
      case 'S':
        final s = steam[t]!;
        if (c.hand?.k == K.rawMomo && s.item == null) {
          s.item = c.hand;
          s.t = 0;
          s.warned = false;
          c.hand = null;
          sfx.play('steam');
        } else if (c.hand == null && s.item != null) {
          c.hand = s.item;
          s.item = null;
          sfx.play('pick');
        } else if (c.hand?.k == K.plate && !c.hand!.full && s.item?.k == K.momo) {
          c.hand!.full = true;
          s.item = null;
          sfx.play('pick');
        } else if (c.hand != null && s.item == null) {
          _nope('Only raw momo goes in the steamer');
        } else if (c.hand != null && s.item?.k == K.burnt) {
          _nope('Burnt! Empty your hands, then take it to the bin');
        } else if (c.hand != null && s.item?.k == K.rawMomo) {
          _nope('Still steaming…');
        }
      case 'O':
        final p = pots[t]!;
        if (c.hand?.k == K.milk && !p.milk) {
          p.milk = true;
          c.hand = null;
          sfx.play('pour');
        } else if (c.hand?.k == K.tea && !p.tea) {
          p.tea = true;
          c.hand = null;
          sfx.play('drop');
        } else if (c.hand?.k == K.cup && !c.hand!.full) {
          if (p.done) {
            c.hand!.full = true;
            pots[t] = _Pot();
            sfx.play('pour');
          } else {
            _nope(p.boiling ? 'Still boiling…' : 'Needs milk and tea leaves first');
          }
        } else if (c.hand != null) {
          _nope('The pot takes milk and tea leaves');
        }
      case 'W':
        final h = c.hand;
        if (h == null) return;
        final isMomo = h.k == K.plate && h.full, isChiya = h.k == K.cup && h.full;
        if (!isMomo && !isChiya) {
          _nope(h.k == K.momo ? 'Put the momo on a plate first' : 'Nobody ordered that');
          return;
        }
        final o = orders.where((o) => o.momo == isMomo).firstOrNull;
        if (o == null) {
          _nope('Nobody ordered that');
          return;
        }
        orders.remove(o);
        final left = 1 - (time - o.created) / o.limit;
        final pts = 20 + (left * 10).round();
        score += pts;
        served++;
        c.hand = null;
        final at = art!.p(t % _cols + 0.5, t ~/ _cols + 0.5, 1.6);
        floats.add(('+$pts', at, time));
        for (var n = 0; n < 16; n++) {
          final ang = rng.nextDouble() * math.pi * 2, sp = 260 + rng.nextDouble() * 300;
          particles.add(_P(at, Offset(math.cos(ang) * sp, math.sin(ang) * sp - 160), 0.9, 14 + rng.nextDouble() * 10, -10,
              n.isEven ? const Color(0xFFFFD34D) : const Color(0xFFFFF3C4),
              star: true));
        }
        sfx.play('serve');
        HapticFeedback.mediumImpact();
      case 'X':
        if (c.hand != null) {
          c.hand = (c.hand!.k == K.plate || c.hand!.k == K.cup) ? Item(c.hand!.k) : null;
          sfx.play('drop');
        }
      default: // counters and boards
        final on = items[t];
        if (c.hand == null && on != null) {
          c.hand = on;
          items.remove(t);
          chop.remove(t);
          sfx.play('pick');
        } else if (c.hand != null && on == null) {
          items[t] = c.hand!;
          c.hand = null;
          sfx.play('drop');
        } else if (c.hand != null && on != null) {
          final r = _combine(c.hand!, on);
          if (r != null) {
            items[t] = r;
            c.hand = null;
            sfx.play('drop');
          } else {
            _nope("Those don't go together");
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
    if (phase != _Phase.play) return;
    final c = cooks[active];
    final t = _target(c);
    if (t == null) return;
    if (tile(t) == 'B' && c.hand == null && (items[t]?.k == K.veg || items[t]?.k == K.dough)) {
      c.chopping = t;
      c.chopTick = 1;
    } else if (tile(t) == 'B' && c.hand != null) {
      _nope('Put it on the board, then chop');
    } else {
      _nope('Chop works at a chopping board');
    }
  }

  void _swap() {
    if (phase != _Phase.play) return;
    active = 1 - active;
    sfx.play('tick', volume: 0.6);
    HapticFeedback.selectionClick();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    final k = e.logicalKey;
    if (e is KeyDownEvent) {
      if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyJ) {
        _grab();
      } else if (k == LogicalKeyboardKey.keyE || k == LogicalKeyboardKey.keyK) {
        _use();
      } else if (k == LogicalKeyboardKey.tab || k == LogicalKeyboardKey.keyQ) {
        _swap();
      } else {
        keys.add(k);
      }
    } else if (e is KeyUpEvent) {
      keys.remove(k);
    }
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final a = art;
    return Scaffold(
      backgroundColor: const Color(0xFF3F3127),
      body: Focus(
        focusNode: focus,
        autofocus: true,
        onKeyEvent: _key,
        child: LayoutBuilder(builder: (context, box) {
          if (a == null) return _loading();
          final kw = _cols * a.ex.dx;
          sc = math.max(box.maxWidth / a.w, box.maxHeight / a.h);
          if (kw * sc > box.maxWidth * 0.99) sc = box.maxWidth * 0.99 / kw;
          off = Offset(box.maxWidth / 2 - a.w / 2 * sc, box.maxHeight / 2 - a.h / 2 * sc + 6);
          final playing = phase == _Phase.play;
          return Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _KitchenPainter(this, a))),
            // joystick: anywhere on the left half of the screen
            Positioned(
              left: 0,
              top: 56,
              bottom: 0,
              width: box.maxWidth * 0.5,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  if (stickPointer != null) return;
                  stickPointer = e.pointer;
                  stickOrigin = e.localPosition;
                  stickNow = e.localPosition;
                },
                onPointerMove: (e) {
                  if (e.pointer != stickPointer) return;
                  stickNow = e.localPosition;
                  // let the base follow a thumb that slides too far
                  final d = stickNow! - stickOrigin!;
                  if (d.distance > 80) stickOrigin = stickNow! - d / d.distance * 80;
                  final v = (stickNow! - stickOrigin!) / 54;
                  stick = v.distance > 1 ? v / v.distance : v;
                },
                onPointerUp: (e) => _release(e.pointer),
                onPointerCancel: (e) => _release(e.pointer),
                child: CustomPaint(painter: _StickPainter(stickOrigin, stickNow, playing)),
              ),
            ),
            if (playing || phase == _Phase.countdown) Positioned(right: 8, bottom: 10, child: _controls()),
            Positioned(left: 0, right: 0, top: 0, child: _topBar(a)),
            if (note != null && time < noteUntil && playing)
              Positioned(
                top: 66,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xE6211A15), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
                      child: Text(note!, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),
            if (phase == _Phase.countdown) Positioned.fill(child: IgnorePointer(child: _countdown())),
            if (phase == _Phase.intro) Positioned.fill(child: _intro(a)),
            if (phase == _Phase.paused) Positioned.fill(child: _pausedPanel()),
            if (phase == _Phase.over) Positioned.fill(child: _results()),
          ]);
        }),
      ),
    );
  }

  void _release(int pointer) {
    if (pointer != stickPointer) return;
    stickPointer = null;
    stickOrigin = null;
    stickNow = null;
    stick = Offset.zero;
  }

  Widget _loading() => Center(
        child: loadError != null
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                const Text("Couldn't open the kitchen", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
              ])
            : const Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: Color(0xFFFFB454))),
                SizedBox(height: 12),
                Text('Lighting the stoves…', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              ]),
      );

  // ------------------------------------------------------------ controls

  Widget _controls() {
    final other = cooks[1 - active];
    return SizedBox(
      width: 112,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _btn('swap', Icons.sync_alt_rounded, 'Switch to ${other.name}', _swap, 50, other.color),
        const SizedBox(height: 6),
        _btn('chop', Icons.restaurant_rounded, 'Chop', _use, 66, const Color(0xFF3F6FD8)),
        const SizedBox(height: 6),
        _btn('grab', Icons.back_hand_rounded, cooks[active].hand == null ? 'Pick up' : 'Put down', _grab, 92, const Color(0xFFF08A24)),
      ]),
    );
  }

  Widget _btn(String id, IconData icon, String label, VoidCallback on, double size, Color color) {
    final down = pressed.contains(id);
    return Listener(
      onPointerDown: (_) {
        pressed.add(id);
        on();
      },
      onPointerUp: (_) => pressed.remove(id),
      onPointerCancel: (_) => pressed.remove(id),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedScale(
          scale: down ? 0.9 : 1,
          duration: const Duration(milliseconds: 70),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.white, 0.18)!, color]),
              border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 3),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 5))],
            ),
            child: Icon(icon, color: Colors.white, size: size * 0.44),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800, shadows: [Shadow(color: Colors.black87, blurRadius: 4)])),
      ]),
    );
  }

  // ------------------------------------------------------------ top bar

  Widget _topBar(_Art a) {
    final left = math.max(0.0, _Rules.shift - time);
    final urgent = left < 30 && phase == _Phase.play;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _roundIcon(phase == _Phase.play ? Icons.pause_rounded : Icons.close_rounded, () {
          if (phase == _Phase.play) {
            setState(() => phase = _Phase.paused);
          } else {
            Navigator.pop(context);
          }
        }),
        const SizedBox(width: 10),
        Expanded(
          child: Row(children: [
            for (final o in orders) Padding(padding: const EdgeInsets.only(right: 8), child: _ticket(a, o)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(7, 5, 14, 5),
          decoration: BoxDecoration(color: const Color(0xD9211A15), borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFE07A), Color(0xFFE9A21B)]),
              ),
              child: const Icon(Icons.star_rounded, size: 18, color: Color(0xFF8A5600)),
            ),
            const SizedBox(width: 8),
            Text('$score', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          ]),
        ),
        const SizedBox(width: 8),
        Transform.scale(
          scale: urgent ? 1 + 0.06 * math.max(0, math.sin(clock * 8)) : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: urgent ? const Color(0xFFD92D20) : const Color(0xD9211A15),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white12),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.timer_outlined, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text('${left ~/ 60}:${(left % 60).floor().toString().padLeft(2, '0')}',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, fontFeatures: [ui.FontFeature.tabularFigures()])),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        _roundIcon(sfx.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, () => setState(() => sfx.muted = !sfx.muted)),
      ]),
    );
  }

  Widget _roundIcon(IconData i, VoidCallback on) => Material(
        color: const Color(0xD9211A15),
        shape: const CircleBorder(side: BorderSide(color: Colors.white12)),
        child: InkWell(customBorder: const CircleBorder(), onTap: on, child: SizedBox(width: 40, height: 40, child: Icon(i, color: Colors.white, size: 22))),
      );

  Widget _ticket(_Art a, _Order o) {
    final f = (1 - (time - o.created) / o.limit).clamp(0.0, 1.0);
    final age = time - o.created;
    final color = f > 0.5 ? const Color(0xFF3CCB7F) : f > 0.25 ? const Color(0xFFF5B300) : const Color(0xFFE5484D);
    final slide = 1 - Curves.easeOutCubic.transform(math.min(1.0, age / 0.35));
    final shake = f < 0.25 ? math.sin(clock * 38) * 2.0 : 0.0;
    return Transform.translate(
      offset: Offset(slide * 120 + shake, 0),
      child: Opacity(
        opacity: 1 - slide,
        child: Container(
          width: 104,
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBF2),
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              height: 6,
              alignment: Alignment.centerLeft,
              color: const Color(0xFFEDE3D0),
              child: FractionallySizedBox(widthFactor: f, child: Container(color: color)),
            ),
            SizedBox(height: 46, width: 104, child: CustomPaint(painter: _IconPainter(a, [o.momo ? 'plateFull' : 'cupFull'], 44))),
            Container(
              height: 26,
              color: const Color(0xFFF3E9D7),
              child: CustomPaint(size: const Size(104, 26), painter: _IconPainter(a, o.momo ? ['dough', 'veg'] : ['milk', 'tea'], 22, gap: 8)),
            ),
          ]),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ panels

  Widget _scrim(Widget child) => Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(radius: 1.2, colors: [Color(0x99140F0B), Color(0xE6140F0B)]),
        ),
        alignment: Alignment.center,
        child: child,
      );

  Widget _card({required Widget child, double width = 560}) => Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(26, 18, 26, 18),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8EC),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE8D6B8), width: 2),
          boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: child,
      );

  Widget _intro(_Art a) {
    Widget step(List<String> icons, String label) => Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 10.0 + icons.length * 40, height: 42, child: CustomPaint(painter: _IconPainter(a, icons, 40, gap: 0))),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF8A7663))),
        ]);
    const arrow = Padding(padding: EdgeInsets.fromLTRB(2, 0, 2, 14), child: Icon(Icons.arrow_forward_rounded, size: 18, color: Color(0xFFC2A886)));
    Widget recipe(String name, List<Widget> steps) => Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 6),
          decoration: BoxDecoration(color: const Color(0xFFF6EBD8), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            SizedBox(width: 64, child: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF3A2E28)))),
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(children: steps))),
          ]),
        );
    return _scrim(SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: _card(
        width: 640,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('BHANCHHA', style: TextStyle(color: Color(0xFFC2410C), fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
          const Text('Thamel momo stall', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF3A2E28), height: 1.15)),
          const SizedBox(height: 12),
          recipe('Momo', [
            step(['dough', 'wrapper'], 'chop dough'),
            arrow,
            step(['veg', 'filling'], 'chop cabbage'),
            arrow,
            step(['rawMomo'], 'put together'),
            arrow,
            step(['momo'], 'steam'),
            arrow,
            step(['plateFull'], 'plate, serve'),
          ]),
          const SizedBox(height: 8),
          recipe('Chiya', [
            step(['milk', 'tea'], 'into the pot'),
            arrow,
            step(['potChiya'], 'boil'),
            arrow,
            step(['cupFull'], 'pour, serve'),
          ]),
          const SizedBox(height: 10),
          Text('Left thumb moves  ·  Pick up / Put down  ·  Chop at a board  ·  Switch cooks to work two stations at once',
              textAlign: TextAlign.center, style: T.cap.copyWith(color: const Color(0xFF6B5A4C), fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          Row(children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(110, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: () => Navigator.pop(context),
              child: const Text('Back'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF08A24),
                  minimumSize: const Size(0, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _start,
                child: const Text('Open the kitchen · 3:00', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
            ),
          ]),
        ]),
      ),
    ));
  }

  Widget _countdown() {
    final t = clock - phaseAt;
    final n = 3 - t.floor();
    final f = t - t.floor();
    return Center(
      child: Transform.scale(
        scale: 1.6 - 0.6 * Curves.easeOutBack.transform(math.min(1.0, f * 2.5)),
        child: Opacity(
          opacity: (1 - math.max(0.0, f - 0.7) / 0.3).clamp(0.0, 1.0),
          child: Text(n > 0 ? '$n' : '',
              style: const TextStyle(
                  fontSize: 120, fontWeight: FontWeight.w900, color: Colors.white, shadows: [Shadow(color: Color(0xAA000000), blurRadius: 18, offset: Offset(0, 6))])),
        ),
      ),
    );
  }

  Widget _pausedPanel() => _scrim(_card(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Paused', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Color(0xFF3A2E28))),
          const SizedBox(height: 4),
          Text('$score points · $served served', style: T.cap.copyWith(color: const Color(0xFF6B5A4C))),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () => Navigator.pop(context),
                child: const Text('Leave'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF08A24), minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () => setState(() => phase = _Phase.play),
                child: const Text('Resume', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ]),
      ));

  Widget _results() {
    final stars = score >= 240 ? 3 : score >= 150 ? 2 : score >= 70 ? 1 : 0;
    final t = clock - phaseAt;
    return _scrim(_card(
      width: 440,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('SHIFT OVER', style: TextStyle(color: Color(0xFFC2410C), fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 3)),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < 3; i++)
            Transform.scale(
              scale: Curves.elasticOut.transform(((t - 0.3 - i * 0.35) / 0.6).clamp(0.0, 1.0)),
              child: Padding(
                padding: EdgeInsets.only(bottom: i == 1 ? 10 : 0),
                child: Icon(Icons.star_rounded, size: i == 1 ? 64 : 52, color: i < stars ? const Color(0xFFF5B300) : const Color(0xFFE6DCCB)),
              ),
            ),
        ]),
        Text('${(score * Curves.easeOut.transform((t / 1.2).clamp(0.0, 1.0))).round()}',
            style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w900, color: Color(0xFF3A2E28), height: 1.05)),
        Text('$served served · $missed walked out', style: T.cap.copyWith(color: const Color(0xFF6B5A4C), fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text('Stars at 70 · 150 · 240', style: T.cap.copyWith(color: const Color(0xFF9A8B7E), fontSize: 11.5)),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: () => Navigator.pop(context),
              child: const Text('Leave'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF08A24), minimumSize: const Size(0, 50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: _start,
              child: const Text('Play again', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
        ]),
      ]),
    ));
  }
}

// ---------------------------------------------------------------- painting

class _IconPainter extends CustomPainter {
  _IconPainter(this.art, this.names, this.size, {this.gap = 4});
  final _Art art;
  final List<String> names;
  final double size, gap;

  @override
  void paint(Canvas canvas, Size s) {
    final total = names.length * size + (names.length - 1) * gap;
    var x = (s.width - total) / 2;
    for (final n in names) {
      art.icon(canvas, n, Rect.fromLTWH(x, (s.height - size) / 2, size, size));
      x += size + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _IconPainter old) => old.names.join() != names.join();
}

class _StickPainter extends CustomPainter {
  _StickPainter(this.origin, this.now, this.playing);
  final Offset? origin, now;
  final bool playing;

  @override
  void paint(Canvas canvas, Size size) {
    if (!playing) return;
    final idle = origin == null;
    final o = origin ?? Offset(110, size.height - 100);
    canvas.drawCircle(o, 62, Paint()..color = Colors.black.withValues(alpha: idle ? 0.18 : 0.3));
    canvas.drawCircle(o, 62, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Colors.white.withValues(alpha: idle ? 0.25 : 0.5));
    var k = idle ? o : now!;
    if ((k - o).distance > 54) k = o + (k - o) / (k - o).distance * 54;
    canvas.drawCircle(k + const Offset(0, 3), 27, Paint()..color = Colors.black26);
    canvas.drawCircle(k, 27, Paint()..color = Colors.white.withValues(alpha: idle ? 0.45 : 0.95));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class _KitchenPainter extends CustomPainter {
  _KitchenPainter(this.g, this.a);
  final _BhanchhaScreenState g;
  final _Art a;
  static final _img = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(g.off.dx, g.off.dy);
    canvas.scale(g.sc);
    canvas.drawImage(a.kitchen, Offset.zero, _img);
    final target = g.phase == _Phase.play ? g._target(g.cooks[g.active]) : null;
    for (var r = 0; r < _rows; r++) {
      final l = a.layers[r];
      if (l != null) canvas.drawImage(l.$1, l.$2, _img);
      if (target != null && target ~/ _cols == r) _highlight(canvas, target);
      // things sitting on this row's counters
      for (var x = 0; x < _cols; x++) {
        final i = r * _cols + x;
        final it = g.items[i];
        if (it != null) a.sprite(canvas, it.sprite, _on(x, r), scale: 1.3);
        final p = g.pots[i];
        if (p != null) {
          final name = p.boiling ? (p.t > _Rules.potTime * 0.5 ? 'potChiya' : 'potMilk') : (p.milk ? 'potMilk' : 'pot');
          a.sprite(canvas, name, a.p(x + 0.5, r + 0.5, 1.2));
        }
      }
      // cooks standing in this row, back to front
      final here = [for (var k = 0; k < g.cooks.length; k++) if (g.cooks[k].y.floor() == r) k]..sort((p, q) => g.cooks[p].y.compareTo(g.cooks[q].y));
      for (final k in here) {
        _cook(canvas, g.cooks[k], k == g.active);
      }
    }
    // x-ray: food hidden behind a cook standing in front of its counter shows through
    g.items.forEach((i, it) {
      final x = i % _cols, r = i ~/ _cols;
      for (final c in g.cooks) {
        if (c.y > r + 1 && c.y < r + 2.6 && (c.x - x - 0.5).abs() < 0.85) {
          a.sprite(canvas, it.sprite, _on(x, r), scale: 1.3, opacity: 0.7);
          break;
        }
      }
    });
    _particles(canvas);
    _badges(canvas);
    _serveSign(canvas);
    if (g.phase == _Phase.play) _marker(canvas, g.cooks[g.active]);
    _floats(canvas);
    canvas.restore();
  }

  Offset _on(int x, int r) => a.p(x + 0.5, r + 0.5, g.tileAt(x, r) == 'B' ? 1.12 : 1.0);

  void _highlight(Canvas canvas, int t) {
    final x = t % _cols, y = t ~/ _cols;
    final z = g.tile(t) == 'X' ? 1.3 : 1.0;
    final r = Rect.fromPoints(a.p(x + 0.04, y + 0.04, z), a.p(x + 0.96, y + 0.96, z));
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(10));
    final pulse = 0.5 + 0.5 * math.sin(g.clock * 6);
    canvas.drawRRect(rr, Paint()..color = Colors.white.withValues(alpha: 0.16 + 0.08 * pulse));
    canvas.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..color = Colors.white.withValues(alpha: 0.75 + 0.25 * pulse));
  }

  void _cook(Canvas canvas, _Cook c, bool active) {
    final ca = a.cooks[c.art]!;
    final feet = a.p(c.x, c.y, 0);
    final blob = Rect.fromCenter(center: feet + const Offset(4, 2), width: a.ex.dx * 0.62, height: a.ey.dy * 0.5);
    canvas.drawOval(blob, Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    if (active && (g.phase == _Phase.play || g.phase == _Phase.countdown)) {
      final e = Rect.fromCenter(center: feet, width: a.ex.dx * 0.86, height: a.ey.dy * 0.86);
      canvas.drawOval(e, Paint()..color = c.color.withValues(alpha: 0.22));
      canvas.drawOval(e, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..color = c.color);
    }
    final String anim;
    final double fps;
    if (c.chopping != null) {
      anim = 'chop';
      fps = 14;
    } else if (c.moving) {
      anim = c.hand != null ? 'carryRun' : 'run';
      fps = 15;
    } else {
      anim = c.hand != null ? 'carryIdle' : 'idle';
      fps = 5;
    }
    final n = ca.frames[anim]!;
    final f = (g.clock * fps).floor() % n;
    final dir = (((math.atan2(c.fy, c.fx) / (math.pi / 4)).round() % 8) + 8) % 8;
    final src = Rect.fromLTWH(f * ca.w, dir * ca.h, ca.w, ca.h);
    final dst = Rect.fromLTWH(feet.dx - ca.anchor.dx, feet.dy - ca.anchor.dy, ca.w, ca.h);
    final held = c.hand;
    final heldAt = a.p(c.x + c.fx * 0.34, c.y + c.fy * 0.3, 1.05);
    final behind = c.fy < -0.3;
    if (held != null && behind) a.sprite(canvas, held.sprite, heldAt, scale: 1.15);
    canvas.drawImageRect(ca.sheets[anim]!, src, dst, _img);
    if (held != null) a.sprite(canvas, held.sprite, heldAt, scale: 1.15, opacity: behind ? 0.55 : 1);
  }

  void _marker(Canvas canvas, _Cook c) {
    final top = a.p(c.x, c.y, 3.6) + Offset(0, math.sin(g.clock * 5) * 8);
    final path = Path()
      ..moveTo(top.dx - 24, top.dy - 28)
      ..lineTo(top.dx + 24, top.dy - 28)
      ..lineTo(top.dx, top.dy)
      ..close();
    canvas.drawPath(path.shift(const Offset(0, 3)), Paint()..color = Colors.black38);
    canvas.drawPath(path, Paint()..color = c.color);
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeJoin = StrokeJoin.round..color = Colors.white);
  }

  void _particles(Canvas canvas) {
    for (final p in g.particles) {
      final k = p.age / p.life;
      final r = math.max(0.5, p.size + p.grow * k);
      if (p.star) {
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final rr = i.isEven ? r : r * 0.45, an = i * math.pi / 5 + p.age * 4;
          final pt = p.pos + Offset(math.cos(an) * rr, math.sin(an) * rr);
          i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        canvas.drawPath(path..close(), Paint()..color = p.color.withValues(alpha: 1 - k));
      } else {
        final alpha = p.fall ? (1 - k) : (p.color == Colors.white ? 0.55 : 0.7) * (1 - k) * math.min(1.0, k * 6);
        canvas.drawCircle(p.pos, r, Paint()..color = p.color.withValues(alpha: alpha));
      }
    }
  }

  void _badge(Canvas canvas, Offset c, String icon, {double? progress, Color ring = Colors.white, bool flash = false, double bounce = 0}) {
    const r = 50.0;
    final center = c + Offset(0, -bounce);
    canvas.drawCircle(center + const Offset(0, 6), r + 5, Paint()..color = Colors.black26);
    canvas.drawCircle(center, r + 5, Paint()..color = flash ? const Color(0xFFE5484D) : ring);
    canvas.drawCircle(center, r - 3, Paint()..color = const Color(0xFFFFFBF2));
    if (progress != null) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: r - 1), -math.pi / 2, math.pi * 2 * progress, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 11..strokeCap = StrokeCap.round..color = const Color(0xFFF08A24));
    }
    a.icon(canvas, icon, Rect.fromCircle(center: center, radius: r - 12));
  }

  void _badges(Canvas canvas) {
    g.steam.forEach((i, s) {
      final it = s.item;
      if (it == null) return;
      final at = a.p(i % _cols + 0.5, i ~/ _cols + 0.5, 3.6);
      switch (it.k) {
        case K.rawMomo:
          _badge(canvas, at, 'momo', progress: (s.t / _Rules.steamTime).clamp(0.0, 1.0));
        case K.momo:
          final warn = s.t - _Rules.steamTime > _Rules.burnAfter * 0.5;
          _badge(canvas, at, 'momo',
              ring: const Color(0xFF3CCB7F), flash: warn && (g.clock * 6).floor().isEven, bounce: warn ? 0 : math.sin(g.clock * 8).abs() * 10);
          if (warn) _bang(canvas, at + const Offset(44, -40));
        case K.burnt:
          _badge(canvas, at, 'burnt', ring: const Color(0xFF2A2522));
        default:
          break;
      }
    });
    g.pots.forEach((i, p) {
      if (!p.milk && !p.tea) return;
      final at = a.p(i % _cols + 0.5, i ~/ _cols + 0.5, 3.4);
      if (p.done) {
        _badge(canvas, at, 'cupFull', ring: const Color(0xFF3CCB7F), bounce: math.sin(g.clock * 8).abs() * 10);
      } else if (p.boiling) {
        _badge(canvas, at, 'potChiya', progress: (p.t / _Rules.potTime).clamp(0.0, 1.0));
      } else {
        // what's in, what's still missing
        for (final (n, has, dx) in [('milk', p.milk, -33.0), ('tea', p.tea, 33.0)]) {
          final c = at + Offset(dx, 0);
          canvas.drawCircle(c, 31, Paint()..color = has ? const Color(0xFF3CCB7F) : Colors.white70);
          canvas.drawCircle(c, 27, Paint()..color = const Color(0xFFFFFBF2));
          canvas.saveLayer(Rect.fromCircle(center: c, radius: 31), Paint()..color = Color.fromRGBO(0, 0, 0, has ? 1 : 0.35));
          a.icon(canvas, n, Rect.fromCircle(center: c, radius: 19));
          canvas.restore();
        }
      }
    });
    g.chop.forEach((i, v) {
      final at = a.p(i % _cols + 0.5, i ~/ _cols + 0.5, 2.6);
      final r = Rect.fromCenter(center: at, width: 130, height: 24);
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(5), const Radius.circular(17)), Paint()..color = const Color(0xCC211A15));
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left, r.top, r.width * (v / _Rules.chopTime).clamp(0.0, 1.0), r.height), const Radius.circular(12)),
          Paint()..color = const Color(0xFF4CC3FF));
    });
  }

  void _bang(Canvas canvas, Offset c) {
    canvas.drawCircle(c, 24, Paint()..color = const Color(0xFFE5484D));
    final tp = TextPainter(text: const TextSpan(text: '!', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900)), textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  void _serveSign(Canvas canvas) {
    for (var i = 0; i < _cols * _rows; i++) {
      if (g.tile(i) != 'W') continue;
      final at = a.p(i % _cols + 0.5, i ~/ _cols + 0.5, 3.0) + Offset(0, math.sin(g.clock * 3) * 5);
      final tp = TextPainter(
          text: const TextSpan(text: 'SERVE', style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 2)),
          textDirection: TextDirection.ltr)
        ..layout();
      final r = Rect.fromCenter(center: at, width: tp.width + 44, height: 60);
      canvas.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 4)), const Radius.circular(30)), Paint()..color = Colors.black38);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(30)), Paint()..color = const Color(0xFF12A150));
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(30)), Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = Colors.white);
      tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _floats(Canvas canvas) {
    for (final (s, at, born) in g.floats) {
      final k = ((g.time - born) / 1.4).clamp(0.0, 1.0);
      final tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: const Color(0xFFFFD34D).withValues(alpha: 1 - k * k),
            fontSize: 80,
            fontWeight: FontWeight.w900,
            shadows: [Shadow(color: Colors.black.withValues(alpha: 0.6 * (1 - k)), blurRadius: 6, offset: const Offset(0, 3))],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, 120 + 110 * Curves.easeOut.transform(k)));
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

/// Starts decoding the kitchen art in the background (called when the Games hub opens).
void precacheBhanchha() => _Art.load().ignore();

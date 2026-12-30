import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/review_prompt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'daily.dart';

/// Akshar: a solo word puzzle. Slide across the letters in the ring to spell words; find every word on the board to
/// clear the level. 1,270 levels from easy four-letter rings to six-letter ones. Progress and points live on the
/// server (the same level counter and points as the rest of Games), so they follow the person between phones.
class AksharScreen extends StatefulWidget {
  const AksharScreen({super.key, this.dailyPuzzle});

  /// "Aaja ko Akshar": today's puzzle number (the same for everyone). Timed and ranked instead of advancing levels.
  final int? dailyPuzzle;

  @override
  State<AksharScreen> createState() => _AksharScreenState();
}

class _Level {
  _Level(this.letters, this.words);
  final String letters;
  final List<String> words;
}

class _Data {
  static List<_Level>? levels;
  static Set<String>? dictionary;

  static Future<void> load() async {
    if (levels != null) return;
    final j = jsonDecode(await rootBundle.loadString('assets/games/akshar_levels.json')) as Map;
    levels = [for (final l in j['levels'] as List) _Level(l['l'] as String, List<String>.from(l['w'] as List))];
    dictionary = (await rootBundle.loadString('assets/games/akshar_words.txt')).split('\n').map((w) => w.trim()).where((w) => w.isNotEmpty).toSet();
  }
}

const _ink = Color(0xFF1B1F3B);
const _saffron = Color(0xFFFF9F1C);
const _sky1 = Color(0xFF2E3A87);
const _sky2 = Color(0xFF7C5CC4);
const _sky3 = Color(0xFFF28C6A);

class _AksharScreenState extends State<AksharScreen> with TickerProviderStateMixin {
  bool ready = false;
  Object? error;
  int number = 1; // the level being played, 1-based
  late _Level level;
  late List<String> ring; // the letters in ring order
  final found = <String>{};
  final bonus = <String>{};
  final revealed = <String, Set<int>>{}; // hint letters shown before the word is found
  int hints = 0;
  final path = <int>[]; // indexes into ring
  Offset? finger;
  String? flash; // short message under the board
  Color flashColor = Colors.white;
  String? lastFound;
  bool saving = false;
  late final AnimationController shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    shake.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      await _Data.load();
      if (!mounted) return;
      final api = apiOf(context);
      if (widget.dailyPuzzle != null) {
        _open(widget.dailyPuzzle!);
        _startedAt = DateTime.now();
      } else {
        final me = Points.me ?? await Points.load(api);
        _open(((me['trekLevel'] as num?) ?? 1).toInt());
      }
      setState(() => ready = true);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  DateTime? _startedAt;
  bool get _daily => widget.dailyPuzzle != null;

  /// Today's puzzle solved: send the result, then show the rank, streak and a share button.
  Future<void> _dailyDone() async {
    final seconds = DateTime.now().difference(_startedAt ?? DateTime.now()).inSeconds;
    setState(() => saving = true);
    Map? r;
    final api = apiOf(context);
    try {
      r = await api.post('/api/daily/AKSHAR', {'hints': hints, 'seconds': seconds}) as Map;
      ReviewPrompt.happyMoment();
      Points.load(api).catchError((_) => <String, dynamic>{});
    } catch (e) {
      if (mounted) showErr(context, e);
    }
    if (!mounted) return;
    setState(() => saving = false);
    if (r != null) await showDailyResult(context, 'AKSHAR', r);
    if (mounted) Navigator.of(context).maybePop();
  }

  int get _serverLevel => ((Points.me?['trekLevel'] as num?) ?? 1).toInt();

  void _open(int n) {
    final all = _Data.levels!;
    number = math.max(1, n);
    level = all[(number - 1) % all.length];
    ring = level.letters.split('');
    found.clear();
    bonus.clear();
    revealed.clear();
    hints = 0;
    path.clear();
    flash = null;
    lastFound = null;
  }

  String get _word => path.map((i) => ring[i]).join();

  void _shuffle() {
    HapticFeedback.selectionClick();
    setState(() => ring.shuffle());
  }

  void _hint() {
    final left = level.words.where((w) => !found.contains(w)).toList();
    if (left.isEmpty) return;
    left.sort((a, b) => a.length.compareTo(b.length));
    final w = left.first;
    final shown = revealed.putIfAbsent(w, () => <int>{});
    final next = List.generate(w.length, (i) => i).firstWhere((i) => !shown.contains(i), orElse: () => -1);
    if (next < 0) return;
    HapticFeedback.lightImpact();
    setState(() {
      shown.add(next);
      hints++;
      if (shown.length == w.length) _accept(w, fromHint: true);
    });
  }

  int get _stars => hints == 0
      ? 3
      : hints <= 2
      ? 2
      : 1;

  void _submit() {
    final w = _word;
    path.clear();
    finger = null;
    if (w.length < 3) {
      setState(() {});
      return;
    }
    if (level.words.contains(w)) {
      if (found.contains(w)) {
        _say('Already found', Colors.white70);
      } else {
        HapticFeedback.mediumImpact();
        _accept(w);
      }
    } else if (_Data.dictionary!.contains(w)) {
      if (bonus.add(w)) {
        HapticFeedback.selectionClick();
        _say('Bonus word: ${w.toUpperCase()}', const Color(0xFFFFD66B));
      } else {
        _say('Already found', Colors.white70);
      }
    } else {
      HapticFeedback.heavyImpact();
      shake.forward(from: 0);
      _say('Not a word here', const Color(0xFFFFB4A8));
    }
    setState(() {});
  }

  void _say(String s, Color c) {
    flash = s;
    flashColor = c;
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted && flash == s) setState(() => flash = null);
    });
  }

  void _accept(String w, {bool fromHint = false}) {
    found.add(w);
    lastFound = w;
    if (!fromHint) _say(['Nice!', 'Great!', 'Shandar!', 'Ramro!', 'Wah!'][found.length % 5], Colors.white);
    if (found.length == level.words.length) {
      Future.delayed(const Duration(milliseconds: 650), _cleared);
    }
  }

  Future<void> _cleared() async {
    if (!mounted || saving) return;
    if (_daily) return _dailyDone();
    setState(() => saving = true);
    var pts = 0;
    final api = apiOf(context);
    try {
      final r = Map<String, dynamic>.from(await api.post('/api/games/me/level', {'level': number, 'stars': _stars}));
      pts = (r['points'] as num?)?.toInt() ?? 0;
      if (r['me'] != null) Points.set(r['me'] as Map);
      if (number % 5 == 0) ReviewPrompt.happyMoment();
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        showErr(context, e);
        // Let them try saving again.
        final again = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Couldn\'t save this level'),
            content: const Text('Check your connection, then try again so your progress and points are kept.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Later')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Try again')),
            ],
          ),
        );
        if (again == true) _cleared();
      }
      return;
    }
    if (!mounted) return;
    setState(() => saving = false);
    final next = math.max(number + 1, _serverLevel);
    await showResult(
      context,
      won: true,
      title: 'Level $number cleared!',
      subtitle: '${'★' * _stars}${'☆' * (3 - _stars)}${bonus.isEmpty ? '' : '   ·   ${bonus.length} bonus ${bonus.length == 1 ? 'word' : 'words'}'}',
      points: pts,
      again: 'Next level',
      onAgain: () {},
    );
    if (!mounted) return;
    setState(() => _open(next));
  }

  // ---------------------------------------------------------------- the letter ring

  List<Offset> _positions(double size) {
    final n = ring.length;
    final r =
        size *
        (n <= 4
            ? 0.30
            : n == 5
            ? 0.32
            : 0.34);
    final c = Offset(size / 2, size / 2);
    return [for (var i = 0; i < n; i++) c + Offset(math.cos(-math.pi / 2 + 2 * math.pi * i / n), math.sin(-math.pi / 2 + 2 * math.pi * i / n)) * r];
  }

  void _touch(Offset p, double size) {
    final pos = _positions(size);
    final hit = size * 0.11;
    for (var i = 0; i < pos.length; i++) {
      if ((pos[i] - p).distance > hit) continue;
      if (path.isEmpty || (!path.contains(i))) {
        path.add(i);
        HapticFeedback.selectionClick();
      } else if (path.length >= 2 && path[path.length - 2] == i) {
        path.removeLast(); // slide back to undo the last letter
      }
      break;
    }
    finger = p;
    setState(() {});
  }

  Widget _ring(double size) {
    final pos = _positions(size);
    final tile = size * 0.19;
    return GestureDetector(
      onPanStart: (d) {
        path.clear();
        _touch(d.localPosition, size);
      },
      onPanUpdate: (d) => _touch(d.localPosition, size),
      onPanEnd: (_) => _submit(),
      onPanCancel: _submit,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.12),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 1.5),
                ),
              ),
            ),
            Positioned.fill(child: CustomPaint(painter: _PathPainter([for (final i in path) pos[i]], path.isEmpty ? null : finger))),
            for (var i = 0; i < ring.length; i++)
              Positioned(
                left: pos[i].dx - tile / 2,
                top: pos[i].dy - tile / 2,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: tile,
                  height: tile,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: path.contains(i) ? _saffron : Colors.white,
                    boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
                  ),
                  child: Text(
                    ring[i].toUpperCase(),
                    style: T.base.copyWith(fontSize: tile * 0.48, fontWeight: FontWeight.w900, color: path.contains(i) ? Colors.white : _ink),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- the board

  Widget _board(double width) {
    final longest = level.words.map((w) => w.length).reduce(math.max);
    final cols = level.words.length > 6 ? 2 : 1;
    final colWidth = (width - (cols - 1) * 16) / cols;
    final box = math.min(36.0, (colWidth - (longest - 1) * 4) / longest);
    Widget row(String w) {
      final got = found.contains(w);
      final shown = revealed[w] ?? const <int>{};
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < w.length; i++)
              AnimatedContainer(
                duration: Duration(milliseconds: 180 + i * 50),
                margin: EdgeInsets.only(right: i == w.length - 1 ? 0 : 4),
                width: box,
                height: box,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: got ? (w == lastFound ? _saffron : const Color(0xFF3FB68B)) : Colors.white.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(box * 0.22),
                ),
                child: got || shown.contains(i)
                    ? Text(
                        w[i].toUpperCase(),
                        style: T.base.copyWith(fontSize: box * 0.55, fontWeight: FontWeight.w900, color: got ? Colors.white : const Color(0xFF8A93A6)),
                      )
                    : null,
              ),
          ],
        ),
      );
    }

    final words = level.words;
    if (cols == 1) return Column(children: [for (final w in words) row(w)]);
    final half = (words.length / 2).ceil();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Column(children: [for (final w in words.take(half)) row(w)]),
        const SizedBox(width: 16),
        Column(children: [for (final w in words.skip(half)) row(w)]),
      ],
    );
  }

  Widget _roundButton(IconData icon, String label, VoidCallback onTap, {String? badge}) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Material(
        color: Colors.white.withValues(alpha: 0.16),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 50,
            child: Badge(
              isLabelVisible: badge != null,
              label: Text(badge ?? ''),
              backgroundColor: _saffron,
              child: Icon(icon, color: Colors.white),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(label, style: T.cap.copyWith(color: Colors.white70, fontSize: 11.5)),
    ],
  );

  void _howTo() => showModalBottomSheet(
    context: context,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (c) => Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How to play Akshar', style: T.t2),
          const SizedBox(height: 10),
          Text(
            '• Slide your finger across the letters in the ring to spell a word, then lift.\n'
            '• Find every word on the board to clear the level.\n'
            '• Real words that aren\'t on the board count as bonus words.\n'
            '• Stuck? Tap the bulb for a letter. Clearing without hints earns 3 stars and more points.\n'
            '• Each new level earns points (up to 30 levels a day).',
            style: T.body.copyWith(height: 1.5),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _sky1,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Text(_daily ? 'Aaja ko Akshar' : ready ? 'Akshar · Level $number' : 'Akshar', style: T.t2.copyWith(color: Colors.white)),
        actions: [
          IconButton(tooltip: 'How to play', onPressed: _howTo, icon: const Icon(Icons.help_outline_rounded)),
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: PointsChip(dark: true)),
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [_sky1, _sky2, _sky3], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: Stack(
          children: [
            // The mountains: a quiet silhouette behind everything.
            const Positioned.fill(child: CustomPaint(painter: _Hills())),
            SafeArea(
              child: !ready
                  ? Center(
                      child: error != null
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: ErrorPanel(error: error!, onRetry: _start),
                            )
                          : const CircularProgressIndicator(color: Colors.white),
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final ringSize = math.min(box.maxWidth - 150, box.maxHeight * 0.40);
                        return Column(
                          children: [
                            const SizedBox(height: 8),
                            Expanded(
                              child: Stack(
                                children: [
                                  Center(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.symmetric(horizontal: 16),
                                      child: AnimatedBuilder(
                                        animation: shake,
                                        builder: (_, child) =>
                                            Transform.translate(offset: Offset(math.sin(shake.value * math.pi * 6) * 8 * (1 - shake.value), 0), child: child),
                                        child: _board(box.maxWidth - 32),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: 44,
                              child: Center(
                                child: path.isNotEmpty
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                                        decoration: BoxDecoration(color: _saffron, borderRadius: BorderRadius.circular(14)),
                                        child: Text(
                                          _word.toUpperCase(),
                                          style: T.base.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: 3),
                                        ),
                                      )
                                    : flash != null
                                    ? Text(
                                        flash!,
                                        style: T.base.copyWith(color: flashColor, fontWeight: FontWeight.w800, fontSize: 17),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                _roundButton(Icons.shuffle_rounded, 'Shuffle', _shuffle),
                                _ring(ringSize),
                                _roundButton(Icons.lightbulb_rounded, 'Hint', _hint),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.points, this.finger);
  final List<Offset> points;
  final Offset? finger;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final p = Paint()
      ..color = _saffron
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final o in points.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    if (finger != null) path.lineTo(finger!.dx, finger!.dy);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_PathPainter old) => true;
}

/// Soft layered hills, drawn, so the game has its own look without image files.
class _Hills extends CustomPainter {
  const _Hills();

  @override
  void paint(Canvas canvas, Size size) {
    void layer(double base, double amp, double phase, Color c) {
      final path = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 6) {
        final y =
            size.height * base - amp * (0.6 * math.sin(x / size.width * math.pi * 2.2 + phase) + 0.4 * math.sin(x / size.width * math.pi * 5.3 + phase * 2));
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = c);
    }

    layer(0.50, 38, 0.4, Colors.white.withValues(alpha: 0.06));
    layer(0.60, 26, 2.1, Colors.white.withValues(alpha: 0.08));
  }

  @override
  bool shouldRepaint(_Hills old) => false;
}

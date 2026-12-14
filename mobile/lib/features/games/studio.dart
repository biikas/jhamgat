import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/frames.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'skins.dart';

/// Avatar studio: spend points on frames and name styles (seen everywhere), boards and card backs (seen in games).
/// Try anything on first. The Champion frame can't be bought: it comes from topping a group for a week.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  String tab = 'FRAME';
  String? trying;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Skins.load().then((_) => mounted ? setState(() {}) : null);
    if (Points.me == null) Points.load(apiOf(context)).then((_) => mounted ? setState(() {}) : null);
  }

  List get items => ((Points.me?['items'] as List?) ?? []).where((i) => i['kind'] == tab).toList();

  bool _inUse(Map i) => switch (tab) {
        'BOARD' => Skins.board == i['id'],
        'CARDS' => Skins.cards == i['id'],
        _ => i['equipped'] == true,
      };

  Map? get current {
    final list = items;
    if (list.isEmpty) return null;
    return list.firstWhere((i) => i['id'] == trying, orElse: () => list.firstWhere((x) => _inUse(x as Map), orElse: () => list.first));
  }

  Future<void> _post(String path, String id) async {
    setState(() => busy = true);
    try {
      final r = await apiOf(context).post('/api/games/me/$path', {'id': id});
      Points.set(r);
      if (mounted) await sessionOf(context).refreshMe();
    } catch (e) {
      if (mounted) toast(context, e.toString());
      rethrow;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _use(Map i) async {
    if (tab == 'BOARD') {
      await Skins.setBoard(i['id']);
    } else if (tab == 'CARDS') {
      await Skins.setCards(i['id']);
    } else {
      await _post('equip', i['id']);
    }
    setState(() {});
  }

  Future<void> _unlock(Map i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Unlock ${i['name']}?'),
        content: Text('This uses ${fmtPts(i['price'] as num)} of your ${fmtPts(Points.balance)} points. Your leaderboard rank stays the same.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unlock')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _post('unlock', i['id']);
    } catch (_) {
      return;
    }
    if (tab == 'BOARD' || tab == 'CARDS') await _use(i);
    if (!mounted) return;
    final rc = rarityColor(i['rarity'] as String?);
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black87,
      transitionDuration: const Duration(milliseconds: 450),
      transitionBuilder: (c, a, _, child) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
      pageBuilder: (c, _, _) => Center(
        child: Material(
          color: Colors.transparent,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('UNLOCKED!', style: T.t1.copyWith(color: const Color(0xFFFFC24B), fontSize: 30, letterSpacing: 4, fontWeight: FontWeight.w900)),
            SizedBox(
              width: 300,
              height: 240,
              child: Stack(alignment: Alignment.center, children: [
                Positioned.fill(child: _Rays(color: rc)),
                Positioned.fill(child: _Sparkles(color: rc, strong: true)),
                _Float(child: _big(i, 130)),
              ]),
            ),
            _RarityTag(text: (i['rarity'] as String?) ?? 'Free', color: rc),
            const SizedBox(height: 6),
            Text('${i['name']}', style: T.t1.copyWith(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(tab == 'FRAME' || tab == 'NAME' ? 'Everyone sees it in chats, games and on the leaderboard.' : 'It\'s now on in your games.',
                textAlign: TextAlign.center, style: T.cap.copyWith(color: Colors.white70)),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFB020), foregroundColor: _bg, padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 14)),
              onPressed: () => Navigator.pop(c),
              child: const Text('AWESOME', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _big(Map i, double size) {
    final me = meAsUser(context);
    return switch (tab) {
      'FRAME' => Avatar.of({...me, 'frame': i['id'] == 'frame-none' ? null : i['id']}, size: size),
      'NAME' => styledName(i['id'], Text(me['name'], style: T.t1.copyWith(fontSize: size * 0.26, color: tab == 'NAME' && size < 100 ? C.text : C.text))),
      'BOARD' => BoardPreview(id: i['id'], size: size * 0.9),
      _ => CardBack(id: i['id'], width: size * 0.62, height: size * 0.86),
    };
  }

  // ---- premium look ----

  static const _bg = Color(0xFF0B0D17);
  static Color rarityColor(String? r) => switch (r) {
        'Legendary' => const Color(0xFFFFB020),
        'Epic' => const Color(0xFFB65CFF),
        'Rare' => const Color(0xFF3EA6FF),
        'Trek' => const Color(0xFF2BD99F),
        _ => const Color(0xFF9AA3B5),
      };

  @override
  Widget build(BuildContext context) {
    final cur = current;
    final me = meAsUser(context);
    final rc = rarityColor(cur?['rarity'] as String?);
    return Scaffold(
      backgroundColor: _bg,
      body: ValueListenableBuilder(
        valueListenable: Points.changes,
        builder: (context, _, _) => Column(children: [
          // Stage: the item under a spotlight, rays turning behind it.
          Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(center: const Alignment(0, 0.1), radius: 1.1, colors: [Color.lerp(rc, _bg, 0.55)!, _bg]),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 16, 16),
                child: Column(children: [
                  Row(children: [
                    const BackButton(color: Colors.white),
                    Expanded(
                      child: Text('AVATAR STUDIO', style: T.t2.copyWith(color: Colors.white, fontSize: 17, letterSpacing: 2.2, fontWeight: FontWeight.w900)),
                    ),
                    const PointsChip(dark: true),
                  ]),
                  if (cur != null) ...[
                    SizedBox(
                      height: 190,
                      child: Stack(alignment: Alignment.center, children: [
                        Positioned.fill(child: _Rays(color: rc)),
                        Positioned.fill(child: _Sparkles(color: rc, strong: cur['rarity'] == 'Legendary' || cur['rarity'] == 'Epic')),
                        // Pedestal glow
                        Positioned(
                          bottom: 8,
                          child: Container(
                            width: 150,
                            height: 24,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(100),
                              gradient: RadialGradient(colors: [rc.withValues(alpha: 0.55), rc.withValues(alpha: 0)]),
                            ),
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 380),
                          switchInCurve: Curves.easeOutBack,
                          transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                          child: KeyedSubtree(
                            key: ValueKey('$tab${cur['id']}'),
                            child: _Float(
                              child: tab == 'NAME'
                                  ? Column(mainAxisSize: MainAxisSize.min, children: [
                                      Avatar.of({...me, 'frame': Points.me?['frame']}, size: 64),
                                      const SizedBox(height: 10),
                                      styledName(cur['id'], Text(me['name'], style: T.t1.copyWith(color: Colors.white, fontSize: 26))),
                                    ])
                                  : _big(cur, 120),
                            ),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 6),
                    _RarityTag(text: (cur['rarity'] as String?) ?? 'Free', color: rc),
                    const SizedBox(height: 6),
                    Text(cur['name'], style: T.t1.copyWith(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 14),
                    _action(cur),
                  ],
                ]),
              ),
            ),
          ),
          // Tabs
          SizedBox(
            height: 54,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 8, 12, 6), children: [
              for (final (k, l, ic) in [
                ('FRAME', 'Frames', Icons.account_circle_rounded),
                ('NAME', 'Name styles', Icons.text_fields_rounded),
                ('BOARD', 'Boards', Icons.grid_on_rounded),
                ('CARDS', 'Card backs', Icons.style_rounded),
              ])
                GestureDetector(
                  onTap: () => setState(() {
                    tab = k;
                    trying = null;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: tab == k ? const LinearGradient(colors: [Color(0xFFFFC24B), Color(0xFFFF8A00)]) : null,
                      color: tab == k ? null : Colors.white.withValues(alpha: 0.07),
                      border: Border.all(color: tab == k ? Colors.transparent : Colors.white12),
                    ),
                    child: Row(children: [
                      Icon(ic, size: 16, color: tab == k ? _bg : Colors.white70),
                      const SizedBox(width: 6),
                      Text(l, style: T.cap.copyWith(fontWeight: FontWeight.w900, color: tab == k ? _bg : Colors.white70, fontSize: 12.5)),
                    ]),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: Points.me == null
                ? const Center(child: CircularProgressIndicator())
                : GridView.count(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 24),
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.74,
                    children: [for (final i in items) _tile(i, cur)],
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _action(Map i) {
    final owned = i['owned'] == true;
    final price = (i['price'] as num).toInt();
    Widget pill(String text, VoidCallback? on, {IconData? icon}) => SizedBox(
          width: double.infinity,
          height: 50,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: on == null ? null : const LinearGradient(colors: [Color(0xFFFFD25E), Color(0xFFFF8A00)]),
              color: on == null ? Colors.white.withValues(alpha: 0.1) : null,
              boxShadow: on == null ? null : [BoxShadow(color: const Color(0xFFFF9F1A).withValues(alpha: 0.45), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: TextButton(
              style: TextButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              onPressed: busy ? null : on,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[Icon(icon, size: 18, color: on == null ? Colors.white70 : _bg), const SizedBox(width: 6)],
                Text(text.toUpperCase(),
                    style: T.body.copyWith(fontWeight: FontWeight.w900, letterSpacing: 1.1, fontSize: 14, color: on == null ? Colors.white70 : _bg)),
              ]),
            ),
          ),
        );
    if (owned && _inUse(i)) return pill('Equipped', null, icon: Icons.check_circle_rounded);
    if (owned) return pill('Equip', () => _use(i), icon: Icons.bolt_rounded);
    if (i['lock'] != null) return pill('${i['lock']}', null, icon: Icons.lock_rounded);
    if (Points.balance >= price) return pill('Unlock · ${fmtPts(price)}', () => _unlock(i), icon: Icons.diamond_rounded);
    return pill('${fmtPts(price - Points.balance)} more points', null, icon: Icons.lock_clock_rounded);
  }

  Widget _tile(Map i, Map? cur) {
    final owned = i['owned'] == true;
    final sel = cur?['id'] == i['id'];
    final me = meAsUser(context);
    final preview = switch (tab) {
      'FRAME' => Avatar.of({...me, 'frame': i['id'] == 'frame-none' ? null : i['id']}, size: 56),
      'NAME' => styledName(i['id'], Text((me['name'] as String).split(' ').first, style: T.t2.copyWith(fontSize: 18, color: Colors.white))),
      'BOARD' => BoardPreview(id: i['id'], size: 50),
      _ => CardBack(id: i['id'], width: 40, height: 56),
    };
    final rarity = i['rarity'] as String?;
    final rc = rarityColor(rarity);
    final shiny = rarity == 'Legendary' || rarity == 'Epic';
    return GestureDetector(
      onTap: () => setState(() => trying = i['id']),
      child: AnimatedScale(
        scale: sel ? 1.04 : 1,
        duration: const Duration(milliseconds: 160),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(colors: [Color.lerp(rc, _bg, 0.62)!, const Color(0xFF151827)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
            border: Border.all(color: sel ? rc : rc.withValues(alpha: 0.3), width: sel ? 2 : 1),
            boxShadow: sel ? [BoxShadow(color: rc.withValues(alpha: 0.5), blurRadius: 16)] : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Stack(children: [
              if (shiny) Positioned.fill(child: _Shimmer(color: rc)),
              Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 7, 8, 0),
                  child: Row(children: [
                    Expanded(
                      child: Text((rarity ?? 'Free').toUpperCase(),
                          style: T.lab.copyWith(fontSize: 8.5, color: rc, letterSpacing: 0.9, fontWeight: FontWeight.w900)),
                    ),
                    if (owned) Icon(_inUse(i) ? Icons.check_circle_rounded : Icons.inventory_2_rounded, size: 13, color: _inUse(i) ? const Color(0xFF2BD99F) : Colors.white54),
                    if (!owned && i['lock'] != null) const Icon(Icons.lock_rounded, size: 13, color: Colors.white38),
                  ]),
                ),
                Expanded(child: Center(child: preview)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(i['name'], maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: T.cap.copyWith(fontWeight: FontWeight.w800, color: Colors.white, fontSize: 12)),
                ),
                const SizedBox(height: 5),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  color: owned ? Colors.white.withValues(alpha: 0.06) : rc.withValues(alpha: 0.22),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (!owned && i['lock'] == null) ...[const Icon(Icons.diamond_rounded, size: 11, color: Color(0xFFFFC24B)), const SizedBox(width: 3)],
                    Text(
                      owned ? (_inUse(i) ? 'EQUIPPED' : 'OWNED') : i['lock'] != null ? 'LOCKED' : fmtPts(i['price'] as num),
                      style: T.cap.copyWith(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.6, color: owned ? Colors.white60 : Colors.white),
                    ),
                  ]),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RarityTag extends StatelessWidget {
  const _RarityTag({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          gradient: LinearGradient(colors: [color.withValues(alpha: 0), color.withValues(alpha: 0.45), color.withValues(alpha: 0)]),
        ),
        child: Text(text.toUpperCase(), style: T.lab.copyWith(color: color, fontSize: 11, letterSpacing: 3, fontWeight: FontWeight.w900)),
      );
}

/// Slowly turning light rays behind the item.
class _Rays extends StatefulWidget {
  const _Rays({required this.color});
  final Color color;

  @override
  State<_Rays> createState() => _RaysState();
}

class _RaysState extends State<_Rays> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: c, builder: (_, _) => CustomPaint(painter: _RaysPainter(widget.color, c.value)));
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.color, this.t);
  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    final r = size.longestSide * 0.75;
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(t * 2 * math.pi);
    const n = 14;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(math.cos(a - 0.09) * r, math.sin(a - 0.09) * r)
        ..lineTo(math.cos(a + 0.09) * r, math.sin(a + 0.09) * r)
        ..close();
      canvas.drawPath(
          path,
          Paint()
            ..shader = RadialGradient(colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset.zero, radius: r)));
    }
    canvas.restore();
    canvas.drawCircle(o, 70, Paint()..shader = RadialGradient(colors: [color.withValues(alpha: 0.4), color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: 70)));
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.t != t || old.color != color;
}

/// Rising sparkles; more of them for Epic and Legendary.
class _Sparkles extends StatefulWidget {
  const _Sparkles({required this.color, this.strong = false});
  final Color color;
  final bool strong;

  @override
  State<_Sparkles> createState() => _SparklesState();
}

class _SparklesState extends State<_Sparkles> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  final seeds = List.generate(26, (i) => (math.Random(i * 7 + 3).nextDouble(), math.Random(i * 13 + 1).nextDouble(), math.Random(i * 5 + 9).nextDouble()));

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: c, builder: (_, _) => CustomPaint(painter: _SparklePainter(widget.color, c.value, seeds.take(widget.strong ? 26 : 12).toList())));
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color, this.t, this.seeds);
  final Color color;
  final double t;
  final List<(double, double, double)> seeds;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, phase, sz) in seeds) {
      final p = (t + phase) % 1.0;
      final dx = size.width * (0.18 + x * 0.64) + math.sin((p + x) * 6) * 8;
      final dy = size.height * (1 - p);
      final alpha = math.sin(p * math.pi);
      final r = 1.2 + sz * 2.4;
      final paint = Paint()..color = Color.lerp(color, Colors.white, 0.5)!.withValues(alpha: alpha * 0.9);
      canvas.drawCircle(Offset(dx, dy), r, paint);
      canvas.drawCircle(Offset(dx, dy), r * 3, Paint()..color = color.withValues(alpha: alpha * 0.15));
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => true;
}

/// The item gently floats.
class _Float extends StatefulWidget {
  const _Float({required this.child});
  final Widget child;

  @override
  State<_Float> createState() => _FloatState();
}

class _FloatState extends State<_Float> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat(reverse: true);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        child: widget.child,
        builder: (_, child) => Transform.translate(offset: Offset(0, -6 * Curves.easeInOut.transform(c.value)), child: child),
      );
}

/// A light sweep across Epic and Legendary tiles.
class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.color});
  final Color color;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: c,
          builder: (_, _) {
            final x = -1.6 + c.value * 4.2;
            return DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(x - 0.5, -1),
                  end: Alignment(x + 0.5, 1),
                  colors: [Colors.transparent, Colors.white.withValues(alpha: 0.16), Colors.transparent],
                  stops: const [0.35, 0.5, 0.65],
                ),
              ),
            );
          },
        ),
      );
}

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'session.dart';
import 'theme.dart';

/// Extras everyone gets: animated avatars, chat effects and friend nudges (once "Premium", now free for all).
/// Also the shaders that draw the avatar effects and chat effects.
class Extras {
  /// The server's /api/premium answer (effects and nudges left today, nudge templates), loaded when needed.
  static final status = ValueNotifier<Map?>(null);

  static Future<Map?> load(BuildContext context) async {
    try {
      final s = Map<String, dynamic>.from(await context.read<Session>().api.get('/api/premium') as Map);
      status.value = s;
      return s;
    } catch (_) {
      return status.value;
    }
  }

  // ---------------------------------------------------------------- shaders

  static ui.FragmentProgram? _aura, _effect;
  static Future<void>? _loading;

  static Future<void> warmUp() => _loading ??= () async {
        try {
          _aura = await ui.FragmentProgram.fromAsset('shaders/aura.frag');
          _effect = await ui.FragmentProgram.fromAsset('shaders/chat_effect.frag');
        } catch (e) {
          debugPrint('Extras shaders failed: $e');
        }
      }();

  static const auras = ['fire', 'thunder', 'frost', 'cosmic', 'lava', 'aurora', 'smoke', 'sakura', 'gold'];
  static const auraNames = {
    'fire': 'Agni',
    'thunder': 'Bijuli',
    'frost': 'Hiun',
    'cosmic': 'Taara',
    'lava': 'Jwala',
    'aurora': 'Jhilimili',
    'smoke': 'Dhuwan',
    'sakura': 'Phool',
    'gold': 'Sunaulo',
  };
  static const auraBlurb = {
    'fire': 'Candle-soft flames',
    'thunder': 'Crackling lightning',
    'frost': 'Ice and cold mist',
    'cosmic': 'Orbiting starlight',
    'lava': 'Molten glowing rim',
    'aurora': 'Northern lights',
    'smoke': 'Drifting incense smoke',
    'sakura': 'Falling petals',
    'gold': 'Golden dust and light',
  };

  static const effects = ['thunder', 'rain', 'lava', 'fire', 'snow', 'fireworks'];
  static const effectNames = {'thunder': 'Thunder', 'rain': 'Rain', 'lava': 'Lava', 'fire': 'Fire', 'snow': 'Snow', 'fireworks': 'Fireworks'};
  static const effectEmoji = {'thunder': '⚡', 'rain': '🌧️', 'lava': '🌋', 'fire': '🔥', 'snow': '❄️', 'fireworks': '🎆'};

  /// Warm gold for effect accents.
  static const gold = Color(0xFFF2C14E);
}

// ---------------------------------------------------------------- animated avatars

/// Draws an animated avatar effect around [child] (a round avatar of [size]): a glow behind it and a thin edge over it.
/// The effect spills outside the avatar's box, like flames rising off it, without changing the layout.
class AuraAvatar extends StatefulWidget {
  const AuraAvatar({super.key, required this.aura, required this.size, required this.child});
  final String aura;
  final double size;
  final Widget child;

  @override
  State<AuraAvatar> createState() => _AuraAvatarState();
}

class _AuraAvatarState extends State<AuraAvatar> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6);
  final _t = ValueNotifier(0.0);

  @override
  void initState() {
    super.initState();
    Extras.warmUp().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.of(context).disableAnimations;
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prog = Extras._aura;
    final kind = Extras.auras.indexOf(widget.aura).clamp(0, Extras.auras.length - 1).toDouble();
    final s = widget.size;
    if (prog == null) return widget.child;
    final pad = s * 0.48; // room for flames above and around
    Widget layer(double front) => Positioned(
          left: -pad,
          top: -pad,
          width: s + 2 * pad,
          height: s + 2 * pad,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _AuraPainter(prog, _t, kind, s / 2, front)),
            ),
          ),
        );
    return SizedBox(
      width: s,
      height: s,
      child: Stack(clipBehavior: Clip.none, children: [layer(0), Positioned.fill(child: widget.child), layer(1)]),
    );
  }
}

class _AuraPainter extends CustomPainter {
  _AuraPainter(this.prog, this.t, this.kind, this.r, this.front) : super(repaint: t);
  final ui.FragmentProgram prog;
  final ValueNotifier<double> t;
  final double kind, r, front;

  @override
  void paint(Canvas canvas, Size size) {
    final sh = prog.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, t.value + kind * 7.3)
      ..setFloat(3, r)
      ..setFloat(4, kind)
      ..setFloat(5, front);
    canvas.drawRect(Offset.zero & size, Paint()..shader = sh);
    sh.dispose();
  }

  @override
  bool shouldRepaint(_AuraPainter o) => o.kind != kind || o.r != r || o.front != front || o.prog != prog;
}

// ---------------------------------------------------------------- chat effects

/// Plays a chat effect over everything in [child] when [play] is called. Used by the chat screen.
class EffectStage extends StatefulWidget {
  const EffectStage({super.key, required this.child});
  final Widget child;

  static EffectStageState? of(BuildContext context) => context.findAncestorStateOfType<EffectStageState>();

  @override
  State<EffectStage> createState() => EffectStageState();
}

class EffectStageState extends State<EffectStage> with SingleTickerProviderStateMixin {
  static const length = 5.0; // seconds
  late final Ticker _ticker = createTicker(_tick);
  final _t = ValueNotifier(0.0);
  String? _effect;
  Duration? _start;

  void play(String effect) {
    if (!Extras.effects.contains(effect)) return;
    Extras.warmUp().then((_) {
      if (!mounted || Extras._effect == null) return;
      if (MediaQuery.of(context).disableAnimations) return;
      setState(() => _effect = effect);
      _start = null;
      if (!_ticker.isActive) _ticker.start();
      if (effect == 'thunder') {
        HapticFeedback.heavyImpact();
        Future.delayed(const Duration(milliseconds: 900), HapticFeedback.heavyImpact);
      } else {
        HapticFeedback.mediumImpact();
      }
    });
  }

  void _tick(Duration d) {
    _start ??= d;
    final s = (d - _start!).inMicroseconds / 1e6;
    if (s > length) {
      _ticker.stop();
      setState(() => _effect = null);
      return;
    }
    _t.value = s;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        if (_effect != null && Extras._effect != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _EffectPainter(Extras._effect!, _t, Extras.effects.indexOf(_effect!).toDouble())),
              ),
            ),
          ),
      ]);
}

class _EffectPainter extends CustomPainter {
  _EffectPainter(this.prog, this.t, this.kind) : super(repaint: t);
  final ui.FragmentProgram prog;
  final ValueNotifier<double> t;
  final double kind;

  @override
  void paint(Canvas canvas, Size size) {
    final s = t.value;
    const len = EffectStageState.length;
    final fade = (s < 0.5 ? s / 0.5 : s > len - 1.0 ? (len - s) / 1.0 : 1.0).clamp(0.0, 1.0);
    final sh = prog.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, s)
      ..setFloat(3, Curves.easeInOut.transform(fade))
      ..setFloat(4, kind);
    canvas.drawRect(Offset.zero & size, Paint()..shader = sh);
    sh.dispose();
  }

  @override
  bool shouldRepaint(_EffectPainter o) => o.kind != kind;
}

// ---------------------------------------------------------------- nudges

/// Send a friend a styled nudge ("Momo tonight? 🥟"), a few a day.
Future<void> showNudgeSheet(BuildContext context, int userId, String name) async {
  final st = await Extras.load(context);
  if (!context.mounted) return;
  final nudges = ((st?['nudges'] as List?) ?? const []).cast<Map>();
  final left = (st?['nudgesLeft'] as num?)?.toInt() ?? 0;
  final first = name.split(' ').first;
  final key = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Nudge $first', style: T.t2),
            const Spacer(),
            Text('$left left today', style: T.cap),
          ]),
          const SizedBox(height: 4),
          Text('They get it as a card in your chat, with a notification.', style: T.cap),
          const SizedBox(height: 12),
          for (final n in nudges)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: C.neutralBg,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: left <= 0 ? null : () => Navigator.pop(c, '${n['key']}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(children: [
                      Expanded(child: Text('${n['text']}', style: T.body.copyWith(fontWeight: FontWeight.w600))),
                      const SizedBox(width: 10),
                      Icon(Icons.send_rounded, size: 18, color: left <= 0 ? C.text2 : const Color(0xFFE0A526)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
    ),
  );
  if (key == null || !context.mounted) return;
  try {
    HapticFeedback.mediumImpact();
    await context.read<Session>().api.post('/api/premium/nudge', {'userId': userId, 'template': key});
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Nudge sent to $first 👋')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}

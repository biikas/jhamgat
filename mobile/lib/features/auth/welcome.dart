import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../splash.dart';

/// A01 · Welcome. Shows what Jhamgat is for before asking for anything: a short story that plays once
/// (a group picks a place, the bill is split, everyone pays), then one decision: "Get started".
/// People who arrived with an invite have a single secondary link. Reduced motion shows the finished story.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin {
  /// The story: about seven seconds, once.
  late final AnimationController story = AnimationController(vsync: this, duration: const Duration(milliseconds: 7200));

  /// The background shapes drift slowly for as long as the screen is open.
  late final AnimationController drift = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      story.value = 1;
      drift.stop();
    } else if (story.status == AnimationStatus.dismissed) {
      Future.delayed(const Duration(milliseconds: 350), () {
        if (mounted) story.forward();
      });
    }
  }

  @override
  void dispose() {
    story.dispose();
    drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      backgroundColor: C.bg,
      body: Stack(children: [
        Positioned.fill(child: _Drift(drift)),
        SafeArea(
          child: Column(children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 8),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight - 18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (session.signedOutReason != null) ...[
                        Note(tone: Tone.wait, icon: Icons.lock_clock, text: session.signedOutReason),
                        const Gap(16),
                      ],
                      const _Brand(),
                      const Gap(22),
                      Semantics(
                        header: true,
                        child: Text.rich(
                          TextSpan(children: [
                            const TextSpan(text: 'Good plans.\n'),
                            TextSpan(text: 'Better company.', style: TextStyle(color: C.accent)),
                          ]),
                          style: T.hero.copyWith(fontSize: 40),
                        ),
                      ),
                      const Gap(10),
                      Text('Pick a place, agree a time, split the bill once and see who has paid.',
                          style: T.body.copyWith(color: C.text2, fontSize: 16)),
                      const Gap(22),
                      _Story(story),
                    ]),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _GetStarted(onTap: () => context.push('/login/phone')),
                const Gap(2),
                Btn('I have an invite link or code', kind: BtnKind.text, onPressed: () => context.push('/join')),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.lock_rounded, size: 13, color: C.text2),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text('Jhamgat never moves money or asks for your bank login.',
                        style: T.cap.copyWith(fontSize: 12), textAlign: TextAlign.center),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Jhamgat',
        excludeSemantics: true,
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Brand.teal,
              borderRadius: BorderRadius.circular(13),
              boxShadow: [BoxShadow(color: Brand.teal.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 5))],
            ),
            child: Image.asset('assets/brand/symbol.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 10),
          const Text('Jhamgat', style: TextStyle(fontFamily: 'JhamgatWordmark', fontSize: 26, color: C.text)),
        ]),
      );
}

/// Soft colour shapes behind everything, drifting on slow circles. Purely decorative.
class _Drift extends StatelessWidget {
  const _Drift(this.t);
  final Animation<double> t;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: AnimatedBuilder(
          animation: t,
          builder: (context, _) {
            final a = t.value * 2 * math.pi;
            Widget blob(Color c, double size, double x, double y, double phase) => Positioned(
                  left: x + 18 * math.cos(a + phase),
                  top: y + 14 * math.sin(a + phase),
                  child: Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c.withValues(alpha: 0.30), c.withValues(alpha: 0)])),
                  ),
                );
            final w = MediaQuery.of(context).size.width;
            return Stack(children: [
              blob(C.accentBright, 320, w - 210, -90, 0),
              blob(const Color(0xFFFF9A3D), 260, -120, 230, 2.1),
              blob(C.community, 220, w - 150, 430, 4.2),
            ]);
          },
        ),
      );
}

/// The big button, with a soft light sweep across it every few seconds so the eye finds it.
class _GetStarted extends StatefulWidget {
  const _GetStarted({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_GetStarted> createState() => _GetStartedState();
}

class _GetStartedState extends State<_GetStarted> with SingleTickerProviderStateMixin {
  late final AnimationController sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      sweep.stop();
    } else if (!sweep.isAnimating) {
      sweep.repeat();
    }
  }

  @override
  void dispose() {
    sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Pressable(
        child: Semantics(
          button: true,
          label: 'Get started',
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              height: 58,
              decoration: BoxDecoration(
                gradient: C.brandGradient,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: C.accent.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: InkWell(
                onTap: widget.onTap,
                child: Stack(children: [
                  AnimatedBuilder(
                    animation: sweep,
                    builder: (context, _) {
                      // Sweep only in the first third of each cycle, then rest.
                      final p = (sweep.value * 3).clamp(0.0, 1.0);
                      return Positioned.fill(
                        child: FractionalTranslation(
                          translation: Offset(-1 + 2.2 * p, 0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: p > 0 && p < 1 ? 0.22 : 0),
                                Colors.white.withValues(alpha: 0),
                              ]),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('Get started', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// The story card: a Friday Friends chat that becomes a plan, then a bill, then "all settled".
/// Every step is a slice of one animation, so it plays exactly once and can't get out of order.
class _Story extends StatelessWidget {
  const _Story(this.t);
  final Animation<double> t;

  static const _people = [
    ('Asha', 'assets/avatars/newari-didi.png'),
    ('Milan', 'assets/avatars/trekker.png'),
    ('Riya', 'assets/avatars/teej-didi.png'),
    ('You', 'assets/avatars/dhaka-topi-dai.png'),
  ];

  /// 0 → 1 progress of the step that runs between [a] and [b] of the whole story.
  double _p(double a, double b) => Curves.easeOutCubic.transform(((t.value - a) / (b - a)).clamp(0.0, 1.0));

  Widget _in(double a, double b, Widget child, {double dy = 14}) {
    final p = _p(a, b);
    return Opacity(opacity: p, child: Transform.translate(offset: Offset(0, dy * (1 - p)), child: child));
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Example: Asha suggests momo tonight, the group picks Courtyard Momo, the NPR 2,400 bill is split NPR 600 each, and everyone pays.',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: t,
        builder: (context, _) => Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [BoxShadow(color: Color(0x14101828), blurRadius: 30, offset: Offset(0, 12))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFFF6B3D), Color(0xFFFF9F43)])),
                child: const Text('FF', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
              ),
              const SizedBox(width: 8),
              Text('Friday Friends', style: T.body.copyWith(fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('4 members', style: T.cap.copyWith(fontSize: 12)),
            ]),
            const SizedBox(height: 10),
            _in(0.00, 0.08, _bubble(0, 'Momo tonight?')),
            // Typing dots, then Milan's reply replaces them.
            if (t.value > 0.09 && t.value < 0.19) _typing(1, _p(0.09, 0.11)),
            if (t.value >= 0.19) _in(0.19, 0.26, _bubble(1, 'Yes! Somewhere near Patan?')),
            const SizedBox(height: 8),
            _in(0.30, 0.42, _place(), dy: 20),
            const SizedBox(height: 8),
            _in(0.50, 0.60, _bill(), dy: 20),
          ]),
        ),
      ),
    );
  }

  Widget _face(int i, double size) => ClipOval(child: Image.asset(_people[i].$2, width: size, height: size, fit: BoxFit.cover));

  Widget _bubble(int who, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _face(who, 26),
          const SizedBox(width: 7),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFFF1F3F8),
                borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16), bottomRight: Radius.circular(16), bottomLeft: Radius.circular(4)),
              ),
              child: Text(text, style: T.body.copyWith(fontSize: 14)),
            ),
          ),
        ]),
      );

  Widget _typing(int who, double show) => Opacity(
        opacity: show,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            _face(who, 26),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(color: const Color(0xFFF1F3F8), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      // Each dot brightens in turn.
                      color: C.text2.withValues(alpha: 0.35 + 0.5 * (0.5 + 0.5 * math.sin(t.value * 160 - i * 1.2))),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      );

  Widget _place() {
    final going = [_p(0.40, 0.44), _p(0.43, 0.47), _p(0.46, 0.50)];
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFFFFF4EA), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(colors: [Color(0xFFFF9A3D), Color(0xFFFF5E7E)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: const Icon(Icons.ramen_dining_rounded, color: Colors.white, size: 24),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Courtyard Momo · Fri 7 PM', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14), overflow: TextOverflow.ellipsis),
            Row(children: [
              const Icon(Icons.star_rounded, size: 15, color: Color(0xFFFBBC04)),
              Text(' 4.6 · Open till 9', style: T.cap.copyWith(fontSize: 12.5)),
            ]),
          ]),
        ),
        // Friends join one by one.
        SizedBox(
          width: 58,
          height: 26,
          child: Stack(children: [
            for (var i = 0; i < 3; i++)
              Positioned(
                left: i * 16.0,
                child: Opacity(
                  opacity: going[i],
                  child: Transform.scale(
                    scale: 0.6 + 0.4 * Curves.easeOutBack.transform(going[i]),
                    child: Container(
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFFFF4EA), width: 2)),
                      child: _face(i == 2 ? 3 : i, 22),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _bill() {
    final paid = [for (var i = 0; i < 4; i++) _p(0.64 + i * 0.06, 0.68 + i * 0.06)];
    final settled = _p(0.90, 0.97);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFEAFBF5), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.receipt_long_rounded, size: 18, color: C.accentInk),
          const SizedBox(width: 6),
          Text('Dinner · NPR 2,400', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
          const Spacer(),
          Text('NPR 600 each', style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.accentInk)),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: Column(children: [
                Stack(clipBehavior: Clip.none, children: [
                  _face(i, 34),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Transform.scale(
                      scale: Curves.easeOutBack.transform(paid[i]),
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(color: C.owed, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFEAFBF5), width: 2)),
                        child: const Icon(Icons.check_rounded, size: 11, color: Colors.white),
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 3),
                Text(_people[i].$1, style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.text)),
              ]),
            ),
        ]),
        const SizedBox(height: 10),
        Opacity(
          opacity: settled,
          child: Transform.scale(
            scale: 0.85 + 0.15 * Curves.easeOutBack.transform(settled),
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: C.owed, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.verified_rounded, size: 15, color: Colors.white),
                const SizedBox(width: 5),
                Text('All settled', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

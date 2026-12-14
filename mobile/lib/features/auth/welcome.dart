import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// A01 · Welcome. A short tour, one feature per page, moved on with "Next": what Jhamgat does before it asks for
/// anything. Each page has its own colours and a picture made of real-looking app cards that slide in when the page
/// opens. "Skip" jumps to the last page, which has "Get started". Reduced motion shows everything in place.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _Page {
  const _Page(this.label, this.icon, this.title, this.accentWords, this.body, this.colors, this.ink, this.art);
  final String label;
  final IconData icon;
  final String title;

  /// The last words of the title, drawn in the page's colours.
  final String accentWords;
  final String body;
  final List<Color> colors;

  /// The page's colour for text on white.
  final Color ink;
  final Widget Function(Animation<double> float) art;
}

final _pages = <_Page>[
  _Page('WELCOME TO JHAMGAT', Icons.waving_hand_rounded, 'Friends, plans and money.', 'One app.',
      'Find places, chat and call, split bills, play games and manage your money. Made for Nepal.',
      const [Color(0xFFE6F4EF), Color(0xFFCDEBDF)], const Color(0xFF0A8F78), (f) => _IntroArt(f)),
  _Page('EXPLORE', Icons.explore_rounded, 'Discover places', 'worth going to.',
      'Cafés, momo spots, viewpoints and hidden gems near you, with photos, ratings and what\'s open right now.',
      const [Color(0xFFFFF1E7), Color(0xFFFFDFCB)], const Color(0xFFE8590C), (f) => _ExploreArt(f)),
  _Page('ASK JHAMGAT', Icons.auto_awesome_rounded, 'Just ask.', 'Get the perfect pick.',
      'Type or say "momo for 4 under NPR 800" and Jhamgat suggests places that fit your group, budget and time.',
      const [Color(0xFFF0ECFF), Color(0xFFDFD6FF)], const Color(0xFF6941C6), (f) => _AskArt(f)),
  _Page('CHATS & CALLS', Icons.forum_rounded, 'Talk, share and', 'call your people.',
      'Messages, photos, voice notes and voice calls with friends and groups, all in one place.',
      const [Color(0xFFE9F1FF), Color(0xFFD3E2FF)], const Color(0xFF1F5BFF), (f) => _ChatArt(f)),
  _Page('SPLIT BILLS', Icons.receipt_long_rounded, 'Split any bill', 'in seconds.',
      'Add the bill once. Everyone sees their share and Jhamgat keeps track of who has paid. No awkward reminders.',
      const [Color(0xFFE7F6EE), Color(0xFFCBEBDA)], const Color(0xFF067647), (f) => _SplitArt(f)),
  _Page('PLAY GAMES', Icons.sports_esports_rounded, 'Game night,', 'any night.',
      'Ludo, Callbreak and Chess with friends or against the computer. Earn points and climb the leaderboard.',
      const [Color(0xFFF4ECFF), Color(0xFFE5D5FF)], const Color(0xFF7A3EE6), (f) => _GamesArt(f)),
  _Page('COMMUNITY', Icons.diversity_3_rounded, 'See what your', 'friends are up to.',
      'Place tips, questions and photos from people you know, plus circles for the things you love.',
      const [Color(0xFFFFECF3), Color(0xFFFFD5E5)], const Color(0xFFC11574), (f) => _CommunityArt(f)),
  _Page('MONEY MANAGER', Icons.account_balance_wallet_rounded, 'Your personal', 'money manager.',
      'Track your accounts, spending and income. Your personal money is private: only you can see it.',
      const [Color(0xFFEAEFFA), Color(0xFFD5DEF3)], const Color(0xFF2F4BC2), (f) => _MoneyArt(f)),
];

class _WelcomeScreenState extends State<WelcomeScreen> with TickerProviderStateMixin {
  final pager = PageController();
  int page = 0;

  /// Bumped on every page change, so the page that opens plays its entrance again.
  int visit = 0;

  /// A slow, endless float for the cards in the pictures.
  late final AnimationController float = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      float.stop();
    } else if (!float.isAnimating) {
      float.repeat();
    }
  }

  @override
  void dispose() {
    float.dispose();
    pager.dispose();
    super.dispose();
  }

  bool get _last => page == _pages.length - 1;

  void _go(int i) {
    HapticFeedback.selectionClick();
    pager.animateToPage(i, duration: const Duration(milliseconds: 520), curve: Curves.easeInOutCubic);
  }

  /// The top colour follows the finger while swiping between two pages.
  List<Color> _colorsAt(double p) {
    final i = p.floor().clamp(0, _pages.length - 1);
    final j = (i + 1).clamp(0, _pages.length - 1);
    final t = (p - i).clamp(0.0, 1.0);
    return [
      Color.lerp(_pages[i].colors[0], _pages[j].colors[0], t)!,
      Color.lerp(_pages[i].colors[1], _pages[j].colors[1], t)!,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final size = MediaQuery.sizeOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final artHeight = (size.height * 0.52).clamp(340.0, 520.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(children: [
          // The coloured panel behind the pictures, blending between pages as you swipe.
          AnimatedBuilder(
            animation: pager,
            builder: (_, _) {
              final p = pager.hasClients && pager.position.haveDimensions ? pager.page ?? page.toDouble() : page.toDouble();
              return Container(
                height: artHeight + top,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: _colorsAt(p), begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
                ),
                child: CustomPaint(painter: _Sparkle(), size: Size.infinite),
              );
            },
          ),
          PageView.builder(
            controller: pager,
            itemCount: _pages.length,
            onPageChanged: (i) => setState(() {
              page = i;
              visit++;
            }),
            itemBuilder: (context, i) {
              final pg = _pages[i];
              final active = i == page;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  height: artHeight + top,
                  child: Padding(
                    padding: EdgeInsets.only(top: top + 56, bottom: 18),
                    child: KeyedSubtree(
                      key: ValueKey('art$i-${active ? visit : -1}'),
                      child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: pg.art(float))),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(26, 22, 26, 0),
                    child: _Rise(
                      key: ValueKey('text$i-${active ? visit : -1}'),
                      delay: 120,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Icon(pg.icon, size: 16, color: pg.ink),
                          const SizedBox(width: 6),
                          Text(pg.label, style: T.lab.copyWith(color: pg.ink, letterSpacing: 1.6, fontWeight: FontWeight.w800)),
                        ]),
                        const SizedBox(height: 10),
                        Semantics(
                          header: true,
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(text: '${pg.title}\n'),
                              TextSpan(text: pg.accentWords, style: TextStyle(color: pg.ink)),
                            ]),
                            style: T.hero.copyWith(fontSize: 31, height: 1.12, letterSpacing: -0.6, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(pg.body, style: T.body.copyWith(color: C.text2, fontSize: 15.5, height: 1.5)),
                      ]),
                    ),
                  ),
                ),
              ]);
            },
          ),
          // Top bar: brand, progress and Skip.
          Positioned(
            top: top + 8,
            left: 20,
            right: 12,
            child: Row(children: [
              const _Brand(),
              const SizedBox(width: 14),
              Expanded(child: _Progress(page: page, count: _pages.length)),
              const SizedBox(width: 4),
              AnimatedOpacity(
                opacity: _last ? 0 : 1,
                duration: const Duration(milliseconds: 200),
                child: TextButton(
                  onPressed: _last ? null : () => _go(_pages.length - 1),
                  style: TextButton.styleFrom(foregroundColor: C.text),
                  child: const Text('Skip', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
          if (session.signedOutReason != null)
            Positioned(
              top: top + 64,
              left: 20,
              right: 20,
              child: Note(tone: Tone.wait, icon: Icons.lock_clock, text: session.signedOutReason),
            ),
          // Bottom actions.
          Positioned(
            left: 22,
            right: 22,
            bottom: MediaQuery.paddingOf(context).bottom + 14,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
              child: _last
                  ? Column(key: const ValueKey('last'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _BigButton(label: 'Get started', colors: const [Color(0xFF0A8F78), Color(0xFF087A66)], onTap: () => context.push('/login/phone')),
                      const SizedBox(height: 2),
                      Btn('I have an invite link or code', kind: BtnKind.text, onPressed: () => context.push('/join')),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.lock_rounded, size: 13, color: C.text2),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text('Jhamgat never moves money or asks for your bank login.',
                              style: T.cap.copyWith(fontSize: 12), textAlign: TextAlign.center),
                        ),
                      ]),
                    ])
                  : Row(key: const ValueKey('next'), children: [
                      if (page > 0)
                        TextButton(onPressed: () => _go(page - 1), child: Text('Back', style: T.body.copyWith(color: C.text2, fontWeight: FontWeight.w700)))
                      else
                        TextButton(
                          onPressed: () => context.push('/join'),
                          child: Text('I have an invite', style: T.body.copyWith(color: C.text2, fontWeight: FontWeight.w700)),
                        ),
                      const Spacer(),
                      _BigButton(label: 'Next', colors: [_pages[page].ink, Color.lerp(_pages[page].ink, Colors.black, 0.12)!], onTap: () => _go(page + 1), width: 150),
                    ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- chrome

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Jhamgat',
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: const Color(0xFF0A8F78), borderRadius: BorderRadius.circular(10)),
            child: Image.asset('assets/brand/symbol.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 8),
          const Text('Jhamgat', style: TextStyle(fontFamily: 'JhamgatWordmark', fontSize: 21, color: C.text)),
        ]),
      );
}

/// One short bar per page; the current one is long and bright.
class _Progress extends StatelessWidget {
  const _Progress({required this.page, required this.count});
  final int page;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Page ${page + 1} of $count',
        child: Row(children: [
          for (var i = 0; i < count; i++)
            Expanded(
              flex: i == page ? 3 : 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: C.text.withValues(alpha: i <= page ? 0.85 : 0.15),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ]),
      );
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.colors, required this.onTap, this.width});
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) => Pressable(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              width: width,
              height: 58,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: colors.first.withValues(alpha: 0.32), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: InkWell(
                onTap: onTap,
                child: Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(label, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 20),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// A few soft dots of light on the coloured panel.
class _Sparkle extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    final p = Paint();
    for (var i = 0; i < 26; i++) {
      p.color = Colors.white.withValues(alpha: 0.25 + rnd.nextDouble() * 0.35);
      canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height), 1 + rnd.nextDouble() * 2.2, p);
    }
    p.color = Colors.white.withValues(alpha: 0.35);
    canvas.drawCircle(Offset(size.width * 0.92, size.height * 0.12), size.width * 0.32, p);
    canvas.drawCircle(Offset(size.width * 0.02, size.height * 0.86), size.width * 0.26, p);
  }

  @override
  bool shouldRepaint(_Sparkle old) => false;
}

// ---------------------------------------------------------------- motion helpers

/// Slides and fades its child in once, after [delay] ms.
class _Rise extends StatelessWidget {
  const _Rise({super.key, required this.child, this.delay = 0, this.dy = 26, this.scale = false});
  final Widget child;
  final int delay;
  final double dy;
  final bool scale;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final total = 560 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutBack),
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, dy * (1 - v)),
          child: scale ? Transform.scale(scale: 0.85 + 0.15 * v, child: c) : c,
        ),
      ),
      child: child,
    );
  }
}

/// Bobs gently up and down, out of step with its neighbours.
class _Float extends StatelessWidget {
  const _Float({required this.t, required this.child, this.phase = 0, this.amp = 5});
  final Animation<double> t;
  final Widget child;
  final double phase;
  final double amp;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: t,
        builder: (_, c) => Transform.translate(offset: Offset(0, amp * math.sin((t.value + phase) * 2 * math.pi)), child: c),
        child: child,
      );
}

// ---------------------------------------------------------------- building blocks for the pictures

const _ink = Color(0xFF101828);
const _sub = Color(0xFF667085);

TextStyle _t(double size, {FontWeight w = FontWeight.w700, Color color = _ink}) =>
    T.body.copyWith(fontSize: size, fontWeight: w, color: color, height: 1.25);

class _Card extends StatelessWidget {
  const _Card({required this.child, this.width, this.padding = const EdgeInsets.all(12), this.radius = 18, this.color = Colors.white});
  final Widget child;
  final double? width;
  final EdgeInsets padding;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        padding: padding,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [BoxShadow(color: Color(0x1A101828), blurRadius: 24, offset: Offset(0, 10))],
        ),
        child: child,
      );
}

class _Face extends StatelessWidget {
  const _Face(this.initials, this.color, {this.size = 30, this.ring = false});
  final String initials;
  final Color color;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.white, 0.35)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: ring ? Border.all(color: Colors.white, width: 2) : null,
        ),
        child: Text(initials, style: _t(size * 0.36, w: FontWeight.w800, color: Colors.white)),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.icon, this.bg = const Color(0xFFF2F4F7), this.fg = _ink});
  final String text;
  final IconData? icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
          Text(text, style: _t(11.5, color: fg)),
        ]),
      );
}

/// A "photo": a gradient landscape with a sun and hills, so no picture files are needed.
class _Photo extends StatelessWidget {
  const _Photo({required this.colors, this.height = 78, this.icon});
  final List<Color> colors;
  final double height;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: height,
          child: Stack(fit: StackFit.expand, children: [
            DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: colors, begin: Alignment.topCenter, end: Alignment.bottomCenter))),
            CustomPaint(painter: _Hills()),
            if (icon != null) Center(child: Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: height * 0.36)),
          ]),
        ),
      );
}

class _Hills extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawCircle(Offset(s.width * 0.78, s.height * 0.3), s.height * 0.14, Paint()..color = Colors.white.withValues(alpha: 0.75));
    final back = Path()
      ..moveTo(0, s.height * 0.75)
      ..quadraticBezierTo(s.width * 0.25, s.height * 0.38, s.width * 0.5, s.height * 0.7)
      ..quadraticBezierTo(s.width * 0.75, s.height * 0.45, s.width, s.height * 0.68)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(back, Paint()..color = Colors.white.withValues(alpha: 0.22));
    final front = Path()
      ..moveTo(0, s.height * 0.9)
      ..quadraticBezierTo(s.width * 0.4, s.height * 0.62, s.width, s.height * 0.88)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(front, Paint()..color = Colors.black.withValues(alpha: 0.12));
  }

  @override
  bool shouldRepaint(_Hills old) => false;
}

class _Stars extends StatelessWidget {
  const _Stars(this.rating);
  final String rating;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFB020)),
        const SizedBox(width: 2),
        Text(rating, style: _t(11.5)),
      ]);
}

// ---------------------------------------------------------------- the pictures

/// Page 1: the app icon, with every feature orbiting it.
class _IntroArt extends StatelessWidget {
  const _IntroArt(this.f);
  final Animation<double> f;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.explore_rounded, Color(0xFFFF7A1A)),
      (Icons.auto_awesome_rounded, Color(0xFF7A5AF8)),
      (Icons.forum_rounded, Color(0xFF2F6BFF)),
      (Icons.receipt_long_rounded, Color(0xFF12B76A)),
      (Icons.sports_esports_rounded, Color(0xFFB13CF0)),
      (Icons.diversity_3_rounded, Color(0xFFE6399B)),
      (Icons.account_balance_wallet_rounded, Color(0xFF3B5BDB)),
    ];
    return SizedBox(
      width: 300,
      height: 300,
      child: AnimatedBuilder(
        animation: f,
        builder: (_, _) => Stack(alignment: Alignment.center, children: [
          for (final r in [128.0, 92.0])
            Container(
              width: r * 2,
              height: r * 2,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF0A8F78).withValues(alpha: 0.18), width: 1.2)),
            ),
          _Rise(
            scale: true,
            dy: 0,
            child: Container(
              width: 104,
              height: 104,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0A8F78),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [BoxShadow(color: const Color(0xFF0A8F78).withValues(alpha: 0.30), blurRadius: 30, offset: const Offset(0, 12))],
              ),
              child: Image.asset('assets/brand/symbol.png', fit: BoxFit.contain),
            ),
          ),
          for (var i = 0; i < items.length; i++)
            Builder(builder: (_) {
              final a = (i / items.length + f.value / 6) * 2 * math.pi;
              final r = i.isEven ? 128.0 : 92.0;
              return Transform.translate(
                offset: Offset(r * math.cos(a), r * math.sin(a)),
                child: _Rise(
                  delay: 120 + 70 * i,
                  dy: 0,
                  scale: true,
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: const Color(0xFF101828).withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 6))],
                    ),
                    child: Icon(items[i].$1, color: items[i].$2, size: 24),
                  ),
                ),
              );
            }),
        ]),
      ),
    );
  }
}

/// Page 2: a search box and two place cards.
class _ExploreArt extends StatelessWidget {
  const _ExploreArt(this.f);
  final Animation<double> f;

  Widget _place(String name, String meta, String rating, String dist, List<Color> photo, IconData icon) => _Card(
        width: 150,
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Photo(colors: photo, icon: icon),
          const SizedBox(height: 8),
          Text(name, style: _t(13)),
          const SizedBox(height: 2),
          Text(meta, style: _t(11, w: FontWeight.w500, color: _sub)),
          const SizedBox(height: 6),
          Row(children: [
            _Stars(rating),
            const Spacer(),
            Text(dist, style: _t(11, w: FontWeight.w600, color: _sub)),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _Rise(
            child: _Card(
              radius: 30,
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
              child: Row(children: [
                const Icon(Icons.search_rounded, color: _sub, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('Rooftop café in Thamel', style: _t(13.5, w: FontWeight.w600))),
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFFF7A1A), Color(0xFFFF3D6E)])),
                  child: const Icon(Icons.mic_rounded, color: Colors.white, size: 18),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Rise(
              delay: 140,
              child: _Float(t: f, child: _place('Himalayan Java', 'Café · open now', '4.7', '650 m', const [Color(0xFFFFB86B), Color(0xFFFF6B6B)], Icons.local_cafe_rounded)),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(top: 26),
              child: _Rise(
                delay: 260,
                child: _Float(
                    t: f,
                    phase: 0.5,
                    child: _place('Sky Deck', 'Rooftop · sunset view', '4.8', '1.2 km', const [Color(0xFF7FB2FF), Color(0xFFB47CFF)], Icons.landscape_rounded)),
              ),
            ),
          ]),
        ]),
      );
}

/// Page 3: a question and Jhamgat's answer.
class _AskArt extends StatelessWidget {
  const _AskArt(this.f);
  final Animation<double> f;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 316,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(
            alignment: Alignment.centerRight,
            child: _Rise(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(5)),
                  boxShadow: [BoxShadow(color: Color(0x1A101828), blurRadius: 20, offset: Offset(0, 8))],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.graphic_eq_rounded, size: 16, color: Color(0xFF6D4AFF)),
                  const SizedBox(width: 6),
                  Text('Momo for 4 under NPR 800', style: _t(13.5, w: FontWeight.w600)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _Rise(
            delay: 220,
            child: _Float(
              t: f,
              amp: 4,
              child: _Card(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFF6D4AFF), Color(0xFF2F6BFF)])),
                      child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 14),
                    ),
                    const SizedBox(width: 8),
                    Text('3 great picks near you', style: _t(13.5)),
                  ]),
                  const SizedBox(height: 10),
                  for (final (name, price, rating, c) in const [
                    ('Momo Magic', 'NPR 180 a plate', '4.6', Color(0xFFFF7A1A)),
                    ('The Dumpling House', 'NPR 220 a plate', '4.5', Color(0xFF12B76A)),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: const Color(0xFFF6F5FF), borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                            child: Icon(Icons.ramen_dining_rounded, color: c, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(name, style: _t(12.5)),
                              Text(price, style: _t(11, w: FontWeight.w500, color: _sub)),
                            ]),
                          ),
                          _Stars(rating),
                        ]),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, children: const [
                    _Pill('Open now', icon: Icons.schedule_rounded, bg: Color(0xFFEDE9FF), fg: Color(0xFF5B3FD9)),
                    _Pill('Fits 4', icon: Icons.group_rounded, bg: Color(0xFFEDE9FF), fg: Color(0xFF5B3FD9)),
                  ]),
                ]),
              ),
            ),
          ),
        ]),
      );
}

/// Page 4: a group chat with a voice note and an incoming call.
class _ChatArt extends StatelessWidget {
  const _ChatArt(this.f);
  final Animation<double> f;

  Widget _bubble(String text, {bool mine = false, String? who, Color? whoColor}) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 220),
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: mine ? const Color(0xFFDDF7EE) : const Color(0xFFF2F4F7),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (who != null) Text(who, style: _t(11, color: whoColor ?? _sub)),
            Text(text, style: _t(12.5, w: FontWeight.w500)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 320,
        height: 260,
        child: Stack(clipBehavior: Clip.none, children: [
          _Rise(
            child: _Card(
              width: 282,
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  const _Face('FF', Color(0xFFFF7A1A), size: 32),
                  const SizedBox(width: 8),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Friday Friends', style: _t(13.5)),
                    Text('Asha, Rohan, Sita and you', style: _t(10.5, w: FontWeight.w500, color: _sub)),
                  ]),
                ]),
                const SizedBox(height: 6),
                _bubble('Momo at 7? 🥟', who: 'Asha', whoColor: const Color(0xFFE6399B)),
                _bubble('I\'m in! Booking a table', mine: true),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                    decoration: BoxDecoration(color: const Color(0xFFF2F4F7), borderRadius: BorderRadius.circular(16)),
                    child: AnimatedBuilder(
                      animation: f,
                      builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(color: Color(0xFF1F5BFF), shape: BoxShape.circle),
                          child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
                        ),
                        const SizedBox(width: 6),
                        for (var i = 0; i < 16; i++)
                          Container(
                            width: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            height: 6 + 12 * (0.5 + 0.5 * math.sin((f.value * 4 + i * 0.35) * math.pi)).abs(),
                            decoration: BoxDecoration(color: const Color(0xFF1F5BFF).withValues(alpha: 0.7), borderRadius: BorderRadius.circular(2)),
                          ),
                        const SizedBox(width: 6),
                        Text('0:12', style: _t(10.5, color: _sub)),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: _Rise(
              delay: 300,
              child: _Float(
                t: f,
                child: _Card(
                  color: const Color(0xFF101828),
                  radius: 20,
                  padding: const EdgeInsets.all(10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const _Face('AR', Color(0xFFE6399B), size: 34),
                    const SizedBox(width: 8),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Asha Rai', style: _t(12.5, color: Colors.white)),
                      Text('Voice call…', style: _t(10.5, w: FontWeight.w500, color: Colors.white60)),
                    ]),
                    const SizedBox(width: 10),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(color: Color(0xFF12B76A), shape: BoxShape.circle),
                      child: const Icon(Icons.call_rounded, color: Colors.white, size: 17),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// Page 5: a bill split four ways, with who has paid.
class _SplitArt extends StatelessWidget {
  const _SplitArt(this.f);
  final Animation<double> f;

  @override
  Widget build(BuildContext context) {
    const people = [
      ('You', 'BS', Color(0xFF0A8F78), true),
      ('Asha', 'AR', Color(0xFFE6399B), true),
      ('Rohan', 'RK', Color(0xFF2F6BFF), true),
      ('Sita', 'SG', Color(0xFFFF8A00), false),
    ];
    return SizedBox(
      width: 310,
      child: _Rise(
        child: _Card(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: const Color(0xFFDCFAE6), borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.restaurant_rounded, color: Color(0xFF079455), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Dinner at Thakali Kitchen', style: _t(13.5)),
                  Text('Split equally · 4 people', style: _t(11, w: FontWeight.w500, color: _sub)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('NPR 4,800', style: _t(24, w: FontWeight.w800)),
              const Spacer(),
              Text('NPR 1,200 each', style: _t(11.5, color: const Color(0xFF079455))),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 0.75),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 8,
                  backgroundColor: const Color(0xFFEAECF0),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFF12B76A)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text('3 of 4 paid', style: _t(11, w: FontWeight.w600, color: _sub)),
            const SizedBox(height: 4),
            for (var i = 0; i < people.length; i++)
              _Rise(
                delay: 200 + 110 * i,
                dy: 10,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    _Face(people[i].$2, people[i].$3, size: 26),
                    const SizedBox(width: 8),
                    Expanded(child: Text(people[i].$1, style: _t(12.5, w: FontWeight.w600))),
                    people[i].$4
                        ? const _Pill('Paid', icon: Icons.check_rounded, bg: Color(0xFFDCFAE6), fg: Color(0xFF067647))
                        : const _Pill('Reminded', icon: Icons.notifications_active_rounded, bg: Color(0xFFFFF3CF), fg: Color(0xFF8A5300)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Page 6: three game tiles and a challenge.
class _GamesArt extends StatelessWidget {
  const _GamesArt(this.f);
  final Animation<double> f;

  Widget _tile(String name, IconData icon, List<Color> c, String meta) => _Card(
        width: 96,
        padding: const EdgeInsets.all(8),
        child: Column(children: [
          Container(
            height: 70,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: LinearGradient(colors: c, begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: Center(child: Icon(icon, color: Colors.white, size: 34)),
          ),
          const SizedBox(height: 7),
          Text(name, style: _t(12.5)),
          Text(meta, style: _t(10, w: FontWeight.w500, color: _sub)),
        ]),
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 320,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Rise(child: _Float(t: f, child: _tile('Ludo', Icons.casino_rounded, const [Color(0xFFFF5C5C), Color(0xFFFFB020)], '4 players'))),
            const SizedBox(width: 10),
            _Rise(delay: 110, child: _Float(t: f, phase: 0.33, child: _tile('Callbreak', Icons.style_rounded, const [Color(0xFF12B76A), Color(0xFF0A8F78)], 'Cards'))),
            const SizedBox(width: 10),
            _Rise(delay: 220, child: _Float(t: f, phase: 0.66, child: _tile('Chess', Icons.castle_rounded, const [Color(0xFF344054), Color(0xFF667085)], 'You vs AI'))),
          ]),
          const SizedBox(height: 16),
          _Rise(
            delay: 340,
            child: _Card(
              radius: 22,
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const _Face('RK', Color(0xFF2F6BFF), size: 34),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Rohan challenged you', style: _t(12.5)),
                  Text('Ludo · starting now', style: _t(10.5, w: FontWeight.w500, color: _sub)),
                ]),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: const LinearGradient(colors: [Color(0xFF8B3DFF), Color(0xFFE6399B)]),
                  ),
                  child: Text('Play', style: _t(12, color: Colors.white)),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          _Rise(
            delay: 440,
            child: Row(mainAxisSize: MainAxisSize.min, children: const [
              _Pill('+50 points', icon: Icons.bolt_rounded, bg: Color(0xFFFFF3CF), fg: Color(0xFF8A5300)),
              SizedBox(width: 6),
              _Pill('#3 this week', icon: Icons.emoji_events_rounded, bg: Colors.white, fg: Color(0xFF8B3DFF)),
            ]),
          ),
        ]),
      );
}

/// Page 7: a friend's place tip, with likes.
class _CommunityArt extends StatelessWidget {
  const _CommunityArt(this.f);
  final Animation<double> f;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 310,
        child: Stack(clipBehavior: Clip.none, children: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: _Rise(
              child: _Card(
                padding: const EdgeInsets.all(12),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const _Face('SG', Color(0xFFFF8A00), size: 32),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Sita Gurung', style: _t(13)),
                        Text('Place tip · Pokhara', style: _t(10.5, w: FontWeight.w500, color: _sub)),
                      ]),
                    ),
                    const _Pill('Tip', icon: Icons.place_rounded, bg: Color(0xFFFFE4F2), fg: Color(0xFFC11574)),
                  ]),
                  const SizedBox(height: 10),
                  const _Photo(colors: [Color(0xFFFFA36B), Color(0xFFE6399B)], height: 104, icon: Icons.sailing_rounded),
                  const SizedBox(height: 10),
                  Text('Sunrise boating at Phewa is magical. Go before 6 am! 🌅', style: _t(12.5, w: FontWeight.w500)),
                  const SizedBox(height: 10),
                  Row(children: [
                    const Icon(Icons.favorite_rounded, color: Color(0xFFE6399B), size: 18),
                    const SizedBox(width: 4),
                    Text('24', style: _t(12)),
                    const SizedBox(width: 14),
                    const Icon(Icons.chat_bubble_outline_rounded, color: _sub, size: 17),
                    const SizedBox(width: 4),
                    Text('6', style: _t(12)),
                    const Spacer(),
                    const Icon(Icons.bookmark_border_rounded, color: _sub, size: 19),
                  ]),
                ]),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 60,
            child: _Rise(
              delay: 320,
              child: _Float(
                t: f,
                child: _Card(
                  radius: 16,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(
                      width: 50,
                      height: 22,
                      child: Stack(children: [
                        Positioned(left: 0, child: _Face('AR', Color(0xFFE6399B), size: 22, ring: true)),
                        Positioned(left: 13, child: _Face('RK', Color(0xFF2F6BFF), size: 22, ring: true)),
                        Positioned(left: 26, child: _Face('BS', Color(0xFF0A8F78), size: 22, ring: true)),
                      ]),
                    ),
                    Text('loved this', style: _t(11)),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// Page 8: a balance card, accounts and this month's spending.
class _MoneyArt extends StatelessWidget {
  const _MoneyArt(this.f);
  final Animation<double> f;

  @override
  Widget build(BuildContext context) {
    const cats = [
      ('Food', 0.42, Color(0xFFFF7A1A)),
      ('Travel', 0.26, Color(0xFF2F6BFF)),
      ('Bills', 0.18, Color(0xFF12B76A)),
      ('Fun', 0.14, Color(0xFFE6399B)),
    ];
    return SizedBox(
      width: 312,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Rise(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [Color(0xFFFFFFFF), Color(0xFFEFF3FF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: const [BoxShadow(color: Color(0x1F101828), blurRadius: 26, offset: Offset(0, 12))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('My money', style: _t(12, w: FontWeight.w600, color: _sub)),
                const Spacer(),
                const Icon(Icons.lock_rounded, size: 13, color: _sub),
                const SizedBox(width: 3),
                Text('Only you', style: _t(10.5, w: FontWeight.w600, color: _sub)),
              ]),
              const SizedBox(height: 4),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 48250),
                duration: const Duration(milliseconds: 1300),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => Text('NPR ${_comma(v.round())}', style: _t(26, w: FontWeight.w800)),
              ),
              const SizedBox(height: 10),
              const Row(children: [
                _Pill('eSewa', icon: Icons.account_balance_wallet_rounded, bg: Color(0xFFE7F8EC), fg: Color(0xFF067647)),
                SizedBox(width: 6),
                _Pill('Bank', icon: Icons.account_balance_rounded, bg: Color(0xFFEAF0FF), fg: Color(0xFF2F4BC2)),
                SizedBox(width: 6),
                _Pill('Cash', icon: Icons.payments_rounded, bg: Color(0xFFFFF3E6), fg: Color(0xFFB54708)),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _Rise(
          delay: 200,
          child: _Float(
            t: f,
            amp: 4,
            child: _Card(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('Spent this month', style: _t(12.5)),
                  const Spacer(),
                  Text('NPR 21,400', style: _t(12.5, color: const Color(0xFF3B5BDB))),
                ]),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 10,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1100),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => Row(children: [
                        for (final c in cats) Expanded(flex: (c.$2 * 1000 * v).round().clamp(1, 1000), child: Container(color: c.$3)),
                        Expanded(flex: ((1 - v) * 1000).round().clamp(0, 1000) + 1, child: Container(color: const Color(0xFFEAECF0))),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 12, runSpacing: 4, children: [
                  for (final c in cats)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: c.$3, shape: BoxShape.circle)),
                      const SizedBox(width: 4),
                      Text('${c.$1} ${(c.$2 * 100).round()}%', style: _t(11, w: FontWeight.w600, color: _sub)),
                    ]),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

String _comma(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// A calm, full-screen explanation shown once before the phone's own permission dialog, so the system
/// prompt never appears out of nowhere.
class PrimerLayout extends StatelessWidget {
  const PrimerLayout({
    super.key,
    required this.art,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.points,
    required this.promise,
    required this.allow,
    required this.onAllow,
    required this.onLater,
    this.color = C.accent,
  });

  final Widget art;
  final String eyebrow, title, body, promise, allow;
  final List<(IconData, String, String)> points;
  final VoidCallback onAllow, onLater;
  final Color color;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 12), children: [
                SizedBox(height: 230, child: art),
                const Gap(18),
                Text(eyebrow.toUpperCase(), style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                const Gap(8),
                Semantics(header: true, child: Text(title, style: T.hero.copyWith(fontSize: 30, height: 1.1, letterSpacing: -0.6))),
                const Gap(10),
                Text(body, style: T.body.copyWith(color: C.text2, fontSize: 15.5, height: 1.45)),
                const Gap(22),
                for (final (icon, head, sub) in points)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
                        child: Icon(icon, size: 20, color: C.text3),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(head, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(sub, style: T.cap.copyWith(fontSize: 13, height: 1.35)),
                        ]),
                      ),
                    ]),
                  ),
                const Gap(2),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.lock_outline_rounded, size: 17, color: C.text2),
                    const SizedBox(width: 10),
                    Expanded(child: Text(promise, style: T.cap.copyWith(fontSize: 12.5, height: 1.4))),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  height: 54,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: C.text,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    onPressed: onAllow,
                    child: Text(allow),
                  ),
                ),
                const Gap(4),
                TextButton(
                  onPressed: onLater,
                  style: TextButton.styleFrom(foregroundColor: C.text2, minimumSize: const Size.fromHeight(46)),
                  child: const Text('Not now', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ]),
        ),
      );
}

/// A soft map with a pin and expanding rings, and three nearby places around it.
class LocationArt extends StatefulWidget {
  const LocationArt({super.key});

  @override
  State<LocationArt> createState() => _LocationArtState();
}

class _LocationArtState extends State<LocationArt> with SingleTickerProviderStateMixin {
  late final AnimationController t = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      t.value = 0.4;
    } else if (!t.isAnimating) {
      t.repeat();
    }
  }

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  static const _places = [
    (Alignment(-0.95, -0.72), Icons.ramen_dining_rounded, 'Momo house', '350 m'),
    (Alignment(0.98, -0.15), Icons.local_cafe_rounded, 'Café · open now', '600 m'),
    (Alignment(-0.7, 0.86), Icons.local_atm_rounded, 'ATM', '200 m'),
  ];

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(fit: StackFit.expand, children: [
          const CustomPaint(painter: _MapPainter()),
          AnimatedBuilder(
            animation: t,
            builder: (_, _) => CustomPaint(painter: _RingPainter(t.value)),
          ),
          Center(
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: C.text,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 4),
                boxShadow: const [BoxShadow(color: Color(0x40101828), blurRadius: 18, offset: Offset(0, 8))],
              ),
              child: const Icon(Icons.near_me_rounded, color: Colors.white, size: 24),
            ),
          ),
          for (final (i, (a, icon, name, dist)) in _places.indexed)
            Align(
              alignment: a,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: AnimatedBuilder(
                  animation: t,
                  builder: (_, child) => Transform.translate(offset: Offset(0, 2.5 * math.sin((t.value + i / 3) * 2 * math.pi)), child: child),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 7, 12, 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: const [BoxShadow(color: Color(0x1F101828), blurRadius: 14, offset: Offset(0, 6))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(8)),
                        child: Icon(icon, size: 15, color: C.text3),
                      ),
                      const SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: C.text)),
                        Text(dist, style: const TextStyle(fontSize: 11, color: C.text2)),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      );
}

class _MapPainter extends CustomPainter {
  const _MapPainter();

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFF2F4F7));
    // Blocks
    final block = Paint()..color = const Color(0xFFE7EAF0);
    final rnd = math.Random(7);
    for (var x = -10.0; x < s.width; x += 62) {
      for (var y = -10.0; y < s.height; y += 54) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x + rnd.nextDouble() * 6, y + rnd.nextDouble() * 6, 46, 38), const Radius.circular(6)), block);
      }
    }
    // A park and a river
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.62, s.height * 0.62, 90, 70), const Radius.circular(10)),
        Paint()..color = const Color(0xFFDDF3E4));
    final river = Path()
      ..moveTo(0, s.height * 0.3)
      ..cubicTo(s.width * 0.3, s.height * 0.18, s.width * 0.45, s.height * 0.5, s.width, s.height * 0.38);
    canvas.drawPath(river, Paint()
      ..color = const Color(0xFFD6E6F7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14);
    // Main roads
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(s.width * 0.5, 0), Offset(s.width * 0.5, s.height), road);
    canvas.drawLine(Offset(0, s.height * 0.62), Offset(s.width, s.height * 0.5), road);
  }

  @override
  bool shouldRepaint(_MapPainter old) => false;
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    for (var k = 0; k < 2; k++) {
      final p = (v + k * 0.5) % 1;
      canvas.drawCircle(c, 30 + p * 80, Paint()..color = C.text.withValues(alpha: 0.10 * (1 - p)));
    }
    canvas.drawCircle(c, 44, Paint()..color = C.text.withValues(alpha: 0.06));
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v;
}

/// A phone notification card sliding into view.
class NotifyArt extends StatefulWidget {
  const NotifyArt({super.key});

  @override
  State<NotifyArt> createState() => _NotifyArtState();
}

class _NotifyArtState extends State<NotifyArt> with SingleTickerProviderStateMixin {
  late final AnimationController t = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 250), () {
      if (mounted) t.forward();
    });
  }

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  Widget _card(IconData icon, Color color, String title, String text, double delay) => AnimatedBuilder(
        animation: t,
        builder: (_, child) {
          final v = Curves.easeOutCubic.transform(((t.value - delay) / (1 - delay)).clamp(0.0, 1.0));
          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: child));
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Color(0x1F101828), blurRadius: 16, offset: Offset(0, 6))],
          ),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.text)),
                Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.text2)),
              ]),
            ),
            const Text('now', style: TextStyle(fontSize: 11, color: C.text2)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [Color(0xFFF2F4F7), Color(0xFFE9EDF3)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _card(Icons.payments_rounded, C.owed, 'Riya paid you', 'NPR 800 for Dinner · check and confirm', 0),
          _card(Icons.event_rounded, C.text, 'Pokhara Weekend changed', 'Now leaves Fri 7:00 AM', 0.2),
          _card(Icons.chat_bubble_rounded, C.accent, 'Friday Friends', 'Asha: same place next month?', 0.4),
        ]),
      );
}

/// Shown once, before Android/iOS asks about location. Pops true when the person chose to allow it.
class LocationPrimerScreen extends StatelessWidget {
  const LocationPrimerScreen({super.key});

  @override
  Widget build(BuildContext context) => PrimerLayout(
        art: const LocationArt(),
        eyebrow: 'Explore near you',
        title: 'See what\'s around you',
        body: 'Jhamgat uses your location to show places near you and plans that start where you are.',
        points: const [
          (Icons.storefront_rounded, 'Open now, nearby', 'Food, cafés, ATMs and pharmacies sorted by distance.'),
          (Icons.route_rounded, 'Plans that fit', 'Day trips and dates within easy reach of you.'),
          (Icons.visibility_off_rounded, 'Never shown to friends', 'Your location isn\'t shared in chats, groups or posts.'),
        ],
        promise: 'Used only while you have Jhamgat open. You can turn it off any time in your phone\'s settings.',
        allow: 'Allow location',
        onAllow: () => Navigator.of(context).pop(true),
        onLater: () => Navigator.of(context).pop(false),
      );
}

/// The notifications explanation for people who signed in without going through sign-up (a new phone, a
/// reinstall). Asks the phone only after "Turn on notifications".
class NotificationPrimerScreen extends StatelessWidget {
  const NotificationPrimerScreen({super.key});

  @override
  Widget build(BuildContext context) => PrimerLayout(
        art: const NotifyArt(),
        eyebrow: 'Stay in the loop',
        title: 'Know when it matters',
        body: 'Get a heads-up the moment something needs you, and nothing more.',
        points: notifyPoints,
        promise: notifyPromise,
        allow: 'Turn on notifications',
        onAllow: () async {
          await Permission.notification.request();
          if (context.mounted) Navigator.of(context).pop(true);
        },
        onLater: () => Navigator.of(context).pop(false),
      );
}

const notifyPoints = [
  (Icons.payments_outlined, 'Payments', 'When a friend reports paying you, and when your payment is confirmed.'),
  (Icons.event_outlined, 'Plans', 'When a plan you\'re in changes or is about to start.'),
  (Icons.chat_bubble_outline_rounded, 'Messages', 'New messages from friends and groups. Mute any chat any time.'),
];
const notifyPromise = 'Amounts are hidden on your lock screen by default. Everything is also in Activity, even if you say no.';

/// After sign-in, the explanation screens the person hasn't seen yet, one after the other: notifications, then
/// location. Returns whether location may be asked for now.
Future<bool> runPrimers(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  final nav = Navigator.of(context, rootNavigator: true);
  if (prefs.getBool('pushPermissionAsked') != true) {
    await prefs.setBool('pushPermissionAsked', true);
    if (!(await Permission.notification.isGranted)) {
      await nav.push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const NotificationPrimerScreen()));
    }
  }
  final loc = await Permission.locationWhenInUse.status;
  if (loc.isGranted) return true;
  if (loc.isPermanentlyDenied || (prefs.getBool('loc_primer_seen') ?? false)) return false;
  await prefs.setBool('loc_primer_seen', true);
  final yes = await nav.push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LocationPrimerScreen()));
  return yes == true;
}

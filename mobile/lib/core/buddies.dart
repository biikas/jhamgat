import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Jhamgat Buddies: soft 3D characters rendered in Blender (art/buddy), each in nine moods.
/// People pick a character, a mood and a background; it becomes their profile picture (uploaded like a photo,
/// so every app and every friend sees it), they can change the mood any time, and send their Buddy's moods
/// as stickers.
class Buddies {
  static const chars = <(String, String, String)>[
    ('momo', 'Momo', '🥟'),
    ('redpanda', 'Rato panda', '🐾'),
    ('yeti', 'Yeti', '❄️'),
    ('chiya', 'Chiya', '☕'),
    ('bagh', 'Bagh', '🐯'),
    ('himal', 'Himal', '🏔️'),
    ('chauri', 'Chauri', '🐂'),
    ('gaida', 'Gaida', '🦏'),
  ];

  static const moods = <(String, String, String)>[
    ('happy', 'Happy', '😊'),
    ('laugh', 'Laughing', '😂'),
    ('love', 'In love', '😍'),
    ('cool', 'Cool', '😎'),
    ('wink', 'Cheeky', '😜'),
    ('surprised', 'Surprised', '😮'),
    ('sleepy', 'Sleepy', '😴'),
    ('sad', 'Sad', '😢'),
    ('angry', 'Angry', '😠'),
  ];

  static const backgrounds = <List<Color>>[
    [Color(0xFFFFE3C2), Color(0xFFFFB38A)], // apricot
    [Color(0xFFD9E8FF), Color(0xFF9DBBFF)], // sky
    [Color(0xFFE6DBFF), Color(0xFFB9A2FF)], // lavender
    [Color(0xFFD5F5E3), Color(0xFF8FDDB5)], // mint
    [Color(0xFFFFD6E3), Color(0xFFFF9BB9)], // rose
    [Color(0xFFFFF1B8), Color(0xFFFFD25E)], // marigold
    [Color(0xFF283058), Color(0xFF151A33)], // night
    [Color(0xFFF2F4F7), Color(0xFFD5D9E2)], // cloud
  ];

  static String asset(String char, String mood) => 'assets/buddies/${char}_$mood.webp';

  static String charName(String key) => chars.firstWhere((c) => c.$1 == key, orElse: () => chars.first).$2;
  static (String, String, String) mood(String key) => moods.firstWhere((m) => m.$1 == key, orElse: () => moods.first);

  // ---------------------------------------------------------------- the person's own Buddy (on this phone)

  static final pick = ValueNotifier<BuddyPick?>(null);
  static const _pref = 'buddy3d.pick';

  static Future<void> load() async {
    final s = (await SharedPreferences.getInstance()).getString(_pref);
    pick.value = s == null ? null : BuddyPick.parse(s);
  }

  static Future<void> save(BuddyPick p) async {
    pick.value = p;
    await (await SharedPreferences.getInstance()).setString(_pref, p.toString());
  }

  // ---------------------------------------------------------------- stickers

  /// Sticker keys look like "b_momo_laugh" (the server accepts [a-z0-9_]{1,32}).
  static String stickerKey(String char, String mood) => 'b_${char}_$mood';

  static (String, String)? parseSticker(String? key) {
    if (key == null || !key.startsWith('b_')) return null;
    final rest = key.substring(2);
    for (final c in chars) {
      if (rest.startsWith('${c.$1}_')) {
        final m = rest.substring(c.$1.length + 1);
        if (moods.any((x) => x.$1 == m)) return (c.$1, m);
      }
    }
    return null;
  }

  /// What older apps and notifications show instead of the picture.
  static String stickerFallback(String char, String mood) {
    final c = chars.firstWhere((x) => x.$1 == char);
    final md = Buddies.mood(mood);
    return '${md.$3} ${c.$2}: ${md.$2}';
  }

  // ---------------------------------------------------------------- the profile picture

  /// The Buddy on its background as a square PNG (the app shows avatars in a circle).
  static Future<Uint8List> avatarPng(BuddyPick p, {int size = 640}) async {
    final data = await rootBundle.load(asset(p.char, p.mood));
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: size);
    final img = (await codec.getNextFrame()).image;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final s = size.toDouble();
    final cols = backgrounds[p.bg.clamp(0, backgrounds.length - 1)];
    c.drawRect(Rect.fromLTWH(0, 0, s, s),
        Paint()..shader = ui.Gradient.radial(Offset(s * 0.42, s * 0.32), s * 0.85, cols));
    // soft glow behind the character
    c.drawCircle(Offset(s / 2, s * 0.48), s * 0.36, Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
    final inset = s * 0.04;
    paintImage(canvas: c, rect: Rect.fromLTWH(inset, inset * 1.6, s - inset * 2, s - inset * 2), image: img, filterQuality: FilterQuality.high);
    final out = await rec.endRecording().toImage(size, size);
    final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }
}

class BuddyPick {
  const BuddyPick(this.char, this.mood, this.bg);
  final String char;
  final String mood;
  final int bg;

  BuddyPick copyWith({String? char, String? mood, int? bg}) => BuddyPick(char ?? this.char, mood ?? this.mood, bg ?? this.bg);

  @override
  String toString() => '$char|$mood|$bg';

  static BuddyPick? parse(String s) {
    final p = s.split('|');
    if (p.length != 3) return null;
    return BuddyPick(p[0], p[1], int.tryParse(p[2]) ?? 0);
  }
}

/// A Buddy picture with a gentle idle bob, like it's breathing.
class BuddyImage extends StatefulWidget {
  const BuddyImage(this.char, this.mood, {super.key, this.size = 100, this.alive = false});
  final String char;
  final String mood;
  final double size;
  final bool alive;

  @override
  State<BuddyImage> createState() => _BuddyImageState();
}

class _BuddyImageState extends State<BuddyImage> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void initState() {
    super.initState();
    if (widget.alive) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = Image.asset(Buddies.asset(widget.char, widget.mood),
        width: widget.size, height: widget.size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true);
    if (!widget.alive) return img;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final t = Curves.easeInOut.transform(_c.value);
        // squash and stretch: a little taller as it rises, a little wider as it settles
        return Transform.translate(
          offset: Offset(0, -widget.size * 0.025 * t),
          child: Transform.scale(scaleX: 1 + 0.012 * (1 - t), scaleY: 1 + 0.014 * t, alignment: Alignment.bottomCenter, child: child),
        );
      },
      child: img,
    );
  }
}

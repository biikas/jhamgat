import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'chat_scenes.dart';
import 'theme.dart';

/// A chat's shared look. Everyone in the chat sees the same theme; anyone can change it.
class ChatTheme {
  /// The accent for text and thin lines: in dark mode a dark accent (deep red, navy...) is lifted so dates,
  /// links and names stay readable on the dark chat.
  Color get ink {
    if (!C.dark || dark) return accent;
    final h = HSLColor.fromColor(accent);
    return h.lightness >= 0.68 ? accent : h.withLightness(0.72).toColor();
  }

  const ChatTheme(this.key, this.label, this.emoji, this.background, this.bubble, this.accent, this.pattern, [this.group = 'Festivals'])
      : scene = null,
        dark = false;

  /// A moving scene, painted live behind the messages (see chat_scenes.dart).
  const ChatTheme.live(this.key, this.label, this.emoji, this.background, this.bubble, this.accent, this.scene, {this.dark = false})
      : pattern = const [],
        group = 'Moving';
  final String key;

  /// The animated scene's name, for moving themes.
  final String? scene;

  /// Dark scenes: what sits straight on the background (day labels, empty chat) turns light.
  final bool dark;

  /// Section in the picker: Festivals, Nepal, Moods, Seasons, Fun.
  final String group;
  final String label;
  final String emoji;
  final List<Color> background;

  /// My own bubbles.
  final Color bubble;
  final Color accent;

  /// Emoji scattered faintly behind the messages.
  final List<String> pattern;

  static ChatTheme get classic => ChatTheme('classic', 'Classic', '💬', [C.bg, C.bg], C.accentSoft, C.accent, [], 'Classic');

  static const groups = ['Moving', 'Classic', 'Festivals', 'Nepal', 'Moods', 'Seasons', 'Fun'];

  static List<ChatTheme> get all => <ChatTheme>[
    classic,
    // Moving scenes
    ChatTheme.live('live_himal', 'Himalayan Dawn', '🏔️', [Color(0xFFAFC0EE), C.lt(0xFFFBE4CF)], C.lt(0xFFE4DDFB), Color(0xFF5B4FA8), 'himal'),
    ChatTheme.live('live_diyo', 'Diyo Night', '🪔', [Color(0xFF170D2B), Color(0xFF4A1828)], C.lt(0xFFFFE1A6), Color(0xFFE8912D), 'diyo', dark: true),
    ChatTheme.live('live_stars', 'Starfall', '🌠', [Color(0xFF060A18), Color(0xFF24204A)], C.lt(0xFFDCE3FF), Color(0xFF6F7DF2), 'stars', dark: true),
    ChatTheme.live('live_aurora', 'Aurora', '🌌', [Color(0xFF03111A), Color(0xFF151A3A)], C.lt(0xFFC9F7E6), Color(0xFF14A37F), 'aurora', dark: true),
    ChatTheme.live('live_monsoon', 'Monsoon Window', '🌧️', [Color(0xFF5B6E86), Color(0xFFB4C1CE)], C.lt(0xFFDDE7F2), Color(0xFF3E5A7A), 'monsoon', dark: true),
    ChatTheme.live('live_gurans', 'Lali Gurans', '🌺', [C.lt(0xFFFFF4EF), C.lt(0xFFF7EEE4)], C.lt(0xFFFAD3D8), Color(0xFFC81D3A), 'gurans'),
    ChatTheme.live('live_holi', 'Holi Colours', '🎨', [C.lt(0xFFFFE3F0), C.lt(0xFFE3F8FD)], C.lt(0xFFFFE4A6), Color(0xFFD6337A), 'holi'),
    ChatTheme.live('live_snow', 'Jaado Snow', '❄️', [C.lt(0xFFD7E6F6), C.lt(0xFFFFFFFF)], C.lt(0xFFD6E8FA), Color(0xFF2F6DB5), 'snow'),
    ChatTheme.live('live_lake', 'Phewa Sunset', '🛶', [Color(0xFFF6A46C), Color(0xFF1E2448)], C.lt(0xFFFFE2BE), Color(0xFFE07A3F), 'lake', dark: true),
    ChatTheme.live('live_flags', 'Prayer Flags', '🎏', [C.lt(0xFFBFDDF8), C.lt(0xFFF6FAFE)], C.lt(0xFFD5E7FA), Color(0xFF1E5BC6), 'flags'),
    ChatTheme.live('live_kites', 'Dashain Kites', '🪁', [Color(0xFF9FD0F5), C.lt(0xFFFFE6C7)], C.lt(0xFFFFE0B8), Color(0xFFE07A16), 'kites'),
    ChatTheme.live('live_fireflies', 'Jun-kiri', '🌿', [Color(0xFF071512), Color(0xFF13321F)], C.lt(0xFFE6F7B8), Color(0xFF6E9E1E), 'fireflies', dark: true),
    ChatTheme('minimal', 'Minimal', '◻️', [C.lt(0xFFFFFFFF), C.lt(0xFFF2F2F2)], C.lt(0xFFE4E4E4), Color(0xFF212121), [], 'Classic'),
    ChatTheme('ocean', 'Ocean Blue', '🫧', [C.lt(0xFFE3F2FD), C.lt(0xFFF5FAFF)], C.lt(0xFFC9E3FB), Color(0xFF1565C0), [], 'Classic'),
    ChatTheme('blush', 'Blush', '🌷', [C.lt(0xFFFFF0F5), C.lt(0xFFFFF8FB)], C.lt(0xFFFBD3E4), Color(0xFFC2185B), [], 'Classic'),
    // Festivals
    ChatTheme('dashain', 'Dashain', '🪁', [C.lt(0xFFFFF3E3), C.lt(0xFFFFE1D2)], C.lt(0xFFFFD3B5), Color(0xFFE8590C), ['🪁', '🌾']),
    ChatTheme('tihar', 'Tihar', '🪔', [C.lt(0xFFFFF7DD), C.lt(0xFFF6E2FA)], C.lt(0xFFF0D7FA), Color(0xFF8E24AA), ['🪔', '🌼', '✨']),
    ChatTheme('holi', 'Holi', '🎨', [C.lt(0xFFE6F2FF), C.lt(0xFFFFE4F1)], C.lt(0xFFFFD1E8), Color(0xFFD81B60), ['🎨', '💦', '🌈']),
    ChatTheme('teej', 'Teej', '💚', [C.lt(0xFFFFEAEF), C.lt(0xFFE9F7EC)], C.lt(0xFFF8D5E1), Color(0xFFC2185B), ['💃', '💚', '🌿']),
    ChatTheme('chhath', 'Chhath', '🌅', [C.lt(0xFFFFF1D6), C.lt(0xFFFFE0CC)], C.lt(0xFFFFDDB0), Color(0xFFE65100), ['🌅', '🍌', '🪔']),
    ChatTheme('losar', 'Losar', '🐉', [C.lt(0xFFFFF3E0), C.lt(0xFFFFEBEE)], C.lt(0xFFFFCDD2), Color(0xFFB71C1C), ['🐉', '🏮', '🎊']),
    ChatTheme('nayabarsha', 'Naya Barsha', '🎉', [C.lt(0xFFEDE7F6), C.lt(0xFFFFF8E1)], C.lt(0xFFD9CCF0), Color(0xFF5E35B1), ['🎉', '🎆', '🥳']),
    ChatTheme('indrajatra', 'Indra Jatra', '🎭', [C.lt(0xFFFFF8E1), C.lt(0xFFFFE6E6)], C.lt(0xFFFFE08A), Color(0xFFC62828), ['🎭', '🥁', '🛕']),
    ChatTheme('christmas', 'Christmas', '🎄', [C.lt(0xFFEAF6EC), C.lt(0xFFFFEFEF)], C.lt(0xFFCDEBD2), Color(0xFF2E7D32), ['🎄', '🎁', '⭐']),
    // Nepal
    ChatTheme('himal', 'Himalaya', '🏔️', [C.lt(0xFFE6F0FB), C.lt(0xFFFFFFFF)], C.lt(0xFFD2E4FB), Color(0xFF1565C0), ['🏔️', '☁️'], 'Nepal'),
    ChatTheme('laligurans', 'Lali Gurans', '🌺', [C.lt(0xFFFDEBEE), C.lt(0xFFFFF6F7)], C.lt(0xFFFAD2D7), Color(0xFFC62828), ['🌺', '🍃'], 'Nepal'),
    ChatTheme('momo', 'Momo & Chiya', '🥟', [C.lt(0xFFFFF7EC), C.lt(0xFFFCEBD5)], C.lt(0xFFFAE0BE), Color(0xFFB26A00), ['🥟', '☕', '🌶️'], 'Nepal'),
    ChatTheme('phewa', 'Phewa Lake', '🛶', [C.lt(0xFFE0F7FA), C.lt(0xFFE8F5E9)], C.lt(0xFFBEEDF3), Color(0xFF00838F), ['🛶', '🏞️', '🐟'], 'Nepal'),
    ChatTheme('everest', 'Everest Base', '🧗', [C.lt(0xFFECEFF1), C.lt(0xFFE3F2FD)], C.lt(0xFFD5DEE3), Color(0xFF37474F), ['🧗', '⛺', '❄️'], 'Nepal'),
    ChatTheme('chitwan', 'Chitwan Safari', '🦏', [C.lt(0xFFF1F8E9), C.lt(0xFFFFF8E1)], C.lt(0xFFDCEDC8), Color(0xFF558B2F), ['🦏', '🐘', '🌴'], 'Nepal'),
    ChatTheme('thamel', 'Thamel Nights', '🎸', [C.lt(0xFFF3E5F5), C.lt(0xFFE8EAF6)], C.lt(0xFFE6CBEB), Color(0xFF6A1B9A), ['🎸', '🎶', '🌙'], 'Nepal'),
    ChatTheme('dalbhat', 'Dal Bhat Power', '🍛', [C.lt(0xFFFFFDE7), C.lt(0xFFFFF3E0)], C.lt(0xFFFFF29A), Color(0xFFE65100), ['🍛', '🥬', '💪'], 'Nepal'),
    ChatTheme('swayambhu', 'Swayambhu', '🛕', [C.lt(0xFFFFF8E1), C.lt(0xFFFFFDE7)], C.lt(0xFFFFE3B3), Color(0xFFEF6C00), ['🛕', '🐒', '🙏'], 'Nepal'),
    ChatTheme('lumbini', 'Lumbini Peace', '☮️', [C.lt(0xFFFFFBF0), C.lt(0xFFF3F8EE)], C.lt(0xFFF2E6C6), Color(0xFF8D6E63), ['🪷', '☮️', '🕊️'], 'Nepal'),
    ChatTheme('mustang', 'Mustang Desert', '🐎', [C.lt(0xFFFBEFE3), C.lt(0xFFF4E2CF)], C.lt(0xFFEFD2B4), Color(0xFF8D4F1E), ['🐎', '🏜️', '🏯'], 'Nepal'),
    // Moods
    ChatTheme('mayalu', 'Mayalu', '💕', [C.lt(0xFFFFF0F5), C.lt(0xFFFCE4EC)], Color(0xFFF8BBD0), Color(0xFFD81B60), ['💕', '💌', '🌹'], 'Moods'),
    ChatTheme('chill', 'Chill Vibes', '🌊', [C.lt(0xFFE0F2F1), C.lt(0xFFE1F5FE)], C.lt(0xFFB3E5FC), Color(0xFF0277BD), ['🌊', '🐚', '🏄'], 'Moods'),
    ChatTheme('night', 'Night Sky', '🌙', [C.lt(0xFFE8EAF6), C.lt(0xFFD9D1F0)], Color(0xFFC5CAE9), Color(0xFF283593), ['🌙', '⭐', '✨'], 'Moods'),
    ChatTheme('galaxy', 'Galaxy', '🪐', [C.lt(0xFFEDE7F6), C.lt(0xFFE1F5FE), C.lt(0xFFFCE4EC)], C.lt(0xFFD7CCF3), Color(0xFF4527A0), ['🪐', '🌌', '☄️'], 'Moods'),
    ChatTheme('goldenhour', 'Golden Hour', '🌇', [C.lt(0xFFFFF3E0), C.lt(0xFFFFE0B2), C.lt(0xFFFCE4EC)], C.lt(0xFFFFCCBC), Color(0xFFD84315), ['🌇', '🧡', '☀️'], 'Moods'),
    ChatTheme('zen', 'Zen', '🍃', [C.lt(0xFFF1F8F4), C.lt(0xFFFAFAF5)], C.lt(0xFFD7EDDF), Color(0xFF2E7D5B), ['🍃', '🪷', '🫖'], 'Moods'),
    ChatTheme('sunshine', 'Sunshine', '🌻', [C.lt(0xFFFFFDE7), C.lt(0xFFFFF9C4)], C.lt(0xFFFFF176), Color(0xFFF9A825), ['🌻', '☀️', '😊'], 'Moods'),
    ChatTheme('aurora', 'Aurora', '🌈', [C.lt(0xFFE0F7FA), C.lt(0xFFEDE7F6), C.lt(0xFFE8F5E9)], C.lt(0xFFB2EBF2), Color(0xFF00897B), ['🌈', '✨', '💫'], 'Moods'),
    // Seasons
    ChatTheme('basanta', 'Basanta', '🌸', [C.lt(0xFFFCE4EC), C.lt(0xFFF1F8E9)], Color(0xFFF8BBD0), Color(0xFFAD1457), ['🌸', '🦋', '🌱'], 'Seasons'),
    ChatTheme('monsoon', 'Monsoon', '☔', [C.lt(0xFFE3F2FD), C.lt(0xFFECEFF1)], C.lt(0xFFBBDEFB), Color(0xFF1565C0), ['☔', '🌧️', '🐸'], 'Seasons'),
    ChatTheme('sharad', 'Sharad Sky', '☁️', [C.lt(0xFFE1F5FE), C.lt(0xFFFFFFFF)], C.lt(0xFFC9EBFB), Color(0xFF0288D1), ['☁️', '🪁', '🌾'], 'Seasons'),
    ChatTheme('jaado', 'Jaado', '❄️', [C.lt(0xFFF5FBFF), C.lt(0xFFE3F2FD)], C.lt(0xFFDCEFFC), Color(0xFF0277BD), ['❄️', '🧣', '☕'], 'Seasons'),
    ChatTheme('garmi', 'Garmi', '🍉', [C.lt(0xFFFFF3E0), C.lt(0xFFE8F5E9)], C.lt(0xFFFFD8B0), Color(0xFFE64A19), ['🍉', '🥭', '🕶️'], 'Seasons'),
    // Fun
    ChatTheme('party', 'Party', '🥳', [C.lt(0xFFF3E5F5), C.lt(0xFFE1F5FE)], Color(0xFFE1BEE7), Color(0xFF8E24AA), ['🥳', '🎈', '🎊'], 'Fun'),
    ChatTheme('cricket', 'Cricket', '🏏', [C.lt(0xFFE8F5E9), C.lt(0xFFF1F8E9)], C.lt(0xFFC8E6C9), Color(0xFF2E7D32), ['🏏', '🏆', '🇳🇵'], 'Fun'),
    ChatTheme('football', 'Football', '⚽', [C.lt(0xFFE8F5E9), C.lt(0xFFFFFFFF)], C.lt(0xFFC5E1A5), Color(0xFF33691E), ['⚽', '🥅', '🏟️'], 'Fun'),
    ChatTheme('roadtrip', 'Road Trip', '🚙', [C.lt(0xFFE3F2FD), C.lt(0xFFFFF3E0)], C.lt(0xFFFFE0B2), Color(0xFFEF6C00), ['🚙', '🗺️', '⛰️'], 'Fun'),
    ChatTheme('study', 'Study Gang', '📚', [C.lt(0xFFFAFAFA), C.lt(0xFFEDE7F6)], C.lt(0xFFD9CEF0), Color(0xFF4527A0), ['📚', '✏️', '💡'], 'Fun'),
    ChatTheme('paisa', 'Paisa Mode', '💸', [C.lt(0xFFE8F5E9), C.lt(0xFFE0F2F1)], C.lt(0xFFB2DFDB), Color(0xFF00695C), ['💸', '💰', '🪙'], 'Fun'),
    ChatTheme('pets', 'Kukur & Biralo', '🐶', [C.lt(0xFFFFF8E1), C.lt(0xFFF3E5F5)], C.lt(0xFFFFE0B2), Color(0xFF6D4C41), ['🐶', '🐱', '🐾'], 'Fun'),
    ChatTheme('gaming', 'Gaming', '🎮', [C.lt(0xFFEDE7F6), C.lt(0xFFE0F7FA)], Color(0xFFD1C4E9), Color(0xFF512DA8), ['🎮', '👾', '🕹️'], 'Fun'),
    ChatTheme('music', 'Music', '🎧', [C.lt(0xFFFCE4EC), C.lt(0xFFEDE7F6)], C.lt(0xFFF3C6DC), Color(0xFFAD1457), ['🎧', '🎵', '🎤'], 'Fun'),
    ChatTheme('foodie', 'Foodie', '🍕', [C.lt(0xFFFFF8E1), C.lt(0xFFFFEBEE)], C.lt(0xFFFFE0A3), Color(0xFFD84315), ['🍕', '🍔', '🍩'], 'Fun'),
    ChatTheme('retro', 'Retro Pop', '📼', [C.lt(0xFFFFFDE7), C.lt(0xFFE0F7FA)], C.lt(0xFFFFF176), Color(0xFF00897B), ['📼', '🕹️', '💾'], 'Fun'),
  ];

  static ChatTheme of(String? key) {
    for (final t in all) {
      if (t.key == key) return t;
    }
    return classic;
  }
}

/// The chat background: the theme's gradient with its emoji tiled very faintly behind the messages.
class ChatBackdrop extends StatelessWidget {
  const ChatBackdrop({super.key, required this.theme, required this.child});
  final ChatTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    if (t.scene != null) {
      return Stack(children: [
        Positioned.fill(child: ExcludeSemantics(child: IgnorePointer(child: LiveScene(scene: t.scene!)))),
        Positioned.fill(child: child),
      ]);
    }
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: t.background)),
      child: Stack(children: [
        if (t.pattern.isNotEmpty)
          Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(child: _PatternLayer(pattern: t.pattern)))),
        Positioned.fill(child: child),
      ]),
    );
  }
}

/// The faint emoji tiles, drawn once into a picture. Drawing dozens of see-through emoji on every frame made
/// scrolling slow on themed chats.
class _PatternLayer extends StatefulWidget {
  const _PatternLayer({required this.pattern});
  final List<String> pattern;

  @override
  State<_PatternLayer> createState() => _PatternLayerState();
}

class _PatternLayerState extends State<_PatternLayer> {
  ui.Image? _img;
  String _made = '';

  @override
  void dispose() {
    _img?.dispose();
    super.dispose();
  }

  ui.Image _paint(Size size, double ratio) {
    const cell = 74.0;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(ratio);
    c.saveLayer(Offset.zero & size, Paint()..color = const Color.fromRGBO(0, 0, 0, 0.09));
    final cols = (size.width / cell).ceil() + 1, rows = (size.height / cell).ceil() + 1;
    final painters = <String, TextPainter>{};
    for (var r = 0; r < rows; r++) {
      for (var col = 0; col < cols; col++) {
        final e = widget.pattern[(r + col) % widget.pattern.length];
        final tp = painters[e] ??= (TextPainter(text: TextSpan(text: e, style: const TextStyle(fontSize: 26)), textDirection: TextDirection.ltr)..layout());
        c.save();
        c.translate(col * cell + (r.isOdd ? cell / 2 : 0) - 14 + tp.width / 2, r * cell + tp.height / 2);
        c.rotate(((r * 7 + col * 3) % 5 - 2) * 0.18);
        tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
        c.restore();
      }
    }
    c.restore();
    for (final tp in painters.values) {
      tp.dispose();
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync((size.width * ratio).ceil(), (size.height * ratio).ceil());
    pic.dispose();
    return img;
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    // Drawn for the whole screen, so the keyboard opening (which shrinks the chat) doesn't redraw it.
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) return const SizedBox.shrink();
    final key = '${widget.pattern.join()}|${size.width.round()}x${size.height.round()}|$ratio';
    if (key != _made) {
      _img?.dispose();
      _img = _paint(size, ratio);
      _made = key;
    }
    return ClipRect(child: RawImage(image: _img, scale: ratio, fit: BoxFit.none, alignment: Alignment.topLeft));
  }
}

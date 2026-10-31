import 'package:flutter/material.dart';

import 'theme.dart';

/// A chat's shared look. Everyone in the chat sees the same theme; anyone can change it.
class ChatTheme {
  const ChatTheme(this.key, this.label, this.emoji, this.background, this.bubble, this.accent, this.pattern, [this.group = 'Festivals']);
  final String key;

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

  static const classic = ChatTheme('classic', 'Classic', '💬', [C.bg, C.bg], C.accentSoft, C.accent, [], 'Classic');

  static const groups = ['Classic', 'Festivals', 'Nepal', 'Moods', 'Seasons', 'Fun'];

  static const all = <ChatTheme>[
    classic,
    ChatTheme('minimal', 'Minimal', '◻️', [Color(0xFFFFFFFF), Color(0xFFF2F2F2)], Color(0xFFE4E4E4), Color(0xFF212121), [], 'Classic'),
    ChatTheme('ocean', 'Ocean Blue', '🫧', [Color(0xFFE3F2FD), Color(0xFFF5FAFF)], Color(0xFFC9E3FB), Color(0xFF1565C0), [], 'Classic'),
    ChatTheme('blush', 'Blush', '🌷', [Color(0xFFFFF0F5), Color(0xFFFFF8FB)], Color(0xFFFBD3E4), Color(0xFFC2185B), [], 'Classic'),
    // Festivals
    ChatTheme('dashain', 'Dashain', '🪁', [Color(0xFFFFF3E3), Color(0xFFFFE1D2)], Color(0xFFFFD3B5), Color(0xFFE8590C), ['🪁', '🌾']),
    ChatTheme('tihar', 'Tihar', '🪔', [Color(0xFFFFF7DD), Color(0xFFF6E2FA)], Color(0xFFF0D7FA), Color(0xFF8E24AA), ['🪔', '🌼', '✨']),
    ChatTheme('holi', 'Holi', '🎨', [Color(0xFFE6F2FF), Color(0xFFFFE4F1)], Color(0xFFFFD1E8), Color(0xFFD81B60), ['🎨', '💦', '🌈']),
    ChatTheme('teej', 'Teej', '💚', [Color(0xFFFFEAEF), Color(0xFFE9F7EC)], Color(0xFFF8D5E1), Color(0xFFC2185B), ['💃', '💚', '🌿']),
    ChatTheme('chhath', 'Chhath', '🌅', [Color(0xFFFFF1D6), Color(0xFFFFE0CC)], Color(0xFFFFDDB0), Color(0xFFE65100), ['🌅', '🍌', '🪔']),
    ChatTheme('losar', 'Losar', '🐉', [Color(0xFFFFF3E0), Color(0xFFFFEBEE)], Color(0xFFFFCDD2), Color(0xFFB71C1C), ['🐉', '🏮', '🎊']),
    ChatTheme('nayabarsha', 'Naya Barsha', '🎉', [Color(0xFFEDE7F6), Color(0xFFFFF8E1)], Color(0xFFD9CCF0), Color(0xFF5E35B1), ['🎉', '🎆', '🥳']),
    ChatTheme('indrajatra', 'Indra Jatra', '🎭', [Color(0xFFFFF8E1), Color(0xFFFFE6E6)], Color(0xFFFFE08A), Color(0xFFC62828), ['🎭', '🥁', '🛕']),
    ChatTheme('christmas', 'Christmas', '🎄', [Color(0xFFEAF6EC), Color(0xFFFFEFEF)], Color(0xFFCDEBD2), Color(0xFF2E7D32), ['🎄', '🎁', '⭐']),
    // Nepal
    ChatTheme('himal', 'Himalaya', '🏔️', [Color(0xFFE6F0FB), Color(0xFFFFFFFF)], Color(0xFFD2E4FB), Color(0xFF1565C0), ['🏔️', '☁️'], 'Nepal'),
    ChatTheme('laligurans', 'Lali Gurans', '🌺', [Color(0xFFFDEBEE), Color(0xFFFFF6F7)], Color(0xFFFAD2D7), Color(0xFFC62828), ['🌺', '🍃'], 'Nepal'),
    ChatTheme('momo', 'Momo & Chiya', '🥟', [Color(0xFFFFF7EC), Color(0xFFFCEBD5)], Color(0xFFFAE0BE), Color(0xFFB26A00), ['🥟', '☕', '🌶️'], 'Nepal'),
    ChatTheme('phewa', 'Phewa Lake', '🛶', [Color(0xFFE0F7FA), Color(0xFFE8F5E9)], Color(0xFFBEEDF3), Color(0xFF00838F), ['🛶', '🏞️', '🐟'], 'Nepal'),
    ChatTheme('everest', 'Everest Base', '🧗', [Color(0xFFECEFF1), Color(0xFFE3F2FD)], Color(0xFFD5DEE3), Color(0xFF37474F), ['🧗', '⛺', '❄️'], 'Nepal'),
    ChatTheme('chitwan', 'Chitwan Safari', '🦏', [Color(0xFFF1F8E9), Color(0xFFFFF8E1)], Color(0xFFDCEDC8), Color(0xFF558B2F), ['🦏', '🐘', '🌴'], 'Nepal'),
    ChatTheme('thamel', 'Thamel Nights', '🎸', [Color(0xFFF3E5F5), Color(0xFFE8EAF6)], Color(0xFFE6CBEB), Color(0xFF6A1B9A), ['🎸', '🎶', '🌙'], 'Nepal'),
    ChatTheme('dalbhat', 'Dal Bhat Power', '🍛', [Color(0xFFFFFDE7), Color(0xFFFFF3E0)], Color(0xFFFFF29A), Color(0xFFE65100), ['🍛', '🥬', '💪'], 'Nepal'),
    ChatTheme('swayambhu', 'Swayambhu', '🛕', [Color(0xFFFFF8E1), Color(0xFFFFFDE7)], Color(0xFFFFE3B3), Color(0xFFEF6C00), ['🛕', '🐒', '🙏'], 'Nepal'),
    ChatTheme('lumbini', 'Lumbini Peace', '☮️', [Color(0xFFFFFBF0), Color(0xFFF3F8EE)], Color(0xFFF2E6C6), Color(0xFF8D6E63), ['🪷', '☮️', '🕊️'], 'Nepal'),
    ChatTheme('mustang', 'Mustang Desert', '🐎', [Color(0xFFFBEFE3), Color(0xFFF4E2CF)], Color(0xFFEFD2B4), Color(0xFF8D4F1E), ['🐎', '🏜️', '🏯'], 'Nepal'),
    // Moods
    ChatTheme('mayalu', 'Mayalu', '💕', [Color(0xFFFFF0F5), Color(0xFFFCE4EC)], Color(0xFFF8BBD0), Color(0xFFD81B60), ['💕', '💌', '🌹'], 'Moods'),
    ChatTheme('chill', 'Chill Vibes', '🌊', [Color(0xFFE0F2F1), Color(0xFFE1F5FE)], Color(0xFFB3E5FC), Color(0xFF0277BD), ['🌊', '🐚', '🏄'], 'Moods'),
    ChatTheme('night', 'Night Sky', '🌙', [Color(0xFFE8EAF6), Color(0xFFD9D1F0)], Color(0xFFC5CAE9), Color(0xFF283593), ['🌙', '⭐', '✨'], 'Moods'),
    ChatTheme('galaxy', 'Galaxy', '🪐', [Color(0xFFEDE7F6), Color(0xFFE1F5FE), Color(0xFFFCE4EC)], Color(0xFFD7CCF3), Color(0xFF4527A0), ['🪐', '🌌', '☄️'], 'Moods'),
    ChatTheme('goldenhour', 'Golden Hour', '🌇', [Color(0xFFFFF3E0), Color(0xFFFFE0B2), Color(0xFFFCE4EC)], Color(0xFFFFCCBC), Color(0xFFD84315), ['🌇', '🧡', '☀️'], 'Moods'),
    ChatTheme('zen', 'Zen', '🍃', [Color(0xFFF1F8F4), Color(0xFFFAFAF5)], Color(0xFFD7EDDF), Color(0xFF2E7D5B), ['🍃', '🪷', '🫖'], 'Moods'),
    ChatTheme('sunshine', 'Sunshine', '🌻', [Color(0xFFFFFDE7), Color(0xFFFFF9C4)], Color(0xFFFFF176), Color(0xFFF9A825), ['🌻', '☀️', '😊'], 'Moods'),
    ChatTheme('aurora', 'Aurora', '🌈', [Color(0xFFE0F7FA), Color(0xFFEDE7F6), Color(0xFFE8F5E9)], Color(0xFFB2EBF2), Color(0xFF00897B), ['🌈', '✨', '💫'], 'Moods'),
    // Seasons
    ChatTheme('basanta', 'Basanta', '🌸', [Color(0xFFFCE4EC), Color(0xFFF1F8E9)], Color(0xFFF8BBD0), Color(0xFFAD1457), ['🌸', '🦋', '🌱'], 'Seasons'),
    ChatTheme('monsoon', 'Monsoon', '☔', [Color(0xFFE3F2FD), Color(0xFFECEFF1)], Color(0xFFBBDEFB), Color(0xFF1565C0), ['☔', '🌧️', '🐸'], 'Seasons'),
    ChatTheme('sharad', 'Sharad Sky', '☁️', [Color(0xFFE1F5FE), Color(0xFFFFFFFF)], Color(0xFFC9EBFB), Color(0xFF0288D1), ['☁️', '🪁', '🌾'], 'Seasons'),
    ChatTheme('jaado', 'Jaado', '❄️', [Color(0xFFF5FBFF), Color(0xFFE3F2FD)], Color(0xFFDCEFFC), Color(0xFF0277BD), ['❄️', '🧣', '☕'], 'Seasons'),
    ChatTheme('garmi', 'Garmi', '🍉', [Color(0xFFFFF3E0), Color(0xFFE8F5E9)], Color(0xFFFFD8B0), Color(0xFFE64A19), ['🍉', '🥭', '🕶️'], 'Seasons'),
    // Fun
    ChatTheme('party', 'Party', '🥳', [Color(0xFFF3E5F5), Color(0xFFE1F5FE)], Color(0xFFE1BEE7), Color(0xFF8E24AA), ['🥳', '🎈', '🎊'], 'Fun'),
    ChatTheme('cricket', 'Cricket', '🏏', [Color(0xFFE8F5E9), Color(0xFFF1F8E9)], Color(0xFFC8E6C9), Color(0xFF2E7D32), ['🏏', '🏆', '🇳🇵'], 'Fun'),
    ChatTheme('football', 'Football', '⚽', [Color(0xFFE8F5E9), Color(0xFFFFFFFF)], Color(0xFFC5E1A5), Color(0xFF33691E), ['⚽', '🥅', '🏟️'], 'Fun'),
    ChatTheme('roadtrip', 'Road Trip', '🚙', [Color(0xFFE3F2FD), Color(0xFFFFF3E0)], Color(0xFFFFE0B2), Color(0xFFEF6C00), ['🚙', '🗺️', '⛰️'], 'Fun'),
    ChatTheme('study', 'Study Gang', '📚', [Color(0xFFFAFAFA), Color(0xFFEDE7F6)], Color(0xFFD9CEF0), Color(0xFF4527A0), ['📚', '✏️', '💡'], 'Fun'),
    ChatTheme('paisa', 'Paisa Mode', '💸', [Color(0xFFE8F5E9), Color(0xFFE0F2F1)], Color(0xFFB2DFDB), Color(0xFF00695C), ['💸', '💰', '🪙'], 'Fun'),
    ChatTheme('pets', 'Kukur & Biralo', '🐶', [Color(0xFFFFF8E1), Color(0xFFF3E5F5)], Color(0xFFFFE0B2), Color(0xFF6D4C41), ['🐶', '🐱', '🐾'], 'Fun'),
    ChatTheme('gaming', 'Gaming', '🎮', [Color(0xFFEDE7F6), Color(0xFFE0F7FA)], Color(0xFFD1C4E9), Color(0xFF512DA8), ['🎮', '👾', '🕹️'], 'Fun'),
    ChatTheme('music', 'Music', '🎧', [Color(0xFFFCE4EC), Color(0xFFEDE7F6)], Color(0xFFF3C6DC), Color(0xFFAD1457), ['🎧', '🎵', '🎤'], 'Fun'),
    ChatTheme('foodie', 'Foodie', '🍕', [Color(0xFFFFF8E1), Color(0xFFFFEBEE)], Color(0xFFFFE0A3), Color(0xFFD84315), ['🍕', '🍔', '🍩'], 'Fun'),
    ChatTheme('retro', 'Retro Pop', '📼', [Color(0xFFFFFDE7), Color(0xFFE0F7FA)], Color(0xFFFFF176), Color(0xFF00897B), ['📼', '🕹️', '💾'], 'Fun'),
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
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: t.background)),
      child: Stack(children: [
        if (t.pattern.isNotEmpty)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: ExcludeSemantics(
                  child: LayoutBuilder(builder: (context, box) {
                    const cell = 74.0;
                    final cols = (box.maxWidth / cell).ceil() + 1;
                    final rows = (box.maxHeight / cell).ceil() + 1;
                    return ClipRect(
                      child: Stack(children: [
                        for (var r = 0; r < rows; r++)
                          for (var c = 0; c < cols; c++)
                            Positioned(
                              left: c * cell + (r.isOdd ? cell / 2 : 0) - 14,
                              top: r * cell,
                              child: Transform.rotate(
                                angle: ((r * 7 + c * 3) % 5 - 2) * 0.18,
                                child: Opacity(
                                  opacity: 0.09,
                                  child: Text(t.pattern[(r + c) % t.pattern.length], style: const TextStyle(fontSize: 26)),
                                ),
                              ),
                            ),
                      ]),
                    );
                  }),
                ),
              ),
            ),
          ),
        Positioned.fill(child: child),
      ]),
    );
  }
}

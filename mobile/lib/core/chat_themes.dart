import 'package:flutter/material.dart';

import 'theme.dart';

/// A chat's shared look. Everyone in the chat sees the same theme; anyone can change it.
class ChatTheme {
  const ChatTheme(this.key, this.label, this.emoji, this.background, this.bubble, this.accent, this.pattern);
  final String key;
  final String label;
  final String emoji;
  final List<Color> background;

  /// My own bubbles.
  final Color bubble;
  final Color accent;

  /// Emoji scattered faintly behind the messages.
  final List<String> pattern;

  static const classic = ChatTheme('classic', 'Classic', '💬', [C.bg, C.bg], C.accentSoft, C.accent, []);

  static const all = <ChatTheme>[
    classic,
    ChatTheme('dashain', 'Dashain', '🪁', [Color(0xFFFFF3E3), Color(0xFFFFE1D2)], Color(0xFFFFD3B5), Color(0xFFE8590C), ['🪁', '🌾']),
    ChatTheme('tihar', 'Tihar', '🪔', [Color(0xFFFFF7DD), Color(0xFFF6E2FA)], Color(0xFFF0D7FA), Color(0xFF8E24AA), ['🪔', '🌼', '✨']),
    ChatTheme('holi', 'Holi', '🎨', [Color(0xFFE6F2FF), Color(0xFFFFE4F1)], Color(0xFFFFD1E8), Color(0xFFD81B60), ['🎨', '💦', '🌈']),
    ChatTheme('himal', 'Himalaya', '🏔️', [Color(0xFFE6F0FB), Color(0xFFFFFFFF)], Color(0xFFD2E4FB), Color(0xFF1565C0), ['🏔️', '☁️']),
    ChatTheme('laligurans', 'Lali Gurans', '🌺', [Color(0xFFFDEBEE), Color(0xFFFFF6F7)], Color(0xFFFAD2D7), Color(0xFFC62828), ['🌺', '🍃']),
    ChatTheme('teej', 'Teej', '💚', [Color(0xFFFFEAEF), Color(0xFFE9F7EC)], Color(0xFFF8D5E1), Color(0xFFC2185B), ['💃', '💚', '🌿']),
    ChatTheme('momo', 'Momo & Chiya', '🥟', [Color(0xFFFFF7EC), Color(0xFFFCEBD5)], Color(0xFFFAE0BE), Color(0xFFB26A00), ['🥟', '☕', '🌶️']),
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

import 'package:flutter/material.dart';

import 'buddies.dart';
import 'theme.dart';

/// A Nepali sticker: big emoji art with a Devanagari greeting. Sent as its key; the message body keeps a
/// plain-text fallback ("🪁 दशैंको शुभकामना") so older apps and notifications still read well.
class NepaliSticker {
  const NepaliSticker(this.key, this.art, this.nepali, this.english, this.colors);
  final String key;
  final String art;
  final String nepali;
  final String english;
  final List<Color> colors;

  String get fallback => isBuddy ? '$art $nepali: $english' : '$art $nepali';

  static const all = <NepaliSticker>[
    // Dashain
    NepaliSticker('dashain_wish', '🪁🌾', 'दशैंको शुभकामना', 'Happy Dashain', [Color(0xFFFF9A3C), Color(0xFFE5174B)]),
    NepaliSticker('dashain_tika', '🌾🙏', 'टीका लगाउन आउनु है', 'Come for tika', [Color(0xFFE5174B), Color(0xFFB0103A)]),
    NepaliSticker('dashain_kite', '🪁', 'चङ्गा चेट!', 'Kite fight!', [Color(0xFF2F6BFF), Color(0xFF14C79A)]),
    NepaliSticker('dashain_ping', '🎡', 'पिङ खेलौं', 'Let\'s swing', [Color(0xFF7A5AF8), Color(0xFFE6399B)]),
    NepaliSticker('dashain_khasi', '🐐', 'खसी आयो!', 'The goat is here!', [Color(0xFF8D6E63), Color(0xFF5D4037)]),
    NepaliSticker('dashain_dakshina', '💸', 'दक्षिणा कति?', 'How much dakshina?', [Color(0xFF12B76A), Color(0xFF05603A)]),
    // Tihar
    NepaliSticker('tihar_wish', '🪔✨', 'शुभ दीपावली', 'Happy Tihar', [Color(0xFFF5A300), Color(0xFF8E24AA)]),
    NepaliSticker('tihar_deusi', '💃🎶', 'देउसी रे!', 'Deusi re!', [Color(0xFFE6399B), Color(0xFFF5A300)]),
    NepaliSticker('tihar_bhailo', '🎶🪔', 'भैलो!', 'Bhailo!', [Color(0xFF8E24AA), Color(0xFF2F6BFF)]),
    NepaliSticker('tihar_kukur', '🐕🌼', 'कुकुर तिहार', 'Kukur Tihar', [Color(0xFFFFB300), Color(0xFFEF6C00)]),
    NepaliSticker('tihar_bhaitika', '🌈🙏', 'भाइटीकाको शुभकामना', 'Happy Bhai Tika', [Color(0xFFE5174B), Color(0xFF7A5AF8)]),
    // Everyday
    NepaliSticker('namaste', '🙏', 'नमस्ते', 'Namaste', [Color(0xFF0A8F78), Color(0xFF05584A)]),
    NepaliSticker('khana', '🍛', 'खाना खानुभयो?', 'Had your meal?', [Color(0xFFFF8A00), Color(0xFFB93815)]),
    NepaliSticker('chiya', '☕', 'चिया खाऔं', 'Tea time', [Color(0xFF8D6E63), Color(0xFFB26A00)]),
    NepaliSticker('momo', '🥟', 'मम पार्टी!', 'Momo party!', [Color(0xFFFF6B3D), Color(0xFFE6399B)]),
    NepaliSticker('ke_cha', '🤔', 'के छ खबर?', 'What\'s up?', [Color(0xFF2F6BFF), Color(0xFF7A5AF8)]),
    NepaliSticker('dhanyabad', '💐', 'धेरै धन्यवाद', 'Thanks a lot', [Color(0xFFE6399B), Color(0xFFFF8A00)]),
    NepaliSticker('ekdam_ramro', '👌', 'एकदम राम्रो!', 'Awesome!', [Color(0xFF12B76A), Color(0xFF0A8F78)]),
    NepaliSticker('jhamgat', '🎉', 'झमगट टाइम!', 'Jhamgat time!', [Color(0xFF14C79A), Color(0xFF2F6BFF)]),
    NepaliSticker('hisab', '🧾', 'हिसाब मिलाऔं', 'Let\'s settle up', [Color(0xFF3A4255), Color(0xFF111827)]),
    NepaliSticker('paisa', '💰', 'पैसा पठाऊ है!', 'Send the money!', [Color(0xFFF5A300), Color(0xFF12B76A)]),
    // More festivals
    NepaliSticker('holi', '🎨💦', 'होली है!', 'Happy Holi', [Color(0xFFE6399B), Color(0xFF2F6BFF)]),
    NepaliSticker('teej', '💃💚', 'तीजको शुभकामना', 'Happy Teej', [Color(0xFFE5174B), Color(0xFF12B76A)]),
    NepaliSticker('new_year', '🎊🇳🇵', 'नयाँ वर्षको शुभकामना', 'Happy New Year', [Color(0xFFDC143C), Color(0xFF003893)]),
  ];

  /// A Buddy sticker ("b_momo_laugh"): the 3D character's mood instead of emoji art.
  bool get isBuddy => key.startsWith('b_');

  static NepaliSticker buddy(String char, String mood) {
    final m = Buddies.mood(mood);
    return NepaliSticker(Buddies.stickerKey(char, mood), m.$3, Buddies.charName(char), m.$2, const [Color(0x00000000), Color(0x00000000)]);
  }

  static NepaliSticker? byKey(String? key) {
    final b = Buddies.parseSticker(key);
    if (b != null) return buddy(b.$1, b.$2);
    for (final s in all) {
      if (s.key == key) return s;
    }
    return null;
  }
}

/// Emoji picks for Nepali chats, grouped like a keyboard. Stock Unicode emoji, so everyone can see them.
const nepaliEmoji = <(String, String, List<String>)>[
  ('🪁', 'Dashain', ['🪁', '🌾', '🔴', '🐐', '🙏', '💸', '🎡', '🍖', '🍌', '🥥', '🌺', '🏵️', '🛕', '🎋', '✨', '🎊']),
  ('🪔', 'Tihar', ['🪔', '🐕', '🐄', '🐦', '🐂', '🌼', '🏵️', '🎆', '🎇', '🪙', '💡', '🎶', '💃', '🌈', '🍬', '🍩']),
  ('🥟', 'Khana', ['🥟', '🍛', '🍚', '🍵', '☕', '🌶️', '🍜', '🥛', '🍢', '🍗', '🥘', '🍯', '🥭', '🍺', '🧋', '🍲']),
  ('🇳🇵', 'Nepal', ['🇳🇵', '🏔️', '⛰️', '🛕', '🐘', '🦏', '🐅', '🐃', '🌺', '🛺', '🏍️', '🚌', '⛺', '🧗', '🥾', '🌄']),
  ('😀', 'Faces', ['😀', '😂', '🤣', '😊', '😍', '🥰', '😎', '🤔', '😅', '😭', '😡', '🥳', '😴', '🤗', '👍', '👏', '🙌', '💪', '❤️', '🔥', '🎉', '💯', '✅', '👀']),
];

/// The sticker as it appears in chat and in the picker.
class StickerArt extends StatelessWidget {
  const StickerArt(this.sticker, {super.key, this.size = 150});
  final NepaliSticker sticker;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = sticker;
    final b = Buddies.parseSticker(s.key);
    if (b != null) {
      return Semantics(
        label: 'Sticker: ${s.nepali} ${s.english}',
        excludeSemantics: true,
        child: BuddyImage(b.$1, b.$2, size: size),
      );
    }
    final small = size < 110;
    return Semantics(
      label: 'Sticker: ${s.english}',
      excludeSemantics: true,
      child: Container(
        width: size,
        padding: EdgeInsets.symmetric(horizontal: size * 0.07, vertical: size * 0.08),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: s.colors),
          borderRadius: BorderRadius.circular(size * 0.18),
          border: Border.all(color: Colors.white, width: small ? 2 : 3),
          boxShadow: [BoxShadow(color: s.colors.last.withValues(alpha: 0.35), blurRadius: small ? 6 : 14, offset: const Offset(0, 4))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(s.art, style: TextStyle(fontSize: size * 0.3, height: 1.15)),
          SizedBox(height: size * 0.03),
          Text(
            s.nepali,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.105, height: 1.2,
                shadows: const [Shadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 1))]),
          ),
          if (!small)
            Text(s.english, textAlign: TextAlign.center, maxLines: 1, style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.9), fontSize: size * 0.075)),
        ]),
      ),
    );
  }
}

/// True for a short message made only of emoji, which chat shows large like WhatsApp does.
bool isJumboEmoji(String? s) {
  if (s == null) return false;
  final t = s.trim();
  if (t.isEmpty || t.characters.length > 3) return false;
  var pictures = 0;
  for (final r in t.runes) {
    if (r == 0x200D || r == 0xFE0F || r == 0x20E3 || r == 0x20 || (r >= 0x1F3FB && r <= 0x1F3FF)) continue; // joiners, variation, skin tones
    if (r >= 0x1F000 || (r >= 0x2600 && r <= 0x27BF) || (r >= 0x2B00 && r <= 0x2BFF) || (r >= 0x2190 && r <= 0x21FF) ||
        r == 0x00A9 || r == 0x00AE || r == 0x203C || r == 0x2049 || r == 0x2122 || r == 0x3030 || r == 0x303D) {
      pictures++;
    } else {
      return false;
    }
  }
  return pictures > 0;
}

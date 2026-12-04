import 'package:flutter/material.dart';

/// Design tokens. Jhamgat teal stays the brand colour; everything around it is vivid and
/// each area of the app has its own hue so screens, states and people are easy to tell apart.
/// Colour of a "seen" double tick, in the chat list and inside chats.
const seenBlue = Color(0xFF1D9BF0);

class C {
  // Surfaces and ink.
  static const bg = Color(0xFFF4F6FB);
  static const surface = Colors.white;
  static const text = Color(0xFF111827);
  static const text2 = Color(0xFF5B6475);
  static const text3 = Color(0xFF2E3647);
  static const border = Color(0xFFE6E9F2);
  static const inputBorder = Color(0xFFCDD3E0);
  static const neutralBg = Color(0xFFEEF0F6);
  static const neutralInk = Color(0xFF3A4255);
  static const noteBg = Color(0xFFEFF2F9);

  // Brand: Jhamgat teal, pushed brighter, with the logo's mint.
  static const accent = Color(0xFF0A8F78);
  static const accentBright = Color(0xFF14C79A);
  static const accentSoft = Color(0xFFD5F6EC);
  static const accentInk = Color(0xFF05584A);
  static const mint = Color(0xFF8BEAC4);

  // Money and status. Four clearly different hues: green / coral / amber / crimson.
  static const owed = Color(0xFF12B76A); // money coming to you
  static const owedSoft = Color(0xFFDCFAE6);
  static const owedInk = Color(0xFF05603A);
  static const owe = Color(0xFFFF6B3D); // money you owe
  static const oweSoft = Color(0xFFFFE9E1);
  static const oweInk = Color(0xFFB93815);

  static const okBg = owedSoft;
  static const okInk = owedInk;
  static const wait = Color(0xFFF5A300);
  static const waitBg = Color(0xFFFFF3CF);
  static const waitInk = Color(0xFF8A5300);
  static const waitNote = Color(0xFF6E4200);
  static const err = Color(0xFFE5174B);
  static const errBg = Color(0xFFFFE4EA);
  static const errInk = Color(0xFFB0103A);
  static const errNote = Color(0xFF8E0C2F);

  // One hue per area of the app.
  static const home = accent;
  static const groups = Color(0xFF2F6BFF);
  static const community = Color(0xFFE6399B);
  static const activity = Color(0xFFFF8A00);
  static const profile = Color(0xFF7A5AF8);
  static const plans = Color(0xFF7A5AF8);
  static const chat = Color(0xFF2F6BFF);
  static const explore = Color(0xFFFF7A1A);

  /// Vivid pairs for people and groups. The same name always gets the same colour.
  static const people = <(Color, Color)>[
    (Color(0xFFFF6B3D), Color(0xFFFF9F43)), // tangerine
    (Color(0xFF2F6BFF), Color(0xFF4FA3FF)), // blue
    (Color(0xFFE6399B), Color(0xFFFF6FB5)), // pink
    (Color(0xFF7A5AF8), Color(0xFFA48BFF)), // violet
    (Color(0xFF0A8F78), Color(0xFF14C79A)), // teal
    (Color(0xFFE5174B), Color(0xFFFF5A7A)), // crimson
    (Color(0xFF0BA5EC), Color(0xFF36CFF5)), // sky
    (Color(0xFFD97706), Color(0xFFF5B400)), // amber
    (Color(0xFF16A34A), Color(0xFF4ADE80)), // green
    (Color(0xFF9333EA), Color(0xFFC06BFF)), // purple
  ];

  static (Color, Color) personPair(String? key) {
    final k = (key ?? '?').trim().toLowerCase();
    var h = 0;
    for (final u in k.codeUnits) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    return people[h % people.length];
  }

  static Color person(String? key) => personPair(key).$1;

  /// Soft background tint for any hue.
  static Color tint(Color c, [double amount = 0.13]) => Color.alphaBlend(c.withValues(alpha: amount), Colors.white);

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF066B5C), Color(0xFF0A9A7E), Color(0xFF19C59A)],
  );
}

/// Shadows: soft and slightly tinted, instead of hairline borders everywhere.
class S {
  static const card = [
    BoxShadow(color: Color(0x0D101828), blurRadius: 18, offset: Offset(0, 6)),
    BoxShadow(color: Color(0x08101828), blurRadius: 3, offset: Offset(0, 1)),
  ];
  static List<BoxShadow> glow(Color c) => [BoxShadow(color: c.withValues(alpha: 0.32), blurRadius: 20, offset: const Offset(0, 8))];
}

class T {
  /// Figtree, bundled with the app in every weight (pubspec fonts), so copyWith(fontWeight: …) uses the real cut.
  static const TextStyle base = TextStyle(fontFamily: 'Figtree');

  /// The Jhamgat wordmark's rounded face. Only for the logo itself, never for titles or text.
  static const display = TextStyle(fontFamily: 'JhamgatWordmark', fontWeight: FontWeight.w700, color: C.text);

  static TextStyle t1 = base.copyWith(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2, color: C.text, letterSpacing: -0.4);
  static TextStyle t2 = base.copyWith(fontSize: 17, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -0.1);
  static TextStyle body = base.copyWith(fontSize: 15, color: C.text, height: 1.4);
  static TextStyle cap = base.copyWith(fontSize: 13, color: C.text2, height: 1.35);
  static TextStyle lab = base.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: C.text2, letterSpacing: 0.8);

  /// Section headers ("Needs you", "Plans").
  static TextStyle section = base.copyWith(fontSize: 16, fontWeight: FontWeight.w800, color: C.text, letterSpacing: -0.1);
  static TextStyle amt = base.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()], color: C.text);
  static TextStyle big = base.copyWith(fontSize: 30, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()], color: C.text, letterSpacing: -0.5);

  /// Large screen titles (Explore, Chats, Money…): the text face at its heaviest, set tight, like the rest of the app.
  static TextStyle screen = base.copyWith(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.7, height: 1.1, color: C.text);

  /// The one big headline on a screen (welcome, empty states).
  static TextStyle hero = base.copyWith(fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.04, color: C.text);
}

ThemeData buildTheme() {
  final shape16 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.accent,
      primary: C.accent,
      secondary: C.community,
      tertiary: C.groups,
      surface: C.surface,
      error: C.errInk,
    ),
    scaffoldBackgroundColor: C.bg,
    fontFamily: 'Figtree',
    appBarTheme: AppBarTheme(
      backgroundColor: C.bg,
      foregroundColor: C.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: T.base.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: C.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFDDE2EC),
        disabledForegroundColor: const Color(0xFF8C95A8),
        minimumSize: const Size.fromHeight(52),
        shape: shape16,
        elevation: 0,
        textStyle: T.base.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.accent,
        backgroundColor: C.accentSoft.withValues(alpha: 0.45),
        minimumSize: const Size.fromHeight(52),
        side: BorderSide.none,
        shape: shape16,
        textStyle: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: C.accent,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: C.accent,
      foregroundColor: Colors.white,
      elevation: 4,
      highlightElevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      extendedTextStyle: T.base.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.inputBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.border, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.accent, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.errInk)),
      labelStyle: T.base.copyWith(color: C.text3, fontWeight: FontWeight.w600, fontSize: 14),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      // Placeholders must never look like entered values, especially for amounts.
      hintStyle: T.base.copyWith(color: const Color(0xFFA0A8B8), fontWeight: FontWeight.w400),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: C.accentSoft,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => T.base.copyWith(
          fontSize: 12, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600, color: s.contains(WidgetState.selected) ? C.text : C.text2)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      labelStyle: T.base.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.text3),
    ),
    dividerTheme: const DividerThemeData(color: C.border, thickness: 1, space: 1),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.accent : null),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.accent : C.text2)),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.accent : null),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.accent),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1B2232),
      actionTextColor: C.mint,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentTextStyle: T.base.copyWith(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    listTileTheme: const ListTileThemeData(iconColor: C.text3),
    // Smooth fade-and-slide between screens.
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// Light or dark, for everyone.
/// The whole app is rebuilt when the result changes ([dark]), because the colour tokens in [C] follow it.
class ThemePref {
  /// What the person picked: 'light', 'dark' or 'system' (follow the phone).
  static final mode = ValueNotifier<String>('dark');

  /// Whether the app is drawn dark right now.
  static final dark = ValueNotifier<bool>(false);

  static Brightness _platform = Brightness.light;

  static Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    mode.value = p.getString('theme.mode') ?? 'dark'; // dark unless the person picked otherwise
    _platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    WidgetsBinding.instance.platformDispatcher.onPlatformBrightnessChanged = () {
      _platform = WidgetsBinding.instance.platformDispatcher.platformBrightness;
      _apply();
    };
    _apply();
  }

  static Future<void> set(String m) async {
    mode.value = m;
    (await SharedPreferences.getInstance()).setString('theme.mode', m);
    _apply();
  }

  static void _apply() {
    final want = (mode.value == 'dark' || (mode.value == 'system' && _platform == Brightness.dark));
    C.dark = want;
    dark.value = want;
  }
}

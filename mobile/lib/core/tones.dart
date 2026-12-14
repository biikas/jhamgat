import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A notification sound people can pick in Settings → Notifications.
class NotifSound {
  const NotifSound(this.id, this.name, this.about, this.icon);
  final String id;
  final String name;
  final String about;
  final IconData icon;

  /// The bundled sound file (android/app/src/main/res/raw and assets/sounds); null = the phone's own sound.
  String? get file => switch (id) {
        'system' => null,
        'jhamgat' => 'jhamgat_soft',
        _ => 'jhamgat_$id',
      };
}

/// The chosen notification sound. Android fixes a channel's sound when the channel is created, so every sound has its
/// own channels: "chat2" for Jhamgat classic, "chat2_bowl" for the singing bowl and so on. The server is told the
/// choice (with the push token) and sends to the same ids.
class Tones {
  static const all = <NotifSound>[
    NotifSound('jhamgat', 'Jhamgat classic', 'Soft and friendly, the original', Icons.favorite_rounded),
    NotifSound('bowl', 'Singing bowl', 'A calm Himalayan bowl', Icons.self_improvement_rounded),
    NotifSound('bansuri', 'Bansuri', 'A short flute phrase', Icons.music_note_rounded),
    NotifSound('marimba', 'Marimba', 'Three bright wooden notes', Icons.piano_rounded),
    NotifSound('chime', 'Glass chime', 'Two clear bells', Icons.notifications_active_rounded),
    NotifSound('ting', 'Temple ting', 'One shimmering bell', Icons.temple_hindu_rounded),
    NotifSound('bubble', 'Bubble', 'Short and playful', Icons.bubble_chart_rounded),
    NotifSound('system', 'Phone default', 'Your phone\'s notification sound', Icons.smartphone_rounded),
  ];

  static const _key = 'notifTone';
  static String current = 'jhamgat';
  static bool _loaded = false;

  static NotifSound get tone => all.firstWhere((t) => t.id == current, orElse: () => all.first);

  static Future<String> load() async {
    if (_loaded) return current;
    try {
      final v = (await SharedPreferences.getInstance()).getString(_key);
      if (v != null && all.any((t) => t.id == v)) current = v;
    } catch (_) {}
    _loaded = true;
    return current;
  }

  static Future<void> save(String id) async {
    current = id;
    _loaded = true;
    try {
      await (await SharedPreferences.getInstance()).setString(_key, id);
    } catch (_) {}
  }

  /// The channel id for [base] with the current sound ("quiet" never changes: it is silent).
  static String channel(String base, [String? tone]) {
    final t = tone ?? current;
    return t == 'jhamgat' || base == 'quiet' ? base : '${base}_$t';
  }

  static AndroidNotificationSound? sound([String? tone]) {
    final f = all.firstWhere((t) => t.id == (tone ?? current), orElse: () => all.first).file;
    return f == null ? null : RawResourceAndroidNotificationSound(f);
  }

  /// Every channel id any sound could have made for [base], used to tidy up after a change.
  static Iterable<String> allChannels(String base) => all.map((t) => channel(base, t.id));
}

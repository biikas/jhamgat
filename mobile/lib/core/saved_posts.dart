import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Posts you saved, kept only on this phone (nobody is told). Newest first, up to 200.
class SavedPosts {
  SavedPosts._();

  static final items = ValueNotifier<List<Map>>(const []);
  static int? _user;

  static String _key(int user) => 'saved.posts.$user';

  static Future<void> load(int user) async {
    if (_user == user) return;
    _user = user;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key(user));
      items.value = raw == null ? const [] : [for (final x in jsonDecode(raw) as List) Map.of(x as Map)];
    } catch (_) {
      items.value = const [];
    }
  }

  static bool isSaved(Map post) => items.value.any((x) => x['id'] == post['id']);

  /// Saves or unsaves; returns true when the post is now saved.
  static Future<bool> toggle(int user, Map post) async {
    await load(user);
    final now = !isSaved(post);
    final list = [...items.value.where((x) => x['id'] != post['id'])];
    if (now) list.insert(0, Map.of(post));
    items.value = list.take(200).toList();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key(user), jsonEncode(items.value));
    } catch (_) {}
    return now;
  }

  static Future<void> remove(int user, Object? id) async {
    final list = items.value.where((x) => x['id'] != id).toList();
    items.value = list;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key(user), jsonEncode(list));
    } catch (_) {}
  }
}

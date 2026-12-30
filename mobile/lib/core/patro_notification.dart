import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/home/aaja.dart';
import 'chat_notifications.dart';

/// "Today's date in the notification bar": a block like a wall patro (big Nepali date, month and weekday, English
/// date, the next festival, the day's ukhan), drawn natively (PatroBlock.kt). Android swaps in each new day just after
/// midnight from the two weeks handed over here, so it stays right even if the app isn't opened.
class PatroNotification {
  static const _pref = 'patro.notify';
  static const _base = 690100;
  static const _days = 14;
  // Default importance, but with no sound or vibration: a "low" channel counts as silent, and Android hides silent
  // notifications' icons from the status bar, which is the whole point here (the date number up by the clock).
  // Channel importance can't be raised once created, hence the new id; the old 'patro' channel is deleted.
  static const channel = AndroidNotificationChannel(
    'patro_date',
    'Today\'s date (Nepali patro)',
    description: 'The Nepali date in your status bar and notifications, if you turn it on',
    importance: Importance.defaultImportance,
    playSound: false,
    enableVibration: false,
    showBadge: false,
  );

  static final on = ValueNotifier<bool>(false);

  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Read the saved choice and, when on, refresh the notification for today. Call at app start.
  static Future<void> start() async {
    if (!_android) return;
    on.value = (await SharedPreferences.getInstance()).getBool(_pref) ?? false;
    if (on.value) await _refresh();
  }

  /// Turn it on or off. Returns false if Android notifications are blocked.
  static Future<bool> set(bool value) async {
    if (!_android) return false;
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      final st = await Permission.notification.request();
      if (!st.isGranted) return false;
    }
    await prefs.setBool(_pref, value);
    on.value = value;
    value ? await _refresh() : await _clear();
    return true;
  }

  static const _native = MethodChannel('jhamgat/patro');

  static Future<void> _clear() async {
    // Older versions scheduled plain notifications for the next two weeks: take those away too.
    final plugin = ChatNotifications.plugin;
    for (var k = 0; k <= _days; k++) {
      await plugin.cancel(id: _base + k);
    }
    try {
      await _native.invokeMethod('clear');
    } catch (_) {}
  }

  /// Hands the next two weeks to Android, which shows today's block now and swaps in each new day after midnight.
  static Future<void> _refresh() async {
    try {
      await ChatNotifications.ensureReady();
      final plugin = ChatNotifications.plugin;
      final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.deleteNotificationChannel(channelId: 'patro');
      await android?.createNotificationChannel(channel);
      for (var k = 1; k <= _days; k++) {
        await plugin.cancel(id: _base + k);
      }
      final today = DateUtils.dateOnly(DateTime.now());
      final days = [for (var k = 0; k <= _days; k++) patroBlock(today.add(Duration(days: k)))];
      await _native.invokeMethod('set', jsonEncode(days));
    } catch (e) {
      debugPrint('patro notification: $e');
    }
  }
}

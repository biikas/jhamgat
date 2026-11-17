import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calls.dart';
import 'chat_notifications.dart';
import 'session.dart';

/// Phone notifications (Firebase Cloud Messaging) with Jhamgat's own sound.
///
/// The server sends a notification for every Activity item (bill added, payment reported or confirmed, new message,
/// plan changes...), following the person's notification settings and quiet hours. When the app is closed or in the
/// background, Android shows it. When the app is open, this class shows it, so it always makes a sound.
/// Tapping one opens the bill, payment, plan or chat it is about.
///
/// Push needs android/app/google-services.json. Without it [enabled] stays false and the app works as before
/// (Activity feed and in-app banners).
class Push {
  Push(this.session);
  final Session session;

  FlutterLocalNotificationsPlugin get _local => ChatNotifications.plugin;
  bool enabled = false;

  /// True once this phone's token is registered for the signed-in person.
  bool registered = false;
  String? _registeredFor;
  String? _token;

  /// Set by the app once navigation is ready; until then a tapped notification waits in [_pending].
  void Function(String path)? _navigate;
  String? _pending;

  static const _sound = ChatNotifications.sound;
  static const _accent = Color(0xFF0A8F78);

  /// Same ids as the server (PushService). People can tune each one in Android's settings.
  /// "…2" ids since 0.1.3: Android keeps a channel's first sound forever, so the softer sound needs new channels.
  static const channels = <AndroidNotificationChannel>[
    AndroidNotificationChannel('money2', 'Bills and payments',
        description: 'Your share of a bill, payments to check, confirmations', importance: Importance.high, sound: _sound),
    AndroidNotificationChannel('chat2', 'Group chat', description: 'New messages in your groups', importance: Importance.high, sound: _sound),
    AndroidNotificationChannel('plans2', 'Plans', description: 'Invites, RSVPs and changes to outings', importance: Importance.high, sound: _sound),
    AndroidNotificationChannel('groups2', 'Groups', description: 'Joins, requests and role changes', importance: Importance.high, sound: _sound),
    AndroidNotificationChannel('community2', 'Community', description: 'Supports and comments on your posts', sound: _sound),
    AndroidNotificationChannel('news', 'News from Jhamgat', description: 'Announcements from the Jhamgat team', importance: Importance.high, sound: _sound),
    AndroidNotificationChannel('quiet', 'During quiet hours',
        description: 'Delivered silently during your quiet hours', importance: Importance.low, playSound: false, enableVibration: false),
  ];

  Future<void> init() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('[push] off: $e');
      return;
    }
    enabled = true;

    await ChatNotifications.ensureReady(onTap: (r) => _openPayload(r.payload, action: r.actionId));
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    for (final old in const ['money', 'chat', 'plans', 'groups', 'community']) {
      await android?.deleteNotificationChannel(channelId: old);
    }
    for (final c in channels) {
      await android?.createNotificationChannel(c);
    }
    for (final old in CallRinger.oldChannels) {
      await android?.deleteNotificationChannel(channelId: old);
    }
    await android?.createNotificationChannel(CallRinger.channel);
    await android?.createNotificationChannel(CallRinger.silentChannel);

    FirebaseMessaging.onMessage.listen(_showWhileOpen);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));
    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      _token = t;
      _registeredFor = null;
      _syncRegistration();
    });

    // Launched by tapping a notification while the app was closed.
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _open(initial.data);
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _openPayload(launch!.notificationResponse?.payload, action: launch.notificationResponse?.actionId);
    }

    session.beforeSignOut.add(_unregister);
    session.onExpired.add(() => FirebaseMessaging.instance.deleteToken().catchError((_) {}));
    session.addListener(_syncRegistration);
    _syncRegistration();
  }

  /// Called by the app when routing is ready (after the splash, once signed in).
  void attach(void Function(String path) navigate) {
    _navigate = navigate;
    final p = _pending;
    _pending = null;
    if (p != null) navigate(p);
  }

  Future<void> _syncRegistration() async {
    if (!enabled || !session.signedIn || session.needsProfile) return;
    if (_registeredFor == session.token) return;
    _registeredFor = session.token;
    try {
      _token ??= await FirebaseMessaging.instance.getToken();
      if (_token == null) return;
      await session.api.post('/api/me/push-tokens', {'token': _token, 'platform': 'ANDROID'});
      registered = true;
      await _askPermissionOnce();
    } catch (e) {
      _registeredFor = null; // try again on the next session change
      debugPrint('[push] register failed: $e');
    }
  }

  /// Android 13+ needs the person's OK before showing notifications. New accounts are asked during sign-up;
  /// people who already had the app are asked once here, the first time push is available to them.
  Future<void> _askPermissionOnce() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('pushPermissionAsked') == true) return;
    final current = await FirebaseMessaging.instance.getNotificationSettings();
    if (current.authorizationStatus != AuthorizationStatus.authorized) {
      await FirebaseMessaging.instance.requestPermission();
    }
    await prefs.setBool('pushPermissionAsked', true);
  }

  Future<void> _unregister() async {
    if (!enabled || _token == null) return;
    try {
      await session.api.delete('/api/me/push-tokens', {'token': _token});
    } catch (_) {}
    registered = false;
    _registeredFor = null;
  }

  /// Firebase doesn't show notifications while the app is open, so we do, with the same channel and sound.
  Future<void> _showWhileOpen(RemoteMessage m) async {
    if (m.data['kind'] == 'call') {
      // Show the call screen straight away; it plays the ringtone itself.
      await CallRinger.ring(m.data, silent: true);
      _open(m.data);
      return;
    }
    if (m.data['kind'] == 'call_end') {
      final id = int.tryParse('${m.data['callId']}');
      if (id != null) await CallRinger.stop(id);
      return;
    }
    session.refreshBadges();
    if (m.data['kind'] == 'chat') {
      await ChatNotifications.show(m.data);
      return;
    }
    final n = m.notification;
    if (n == null) return;
    final channelId = m.data['channel'] ?? 'groups2';
    final channel = channels.firstWhere((c) => c.id == channelId, orElse: () => channels[3]);
    await _local.show(
      id: int.tryParse(m.data['activityId'] ?? '') ?? m.hashCode,
      title: n.title,
      body: n.body,
      payload: jsonEncode(m.data),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: channel.importance,
          priority: channel.importance == Importance.low ? Priority.low : Priority.high,
          playSound: channel.playSound,
          sound: channel.sound,
          icon: 'ic_notification',
          color: _accent,
          tag: m.data['category'] == 'MESSAGES' && (m.data['groupId'] ?? '').isNotEmpty ? 'chat-${m.data['groupId']}' : null,
          visibility: NotificationVisibility.private,
        ),
      ),
    );
  }

  void _openPayload(String? payload, {String? action}) {
    if (payload == null || payload.isEmpty) return;
    try {
      final d = Map<String, dynamic>.from(jsonDecode(payload));
      if (action == 'answer') d['answer'] = '1';
      _open(d);
    } catch (_) {}
  }

  void _open(Map<String, dynamic> data) {
    final path = pathFor(data);
    final id = data['activityId'];
    if (id != null && session.signedIn) {
      session.api.post('/api/activity/$id/read').then((_) => session.refreshBadges()).catchError((_) {});
    }
    if (path == null) return;
    final nav = _navigate;
    if (nav == null) {
      _pending = path;
    } else {
      nav(path);
    }
  }

  /// The screen a notification is about.
  static String? pathFor(Map<String, dynamic> d) {
    final ref = d['refId']?.toString() ?? '';
    final group = d['groupId']?.toString() ?? '';
    if ((d['kind'] == 'call' || d['kind'] == 'call_open') && d['callId'] != null) {
      return '/call?id=${d['callId']}${d['answer'] == '1' ? '&answer=1' : ''}';
    }
    if (d['type'] == 'MISSED_CALL' && group.isNotEmpty) return '/groups/$group';
    if (d['category'] == 'MESSAGES' && group.isNotEmpty) return '/groups/$group';
    return switch (d['refType']) {
      'EXPENSE' when ref.isNotEmpty => '/expenses/$ref',
      'CLAIM' when ref.isNotEmpty => '/claims/$ref',
      'OUTING' when ref.isNotEmpty => '/outings/$ref',
      'GROUP' => '/groups/${ref.isNotEmpty ? ref : group}',
      'PROFILE' => '/profile/receiving',
      'POST' when ref.isNotEmpty => '/posts/$ref',
      'SESSION' => '/linked-devices',
      _ => '/activity',
    };
  }
}

/// Firebase delivers chat messages here when the app is in the background or closed (they arrive as data, so the
/// app can show them WhatsApp-style). Must be a top-level function.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundMessage(RemoteMessage m) async {
  await Firebase.initializeApp();
  if (m.data['kind'] == 'chat') await ChatNotifications.show(m.data);
  if (m.data['kind'] == 'call') await CallRinger.ring(m.data);
  if (m.data['kind'] == 'call_end') {
    final id = int.tryParse('${m.data['callId']}');
    if (id != null) await CallRinger.stop(id);
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'calls.dart';
import 'chat_notifications.dart';
import 'session.dart';
import 'tones.dart';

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

  static const _accent = Color(0xFF0A8F78);

  /// Same ids as the server (PushService). People can tune each one in Android's settings.
  /// "…2" ids since 0.1.3: Android keeps a channel's first sound forever, so the softer sound needs new channels; and
  /// since 0.1.38 each sound in Settings → Notifications has its own set ("chat2_bowl"), see [Tones].
  static const _bases = <(String, String, String, Importance)>[
    ('money2', 'Bills and payments', 'Your share of a bill, payments to check, confirmations', Importance.high),
    ('chat2', 'Group chat', 'New messages in your groups', Importance.high),
    ('plans2', 'Plans', 'Invites, RSVPs and changes to outings', Importance.high),
    ('groups2', 'Groups', 'Joins, requests and role changes', Importance.high),
    ('community2', 'Community', 'Supports and comments on your posts', Importance.defaultImportance),
    ('news', 'News from Jhamgat', 'Announcements from the Jhamgat team', Importance.high),
  ];

  static List<AndroidNotificationChannel> get channels => [
        for (final (id, name, about, importance) in _bases)
          AndroidNotificationChannel(Tones.channel(id), name, description: about, importance: importance, sound: Tones.sound()),
        const AndroidNotificationChannel('quiet', 'During quiet hours',
            description: 'Delivered silently during your quiet hours', importance: Importance.low, playSound: false, enableVibration: false),
      ];

  /// Makes the channels for the chosen sound and removes the other sounds' channels.
  Future<void> _makeChannels() async {
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    final keep = channels.map((c) => c.id).toSet();
    for (final (id, _, _, _) in _bases) {
      for (final old in Tones.allChannels(id)) {
        if (!keep.contains(old)) await android.deleteNotificationChannel(channelId: old);
      }
    }
    for (final c in channels) {
      await android.createNotificationChannel(c);
    }
  }

  /// Settings → Notifications → Sound: switch every notification to [tone], here and on the server.
  Future<void> setTone(String tone) async {
    await Tones.save(tone);
    await _makeChannels();
    _registeredFor = null;
    await _syncRegistration();
  }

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
    await Tones.load();
    await _makeChannels();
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
      await session.api.post('/api/me/push-tokens', {'token': _token, 'platform': 'ANDROID', 'tone': Tones.current});
      registered = true;
      await _askPermissionOnce();
    } catch (e) {
      _registeredFor = null; // try again on the next session change
      debugPrint('[push] register failed: $e');
    }
  }

  /// Android 13+ needs the person's OK before showing notifications. New accounts are asked during sign-up;
  /// people who already had the app are asked once here, the first time push is available to them.
  ///
  /// The phone's own dialog is never fired from here any more: the explanation screen (NotificationPrimerScreen,
  /// shown once on the first open of Explore, or PermissionScreen during sign-up) asks, so two prompts can't
  /// pile on top of each other.
  Future<void> _askPermissionOnce() async {}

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
    final channelId = m.data['channel'] ?? Tones.channel('groups2');
    final all = channels;
    final channel = all.firstWhere((c) => c.id == channelId, orElse: () => all[3]);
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
    if (d['kind'] == 'patro') return '/explore';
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

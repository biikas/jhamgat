import 'tones.dart';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:jhamgat_bubbles/jhamgat_bubbles.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'api.dart' show apiBase;
import 'calls.dart';

/// WhatsApp-style chat notifications: one notification per group with the latest messages stacked, plus
/// "Reply" (type an answer right in the notification) and "Mark as read".
///
/// Everything here also runs when the app is closed (Firebase background handler, notification action isolate),
/// so it only uses plugins and the saved sign-in token, never the in-memory session.
class ChatNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// The group chat open on screen right now; its messages don't need a notification.
  static int? activeGroupId;

  /// This copy of the app is running inside a chat bubble: its notification must stay, or the bubble closes.
  static final bool inBubble = PlatformDispatcher.instance.defaultRouteName.contains('bubble=1');

  static const sound = RawResourceAndroidNotificationSound('jhamgat_soft');
  static const _accent = Color(0xFF0A8F78);
  static const _keep = 10; // messages shown per group

  static int _id(int groupId) => 500000 + groupId;
  static String _key(int groupId) => 'chatNotif.$groupId';

  /// Initialises the plugin in whichever isolate we're in. [onTap] is only given by the running app.
  static Future<void> ensureReady({void Function(NotificationResponse r)? onTap}) async {
    if (_ready && onTap == null) return;
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: (r) {
        if (r.actionId == 'decline') {
          CallRinger.declineInBackground(r);
        } else if (r.actionId == 'reply' || r.actionId == 'read') {
          handleAction(r);
        } else {
          onTap?.call(r);
        }
      },
      onDidReceiveBackgroundNotificationResponse: notificationActionInBackground,
    );
    _ready = true;
  }

  static FlutterLocalNotificationsPlugin get plugin => _plugin;

  /// A message arrived (from Firebase data: groupId, groupName, senderName, text, messageId, channel...).
  static Future<void> show(Map<String, dynamic> d) async {
    final gid = int.tryParse('${d['groupId']}');
    if (gid == null) return;
    if (gid == activeGroupId) return;
    await ensureReady();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload(); // another isolate may have written since
    // A locked chat (chat_lock.dart) shows no name or text, on the lock screen or anywhere else.
    if ((prefs.getStringList('chatlock.chats') ?? const []).contains('$gid')) {
      d = {...d, 'senderName': 'Jhamgat', 'text': 'New message', 'groupName': 'Locked chat'};
    }
    final list = _load(prefs, gid)
      ..add({'s': d['senderName'] ?? '', 'k': d['senderId'] ?? '', 't': d['text'] ?? '', 'ts': DateTime.now().millisecondsSinceEpoch});
    while (list.length > _keep) {
      list.removeAt(0);
    }
    await prefs.setString(_key(gid), jsonEncode(list));
    await _render(gid, '${d['groupName'] ?? 'Group chat'}', list, d, silent: false);
  }

  static List<Map<String, dynamic>> _load(SharedPreferences prefs, int gid) {
    try {
      final raw = prefs.getString(_key(gid));
      return raw == null ? [] : (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _render(int gid, String groupName, List<Map<String, dynamic>> list, Map<String, dynamic> d,
      {required bool silent, String? note}) async {
    const me = Person(name: 'You', key: 'me');
    final messages = [
      for (final m in list)
        Message('${m['t']}', DateTime.fromMillisecondsSinceEpoch((m['ts'] as num).toInt()),
            m['me'] == true ? null : Person(name: '${m['s']}', key: 'u${m['k']}')),
    ];
    final quiet = d['channel'] == 'quiet' || silent;
    await Tones.load(); // may run in the background, where nothing is loaded yet
    final channelId = quiet ? 'quiet' : Tones.channel('chat2');
    final incoming = list.where((m) => m['me'] != true).length;
    final payload = jsonEncode({
      'category': 'MESSAGES',
      'groupId': '$gid',
      'groupName': groupName,
      'messageId': d['messageId'] ?? '',
      'channel': d['channel'] ?? 'chat2',
      'hideOnLockScreen': d['hideOnLockScreen'] ?? 'true',
    });
    await _plugin.show(
      id: _id(gid),
      title: groupName,
      body: note ?? (list.isEmpty ? '' : '${list.last['me'] == true ? 'You' : list.last['s']}: ${list.last['t']}'),
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          quiet ? 'During quiet hours' : 'Group chat',
          channelDescription: quiet ? 'Delivered silently during your quiet hours' : 'New messages in your groups',
          importance: quiet ? Importance.low : Importance.high,
          priority: quiet ? Priority.low : Priority.high,
          playSound: !quiet,
          sound: quiet ? null : Tones.sound(),
          onlyAlertOnce: silent,
          icon: 'ic_notification',
          color: _accent,
          category: AndroidNotificationCategory.message,
          number: incoming,
          visibility: d['hideOnLockScreen'] == 'false' ? NotificationVisibility.public : NotificationVisibility.private,
          styleInformation: MessagingStyleInformation(me, conversationTitle: groupName, groupConversation: true, messages: messages),
          actions: const [
            AndroidNotificationAction('reply', 'Reply',
                inputs: [AndroidNotificationActionInput(label: 'Message')],
                allowGeneratedReplies: true,
                cancelNotification: false,
                semanticAction: SemanticAction.reply),
            AndroidNotificationAction('read', 'Mark as read', semanticAction: SemanticAction.markAsRead),
          ],
        ),
      ),
    );
    // Android 11+: let this chat float as a bubble over other apps (a game, say), like Messenger.
    if (!quiet) {
      await JhamgatBubbles.attach(
          notificationId: _id(gid), groupId: gid, title: groupName, activity: 'np.groupexpenses.group_expenses.BubbleActivity');
    }
  }

  /// The chat was opened (or read elsewhere in the app): remove its notification and history.
  static Future<void> clear(int groupId) async {
    if (inBubble) return;
    await ensureReady();
    await _plugin.cancel(id: _id(groupId));
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(groupId));
  }

  /// Reply / Mark as read, from the notification itself. Works with the app closed.
  static Future<void> handleAction(NotificationResponse r) async {
    Map<String, dynamic> d;
    try {
      d = Map<String, dynamic>.from(jsonDecode(r.payload ?? '{}'));
    } catch (_) {
      return;
    }
    final gid = int.tryParse('${d['groupId']}');
    if (gid == null) return;
    final token = await const FlutterSecureStorage().read(key: 'token');
    if (token == null) return;
    final dio = Dio(BaseOptions(
      baseUrl: apiBase,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Authorization': 'Bearer $token'},
    ));
    if (r.actionId == 'read') {
      final mid = int.tryParse('${d['messageId']}');
      try {
        if (mid != null) await dio.post('/api/groups/$gid/read', data: {'messageId': mid});
      } catch (_) {}
      await clear(gid);
      return;
    }
    if (r.actionId == 'reply') {
      final text = (r.input ?? '').trim();
      if (text.isEmpty) return;
      await ensureReady();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final list = _load(prefs, gid);
      try {
        final res = await dio.post('/api/groups/$gid/messages', data: {'body': text, 'clientId': const Uuid().v4()});
        final sentId = (res.data is Map ? res.data['id'] : null) as num?;
        // Replying means you've seen the conversation.
        if (sentId != null) {
          try {
            await dio.post('/api/groups/$gid/read', data: {'messageId': sentId.toInt()});
          } catch (_) {}
        }
        list.add({'s': 'You', 'k': 'me', 't': text, 'ts': DateTime.now().millisecondsSinceEpoch, 'me': true});
        while (list.length > _keep) {
          list.removeAt(0);
        }
        await prefs.setString(_key(gid), jsonEncode(list));
        await _render(gid, '${d['groupName'] ?? 'Group chat'}', list, d, silent: true);
      } catch (_) {
        await _render(gid, '${d['groupName'] ?? 'Group chat'}', list, d, silent: true, note: 'Reply not sent. Open the chat to try again.');
      }
    }
  }
}

/// Entry point for notification buttons pressed while the app isn't running.
@pragma('vm:entry-point')
void notificationActionInBackground(NotificationResponse r) {
  if (r.actionId == 'decline') {
    CallRinger.declineInBackground(r);
    return;
  }
  ChatNotifications.handleAction(r);
}

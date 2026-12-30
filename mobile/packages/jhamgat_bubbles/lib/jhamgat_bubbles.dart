import 'package:flutter/services.dart';

/// Android chat bubbles (Android 11+): a chat notification that can float over any app, like Messenger.
/// Everything is a no-op (false) where bubbles aren't available.
class JhamgatBubbles {
  static const _ch = MethodChannel('jhamgat/bubbles');

  /// Turn the chat notification [notificationId] (already shown) into a conversation that can bubble.
  /// [activity] is the full class name of the activity that shows one chat inside the bubble.
  static Future<bool> attach({required int notificationId, required int groupId, required String title, required String activity}) async {
    try {
      return await _ch.invokeMethod<bool>('attach', {'notificationId': notificationId, 'groupId': groupId, 'title': title, 'activity': activity}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 'all', 'selected', 'none', or 'unsupported' (older Android).
  static Future<String> preference() async {
    try {
      return await _ch.invokeMethod<String>('preference') ?? 'unsupported';
    } catch (_) {
      return 'unsupported';
    }
  }

  /// Opens the phone's bubble settings for Jhamgat.
  static Future<void> openSettings() async {
    try {
      await _ch.invokeMethod('openSettings');
    } catch (_) {}
  }
}

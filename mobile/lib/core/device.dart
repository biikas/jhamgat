import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';

/// Phone features done natively (Android): voice input and the "Turn on location" system dialog.
class Device {
  static const _ch = MethodChannel('jhamgat/device');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Listens with the phone's own speech recogniser and returns what was said, or null if cancelled.
  static Future<String?> listen({String prompt = 'Speak now', String? language}) async {
    if (!supported) return null;
    try {
      final r = await _ch.invokeMethod<String>('speech', {'prompt': prompt, 'language': language});
      final t = r?.trim();
      return t == null || t.isEmpty ? null : t;
    } on PlatformException {
      return null;
    }
  }

  /// Asks Android to switch location on (Google's "Location Accuracy" dialog). True when location is now on.
  static Future<bool> enableLocation() async {
    if (!supported) return false;
    try {
      return await _ch.invokeMethod<bool>('enableLocation') ?? false;
    } on PlatformException {
      return false;
    }
  }
}

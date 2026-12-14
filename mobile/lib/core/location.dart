import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'device.dart';

/// Where the phone is, for Explore. Asks for permission the first time; remembers the answer for two minutes so
/// every search doesn't wait for GPS again.
class Here {
  Here._();

  static Position? _last;
  static DateTime? _at;

  /// Why we couldn't get a location, in words for the person; null when [get] succeeded.
  static String? problem;

  /// True when the last try found the phone's location switched off (not just permission missing).
  static bool serviceOff = false;

  static Future<Position?> get({bool ask = true}) async {
    if (_last != null && _at != null && DateTime.now().difference(_at!) < const Duration(minutes: 2)) return _last;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        // Location switched off on the phone: offer Android's own "Turn on" dialog (one tap), like ride apps do.
        final on = ask && await Device.enableLocation();
        if (!on) {
          serviceOff = true;
          problem = 'Location is off on this phone. Turn it on to see places near you.';
          return _last;
        }
        await Future.delayed(const Duration(milliseconds: 600)); // let the first fix arrive
      }
      serviceOff = false;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied && ask) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        problem = p == LocationPermission.deniedForever
            ? 'Jhamgat isn\'t allowed to use your location. Allow it in Settings, or name an area, like "momo in Baneshwor".'
            : 'Allow location to find places near you, or name an area, like "momo in Baneshwor".';
        return null;
      }
      // "Medium" (about 100 m) is plenty for "near me" and doesn't make Android ask to turn on Google's
      // Location Accuracy; if even that fails, the last known position is good enough.
      Position? pos;
      // A fix from the last few minutes is good enough for "near me", and instant.
      final recent = await Geolocator.getLastKnownPosition(forceAndroidLocationManager: !kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          .catchError((_) => null);
      if (recent != null && DateTime.now().difference(recent.timestamp).abs() < const Duration(minutes: 30)) pos = recent;
      try {
        // A quick, coarse fix (cell towers and Wi-Fi) usually comes back in a second or two.
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
              ? AndroidSettings(accuracy: LocationAccuracy.low, forceLocationManager: true, timeLimit: const Duration(seconds: 4))
              : const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 4)),
        );
      } catch (_) {}
      try {
        // On Android, the phone's own location service first: Google's fused one asks people to turn on
        // "Location Accuracy" with a long consent dialog, which many decline.
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
              ? AndroidSettings(accuracy: LocationAccuracy.medium, forceLocationManager: true, timeLimit: const Duration(seconds: 6))
              : const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 8)),
        );
      } catch (_) {}
      try {
        pos ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 8)),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition(forceAndroidLocationManager: true).catchError((_) => null)
            ?? await Geolocator.getLastKnownPosition().catchError((_) => null);
      }
      if (pos == null) {
        problem = 'Couldn\'t find your location right now. Name an area, like "momo in Baneshwor".';
        return _last;
      }
      _last = pos;
      _at = DateTime.now();
      problem = null;
      return pos;
    } catch (_) {
      final known = await Geolocator.getLastKnownPosition().catchError((_) => null);
      if (known != null) return _last = known;
      problem = 'Couldn\'t find your location right now. Name an area, like "momo in Baneshwor".';
      return null;
    }
  }

  static Future<void> openSettings() => Geolocator.openAppSettings();
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Asks for a Google Play review with Google's own sheet, rarely and only at a calm moment.
///
/// - Only after the app has been installed for 2+ days and opened on 5+ different days.
/// - At most once every 120 days, and never more than 3 times in total.
/// - Only on a main tab after a quiet pause (never during payment, sign-in, a call or typing).
/// Google decides whether the sheet really appears (it limits apps itself and skips people who already reviewed),
/// and doesn't tell the app whether a review was left, so these local rules only keep Jhamgat from being pushy.
class ReviewPrompt {
  ReviewPrompt._();

  static const _first = 'review.firstOpen', _days = 'review.openDays', _last = 'review.lastAsked', _count = 'review.count';
  static const minAge = Duration(days: 2), gap = Duration(days: 120);
  static const minOpenDays = 5, maxAsks = 3;
  static Timer? _wait;

  /// Records today as a day the app was opened.
  static Future<void> noteOpen() async {
    if (kIsWeb) return;
    try {
      final p = await SharedPreferences.getInstance();
      final now = DateTime.now();
      if (p.getInt(_first) == null) await p.setInt(_first, now.millisecondsSinceEpoch);
      final today = '${now.year}-${now.month}-${now.day}';
      final days = p.getStringList(_days) ?? [];
      if (!days.contains(today)) {
        days.add(today);
        // Only the count matters; keep the list short.
        await p.setStringList(_days, days.length > 30 ? days.sublist(days.length - 30) : days);
      }
    } catch (_) {}
  }

  /// Call when a main tab is showing. Waits a few quiet seconds, checks [stillCalm], then maybe asks.
  static void maybeAsk(bool Function() stillCalm) {
    if (kIsWeb) return;
    _wait?.cancel();
    _wait = Timer(const Duration(seconds: 6), () async {
      try {
        if (!stillCalm()) return;
        final p = await SharedPreferences.getInstance();
        final now = DateTime.now();
        final first = p.getInt(_first);
        if (first == null || now.difference(DateTime.fromMillisecondsSinceEpoch(first)) < minAge) return;
        if ((p.getStringList(_days) ?? []).length < minOpenDays) return;
        final count = p.getInt(_count) ?? 0;
        if (count >= maxAsks) return;
        final last = p.getInt(_last);
        if (last != null && now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < gap) return;
        final review = InAppReview.instance;
        if (!await review.isAvailable()) return;
        // Count the attempt first, so a crash or a dismissed sheet still respects the gap.
        await p.setInt(_last, now.millisecondsSinceEpoch);
        await p.setInt(_count, count + 1);
        await review.requestReview();
      } catch (_) {}
    });
  }

  static void cancel() => _wait?.cancel();
}

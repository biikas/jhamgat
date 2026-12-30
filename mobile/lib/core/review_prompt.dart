import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'theme.dart';

/// Now and then, a small "Rate Jhamgat" card for people who haven't rated yet.
///
/// - Only after the app has been installed for 2+ days and opened on 3+ different days.
/// - Only on a main tab after a quiet pause (never during payment, sign-in, a call or typing).
/// - "Later" hides it for 10 days; it shows at most 6 times in all.
/// - Once someone taps "Rate" (here or in Profile) it never shows again.
/// - A happy moment (a game won, the daily puzzle solved, a bill settled) can bring it a little sooner.
/// Google doesn't tell apps who has rated, so "rated" means "tapped Rate", remembered on the account (every phone of
/// that person stops asking). The card asks no opinion question first and offers nothing in return, as Google
/// Play's rules require.
class ReviewPrompt {
  ReviewPrompt._();

  static const _first = 'review.firstOpen', _days = 'review.openDays', _last = 'review.lastShown', _count = 'review.shown', _rated = 'review.rated';
  static const minAge = Duration(days: 2), gap = Duration(days: 10);
  static const minOpenDays = 3, maxShows = 6;

  static Api? _api;
  static bool _happy = false;

  /// After sign-in: if this account already tapped Rate (maybe on another phone), never ask here either.
  static Future<void> syncAccount(Map me, Api api) async {
    _api = api;
    if (kIsWeb) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (me['rated'] == true) {
        await p.setBool(_rated, true);
      } else if (p.getBool(_rated) == true) {
        // Tapped Rate before the account kept it: tell the server once.
        api.post('/api/me/rated').catchError((_) => null);
      }
    } catch (_) {}
  }

  /// Something good just happened (won a game, solved the daily, settled up): the next calm moment may ask, with
  /// lower thresholds (installed a day, opened on 2 days). The gap and the limit still apply.
  static void happyMoment() => _happy = true;

  /// True while the card is on screen.
  static final card = ValueNotifier<bool>(false);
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

  /// Call when a main tab is showing. Waits a few quiet seconds, checks [stillCalm], then maybe shows the card.
  /// True while another ask is on screen: the rating card waits.
  static bool hold = false;

  static void maybeAsk(bool Function() stillCalm) {
    if (kIsWeb || card.value) return;
    _wait?.cancel();
    _wait = Timer(const Duration(seconds: 8), () async {
      try {
        if (!stillCalm() || hold) return;
        final p = await SharedPreferences.getInstance();
        if (p.getBool(_rated) == true) return;
        final now = DateTime.now();
        final first = p.getInt(_first);
        final happy = _happy;
        if (first == null || now.difference(DateTime.fromMillisecondsSinceEpoch(first)) < (happy ? const Duration(days: 1) : minAge)) return;
        if ((p.getStringList(_days) ?? []).length < (happy ? 2 : minOpenDays)) return;
        final count = p.getInt(_count) ?? 0;
        if (count >= maxShows) return;
        final last = p.getInt(_last);
        if (last != null && now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < gap) return;
        // Count it when shown, so closing the app with the card up still respects the gap.
        await p.setInt(_last, now.millisecondsSinceEpoch);
        await p.setInt(_count, count + 1);
        if (stillCalm() && !hold) {
          _happy = false;
          card.value = true;
        }
      } catch (_) {}
    });
  }

  static void cancel() => _wait?.cancel();

  /// Opens Jhamgat on Google Play and stops asking.
  static Future<void> rate() async {
    card.value = false;
    await markRated();
    try {
      await InAppReview.instance.openStoreListing();
    } catch (_) {}
  }

  static Future<void> markRated() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(_rated, true);
    } catch (_) {}
    try {
      await _api?.post('/api/me/rated');
    } catch (_) {}
  }

  static void later() => card.value = false;
}

/// The card itself, floating above the bottom tabs.
class RateCard extends StatelessWidget {
  const RateCard({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x33101828), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: C.lt(0xFFFFF4D6), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.star_rounded, color: Color(0xFFF5A300), size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Rate Jhamgat',
                  style: T.body.copyWith(fontWeight: FontWeight.w800, color: C.text),
                ),
                Text('A quick rating on Google Play helps your friends find us.', maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap),
              ],
            ),
          ),
          TextButton(
            onPressed: ReviewPrompt.later,
            style: TextButton.styleFrom(foregroundColor: C.text2),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: ReviewPrompt.rate,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            child: const Text('Rate'),
          ),
        ],
      ),
    ),
  );
}

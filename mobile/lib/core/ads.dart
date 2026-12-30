import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'widgets.dart' show apiOf;
import 'extras.dart';
import 'theme.dart';

/// Google AdMob, kept to a few quiet places that look like the app:
/// - one native card in Explore,
/// - one native post in Community after the 3rd post, then every 8th,
/// - one small native row in the Chats list (never inside a chat),
/// - a small native card after a game,
/// - and an optional "watch a short ad for 1 more question" when Explore questions run out.
/// Never inside a chat, money, bills or payments. Admin → Extras can switch all ads off at once ("ads" in /api/premium).
class Ads {
  static const _real = {
    'explore': 'ca-app-pub-2845686452618908/2396705108',
    'community': 'ca-app-pub-2845686452618908/2327413189',
    'chats': 'ca-app-pub-2845686452618908/2327413189', // same native unit as Community
    'gameover': 'ca-app-pub-2845686452618908/4020457164',
    'rewarded': 'ca-app-pub-2845686452618908/2651535170',
  };

  // Google's sample units: debug and profile builds never request real ads (clicking your own real ads breaks AdMob rules).
  static const _testNative = 'ca-app-pub-3940256099942544/2247696110';
  static const _testRewarded = 'ca-app-pub-3940256099942544/5224354917';

  /// --dart-define=ADS_TEST=true: a release build that still uses Google's test ads (for checking the layout).
  static const _forceTest = bool.fromEnvironment('ADS_TEST');

  static String unit(String place) => kReleaseMode && !_forceTest ? _real[place]! : (place == 'rewarded' ? _testRewarded : _testNative);

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Server switch (Admin → Extras). Unknown until /api/premium has loaded once: then ads wait.
  static bool get on => supported && Extras.status.value?['ads'] == true;

  static Future<void>? _started;

  /// Asks for consent where the law needs it (EEA, UK, Switzerland: Google's own form), then starts the SDK. Once.
  static Future<void> start() => _started ??= () async {
        if (!supported) return;
        try {
          final done = Completer<void>();
          ConsentInformation.instance.requestConsentInfoUpdate(
            ConsentRequestParameters(),
            () async {
              await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
              if (!done.isCompleted) done.complete();
            },
            (_) {
              if (!done.isCompleted) done.complete();
            },
          );
          await done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
          if (await ConsentInformation.instance.canRequestAds()) await MobileAds.instance.initialize();
        } catch (e) {
          debugPrint('ads: $e');
        }
      }();

  /// Makes sure the server switch is known and the SDK is ready. False when ads shouldn't show.
  static Future<bool> ready(BuildContext context) async {
    if (!supported) return false;
    if (Extras.status.value == null) await Extras.load(context);
    if (!on) return false;
    await start();
    return ConsentInformation.instance.canRequestAds();
  }

  /// Loads and shows a rewarded ad the person chose to watch. Calls [onReward] only if they watched to the end.
  static Future<bool> showRewarded(BuildContext context) async {
    if (!await ready(context)) return false;
    final got = Completer<bool>();
    var rewarded = false;
    await RewardedAd.load(
      adUnitId: unit('rewarded'),
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (a) {
              a.dispose();
              if (!got.isCompleted) got.complete(rewarded);
            },
            onAdFailedToShowFullScreenContent: (a, _) {
              a.dispose();
              if (!got.isCompleted) got.complete(false);
            },
          );
          ad.show(onUserEarnedReward: (_, _) => rewarded = true);
        },
        onAdFailedToLoad: (_) {
          if (!got.isCompleted) got.complete(false);
        },
      ),
    );
    return got.future.timeout(const Duration(minutes: 3), onTimeout: () => false);
  }

  /// Rewarded ad for one more Explore question: watch, then the server adds it. Returns the new status, or null.
  static Future<Map?> extraQuestion(BuildContext context) async {
    final api = apiOf(context);
    final ok = await showRewarded(context);
    if (!ok) return null;
    try {
      return await api.post('/api/explore/ad-reward') as Map;
    } catch (_) {
      return null;
    }
  }
}

/// A native ad drawn with Google's template in the app's own colours, inside a card like the ones around it, with a
/// plain "Sponsored" label. Takes no space at all until an ad has loaded, and none if there is no ad.
class NativeAdCard extends StatefulWidget {
  const NativeAdCard({super.key, required this.place, this.small = false, this.margin = const EdgeInsets.fromLTRB(14, 0, 14, 12)});
  final String place;
  final bool small;
  final EdgeInsets margin;

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  NativeAd? _ad;
  bool _loaded = false;
  bool? _dark;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A new theme (light/dark) needs a new ad: the template's colours are fixed when it loads.
    if (_dark != C.dark) {
      _dark = C.dark;
      _load();
    }
  }

  Future<void> _load() async {
    _ad?.dispose();
    _ad = null;
    _loaded = false;
    if (!await Ads.ready(context) || !mounted) return;
    final text = NativeTemplateTextStyle(textColor: C.text, size: 15, style: NativeTemplateFontStyle.bold);
    final ad = NativeAd(
      adUnitId: Ads.unit(widget.place),
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: widget.small ? TemplateType.small : TemplateType.medium,
        mainBackgroundColor: C.surface,
        cornerRadius: 14,
        callToActionTextStyle: NativeTemplateTextStyle(textColor: Colors.white, backgroundColor: C.accent, size: 14, style: NativeTemplateFontStyle.bold),
        primaryTextStyle: text,
        secondaryTextStyle: NativeTemplateTextStyle(textColor: C.text2, size: 13),
        tertiaryTextStyle: NativeTemplateTextStyle(textColor: C.text2, size: 12),
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted) setState(() => _ad = null);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ad == null || !_loaded) return const SizedBox.shrink();
    return Container(
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 10, bottom: 2),
          child: Text('Sponsored', style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.text3)),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: widget.small ? 96 : 330, maxHeight: widget.small ? 120 : 380),
          child: AdWidget(ad: _ad!),
        ),
      ]),
    );
  }
}

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'review_prompt.dart';
import 'theme.dart';

/// Keeps people on a supported app. The server says which version codes are allowed (set in the admin panel):
/// below the minimum, the whole app is replaced by "Update Jhamgat"; below the latest, a card offers the update
/// (at most once a day). Checked at start and whenever the app comes back to the front.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.api, required this.child});
  final Api api;
  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  static const _snoozeKey = 'update.snoozedUntil';
  static const _playId = 'np.jhamgat.app';

  int? mine;
  bool required = false;
  bool offered = false;
  String? message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    // Jhamgat Web is always the newest build the site serves: no Play Store updates to ask for.
    if (kIsWeb) return;
    try {
      final info = await PackageInfo.fromPlatform();
      mine ??= int.tryParse(info.buildNumber) ?? 0;
      // The server remembers which version each person runs (admin Users).
      final v = await widget.api.get('/api/app/version', {'build': mine, 'version': info.version}) as Map;
      final min = (v['minVersionCode'] as num?)?.toInt() ?? 0;
      final latest = (v['latestVersionCode'] as num?)?.toInt() ?? 0;
      final prefs = await SharedPreferences.getInstance();
      final snoozed = DateTime.now().millisecondsSinceEpoch < (prefs.getInt(_snoozeKey) ?? 0);
      if (!mounted) return;
      setState(() {
        message = (v['message'] as String?)?.trim();
        required = mine! < min;
        offered = !required && mine! < latest && !snoozed;
      });
    } catch (_) {
      // Offline or an older server: never block the app on this check.
    }
  }

  Future<void> _openStore() async {
    if (!await launchUrl(Uri.parse('market://details?id=$_playId'), mode: LaunchMode.externalApplication)) {
      await launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=$_playId'), mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _later() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_snoozeKey, DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch);
    setState(() => offered = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (offered)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12 + MediaQuery.paddingOf(context).bottom + 70,
            child: _OfferCard(message: message, onUpdate: _openStore, onLater: _later),
          ),
        // "Rate Jhamgat", now and then (never together with the update card).
        if (!offered && !required)
          ValueListenableBuilder<bool>(
            valueListenable: ReviewPrompt.card,
            builder: (context, show, _) => show
                ? Positioned(left: 12, right: 12, bottom: 12 + MediaQuery.paddingOf(context).bottom + 70, child: const RateCard())
                : const SizedBox.shrink(),
          ),
        if (required)
          Positioned.fill(
            child: _RequiredScreen(message: message, onUpdate: _openStore),
          ),
      ],
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.message, required this.onUpdate, required this.onLater});
  final String? message;
  final VoidCallback onUpdate;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      decoration: BoxDecoration(
        // always the dark banner, in both themes (its ink is white)
        color: const Color(0xFF1B2233),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x33101828), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(gradient: C.brandGradient, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.system_update_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'A new Jhamgat is ready',
                  style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                Text(
                  message?.isNotEmpty == true ? message! : 'Update for the latest fixes and features.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: T.cap.copyWith(color: Colors.white70),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onLater,
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: onUpdate,
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40), backgroundColor: C.accentBright, foregroundColor: C.text),
            child: const Text('Update'),
          ),
        ],
      ),
    ),
  );
}

/// Full screen, no way around it: this version no longer works with the server.
class _RequiredScreen extends StatelessWidget {
  const _RequiredScreen({required this.message, required this.onUpdate});
  final String? message;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Material(
      child: Container(
        decoration: const BoxDecoration(gradient: C.brandGradient),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 108,
                  height: 108,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(32)),
                  child: Image.asset('assets/brand/symbol.png'),
                ),
                const SizedBox(height: 28),
                Text(
                  'Update Jhamgat',
                  textAlign: TextAlign.center,
                  style: T.screen.copyWith(color: Colors.white, fontSize: 30),
                ),
                const SizedBox(height: 12),
                Text(
                  'This version is no longer supported. Update from Google Play to keep using Jhamgat. '
                  'Your groups, bills and money records are safe.',
                  textAlign: TextAlign.center,
                  style: T.body.copyWith(color: Colors.white.withValues(alpha: 0.9), fontSize: 16, height: 1.5),
                ),
                if (message?.isNotEmpty == true) ...[
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("WHAT'S NEW", style: T.lab.copyWith(color: Colors.white70)),
                        const SizedBox(height: 6),
                        Text(message!, style: T.body.copyWith(color: Colors.white)),
                      ],
                    ),
                  ),
                ],
                const Spacer(),
                FilledButton.icon(
                  onPressed: onUpdate,
                  style: FilledButton.styleFrom(backgroundColor: C.surface, foregroundColor: C.accentInk),
                  icon: const Icon(Icons.shop_rounded),
                  label: const Text('Update on Google Play'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

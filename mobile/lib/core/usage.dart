import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'session.dart';

/// Tells the server which screens are used and for how long, and the screen the app was left from, for the admin
/// Insights page. Only the screen's route pattern is sent (like /groups/:id): never ids, names or anything typed.
class UsageReporter {
  UsageReporter(this.session, this.router);

  final Session session;
  final GoRouter router;
  final _queue = <Map<String, dynamic>>[];
  AppLifecycleListener? _life;
  Timer? _timer;
  String? _screen;
  DateTime? _since;
  String _visit = _newKey();
  bool _foreground = true;
  bool _sending = false;
  int? _build;

  static String _newKey() {
    final r = Random();
    return '${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}${r.nextInt(1 << 30).toRadixString(36)}';
  }

  void start() {
    PackageInfo.fromPlatform().then((i) => _build = int.tryParse(i.buildNumber)).catchError((_) => null);
    router.routerDelegate.addListener(_onRoute);
    _life = AppLifecycleListener(onHide: _onLeave, onShow: _onReturn);
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _send());
    _onRoute();
  }

  void dispose() {
    router.routerDelegate.removeListener(_onRoute);
    _life?.dispose();
    _timer?.cancel();
  }

  /// The route pattern of what is on screen, e.g. /groups/:id (for a pushed screen, its own pattern).
  @visibleForTesting
  String? currentScreen() => _current();

  String? _current() {
    try {
      final cfg = router.routerDelegate.currentConfiguration;
      if (cfg.isEmpty) return null;
      final last = cfg.last;
      final path = last is ImperativeRouteMatch ? last.matches.fullPath : cfg.fullPath;
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  void _onRoute() {
    if (!_foreground) return;
    final now = _current();
    if (now == _screen) return;
    _finish(closedApp: false);
    _screen = now;
    _since = DateTime.now();
  }

  void _onLeave() {
    if (!_foreground) return;
    _foreground = false;
    _finish(closedApp: true);
    _send();
  }

  void _onReturn() {
    if (_foreground) return;
    _foreground = true;
    _visit = _newKey(); // each return to the app is a new "app open"
    _screen = _current();
    _since = DateTime.now();
  }

  void _finish({required bool closedApp}) {
    final s = _screen, at = _since;
    if (s == null || at == null || !session.signedIn) return;
    final ms = DateTime.now().difference(at).inMilliseconds;
    if (ms < 300 && !closedApp) return; // passing through a redirect
    _queue.add({'k': _visit, 's': s.length > 80 ? s.substring(0, 80) : s, 'at': at.toUtc().toIso8601String(), 'ms': ms, 'c': closedApp});
    if (_queue.length > 300) _queue.removeRange(0, _queue.length - 300);
    _since = DateTime.now();
  }

  Future<void> _send() async {
    if (_sending || _queue.isEmpty || !session.signedIn) return;
    _sending = true;
    final batch = _queue.take(100).toList();
    try {
      await session.api.post('/api/me/usage', {'visits': batch, 'build': _build});
      _queue.removeRange(0, batch.length);
    } catch (_) {
      // Offline or an older server: keep them for the next try.
    } finally {
      _sending = false;
    }
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'platform.dart' as platform;
import 'money_vault.dart';
import 'review_prompt.dart';

/// Signed-in state. The token is kept in Android Keystore-backed secure storage.
class Session extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  late final Api api = Api(() => token, _expired);

  String? token;
  Map<String, dynamic>? me;
  bool ready = false;

  /// Where to go after sign-in (deep link, invite, or the screen open when the session expired).
  String? pendingDestination;
  String? signedOutReason;

  int waitingCount = 0;
  int unreadCount = 0;

  /// Messages not seen yet across chats (muted and archived chats left out): the number on the Chats tab.
  int unreadMessages = 0;
  Timer? _poll;
  AppLifecycleListener? _lifecycle;

  /// Goes up whenever something new happens for this user (a bill, a payment, a message...). Open screens
  /// listen to it and refresh themselves, so nobody has to reload the app to see changes.
  int changeTick = 0;

  /// A call ringing for me, seen by polling (backup for when the call's push doesn't arrive).
  final ringingCall = ValueNotifier<Map?>(null);
  int _latestId = -1;
  String _latestAt = '';

  /// Run before signing out while the token is still valid (e.g. push removes this phone's registration).
  final beforeSignOut = <Future<void> Function()>[];

  /// Run when the server ends the session (expired or revoked elsewhere).
  final onExpired = <void Function()>[];

  /// The newest unread item, set when it arrives while the app is open (shown as an in-app banner).
  final incoming = ValueNotifier<Map?>(null);

  bool get signedIn => token != null;
  bool get needsProfile => me != null && (me!['displayName'] == null || me!['termsAccepted'] != true);
  int get myId => (me?['id'] as num?)?.toInt() ?? -1;
  String get firstName => (me?['displayName'] as String? ?? '').split(' ').first;

  Future<void> load() async {
    // Jhamgat Web: the session is an HttpOnly cookie the page can't read; the site already let us in.
    token = kIsWeb ? 'web' : await _storage.read(key: 'token');
    if (token != null) {
      try {
        me = Map<String, dynamic>.from(await api.get('/api/me'));
    ReviewPrompt.syncAccount(me!, api);
        ReviewPrompt.syncAccount(me!, api);
        _startPolling();
      } on ApiError catch (e) {
        if (e.status == 401) {
          token = null;
          if (kIsWeb) platform.goToWebLogin();
        }
        // Offline at launch: keep the token and let screens show their own offline state.
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> signIn(String newToken, Map<String, dynamic> user) async {
    token = newToken;
    me = user;
    signedOutReason = null;
    if (!kIsWeb) await _storage.write(key: 'token', value: newToken);
    _startPolling();
    notifyListeners();
  }

  Future<void> refreshMe() async {
    me = Map<String, dynamic>.from(await api.get('/api/me'));
    notifyListeners();
  }

  void setMe(Map<String, dynamic> user) {
    me = user;
    notifyListeners();
  }

  Future<void> signOut({bool callServer = true}) async {
    if (token != null) {
      for (final f in beforeSignOut) {
        await f().catchError((_) {});
      }
    }
    if (callServer && token != null) {
      try {
        await api.post(kIsWeb ? '/bff/logout' : '/api/auth/logout');
      } catch (_) {}
    }
    await _clear();
    if (kIsWeb) platform.goToWebLogin();
  }

  Future<void> _clear() async {
    _poll?.cancel();
    token = null;
    me = null;
    waitingCount = 0;
    unreadCount = 0;
    unreadMessages = 0;
    _latestId = -1;
    _latestAt = '';
    incoming.value = null;
    if (!kIsWeb) await _storage.delete(key: 'token');
    await MoneyVault.clear(); // private balances and drafts never outlive the session
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('lastLocation');
    notifyListeners();
  }

  void _expired(String message) {
    if (token == null) return;
    signedOutReason = message;
    for (final f in onExpired) {
      f();
    }
    _clear().then((_) {
      if (kIsWeb) platform.goToWebLogin();
    });
  }

  /// Something changed on this phone (left a group, archived...): open screens refresh themselves.
  void dataChanged() {
    changeTick++;
    notifyListeners();
  }

  static const _every = Duration(seconds: 8);

  void _startPolling() {
    _poll?.cancel();
    _latestId = -1;
    refreshBadges();
    _poll = Timer.periodic(_every, (_) => refreshBadges());
    // Check straight away when the app comes back to the screen; stop checking while it's in the background.
    _lifecycle ??= AppLifecycleListener(
      onResume: () {
        if (token == null) return;
        refreshBadges();
        _poll?.cancel();
        _poll = Timer.periodic(_every, (_) => refreshBadges());
      },
      onPause: () => _poll?.cancel(),
    );
  }

  Future<void> refreshBadges() async {
    if (token == null) return;
    try {
      final a = await api.get('/api/activity/pulse');
      final w = (a['waitingCount'] as num).toInt();
      final u = (a['unreadCount'] as num).toInt();
      final um = (a['unreadMessages'] as num?)?.toInt() ?? 0;
      final latest = (a['latestId'] as num).toInt();
      final latestAt = (a['latestAt'] ?? '').toString();
      final first = _latestId < 0;
      final isNew = !first && latest > _latestId;
      final changed = isNew || (!first && latestAt != _latestAt) || w != waitingCount || u != unreadCount || um != unreadMessages;
      _latestId = latest;
      _latestAt = latestAt;
      if (isNew && a['latest'] != null) incoming.value = Map.from(a['latest']);
      ringingCall.value = a['ringingCall'] == null ? null : Map.from(a['ringingCall']);
      if (changed) {
        waitingCount = w;
        unreadCount = u;
        unreadMessages = um;
        if (!first) changeTick++;
        notifyListeners();
      }
    } catch (_) {}
  }
}

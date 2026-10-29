import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'widgets.dart';

/// Chat lock for one-to-one chats: a 4-digit PIN kept on this phone (in Android's encrypted storage), never sent
/// to the server. Locked chats ask for the PIN when opened, and hide their messages in the chat list and in
/// notifications. Once opened they stay open until the app goes to the background.
class ChatLock with WidgetsBindingObserver {
  ChatLock._();
  static final _instance = ChatLock._();
  static const _storage = FlutterSecureStorage();
  static const _pinKey = 'chatlock.pin';

  /// Locked chat ids live in plain preferences: the notification isolate needs them, and they aren't secret.
  static const chatsKey = 'chatlock.chats';

  static Set<int> _locked = {};
  static final _open = <int>{};
  static bool _ready = false;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _locked = (prefs.getStringList(chatsKey) ?? []).map(int.tryParse).whereType<int>().toSet();
    if (!_ready) WidgetsBinding.instance.addObserver(_instance);
    _ready = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _open.clear();
  }

  static bool isLocked(dynamic groupId) => _locked.contains(groupId is int ? groupId : int.tryParse('$groupId'));

  /// Locked and not opened with the PIN since the app came to the front.
  static bool needsPin(int groupId) => _locked.contains(groupId) && !_open.contains(groupId);

  static void opened(int groupId) => _open.add(groupId);

  static Future<bool> hasPin() async => (await _storage.read(key: _pinKey)) != null;

  static Future<bool> check(String pin) async => (await _storage.read(key: _pinKey)) == pin;

  static Future<void> setPin(String pin) => _storage.write(key: _pinKey, value: pin);

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(chatsKey, _locked.map((e) => '$e').toList());
  }

  static Future<void> lock(int groupId) async {
    _locked.add(groupId);
    _open.add(groupId); // it's on screen now; it locks when the app goes to the background
    await _save();
  }

  static Future<void> unlock(int groupId) async {
    _locked.remove(groupId);
    await _save();
  }

  /// Forgot the PIN: after confirming the phone number, every lock and the PIN are removed.
  static Future<void> reset() async {
    _locked.clear();
    _open.clear();
    await _save();
    await _storage.delete(key: _pinKey);
  }

  /// Locks a chat, creating the PIN first if there is none. True when locked.
  static Future<bool> lockWithPin(BuildContext context, int groupId) async {
    if (!await hasPin()) {
      if (!context.mounted) return false;
      final ok = await Navigator.push<bool>(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PinScreen(create: true)));
      if (ok != true) return false;
    }
    await lock(groupId);
    return true;
  }

  /// Asks for the PIN. True when it was right (or reset after "Forgot PIN").
  static Future<bool> askPin(BuildContext context, {String title = 'Enter your chat PIN'}) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => PinScreen(title: title)));
    return ok == true;
  }
}

/// Four dots and a number pad. [create]: type a new PIN twice. Otherwise: check the PIN, with "Forgot PIN?".
class PinScreen extends StatefulWidget {
  const PinScreen({super.key, this.create = false, this.title = 'Enter your chat PIN'});
  final bool create;
  final String title;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String pin = '';
  String? first; // create: the PIN typed the first time
  String? error;
  int wrong = 0;
  DateTime? waitUntil;

  String get title => widget.create ? (first == null ? 'Create a 4-digit PIN' : 'Type it again') : widget.title;

  Future<void> _tap(String d) async {
    if (waitUntil != null && DateTime.now().isBefore(waitUntil!)) return;
    HapticFeedback.selectionClick();
    setState(() {
      error = null;
      if (d == '<') {
        if (pin.isNotEmpty) pin = pin.substring(0, pin.length - 1);
      } else if (pin.length < 4) {
        pin += d;
      }
    });
    if (pin.length == 4) await _done();
  }

  Future<void> _done() async {
    final p = pin;
    if (widget.create) {
      if (first == null) {
        setState(() {
          first = p;
          pin = '';
        });
      } else if (first == p) {
        await ChatLock.setPin(p);
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() {
          first = null;
          pin = '';
          error = "The PINs didn't match. Start again.";
        });
      }
      return;
    }
    if (await ChatLock.check(p)) {
      if (mounted) Navigator.pop(context, true);
      return;
    }
    wrong++;
    setState(() {
      pin = '';
      if (wrong % 5 == 0) {
        waitUntil = DateTime.now().add(const Duration(seconds: 30));
        error = 'Too many tries. Wait 30 seconds.';
      } else {
        error = 'Wrong PIN. Try again.';
      }
    });
  }

  /// Confirms the phone number with a sign-in code, then removes the PIN and every lock.
  Future<void> _forgot() async {
    final sure = await confirmDialog(context,
        title: 'Forgot your PIN?',
        body: "We'll send a code to your number. After that, the PIN and all chat locks on this phone are removed. Your messages stay.",
        confirm: 'Send code');
    if (!sure || !mounted) return;
    final api = apiOf(context);
    try {
      final sent = await api.post('/api/auth/reauth/request');
      if (!mounted) return;
      final code = await askText(context,
          title: 'Enter the code',
          body: 'Sent to your number.${sent['devCode'] != null ? ' Dev code: ${sent['devCode']}' : ''}',
          hint: '6-digit code',
          action: 'Confirm');
      if (code == null) return;
      await api.post('/api/auth/reauth/verify', {'code': code.trim()});
      await ChatLock.reset();
      if (!mounted) return;
      toast(context, 'Chat locks removed. You can lock chats again with a new PIN.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context, false))),
      body: SafeArea(
        child: Column(children: [
          const Spacer(),
          const Icon(Icons.lock_rounded, size: 40, color: C.accent),
          const Gap(12),
          Text(title, style: T.t2),
          const Gap(6),
          Text(widget.create ? 'You\'ll use it to open locked chats on this phone.' : 'This chat is locked.', style: T.cap),
          const Gap(24),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 4; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                margin: const EdgeInsets.symmetric(horizontal: 10),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < pin.length ? C.accent : Colors.transparent,
                  border: Border.all(color: error != null ? C.errInk : C.accent, width: 2),
                ),
              ),
          ]),
          SizedBox(height: 40, child: Center(child: Text(error ?? '', style: T.cap.copyWith(color: C.errInk)))),
          for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['', '0', '<']])
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final k in row)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: SizedBox(
                    width: 76,
                    height: 64,
                    child: k.isEmpty
                        ? null
                        : TextButton(
                            style: TextButton.styleFrom(shape: const CircleBorder(), backgroundColor: k == '<' ? null : C.neutralBg),
                            onPressed: () => _tap(k),
                            child: k == '<'
                                ? const Icon(Icons.backspace_outlined, color: C.text2)
                                : Text(k, style: T.t1.copyWith(fontWeight: FontWeight.w600)),
                          ),
                  ),
                ),
            ]),
          const Gap(8),
          if (!widget.create) TextButton(onPressed: _forgot, child: const Text('Forgot PIN?')),
          const Spacer(),
        ]),
      ),
    );
  }
}

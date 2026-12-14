import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'auth_layout.dart';
/// Demo-account hint on the sign-in screen: on in debug, or in test builds via --dart-define=DEMO_HINTS=true.
const showDemoHints = bool.fromEnvironment('DEMO_HINTS', defaultValue: kDebugMode);

/// A02 · Phone number.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key, this.intent});
  final String? intent;

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  final ctrl = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final s = sessionOf(context);
    if (widget.intent == 'create' && s.pendingDestination == null) s.pendingDestination = '/groups-new';
  }

  bool get valid => RegExp(r'^9\d{9}$').hasMatch(ctrl.text.replaceAll(' ', ''));

  Future<void> submit() async {
    if (!valid) {
      setState(() => error = 'Enter a 10-digit Nepali mobile number, like 98XXXXXXXX.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await apiOf(context).post('/api/auth/otp/request', {'phone': ctrl.text});
      if (!mounted) return;
      context.push(Uri(path: '/login/otp', queryParameters: {
        'phone': ctrl.text,
        if (r['devCode'] != null) 'dev': r['devCode'],
        if (r['resendsLeft'] != null) 'left': '${r['resendsLeft']}',
      }).toString());
    } on ApiError catch (e) {
      if (e.code == 'RESEND_COOLDOWN' && mounted) {
        // A code was just sent; go enter it rather than blocking.
        context.push(Uri(path: '/login/otp', queryParameters: {'phone': ctrl.text}).toString());
      } else {
        setState(() => error = e.message);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      step: 1,
      title: 'What\'s your number?',
      subtitle: "New here or coming back, it works the same way. We'll text you a 6-digit code.",
      button: AuthButton('Continue', busy: busy, onPressed: ctrl.text.length == 10 ? submit : null),
      below: [AuthLink("I can't use my old number", onPressed: () => context.push('/recovery'))],
      children: [
        TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600, letterSpacing: 1.2, color: C.text),
          decoration: authInput(
            hint: '98XXXXXXXX',
            error: error,
            prefix: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 12, 0),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🇳🇵', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                const Text('+977', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: C.text)),
                const SizedBox(width: 12),
                Container(width: 1, height: 26, color: C.border),
              ]),
            ),
          ),
          onChanged: (_) => setState(() => error = null),
          onSubmitted: (_) => submit(),
        ),
        const Gap(14),
        Row(children: [
          const Icon(Icons.lock_outline_rounded, size: 16, color: C.text2),
          const SizedBox(width: 8),
          Expanded(child: Text('Your number stays private. Friends find you only if they already have it.', style: T.cap.copyWith(fontSize: 13))),
        ]),
        if (showDemoHints) ...[
          const Gap(24),
          Note(
            title: 'Demo accounts (test build):',
            text: '9800000001 Bikash · 9800000002 Asha · 9800000003 Milan · 9800000004 Riya · 9800000005 Nisha (not in a group). '
                'The code is shown on the next screen.',
          ),
        ],
      ],
    );
  }
}

/// A03 · One-time code, with incorrect / expired / throttled / cooldown states.
class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone, this.devCode, this.resendsLeft});
  final String phone;
  final String? devCode;
  final int? resendsLeft;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final ctrl = TextEditingController();
  String? error;
  String? devCode;
  bool busy = false;
  bool expired = false;
  int cooldown = 60;
  int? resendsLeft;
  /// Seconds until the number is unblocked, when it has been blocked.
  int? blockedFor;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    devCode = widget.devCode;
    resendsLeft = widget.resendsLeft;
    _startCooldown(60);
  }

  void _startCooldown(int s) {
    timer?.cancel();
    setState(() => cooldown = s);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        cooldown = cooldown > 0 ? cooldown - 1 : 0;
        if (blockedFor != null) blockedFor = blockedFor! > 0 ? blockedFor! - 1 : null;
        if (cooldown == 0 && blockedFor == null && !expired) {
          expired = true;
          error = 'This code has expired. Request a new one.';
        }
      });
      if (cooldown == 0 && blockedFor == null) t.cancel();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> verify() async {
    if (ctrl.text.length != 6 || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final session = sessionOf(context);
    try {
      final r = await session.api.post('/api/auth/otp/verify', {'phone': widget.phone, 'code': ctrl.text, 'deviceName': 'Android phone'});
      await session.signIn(r['token'], Map<String, dynamic>.from(r['user']));
      if (!mounted) return;
      if (session.needsProfile) {
        context.go('/setup/profile');
      } else {
        final dest = session.pendingDestination ?? '/explore';
        session.pendingDestination = null;
        context.go(dest);
      }
    } on ApiError catch (e) {
      setState(() {
        error = e.message;
        if (e.code == 'OTP_BLOCKED') _block(e);
        expired = e.code == 'OTP_EXPIRED' || e.code == 'THROTTLED' || e.code == 'OTP_BLOCKED';
        ctrl.clear(); // typed phone is kept; only the wrong code is cleared
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _block(ApiError e) {
    blockedFor = (e.details['retryAfterSeconds'] as num?)?.toInt() ?? 3 * 3600;
    resendsLeft = 0;
    _startCooldown(0);
  }

  Future<void> resend() async {
    if (resendsLeft == 0 || blockedFor != null) return;
    try {
      final r = await apiOf(context).post('/api/auth/otp/request', {'phone': widget.phone});
      setState(() {
        devCode = r['devCode'];
        resendsLeft = (r['resendsLeft'] as num?)?.toInt() ?? resendsLeft;
        error = null;
        expired = false;
        ctrl.clear();
      });
      _startCooldown((r['resendInSeconds'] as num?)?.toInt() ?? 60);
      if (mounted) toast(context, 'New code sent.');
    } on ApiError catch (e) {
      final wait = (e.details['retryAfterSeconds'] as num?)?.toInt();
      if (wait != null && e.code == 'RESEND_COOLDOWN') _startCooldown(wait);
      setState(() {
        if (e.code == 'OTP_BLOCKED') _block(e);
        error = e.message;
      });
    }
  }

  static String _hm(int s) => s >= 3600 ? '${s ~/ 3600} h ${(s % 3600) ~/ 60} min' : s >= 60 ? '${(s + 59) ~/ 60} min' : '$s s';

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      step: 2,
      title: 'Enter the code',
      subtitle: 'We sent a 6-digit code to +977 ${widget.phone}.',
      button: blockedFor != null
          ? const SizedBox.shrink()
          : AuthButton(expired ? 'Request a new code' : 'Verify', busy: busy,
              onPressed: expired ? (cooldown == 0 && resendsLeft != 0 ? resend : null) : (ctrl.text.length == 6 ? verify : null)),
      below: [
        if (blockedFor == null)
          TextButton(
            onPressed: cooldown > 0 || resendsLeft == 0 ? null : resend,
            style: TextButton.styleFrom(foregroundColor: C.text, minimumSize: const Size.fromHeight(46)),
            child: Text(
              cooldown > 0
                  ? 'Resend code in ${cooldown}s'
                  : resendsLeft == 0
                      ? 'No resends left'
                      : 'Resend code${resendsLeft == null ? '' : ' ($resendsLeft left)'}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
      ],
      children: [
        OtpBoxes(
          controller: ctrl,
          error: error != null,
          enabled: blockedFor == null,
          onChanged: (v) {
            setState(() => error = null);
            if (v.length == 6) verify();
          },
        ),
        if (error != null) ...[
          const Gap(10),
          Text(error!, style: T.cap.copyWith(color: C.err, fontSize: 13.5)),
        ],
        const Gap(16),
        Row(children: [
          Expanded(child: _Countdown(seconds: cooldown, total: 60, blockedFor: blockedFor, expired: expired)),
          TextButton(
            onPressed: () => context.pop(),
            style: TextButton.styleFrom(foregroundColor: C.text),
            child: const Text('Change number', style: TextStyle(fontWeight: FontWeight.w600, decoration: TextDecoration.underline)),
          ),
        ]),
        if (blockedFor != null) ...[
          const Gap(16),
          Note(
            tone: Tone.err,
            icon: Icons.lock_clock,
            text: 'For your safety this number is blocked for 3 hours after too many codes. Try again in ${_hm(blockedFor!)}.',
          ),
        ],
        if (resendsLeft == 0 && cooldown > 0) ...[
          const Gap(8),
          Text('This is the last code we can send for 3 hours.', style: T.cap),
        ],
        // Shown only when the dev server returns the code (SMS not connected); a production server never does.
        if (devCode != null) ...[
          const Gap(20),
          Note(title: 'Dev code:', text: '$devCode (SMS delivery is not connected in this build).', child: null),
          Btn('Fill dev code', kind: BtnKind.text, onPressed: () {
            ctrl.text = devCode!;
            verify();
          }),
        ],
      ],
    );
  }
}

/// The code's 60 seconds, as one quiet line.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.seconds, required this.total, this.blockedFor, required this.expired});
  final int seconds, total;
  final int? blockedFor;
  final bool expired;

  @override
  Widget build(BuildContext context) {
    final bad = blockedFor != null || expired;
    final text = blockedFor != null
        ? 'Blocked for now'
        : expired
            ? 'This code has expired'
            : 'Code expires in 0:${seconds.toString().padLeft(2, '0')}';
    return Row(children: [
      Icon(bad ? Icons.error_outline_rounded : Icons.schedule_rounded, size: 17, color: bad ? C.err : C.text2),
      const SizedBox(width: 6),
      Flexible(child: Text(text, style: T.cap.copyWith(fontSize: 13.5, color: bad ? C.err : C.text2, fontFeatures: const [FontFeature.tabularFigures()]))),
    ]);
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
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
      context.push(Uri(path: '/login/otp', queryParameters: {'phone': ctrl.text, if (r['devCode'] != null) 'dev': r['devCode']}).toString());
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
    return Scaffold(
      appBar: AppBar(leading: const BackButton()),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Enter your mobile number', style: T.t1),
        const Gap(8),
        Text("New here or coming back, it works the same way: we'll send a 6-digit code to this number.", style: T.cap.copyWith(fontSize: 15)),
        const Gap(24),
        TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          style: T.body.copyWith(fontSize: 20, letterSpacing: 1.5),
          decoration: InputDecoration(
            labelText: 'Mobile number',
            prefixText: '+977  ',
            hintText: '98XXXXXXXX',
            errorText: error,
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => error = null),
          onSubmitted: (_) => submit(),
        ),
        const Gap(20),
        Btn('Continue', busy: busy, onPressed: ctrl.text.length == 10 ? submit : null),
        const Gap(12),
        Btn("I can't use my old number", kind: BtnKind.text, onPressed: () => context.push('/recovery')),
        if (showDemoHints) ...[
          const Gap(24),
          Note(
            title: 'Demo accounts (test build):',
            text: '9800000001 Bikash · 9800000002 Asha · 9800000003 Milan · 9800000004 Riya · 9800000005 Nisha (not in a group). '
                'The code is shown on the next screen.',
          ),
        ],
      ]),
    );
  }
}

/// A03 · One-time code, with incorrect / expired / throttled / cooldown states.
class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.phone, this.devCode});
  final String phone;
  final String? devCode;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final ctrl = TextEditingController();
  String? error;
  String? devCode;
  bool busy = false;
  bool expired = false;
  int cooldown = 30;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    devCode = widget.devCode;
    _startCooldown(30);
  }

  void _startCooldown(int s) {
    timer?.cancel();
    setState(() => cooldown = s);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => cooldown = cooldown > 0 ? cooldown - 1 : 0);
      if (cooldown == 0) t.cancel();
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
        expired = e.code == 'OTP_EXPIRED' || e.code == 'THROTTLED';
        ctrl.clear(); // typed phone is kept; only the wrong code is cleared
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resend() async {
    try {
      final r = await apiOf(context).post('/api/auth/otp/request', {'phone': widget.phone});
      setState(() {
        devCode = r['devCode'];
        error = null;
        expired = false;
      });
      _startCooldown((r['resendInSeconds'] as num?)?.toInt() ?? 30);
      if (mounted) toast(context, 'New code sent.');
    } on ApiError catch (e) {
      final wait = (e.details['retryAfterSeconds'] as num?)?.toInt();
      if (wait != null && e.code == 'RESEND_COOLDOWN') _startCooldown(wait);
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: const BackButton()),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Enter the code', style: T.t1),
        const Gap(8),
        Text('Sent to +977 ${widget.phone}. It expires in 5 minutes.', style: T.cap.copyWith(fontSize: 15)),
        TextButton(onPressed: () => context.pop(), child: const Text('Change number')),
        const Gap(8),
        TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textAlign: TextAlign.center,
          style: T.amt.copyWith(fontSize: 28, letterSpacing: 12),
          decoration: InputDecoration(labelText: '6-digit code', errorText: error, errorMaxLines: 3, counterText: ''),
          onChanged: (v) {
            setState(() => error = null);
            if (v.length == 6) verify();
          },
        ),
        const Gap(20),
        Btn(expired ? 'Request a new code' : 'Verify', busy: busy, onPressed: expired ? (cooldown == 0 ? resend : null) : (ctrl.text.length == 6 ? verify : null)),
        const Gap(8),
        Btn(cooldown > 0 ? 'Resend code in ${cooldown}s' : 'Resend code', kind: BtnKind.text, onPressed: cooldown > 0 ? null : resend),
        // Shown only when the dev server returns the code (SMS not connected); a production server never does.
        if (devCode != null) ...[
          const Gap(16),
          Note(
            title: 'Dev code:',
            text: '$devCode (SMS delivery is not connected in this build).',
            child: null,
          ),
          Btn('Fill dev code', kind: BtnKind.text, onPressed: () {
            ctrl.text = devCode!;
            verify();
          }),
        ],
      ]),
    );
  }
}

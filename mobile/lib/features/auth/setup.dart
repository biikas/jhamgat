import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'auth_layout.dart';
import 'primer.dart';

/// A04 · Display name and terms. QR setup is not asked for here; it's optional and can wait.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final name = TextEditingController();
  bool terms = false;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    name.text = sessionOf(context).me?['displayName'] ?? '';
  }

  String get initials {
    final p = name.text.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    return (p.length > 1 ? p.first[0] + p.last[0] : p.first.substring(0, p.first.length >= 2 ? 2 : 1)).toUpperCase();
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final s = sessionOf(context);
      final me = await s.api.put('/api/me', {'displayName': name.text.trim(), 'acceptTerms': terms});
      s.setMe(Map<String, dynamic>.from(me));
      if (mounted) context.go('/setup/permissions');
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ok = name.text.trim().length >= 2 && terms;
    return AuthPage(
      step: 3,
      canBack: false,
      title: 'What should friends call you?',
      subtitle: 'Use the name people know you by. It shows in chats, plans and bills.',
      button: AuthButton('Continue', busy: busy, onPressed: ok ? save : null),
      children: [
        TextField(
          controller: name,
          autofocus: name.text.isEmpty,
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: C.text),
          decoration: authInput(
            hint: 'Full name',
            error: error,
            prefix: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 10, 10), child: Avatar(initials, size: 34)),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const Gap(22),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => terms = !terms),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: terms ? C.text : C.border, width: terms ? 1.4 : 1),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 1),
                decoration: BoxDecoration(
                  color: terms ? C.text : Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: terms ? C.text : C.text3, width: 1.5),
                ),
                child: terms ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(checked: terms, child: Text('I agree to the Terms and Privacy Policy', style: T.body.copyWith(fontWeight: FontWeight.w600))),
                  const SizedBox(height: 3),
                  Text('We keep track of bills and who has paid. We never move money.', style: T.cap.copyWith(fontSize: 13)),
                ]),
              ),
            ]),
          ),
        ),
        const Gap(6),
        Row(children: [
          TextButton(
            onPressed: () => openPublicPage(context, PublicPage.terms),
            style: TextButton.styleFrom(foregroundColor: C.text2),
            child: const Text('Read terms', style: TextStyle(decoration: TextDecoration.underline)),
          ),
          TextButton(
            onPressed: () => openPublicPage(context, PublicPage.privacy),
            style: TextButton.styleFrom(foregroundColor: C.text2),
            child: const Text('Read privacy policy', style: TextStyle(decoration: TextDecoration.underline)),
          ),
        ]),
      ],
    );
  }
}

/// A05 · Notification permission, asked only after explaining the benefit. Denial never blocks.
class PermissionScreen extends StatelessWidget {
  const PermissionScreen({super.key});

  void _next(BuildContext context) {
    SharedPreferences.getInstance().then((p) => p.setBool('pushPermissionAsked', true));
    final s = sessionOf(context);
    final dest = s.pendingDestination ?? '/explore';
    s.pendingDestination = null;
    context.go(dest);
  }

  @override
  Widget build(BuildContext context) => PrimerLayout(
        art: const NotifyArt(),
        eyebrow: 'Stay in the loop',
        title: 'Know when it matters',
        body: 'Get a heads-up the moment something needs you, and nothing more.',
        points: notifyPoints,
        promise: notifyPromise,
        allow: 'Turn on notifications',
        onAllow: () async {
          await Permission.notification.request();
          if (context.mounted) _next(context);
        },
        onLater: () => _next(context),
      );
}

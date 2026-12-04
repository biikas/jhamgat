import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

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
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, title: const Text('About you')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Center(child: Avatar(initials, size: 72)),
        const Gap(6),
        Center(child: Text('Friends see your initials. You can add a photo later in Profile.', style: T.cap)),
        const Gap(20),
        TextField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          decoration: InputDecoration(labelText: 'Your name', hintText: 'The name friends know you by', errorText: error),
          onChanged: (_) => setState(() {}),
        ),
        const Gap(8),
        CheckboxListTile(
          value: terms,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: (v) => setState(() => terms = v ?? false),
          title: Text('I agree to the Terms and Privacy Policy', style: T.body),
          subtitle: Text('We keep track of bills and who has paid. We never move money.', style: T.cap),
        ),
        Row(children: [
          TextButton(onPressed: () => openPublicPage(context, PublicPage.terms), child: const Text('Read terms')),
          TextButton(onPressed: () => openPublicPage(context, PublicPage.privacy), child: const Text('Read privacy policy')),
        ]),
      ]),
      bottomNavigationBar: Footer(children: [Btn('Continue', busy: busy, onPressed: ok ? save : null)]),
    );
  }
}

/// A05 · Notification permission, asked only after explaining the benefit. Denial never blocks.
class PermissionScreen extends StatelessWidget {
  const PermissionScreen({super.key});

  void _next(BuildContext context) {
    final s = sessionOf(context);
    final dest = s.pendingDestination ?? '/explore';
    s.pendingDestination = null;
    context.go(dest);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.notifications_active_outlined, size: 48, color: C.accent),
        const Gap(16),
        Text('Know when it matters', style: T.t1),
        const Gap(12),
        Text('Get a notification when:', style: T.body),
        const Gap(8),
        for (final t in [
          'a friend reports paying you, so you can check and confirm',
          'your payment is confirmed',
          'a plan you\'re in changes',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.check, size: 20, color: C.accent),
              const SizedBox(width: 10),
              Expanded(child: Text(t, style: T.body)),
            ]),
          ),
        const Gap(8),
        const Note(text: 'Amounts are hidden on your lock screen by default. Everything is also in Activity, even if you say no.'),
      ]),
      bottomNavigationBar: Footer(children: [
        Btn('Turn on notifications', onPressed: () async {
          await Permission.notification.request();
          if (context.mounted) _next(context);
        }),
        Btn('Not now', kind: BtnKind.text, onPressed: () => _next(context)),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// "How Jhamgat keeps you safe": what protects each part of the app, in plain words. Every line here must stay true
/// to what the app and server actually do. Chats are NOT end-to-end encrypted, and the page says so.
class SecurityScreen extends StatelessWidget {
  const SecurityScreen({super.key});

  static const _modules = <(IconData, Color, String, List<String>)>[
    (Icons.lock_person_rounded, Color(0xFF2F6BFF), 'Signing in', [
      'You sign in with a one-time code sent to your phone. Codes work for 60 seconds, and a number is paused for 3 hours after too many tries.',
      'We keep only a one-way fingerprint (SHA-256) of each code and of your login token, never the token itself.',
      'If you don\'t use the app for 30 days, you\'re signed out. You can see every signed-in device in Profile and sign any of them out.',
    ]),
    (Icons.https_rounded, Color(0xFF12B76A), 'Connection', [
      'Every request carries your private sign-in key, and the server checks it before showing or changing anything.',
      'Right now the app reaches our server directly, and that connection is not encrypted yet. If it can\'t be reached, the app uses a backup route over HTTPS through Cloudflare. We\'re working to make HTTPS the only route.',
    ]),
    (Icons.forum_rounded, Color(0xFF7A5AF8), 'Chats and calls', [
      'Only members of a chat can open its messages, photos, videos and voice notes. Every file is checked against who is allowed to see it.',
      'Lock any one-to-one chat with a PIN. The PIN stays on your phone and is never sent to us; locked chats are hidden in the list and in notifications.',
      'Block anyone at any time. They can\'t message you, and their messages are hidden from you.',
      'Chats are not end-to-end encrypted. They are encrypted on the way to our server and protected by these access checks, but our server can technically read them.',
    ]),
    (Icons.receipt_long_rounded, Color(0xFFFF7A1A), 'Bills and money', [
      'Jhamgat never moves money and never asks for your bank or wallet login. It only keeps track of who paid what.',
      'Only the people in a bill can see it. Changes to a bill are recorded, and a payment counts only when the person who was paid confirms it.',
      'My Money is private to you. What it saves on your phone for offline use is encrypted by Android and wiped when you sign out.',
    ]),
    (Icons.place_rounded, Color(0xFFE5174B), 'Location and Explore', [
      'Your location is used only while you have Jhamgat open, to find places near you.',
      'It is never shown to friends, groups or in posts.',
      'Explore searches go to Google Maps and our AI helper without your name or phone number.',
    ]),
    (Icons.diversity_3_rounded, Color(0xFF0A8F78), 'Community and stories', [
      'You choose who sees each post and story. Circles have named hosts who approve members.',
      'Report any post, story or person; reports go to a real person on our team.',
    ]),
    (Icons.laptop_chromebook_rounded, Color(0xFF0BA5EC), 'Jhamgat Web', [
      'Using Jhamgat on a computer needs your phone to scan a QR code. Each computer session ends after 7 days, and you can sign it out from your phone at any time.',
    ]),
    (Icons.admin_panel_settings_rounded, Color(0xFF475467), 'Our team and servers', [
      'Only a small team can sign in to the admin panel, and every admin action is written to an audit log.',
      'The database is backed up before every update, and backups are kept private.',
      'You can download all your data or delete your account at any time from Profile.',
    ]),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(backgroundColor: Colors.white, surfaceTintColor: Colors.white, title: const Text('Security')),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          Text('How Jhamgat keeps you safe', style: T.hero.copyWith(fontSize: 26, height: 1.15, letterSpacing: -0.5)),
          const Gap(8),
          Text('What protects each part of the app, in plain words. If something here is unclear, ask us from Help and support.',
              style: T.body.copyWith(color: C.text2, height: 1.45)),
          const Gap(20),
          for (final (icon, color, title, points) in _modules) _Module(icon: icon, color: color, title: title, points: points),
          const Gap(8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Found a security problem?', style: T.body.copyWith(fontWeight: FontWeight.w700)),
              const Gap(4),
              Text('Tell us from Help and support. We look at every report and reply.', style: T.cap.copyWith(fontSize: 13.5, height: 1.4)),
              const Gap(10),
              OutlinedButton.icon(
                onPressed: () => context.push('/profile/support'),
                icon: const Icon(Icons.support_agent_rounded, size: 18),
                label: const Text('Help and support'),
                style: OutlinedButton.styleFrom(foregroundColor: C.text, backgroundColor: Colors.white, side: const BorderSide(color: C.border)),
              ),
            ]),
          ),
        ]),
      );
}

class _Module extends StatelessWidget {
  const _Module({required this.icon, required this.color, required this.title, required this.points});
  final IconData icon;
  final Color color;
  final String title;
  final List<String> points;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.border)),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: C.tint(color, 0.12), borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 20, color: color),
            ),
            title: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 15.5)),
            subtitle: Text('${points.length} ${points.length == 1 ? 'protection' : 'protections'}', style: T.cap.copyWith(fontSize: 12.5)),
            children: [
              for (final p in points)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        p.startsWith('Chats are not end-to-end') ? Icons.info_outline_rounded : Icons.check_circle_rounded,
                        size: 17,
                        color: p.startsWith('Chats are not end-to-end') ? C.text2 : color,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(p, style: T.body.copyWith(fontSize: 14, height: 1.45, color: C.text))),
                  ]),
                ),
            ],
          ),
        ),
      );
}

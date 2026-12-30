import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'business.dart';
import '../../core/extras.dart';
import '../../core/review_prompt.dart';
import '../../core/session.dart';
import '../../core/buddies.dart';
import '../../core/theme.dart';
import 'buddy_studio.dart';
import '../../core/widgets.dart';

/// U01 · Profile and settings.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final me = s.me ?? {};
    Widget row(IconData i, Color c, String t, String path, {String? sub}) =>
        RowTile(leading: IconBadge(i, color: c, filled: true, size: 36), title: t, subtitle: sub,
            // Main tabs are switched to, not stacked on top of Profile.
            onTap: () => path.startsWith('/money?') ? context.go(path) : context.push(path));
    return Scaffold(
      appBar: AppBar(title: Text('Profile', style: T.screen)),
      body: RefreshIndicator(
        onRefresh: s.refreshMe,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 20, 8, 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF5B3FE0), Color(0xFF7A5AF8), Color(0xFFB06CFF)],
              ),
              borderRadius: BorderRadius.circular(26),
              boxShadow: S.glow(C.profile),
            ),
            child: Row(children: [
              Builder(builder: (_) {
                final ring = Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: _PhotoButton(me: me),
                );
                final aura = me['aura'] as String?;
                // Your animated avatar, here too.
                if (aura == null || !Extras.auras.contains(aura)) return ring;
                return AuraAvatar(aura: aura, size: 70, child: ring);
              }),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text(me['displayName'] ?? '', style: T.t2.copyWith(color: Colors.white, fontSize: 19), overflow: TextOverflow.ellipsis)),
                  ]),
                  const SizedBox(height: 2),
                  Text(me['phone'] ?? '', style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                ]),
              ),
              IconButton(
                tooltip: 'Edit name',
                style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.18)),
                icon: const Icon(Icons.edit_rounded, color: Colors.white),
                onPressed: () async {
                  final n = await askText(context, title: 'Your name', initial: me['displayName'], action: 'Save', maxLines: 1);
                  if (n == null) return;
                  try {
                    s.setMe(Map<String, dynamic>.from(await s.api.put('/api/me', {'displayName': n})));
                  } catch (e) {
                    if (context.mounted) showErr(context, e);
                  }
                },
              ),
            ]),
          ),
          const Gap(16),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.local_fire_department_rounded, const Color(0xFFE8590C), 'Look and feel', '/look', sub: 'Animated avatar, light or dark mode'),
            const Hr(),
            row(Icons.assistant_rounded, C.profile, 'What can Jhamgat do?', '/guide', sub: 'Ask the Jhamgat guide anything about the app'),
          ]),
          const Gap(16),
          // Today's mood, for people whose picture is their Buddy
          ValueListenableBuilder(
            valueListenable: Buddies.pick,
            builder: (context, bp, _) => bp == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: AppCard(padding: const EdgeInsets.fromLTRB(10, 6, 14, 6), children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => showBuddyMoodSheet(context),
                        child: Row(children: [
                          BuddyImage(bp.char, bp.mood, size: 58),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('Today\'s mood', style: T.body.copyWith(fontWeight: FontWeight.w800, color: C.text)),
                              Text('${Buddies.charName(bp.char)} is ${Buddies.mood(bp.mood).$2.toLowerCase()} · tap to change', style: T.cap),
                            ]),
                          ),
                          Icon(Icons.chevron_right_rounded, color: C.text3),
                        ]),
                      ),
                    ]),
                  ),
          ),
          const SectionLabel('Money', color: C.owed),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.account_balance_wallet_rounded, const Color(0xFF3B5BDB), 'My Money', '/money?view=personal', sub: 'Your own accounts, privately'),
            row(Icons.qr_code_2_rounded, C.owed, 'How friends pay you', '/profile/receiving', sub: me['hasReceivingProfile'] == true ? 'Payment QR and account details' : 'Not set up · optional'),
          ]),
          const Gap(16),
          const SectionLabel('Own a business?', color: C.explore),
          const BusinessBanner(),
          const Gap(16),
          const SectionLabel('Settings', color: C.groups),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.toggle_on_rounded, C.accent, 'Phone permissions', '/profile/permissions', sub: 'Location, notifications, camera, contacts'),
            const Hr(),
            row(Icons.notifications_rounded, C.activity, 'Notifications and quiet hours', '/profile/notifications'),
            const Hr(),
            row(Icons.shield_rounded, C.groups, 'Privacy and blocked people', '/profile/privacy'),
            const Hr(),
            row(Icons.verified_user_rounded, C.owed, 'Security', '/profile/security', sub: 'How Jhamgat keeps you safe'),
            const Hr(),
            // Linking devices and changing the phone number need the phone itself.
            if (!kIsWeb) ...[
              row(Icons.laptop_chromebook_rounded, C.chat, 'Linked devices', '/linked-devices', sub: 'Use Jhamgat on your computer'),
              const Hr(),
              row(Icons.smartphone_rounded, const Color(0xFF0BA5EC), 'Devices and phone number', '/profile/sessions'),
              const Hr(),
            ],
            row(Icons.download_rounded, C.accent, 'Export your data', '/profile/export'),
          ]),
          const Gap(16),
          const SectionLabel('Help', color: C.community),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.luggage_rounded, const Color(0xFFC8102E), 'Visitor kit', '/visitor', sub: 'Rupees in your money, phrases, emergency numbers'),
            const Hr(),
            row(Icons.support_agent_rounded, C.community, 'Help and support', '/profile/support'),
            if (!kIsWeb) const Hr(),
            if (!kIsWeb)
              RowTile(
                leading: const IconBadge(Icons.star_rounded, color: Color(0xFFF5A300), filled: true, size: 36),
                title: 'Rate Jhamgat',
                subtitle: 'Leave a review on Google Play',
                onTap: ReviewPrompt.rate,
              ),
            const Hr(),
            row(Icons.auto_awesome_rounded, C.profile, 'Coming later', '/profile/later', sub: 'Item splits and more'),
            const Hr(),
            RowTile(
              leading: const IconBadge(Icons.policy_rounded, color: C.groups, filled: true, size: 36),
              title: 'Privacy policy and terms',
              onTap: () => openPublicPage(context, PublicPage.privacy),
            ),
          ]),
          const Gap(24),
          Btn('Sign out', icon: Icons.logout_rounded, kind: BtnKind.secondary, onPressed: () async {
            if (await confirmDialog(context, title: 'Sign out?', body: 'Drafts on this phone stay saved. You can sign back in with your number.', confirm: 'Sign out')) {
              await s.signOut();
            }
          }),
          const Gap(8),
          // Deleting the account needs the phone (Jhamgat Web can't).
          if (!kIsWeb)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: C.errInk),
              onPressed: () => context.push('/profile/delete'),
              child: const Text('Delete account'),
            ),
          const Gap(8),
          Center(child: Text('Jhamgat · v0.1 · NPR', style: T.cap)),
          const Gap(4),
          // Credits the data licences ask for (MET Norway's is CC BY 4.0).
          Center(child: Text('Weather data: MET Norway · Exchange rates: Nepal Rastra Bank', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 10.5))),
        ]),
      ),
    );
  }
}

/// Profile photo with a small camera badge: tap to take or choose a photo, or remove it.
class _PhotoButton extends StatefulWidget {
  const _PhotoButton({required this.me});
  final Map me;

  @override
  State<_PhotoButton> createState() => _PhotoButtonState();
}

class _PhotoButtonState extends State<_PhotoButton> {
  double? progress;

  /// Photo or avatar: one screen for both. Removing is replaced by choosing again, since everyone has one.
  Future<void> _change() async {
    await context.push('/profile/avatar');
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    return Semantics(
      button: true,
      label: 'Change profile photo',
      child: GestureDetector(
        onTap: progress == null ? _change : null,
        child: Stack(clipBehavior: Clip.none, children: [
          Avatar(me['initials'] ?? '?', size: 64, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt()),
          if (progress != null)
            Positioned.fill(child: CircularProgressIndicator(value: progress == 0 ? null : progress, strokeWidth: 3, color: C.accent)),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(color: C.owe, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
              child: const Icon(Icons.photo_camera, size: 13, color: Colors.white),
            ),
          ),
        ]),
      ),
    );
  }
}

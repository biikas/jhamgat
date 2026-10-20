import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../expenses/receipt.dart' show pickAndCropImage;

/// U01 · Profile and settings.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final me = s.me ?? {};
    Widget row(IconData i, Color c, String t, String path, {String? sub}) =>
        RowTile(leading: IconBadge(i, color: c, filled: true, size: 36), title: t, subtitle: sub, onTap: () => context.push(path));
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
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: _PhotoButton(me: me),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me['displayName'] ?? '', style: T.t2.copyWith(color: Colors.white, fontSize: 19)),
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
          const Gap(20),
          const SectionLabel('Money', color: C.owed),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.account_balance_wallet_rounded, const Color(0xFF3B5BDB), 'My Money', '/money', sub: 'Your own accounts, privately'),
            row(Icons.qr_code_2_rounded, C.owed, 'How friends pay you', '/profile/receiving', sub: me['hasReceivingProfile'] == true ? 'Payment QR and account details' : 'Not set up · optional'),
          ]),
          const Gap(16),
          const SectionLabel('Settings', color: C.groups),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.notifications_rounded, C.activity, 'Notifications and quiet hours', '/profile/notifications'),
            const Hr(),
            row(Icons.shield_rounded, C.groups, 'Privacy and blocked people', '/profile/privacy'),
            const Hr(),
            row(Icons.smartphone_rounded, const Color(0xFF0BA5EC), 'Devices and phone number', '/profile/sessions'),
            const Hr(),
            row(Icons.download_rounded, C.accent, 'Export your data', '/profile/export'),
          ]),
          const Gap(16),
          const SectionLabel('Help', color: C.community),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            row(Icons.support_agent_rounded, C.community, 'Help and support', '/profile/support'),
            const Hr(),
            row(Icons.auto_awesome_rounded, C.profile, 'Coming later', '/profile/later', sub: 'Polls, item splits, Premium and more'),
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
          TextButton(
            style: TextButton.styleFrom(foregroundColor: C.errInk),
            onPressed: () => context.push('/profile/delete'),
            child: const Text('Delete account'),
          ),
          const Gap(8),
          Center(child: Text('Jhamgat · v0.1 · NPR', style: T.cap)),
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

  Future<void> _change() async {
    final hasPhoto = widget.me['avatarFileId'] != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true, // above the bottom navigation bar
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, 'camera')),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(c, 'gallery')),
          if (hasPhoto)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: C.errInk),
              title: const Text('Remove photo', style: TextStyle(color: C.errInk)),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    final s = sessionOf(context);
    try {
      if (choice == 'remove') {
        s.setMe(Map<String, dynamic>.from(await s.api.delete('/api/me/avatar')));
        if (mounted) toast(context, 'Photo removed');
        return;
      }
      final path = await pickAndCropImage(context, camera: choice == 'camera', title: 'Your photo', square: true);
      if (path == null || !mounted) return;
      setState(() => progress = 0);
      final f = await s.api.upload('/api/files', path, {'purpose': 'AVATAR'},
          contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg', onProgress: (v) => setState(() => progress = v));
      s.setMe(Map<String, dynamic>.from(await s.api.put('/api/me/avatar', {'fileId': f['id']})));
      if (mounted) toast(context, 'Photo updated. Friends see it next to your name.');
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => progress = null);
    }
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

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/session.dart';
import 'core/theme.dart';
import 'core/widgets.dart';

/// Jhamgat Web on a computer: a desktop layout around the same screens the phone app has.
/// A sidebar replaces the bottom tabs, pages open to the right of it, and chats show list and conversation side by side.
bool isDesktop(BuildContext context) => kIsWeb && MediaQuery.sizeOf(context).width >= 900;

class DesktopFrame extends StatelessWidget {
  const DesktopFrame({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  static const _sideWidth = 248.0;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    if (!isDesktop(context) || !session.signedIn || session.needsProfile) return child;
    return ListenableBuilder(
      listenable: router.routerDelegate,
      builder: (context, _) {
        final loc = router.routerDelegate.currentConfiguration.uri.path;
        return ColoredBox(
          color: const Color(0xFFE9EDF4),
          child: Row(children: [
            SizedBox(width: _sideWidth, child: Material(type: MaterialType.transparency, child: _Sidebar(router: router, location: loc))),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                child: Material(
                  color: C.bg,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(18),
                  elevation: 0,
                  // Chats use the full width (list + conversation); other pages sit at a readable width.
                  // The news feed reads like a feed (one column), other pages at a comfortable width.
                  child: loc == '/groups'
                      ? child
                      : ColoredBox(
                          color: C.bg,
                          child: Center(
                            child: ConstrainedBox(constraints: BoxConstraints(maxWidth: loc == '/home' || loc.startsWith('/posts') ? 720 : 1040), child: child),
                          ),
                        ),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.router, required this.location});
  final GoRouter router;
  final String location;

  static const _items = [
    ('/home', Icons.dynamic_feed_rounded, 'News feed', C.community),
    ('/groups', Icons.chat_bubble_rounded, 'Chats', C.chat),
    ('/dashboard', Icons.space_dashboard_rounded, 'Dashboard', C.accent),
    ('/money', Icons.account_balance_wallet_rounded, 'My Money', Color(0xFF3B5BDB)),
    ('/explore', Icons.auto_awesome_rounded, 'Explore places', Color(0xFFFF7A1A)),
    ('/activity', Icons.notifications_rounded, 'Activity', C.activity),
    ('/profile', Icons.person_rounded, 'Profile & settings', C.profile),
  ];

  bool _active(String path) =>
      location == path || location.startsWith('$path/') || (path == '/groups' && (location.startsWith('/chats') || location.startsWith('/expenses') || location.startsWith('/outings')));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final me = s.me ?? {};
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          // The real app icon, crisp at any screen density.
          ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.asset('assets/brand/app_icon.png', width: 42, height: 42, filterQuality: FilterQuality.high),
          ),
          const SizedBox(width: 10),
          Text('Jhamgat', style: const TextStyle(fontFamily: 'JhamgatWordmark', fontSize: 26, fontWeight: FontWeight.w700, color: Color(0xFF08685D), height: 1)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(8)),
            child: Text('Web', style: T.cap.copyWith(color: C.accentInk, fontWeight: FontWeight.w800, fontSize: 11)),
          ),
        ]),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: () => router.push('/chats/new'),
          icon: const Icon(Icons.edit_rounded, size: 18),
          label: const Text('New chat'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44), alignment: Alignment.centerLeft, padding: const EdgeInsets.symmetric(horizontal: 16)),
        ),
        const SizedBox(height: 14),
        for (final (path, icon, label, color) in _items)
          _NavItem(
            icon: icon,
            label: label,
            color: color,
            active: _active(path),
            badge: path == '/activity' ? s.waitingCount : path == '/groups' ? s.unreadCount : 0,
            onTap: () => path == '/money' || path == '/explore' ? router.push(path) : router.go(path),
          ),
        const Divider(height: 28),
        _NavItem(icon: Icons.group_add_rounded, label: 'New group', color: C.groups, onTap: () => router.push('/chats/new-group')),
        _NavItem(icon: Icons.receipt_long_rounded, label: 'Add a bill', color: C.owe, onTap: () => router.go('/dashboard')),
        _NavItem(icon: Icons.link_rounded, label: 'Join with a code', color: C.groups, onTap: () => router.push('/join')),
        const Spacer(),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Avatar.of({'initials': me['initials'], 'name': me['displayName'], 'avatarFileId': me['avatarFileId']}, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${me['displayName'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                Text('Linked browser', style: T.cap.copyWith(fontSize: 11.5)),
              ]),
            ),
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: C.errInk, size: 20),
              onPressed: () async {
                // The sidebar sits beside the app's navigator, so the dialog opens on the navigator's context.
                final nav = router.routerDelegate.navigatorKey.currentContext;
                if (nav == null) return;
                if (await confirmDialog(nav, title: 'Log out?', body: 'This browser signs out. Your phone stays signed in.', confirm: 'Log out')) {
                  await s.signOut();
                }
              },
            ),
          ]),
        ),
      ]),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.color, required this.onTap, this.active = false, this.badge = 0});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool active;
  final int badge;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Material(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(children: [
                Icon(icon, size: 21, color: active ? color : C.text2),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: T.body.copyWith(fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: active ? C.text : C.text3))),
                if (badge > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: C.err, borderRadius: BorderRadius.circular(10)),
                    child: Text('$badge', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                  ),
              ]),
            ),
          ),
        ),
      );
}

/// Pages other than chats read best at a comfortable width on a big screen.
class DesktopWidth extends StatelessWidget {
  const DesktopWidth({super.key, required this.child, this.maxWidth = 980});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => isDesktop(context)
      ? Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child))
      : child;
}

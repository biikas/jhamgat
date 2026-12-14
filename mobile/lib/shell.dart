import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/session.dart';
import 'core/theme.dart';
import 'desktop.dart';
import 'features/offline/offline.dart';

/// Four destinations around one loop: Explore (find a place), Chats (plan and talk), Community (friends' news)
/// and Money (settle up). Profile is behind your photo and Activity behind the bell on every tab.
/// Focused flows (add bill, pay, confirm) open above this shell, so they never compete with global navigation.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  /// Each tab has its own colour, so you always know where you are.
  static const _tabs = [
    (Icons.explore_outlined, Icons.explore_rounded, 'Explore', C.explore),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chats', C.chat),
    (Icons.diversity_3_outlined, Icons.diversity_3_rounded, 'Community', C.community),
    (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Money', C.home),
  ];

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<Session>().unreadMessages;
    final current = _tabs[shell.currentIndex].$4;
    // Jhamgat Web on a computer: the sidebar (desktop.dart) replaces these tabs.
    if (isDesktop(context)) return Scaffold(body: shell);
    return Scaffold(
      body: TabEntrance(index: shell.currentIndex, child: shell),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        const OfflineBar(),
        DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x12101828), blurRadius: 24, offset: Offset(0, -4))],
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          height: 70,
          indicatorColor: C.tint(current, 0.16),
          animationDuration: const Duration(milliseconds: 450),
          onDestinationSelected: (i) {
            if (i != shell.currentIndex) HapticFeedback.selectionClick();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          destinations: [
            for (var i = 0; i < _tabs.length; i++)
              _destination(i, badge: i == 1 ? unread : 0),
          ],
        ),
      ),
      ]),
    );
  }

  NavigationDestination _destination(int i, {int badge = 0}) {
    final (icon, selected, label, color) = _tabs[i];
    Widget wrap(Widget w) => badge > 0
        ? Badge(backgroundColor: C.chat, label: Text(badge > 99 ? '99+' : '$badge'), child: w)
        : w;
    return NavigationDestination(
      icon: wrap(Icon(icon, color: C.text2)),
      selectedIcon: wrap(_Pop(key: ValueKey(i), child: Icon(selected, color: color))),
      label: label,
      tooltip: badge > 0 ? '$label, $badge unread' : label,
    );
  }
}

/// Small springy bounce when an icon becomes selected.
class _Pop extends StatelessWidget {
  const _Pop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.6, end: 1),
        duration: const Duration(milliseconds: 500),
        curve: Curves.elasticOut,
        builder: (context, v, child) => Transform.scale(scale: v, child: child),
        child: child,
      );
}

/// When you switch tabs, the new tab fades in and rises a few pixels instead of cutting.
/// It animates the shell as a whole, so tab state (scroll, drafts) is kept by the standard IndexedStack.
class TabEntrance extends StatefulWidget {
  const TabEntrance({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<TabEntrance> createState() => _TabEntranceState();
}

class _TabEntranceState extends State<TabEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 240), value: 1);

  @override
  void didUpdateWidget(TabEntrance old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.of(context).disableAnimations) c.forward(from: 0);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        child: widget.child,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(c.value);
          return Opacity(opacity: 0.55 + 0.45 * t, child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child));
        },
      );
}

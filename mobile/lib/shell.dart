import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/session.dart';
import 'core/theme.dart';
import 'desktop.dart';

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
    final unread = context.watch<Session>().unreadCount;
    final current = _tabs[shell.currentIndex].$4;
    // Jhamgat Web on a computer: the sidebar (desktop.dart) replaces these tabs.
    if (isDesktop(context)) return Scaffold(body: shell);
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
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

/// Keeps every tab alive (scroll position, drafts) like an IndexedStack, but the tab you pick fades in and
/// rises a few pixels instead of cutting. Hidden tabs stop animating and can't be tapped.
class TabFade extends StatelessWidget {
  const TabFade({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    const d = Duration(milliseconds: 220);
    return Stack(fit: StackFit.expand, children: [
      for (var i = 0; i < children.length; i++)
        IgnorePointer(
          ignoring: i != index,
          child: TickerMode(
            enabled: i == index,
            child: AnimatedOpacity(
              opacity: i == index ? 1 : 0,
              duration: still ? Duration.zero : d,
              curve: Curves.easeOut,
              child: AnimatedSlide(
                offset: i == index ? Offset.zero : const Offset(0, 0.015),
                duration: still ? Duration.zero : d,
                curve: Curves.easeOutCubic,
                child: children[i],
              ),
            ),
          ),
        ),
    ]);
  }
}

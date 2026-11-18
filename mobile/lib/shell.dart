import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/session.dart';
import 'core/theme.dart';
import 'desktop.dart';

/// Five top-level destinations. Focused flows (add bill, pay, confirm) open above this shell,
/// so they never compete with global navigation.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  /// Each tab has its own colour, so you always know where you are.
  static const _tabs = [
    (Icons.home_outlined, Icons.home_rounded, 'Home', C.community),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chats', C.chat),
    (Icons.account_balance_wallet_rounded, Icons.account_balance_wallet_rounded, 'Dashboard', C.home),
    (Icons.notifications_outlined, Icons.notifications_rounded, 'Activity', C.activity),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile', C.profile),
  ];

  @override
  Widget build(BuildContext context) {
    final waiting = context.watch<Session>().waitingCount;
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
          indicatorColor: shell.currentIndex == _dashboard ? Colors.transparent : C.tint(current, 0.16),
          animationDuration: const Duration(milliseconds: 450),
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [
            for (var i = 0; i < _tabs.length; i++)
              _destination(i, badge: i == 3 && waiting > 0 ? waiting : 0),
          ],
        ),
      ),
    );
  }

  /// Index of the Dashboard tab, which always stands out with a bright, bold button.
  static const _dashboard = 2;

  NavigationDestination _destination(int i, {int badge = 0}) {
    final (icon, selected, label, color) = _tabs[i];
    if (i == _dashboard) {
      return NavigationDestination(
        icon: const _DashboardIcon(selected: false),
        selectedIcon: _Pop(key: ValueKey(i), child: const _DashboardIcon(selected: true)),
        label: label,
        tooltip: 'Dashboard: balances, what needs you, plans',
      );
    }
    Widget wrap(Widget w) => badge > 0
        ? Badge(backgroundColor: C.err, label: Text('$badge'), child: w)
        : w;
    return NavigationDestination(
      icon: wrap(Icon(icon, color: C.text2)),
      selectedIcon: wrap(_Pop(key: ValueKey(i), child: Icon(selected, color: color))),
      label: label,
      tooltip: badge > 0 ? '$label, $badge waiting on you' : label,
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

/// The Dashboard tab's icon: a solid brand-teal tile with a bold white wallet, bright even when another
/// tab is open.
class _DashboardIcon extends StatelessWidget {
  const _DashboardIcon({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: selected ? 50 : 46,
        height: selected ? 34 : 32,
        decoration: BoxDecoration(
          color: selected ? C.accent : C.accentBright,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: C.accent.withValues(alpha: selected ? 0.45 : 0.3), blurRadius: 8, offset: const Offset(0, 3))],
        ),
        child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 21),
      );
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/top_bar.dart';
import 'shared_money.dart';
import 'my_money.dart';

/// The Money tab: Shared (what you owe and will get back with friends) and Personal (My Money, only you).
/// Shared and Personal are kept apart on purpose: group debts are never mixed into your own balances.
class MoneyTab extends StatefulWidget {
  const MoneyTab({super.key, this.view});

  /// "personal" opens My Money; anything else opens Shared.
  final String? view;

  @override
  State<MoneyTab> createState() => _MoneyTabState();
}

class _MoneyTabState extends State<MoneyTab> with SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 2, vsync: this, initialIndex: widget.view == 'personal' ? 1 : 0)
    ..addListener(() {
      if (!tabs.indexIsChanging) setState(() {});
    });
  final personal = GlobalKey<MyMoneyScreenState>();
  bool personalReady = false;

  @override
  void didUpdateWidget(MoneyTab old) {
    super.didUpdateWidget(old);
    // A link to /money?view=personal while the tab is already open switches the view.
    if (widget.view != old.view) tabs.animateTo(widget.view == 'personal' ? 1 : 0);
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onPersonal = tabs.index == 1;
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 56,
        leading: const MeButton(),
        titleSpacing: 12,
        title: Text('Money', style: T.screen),
        actions: [
          IconButton(
            tooltip: 'Ask Jhamgat about your money',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => context.push('/assistant'),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: onPersonal && personalReady
                ? Row(key: const ValueKey('p'), mainAxisSize: MainAxisSize.min, children: [
                    IconButton(tooltip: 'Search your records', icon: const Icon(Icons.search_rounded), onPressed: () => personal.currentState?.open('/money/search')),
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      onSelected: (v) => personal.currentState?.open(v),
                      itemBuilder: (c) => const [
                        PopupMenuItem(value: '/money/loans', child: Text('Loans (borrowed and lent)')),
                        PopupMenuItem(value: '/money/report', child: Text('Monthly spending')),
                        PopupMenuItem(value: '/money/settings', child: Text('Settings, export and turn off')),
                      ],
                    ),
                  ])
                : !onPersonal
                    ? IconButton(key: const ValueKey('s'), tooltip: 'Search bills and people', icon: const Icon(Icons.search_rounded), onPressed: () => context.push('/search'))
                    : const SizedBox(key: ValueKey('n')),
          ),
          const BellButton(),
        ],
        bottom: TabBar(
          controller: tabs,
          labelStyle: T.body.copyWith(fontWeight: FontWeight.w800),
          unselectedLabelStyle: T.body.copyWith(fontWeight: FontWeight.w600),
          labelColor: C.text,
          unselectedLabelColor: C.text2,
          indicatorColor: C.accent,
          indicatorWeight: 3,
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: C.border,
          tabs: const [
            Tab(text: 'Shared'),
            Tab(text: 'Personal'),
          ],
        ),
      ),
      body: TabBarView(
        controller: tabs,
        children: [
          const SharedMoney(),
          MyMoneyScreen(
            key: personal,
            embedded: true,
            onReady: (r) {
              if (mounted && r != personalReady) setState(() => personalReady = r);
            },
          ),
        ],
      ),
    );
  }
}

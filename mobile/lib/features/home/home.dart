import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/drafts.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../router.dart';
import '../money/my_money.dart';
import '../outings/outing.dart';

/// Dashboard: balances, what needs you, drafts and plans. (Was Home; Home is now the community feed.)
/// H01 empty · H02 organiser · H03 participant. Same screen; content follows the person's records.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.embedded = false});

  /// Inside the Money tab (Shared): no title bar of its own.
  final bool embedded;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final key = GlobalKey<LoaderState<(Map<String, dynamic>, List<ExpenseDraft>)>>();
  final moneyKey = GlobalKey<MyMoneyCardState>();

  Future<void> _open(String path) async {
    await context.push(path);
    key.currentState?.reload(silent: true);
    moneyKey.currentState?.reload();
  }

  bool showWaiting = false;

  @override
  Widget build(BuildContext context) {
    final s = sessionOf(context);
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: widget.embedded ? null : AppBar(
        title: Text('Dashboard', style: T.screen),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton.filledTonal(
              tooltip: 'Search',
              style: IconButton.styleFrom(backgroundColor: C.surface),
              icon: Icon(Icons.search_rounded, color: C.text),
              onPressed: () => context.push('/search'),
            ),
          ),
        ],
      ),
      body: Loader<(Map<String, dynamic>, List<ExpenseDraft>)>(
        key: key,
        poll: const Duration(seconds: 30),
        load: () async => (Map<String, dynamic>.from(await s.api.get('/api/home')), await DraftStore.all()),
        builder: (context, data, reload) {
          final (h, drafts) = data;
          if (h['hasGroups'] != true) return _empty(h);
          final attention = (h['attention'] as List);
          final info = (h['info'] as List);
          // Past events never show (older servers still sent plans from the last few days).
          final today = DateTime.now();
          final startOfToday = DateTime(today.year, today.month, today.day);
          final plans = (h['plans'] as List).where((p) {
            final end = DateTime.tryParse('${p['endAt'] ?? p['startAt']}')?.toLocal();
            return end == null || !end.isBefore(startOfToday);
          }).toList();
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: staggered([
              // In the Money tab, My Money has its own Personal tab right beside this one.
              if (!widget.embedded) MyMoneyCard(key: moneyKey),
              const Gap(12),
              _balances(h),
              if (drafts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(children: [
                    for (final d in drafts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(accent: C.wait, onTap: () => _open('/expenses/new?draft=${d.id}'), children: [
                          Row(children: [
                            const IconBadge(Icons.edit_note_rounded, color: C.wait),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(d.title.isEmpty ? 'Untitled bill' : d.title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                                Text('Only on this phone', style: T.cap),
                              ]),
                            ),
                            Tag(d.sync == 'UNCERTAIN' ? 'Check status' : 'Draft', tone: Tone.wait),
                          ]),
                        ]),
                      ),
                  ]),
                ),
              const Gap(20),
              SectionLabel('Needs you', color: C.activity, trailing: attention.isEmpty ? null : _count(attention.length, C.activity)),
              if (attention.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 2, top: 2),
                  child: Text('Swipe or tap × to remove one from here. It stays in its chat.', style: T.cap.copyWith(fontSize: 12)),
                ),
              const Gap(6),
              if (attention.isEmpty)
                AppCard(children: [
                  Row(children: [
                    const IconBadge(Icons.celebration_rounded, color: C.owed),
                    const SizedBox(width: 12),
                    Expanded(child: Text('All clear. Nothing needs you right now.', style: T.body.copyWith(fontWeight: FontWeight.w600))),
                  ]),
                ])
              else
                AppCard(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), gap: 0, children: [
                  for (var i = 0; i < attention.length; i++) ...[
                    if (i > 0) const Padding(padding: EdgeInsets.only(left: 60), child: Hr()),
                    _needsItem(attention[i]),
                  ],
                ]),
              if ((h['dismissedCount'] as num? ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Text('${h['dismissedCount']} more removed from here · still shown in their chats', style: T.cap.copyWith(fontSize: 12)),
                ),
              if (info.isNotEmpty) ...[
                const Gap(8),
                _waitingToggle(info.length),
                AnimatedSize(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: showWaiting
                      ? AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
                          for (var i = 0; i < info.length; i++) ...[if (i > 0) const Hr(), _item(info[i])],
                        ])
                      : const SizedBox(width: double.infinity),
                ),
              ],
              const Gap(20),
              const SectionLabel('Plans', color: C.plans),
              const Gap(6),
              if (plans.isEmpty)
                EmptyState(
                  icon: Icons.celebration_outlined,
                  color: C.plans,
                  title: 'No upcoming plans',
                  body: 'Start one from any group.',
                  actionLabel: 'Open groups',
                  onAction: () => context.go('/groups'),
                )
              else
                Column(children: [
                  for (final p in plans)
                    Padding(padding: const EdgeInsets.only(bottom: 10), child: PlanCard(plan: p, onTap: () => _open('/outings/${p['id']}'))),
                ]),
            ])),
          );
        },
      ),
    );
  }

  Widget _count(int n, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(20)),
        child: Text('$n', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      );

  Widget _waitingToggle(int n) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => showWaiting = !showWaiting),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(children: [
            Icon(Icons.hourglass_top_rounded, size: 18, color: C.text2),
            const SizedBox(width: 8),
            Expanded(child: Text('Waiting on others · $n', style: T.body.copyWith(fontWeight: FontWeight.w700, color: C.text2))),
            AnimatedRotation(
              turns: showWaiting ? 0.5 : 0,
              duration: const Duration(milliseconds: 250),
              child: Icon(Icons.expand_more_rounded, color: C.text2),
            ),
          ]),
        ),
      );

  /// Group balances: what friends owe me and what I owe, across all chats. Quieter than My Money above it.
  Widget _balances(Map h) {
    final owe = h['owe'] as num, owed = h['owed'] as num;
    final owedPending = h['owedPending'] as num, owePending = h['owePending'] as num;
    final oweTo = (h['oweTo'] as List);
    Widget half(String label, num value, IconData icon, Color color, String? sub) => Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: C.tint(color, 0.14), shape: BoxShape.circle),
              child: Icon(icon, size: 14, color: color),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: MoneyText(value, style: T.amt.copyWith(fontSize: 16.5, color: value > 0 ? Color.lerp(color, Colors.black, 0.25) : C.text)),
                ),
                if (sub != null) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 11.5)),
              ]),
            ),
          ]),
        );
    return AppCard(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), children: [
      Row(children: [
        Text('In your groups', style: T.lab.copyWith(fontSize: 11)),
        const Spacer(),
        if (owe > 0 || owed > 0) Text('Across all chats', style: T.cap.copyWith(fontSize: 11.5)),
      ]),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          half('You\'ll get back', owed, Icons.south_west_rounded, C.owed, owedPending > 0 ? '${npr(owedPending)} to confirm' : null),
          VerticalDivider(width: 20, color: C.border),
          half('You need to pay', owe, Icons.north_east_rounded, C.owe,
              owe > 0 ? 'To ${oweTo.map((x) => firstName(x['user'])).join(', ')}${owePending > 0 ? ' · ${npr(owePending)} sent' : ''}' : null),
        ]),
      ),
    ]);
  }

  /// A "Needs you" row: swipe it away or tap × to remove it from the Dashboard (it stays in its chat).
  Widget _needsItem(dynamic it) {
    final key = it['key']?.toString();
    final row = Row(children: [
      Expanded(child: _item(it)),
      if (key != null)
        IconButton(
          tooltip: 'Remove from Dashboard',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.close_rounded, size: 18, color: C.text2),
          onPressed: () => _dismiss(it),
        ),
    ]);
    if (key == null) return row;
    return Dismissible(
      key: ValueKey(key),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        decoration: BoxDecoration(color: C.tint(C.text2, 0.1), borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Remove', style: T.cap.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          Icon(Icons.visibility_off_rounded, size: 18, color: C.text2),
        ]),
      ),
      onDismissed: (_) => _dismiss(it, swiped: true),
      child: row,
    );
  }

  Future<void> _dismiss(dynamic it, {bool swiped = false}) async {
    final s = sessionOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final itemKey = it['key'];
    try {
      await s.api.post('/api/home/dismiss', {'key': itemKey});
      await key.currentState?.reload(silent: true);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(it['groupName'] != null ? 'Removed. You\'ll still see it in ${it['groupName']}.' : 'Removed from your Dashboard.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await s.api.post('/api/home/undismiss', {'key': itemKey});
            key.currentState?.reload(silent: true);
          },
        ),
      ));
    } catch (e) {
      if (mounted) showErr(context, e);
      if (swiped) key.currentState?.reload(silent: true);
    }
  }

  Widget _item(dynamic it) => RowTile(
        leading: it['actor'] != null ? Avatar.of(it['actor'], size: 40) : IconBadge(_refIcon(it['refType']), color: _refColor(it['refType']), size: 40),
        title: it['title'],
        subtitle: it['body'],
        onTap: () async {
          openRef(context, it['refType'], it['refId']);
        },
      );

  static IconData _refIcon(String? t) => switch (t) {
        'EXPENSE' => Icons.receipt_long_rounded,
        'CLAIM' => Icons.payments_rounded,
        'OUTING' => Icons.celebration_rounded,
        'GROUP' => Icons.group_rounded,
        'POST' => Icons.forum_rounded,
        _ => Icons.priority_high_rounded,
      };

  static Color _refColor(String? t) => switch (t) {
        'EXPENSE' => C.owe,
        'CLAIM' => C.owed,
        'OUTING' => C.plans,
        'GROUP' => C.groups,
        'POST' => C.community,
        _ => C.activity,
      };

  Widget _empty(Map h) => ListView(padding: const EdgeInsets.all(16), children: [
        if ((h['pendingGroups'] as List).isNotEmpty)
          for (final g in h['pendingGroups'])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Note(tone: Tone.wait, icon: Icons.hourglass_top, text: 'Your request to join ${g['name']} is waiting for an admin.'),
            ),
        Appear(
          child: EmptyState(
            icon: Icons.groups_rounded,
            color: C.groups,
            title: 'Start with your friends',
            body: 'Chat, plans and every bill live in a group.',
            actionLabel: 'Create a group',
            onAction: () => _open('/groups-new'),
          ),
        ),
        const Gap(10),
        Appear(index: 1, child: Btn('Join with a code or link', kind: BtnKind.secondary, icon: Icons.link_rounded, onPressed: () => _open('/join'))),
      ]);
}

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
  const DashboardScreen({super.key});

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
      appBar: AppBar(
        title: Text('Dashboard', style: T.screen),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton.filledTonal(
              tooltip: 'Search',
              style: IconButton.styleFrom(backgroundColor: Colors.white),
              icon: const Icon(Icons.search_rounded, color: C.text),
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
          final plans = (h['plans'] as List);
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: staggered([
              _balances(h),
              const Gap(12),
              MyMoneyCard(key: moneyKey),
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
                AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
                  for (var i = 0; i < attention.length; i++) ...[
                    if (i > 0) const Hr(),
                    _item(attention[i]),
                  ],
                ]),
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
            const Icon(Icons.hourglass_top_rounded, size: 18, color: C.text2),
            const SizedBox(width: 8),
            Expanded(child: Text('Waiting on others · $n', style: T.body.copyWith(fontWeight: FontWeight.w700, color: C.text2))),
            AnimatedRotation(
              turns: showWaiting ? 0.5 : 0,
              duration: const Duration(milliseconds: 250),
              child: const Icon(Icons.expand_more_rounded, color: C.text2),
            ),
          ]),
        ),
      );

  Widget _balances(Map h) {
    final owe = h['owe'] as num, owed = h['owed'] as num;
    final owedPending = h['owedPending'] as num, owePending = h['owePending'] as num;
    final oweTo = (h['oweTo'] as List);
    final amount = T.amt.copyWith(fontSize: 24, color: Colors.white, letterSpacing: -0.4);
    Widget half(String label, num value, IconData icon, Color chip, String? sub) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(color: chip, shape: BoxShape.circle),
                child: Icon(icon, size: 14, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 8),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: MoneyText(value, style: amount)),
            if (sub != null) ...[
              const SizedBox(height: 4),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12, color: Colors.white.withValues(alpha: 0.75))),
            ],
          ]),
        );
    return Container(
      decoration: BoxDecoration(gradient: C.brandGradient, borderRadius: BorderRadius.circular(26), boxShadow: S.glow(C.accent)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        // Soft brand circles in the background.
        Positioned(right: -40, top: -50, child: _circle(150, C.mint.withValues(alpha: 0.18))),
        Positioned(left: -30, bottom: -60, child: _circle(130, Colors.white.withValues(alpha: 0.07))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              half('You\'ll get back', owed, Icons.south_west_rounded, C.owed, owedPending > 0 ? '${npr(owedPending)} to confirm' : null),
              Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 14), color: Colors.white.withValues(alpha: 0.2)),
              half('You need to pay', owe, Icons.north_east_rounded, C.owe,
                  owe > 0 ? 'To ${oweTo.map((x) => firstName(x['user'])).join(', ')}${owePending > 0 ? ' · ${npr(owePending)} sent' : ''}' : null),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _circle(double d, Color c) => Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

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

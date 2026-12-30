import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../router.dart' show openRef;

/// Money → Shared: what you owe and what you'll get back, as two separate amounts (never netted),
/// the payments waiting for you to check, what else needs you, and one row per person per direction.
class SharedMoney extends StatefulWidget {
  const SharedMoney({super.key});

  @override
  State<SharedMoney> createState() => _SharedMoneyState();
}

class _SharedMoneyState extends State<SharedMoney> {
  final key = GlobalKey<LoaderState<Map<String, dynamic>>>();

  Future<void> _open(String path) async {
    await context.push(path);
    key.currentState?.reload(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return Loader<Map<String, dynamic>>(
      key: key,
      poll: const Duration(seconds: 30),
      load: () async => Map<String, dynamic>.from(await apiOf(context).get('/api/home') as Map),
      builder: (context, h, reload) {
        final attention = [for (final a in (h['attention'] as List? ?? [])) Map<String, dynamic>.from(a as Map)];
        final toConfirm = attention.where((a) => a['refType'] == 'CLAIM').toList();
        final other = attention.where((a) => a['refType'] != 'CLAIM').toList();
        final oweTo = (h['oweTo'] as List? ?? []);
        final owedBy = (h['owedBy'] as List? ?? []);
        final owe = (h['owe'] as num?) ?? 0, owed = (h['owed'] as num?) ?? 0;
        final owePending = (h['owePending'] as num?) ?? 0, owedPending = (h['owedPending'] as num?) ?? 0;
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: staggered([
              // Same height side by side, even when one subtitle wraps to two lines.
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: _Total(
                    label: 'You owe',
                    amount: owe,
                    color: C.owe,
                    bg: C.oweSoft,
                    sub: owePending > 0 ? 'incl. ${npr(owePending)} awaiting confirmation' : oweTo.isEmpty ? 'Nothing to pay' : 'to ${_people(oweTo.length)}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Total(
                    label: 'You\'ll get back',
                    amount: owed,
                    color: C.owed,
                    bg: C.owedSoft,
                    sub: owedPending > 0 ? 'incl. ${npr(owedPending)} to confirm' : owedBy.isEmpty ? 'Nobody owes you' : 'from ${_people(owedBy.length)}',
                  ),
                ),
              ]),
              ),
              const Gap(12),
              Row(children: [
                Expanded(child: Btn('Add a bill', icon: Icons.add_rounded, onPressed: () => _open('/expenses/new'))),
                const SizedBox(width: 10),
                Expanded(child: Btn('Get paid', icon: Icons.qr_code_2_rounded, kind: BtnKind.secondary, onPressed: () => _open('/profile/receiving'))),
              ]),
              if (toConfirm.isNotEmpty) ...[
                const Gap(18),
                SectionLabel('To confirm', color: C.wait, trailing: Text('Check your account first', style: T.cap.copyWith(fontSize: 12))),
                for (final a in toConfirm) _Task(a, highlight: true, onTap: () async {
                  openRef(context, a['refType'], a['refId']);
                }),
              ],
              if (other.isNotEmpty) ...[
                const Gap(18),
                const SectionLabel('Needs you', color: C.activity),
                for (final a in other) _Task(a, onTap: () => openRef(context, a['refType'], a['refId'])),
              ],
              const Gap(18),
              SectionLabel('People', color: C.accent, trailing: Text('Each debt on its own', style: T.cap.copyWith(fontSize: 12))),
              if (oweTo.isEmpty && owedBy.isEmpty)
                AppCard(children: [
                  Row(children: [
                    const IconBadge(Icons.check_circle_rounded, color: C.owed, size: 40, filled: true),
                    const SizedBox(width: 12),
                    Expanded(child: Text('All settled. Nobody owes anyone right now.', style: T.body.copyWith(fontWeight: FontWeight.w700))),
                  ]),
                ])
              else
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                  for (final (i, r) in [
                    for (final x in oweTo) (x as Map, true),
                    for (final x in owedBy) (x as Map, false),
                  ].indexed) ...[
                    if (i > 0) const Hr(),
                    _PersonRow(r.$1, owe: r.$2, onTap: () => _open('/people/${r.$1['user']?['id']}')),
                  ],
                ]),
            ]),
          ),
        );
      },
    );
  }

  static String _people(int n) => n == 1 ? '1 person' : '$n people';
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.amount, required this.color, required this.bg, required this.sub});
  final String label;
  final num amount;
  final Color color, bg;
  final String sub;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: T.cap.copyWith(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          // The figure counts up from zero the first time it appears.
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: amount.toDouble()),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(npr(v.round()), style: T.big.copyWith(fontSize: 24, letterSpacing: -0.6)),
            ),
          ),
          Text(sub, maxLines: 2, style: T.cap.copyWith(fontSize: 12)),
        ]),
      );
}

class _Task extends StatelessWidget {
  const _Task(this.a, {required this.onTap, this.highlight = false});
  final Map<String, dynamic> a;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: C.surface,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
              decoration: highlight
                  ? BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: C.wait, width: 1.6))
                  : null,
              child: Row(children: [
                if (a['actor'] != null) Avatar.of(a['actor'], size: 40) else const IconBadge(Icons.priority_high_rounded, color: C.activity, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${a['title']}', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    if (a['body'] != null || a['groupName'] != null)
                      Text([a['body'], a['groupName']].whereType<String>().join(' · '),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5)),
                  ]),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: highlight ? C.wait : C.accent, borderRadius: BorderRadius.circular(99)),
                  child: Text(highlight ? 'Check' : 'Open', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow(this.r, {required this.owe, required this.onTap});
  final Map r;
  final bool owe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Avatar.of(r['user'], size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r['user']?['name'] ?? 'Someone'}', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5)),
                Text(owe ? 'You owe' : 'Owes you', style: T.cap.copyWith(fontSize: 12.5, color: owe ? C.oweInk : C.owedInk, fontWeight: FontWeight.w600)),
              ]),
            ),
            Text(npr(r['amount'] as num?), style: T.amt.copyWith(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

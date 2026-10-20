import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// O06 · Settlement summary. Restrained when all settled: facts, not confetti.
class OutingSummaryScreen extends StatelessWidget {
  const OutingSummaryScreen({super.key, required this.outingId});
  final int outingId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Outing summary')),
      body: Loader<Map>(
        load: () async => await apiOf(context).get('/api/outings/$outingId') as Map,
        builder: (context, o, reload) {
          final s = o['summary'] as Map;
          final settled = s['allSettled'] == true;
          final people = s['people'] as List;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Align(
              alignment: Alignment.centerLeft,
              child: settled
                  ? const Tag('All paid', tone: Tone.ok, icon: Icons.check_circle_outline)
                  : (s['totalSpent'] as num) == 0
                      ? const Tag('No bills yet')
                      : const Tag('Paying up', tone: Tone.wait),
            ),
            const Gap(10),
            Text(o['title'], style: T.t1),
            const Gap(14),
            AppCard(gap: 2, children: [
              AmountRow('Total spent by the group', s['totalSpent']),
              AmountRow('Your personal cost', s['myPersonalCost']),
              if ((s['repaidToMe'] as num) > 0 || (s['owedToMe'] as num) > 0) AmountRow('Repaid to you, confirmed', s['repaidToMe']),
              if ((s['owedToMe'] as num) > 0) AmountRow('You\'ll get back', s['owedToMe'], strong: true),
              if ((s['pendingToMe'] as num) > 0) Text('${npr(s['pendingToMe'])} of that is paid, waiting for you to confirm.', style: T.cap),
              if ((s['iRepaid'] as num) > 0) AmountRow('You repaid, confirmed', s['iRepaid']),
              if ((s['iOwe'] as num) > 0) AmountRow('You still need to pay', s['iOwe'], strong: true),
              if ((s['myPending'] as num) > 0) Text('${npr(s['myPending'])} of that is paid, waiting to be confirmed.', style: T.cap),
            ]),
            if (people.isNotEmpty) ...[
              const Gap(16),
              const SectionLabel('Paying you back'),
              AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                for (var i = 0; i < people.length; i++) ...[
                  if (i > 0) const Hr(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Avatar.of(people[i]['user']),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(firstName(people[i]['user']), style: T.body),
                          if ((people[i]['breakdown'] as String).isNotEmpty) Text(people[i]['breakdown'], style: T.cap),
                          if ((people[i]['outstanding'] as num) > 0) Text('${npr(people[i]['outstanding'])} left to pay', style: T.cap),
                        ]),
                      ),
                      Text(npr(people[i]['confirmed']), style: T.amt),
                    ]),
                  ),
                ],
              ]),
            ],
            const Gap(14),
            Text('Bills, payments and their history stay available after archiving.', style: T.cap),
            const Gap(8),
            Btn('Export summary', kind: BtnKind.text, icon: Icons.ios_share, onPressed: () => _export(context)),
            const Gap(8),
            Btn('Plan the next outing', onPressed: () => context.push('/outings/$outingId/repeat')),
            if (o['canManage'] == true && o['status'] != 'ARCHIVED') ...[
              const Gap(8),
              Btn('Archive this outing', kind: BtnKind.secondary, onPressed: () async {
                try {
                  await apiOf(context).post('/api/outings/$outingId/archive', {'acknowledgeOutstanding': settled});
                  if (context.mounted) {
                    toast(context, 'Archived. Find it under Outings → Archived.');
                    reload();
                  }
                } catch (e) {
                  if (context.mounted) {
                    await confirmDialog(context, title: 'Some bills aren\'t paid yet', body: '$e Archive from the outing\'s menu if you still want to.', confirm: 'OK', cancel: 'Close');
                  }
                }
              }),
            ],
          ]);
        },
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    var names = true, repayments = false;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, setS) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: FutureBuilder<String>(
              future: apiOf(context).getText('/api/outings/$outingId/export', {'includeNames': names, 'includeRepayments': repayments}),
              builder: (c, snap) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Export summary', style: T.t2),
                const Gap(4),
                Text('Payment proofs, references and bank details are never included.', style: T.cap),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Include names'), value: names, onChanged: (v) => setS(() => names = v)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Include who has paid'), subtitle: const Text('Only rows you\'re part of'), value: repayments, onChanged: (v) => setS(() => repayments = v)),
                Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
                  child: SingleChildScrollView(child: Text(snap.data ?? 'Preparing preview…', style: T.cap.copyWith(fontFamily: 'monospace', color: C.text))),
                ),
                const Gap(12),
                Btn('Share…', icon: Icons.ios_share, onPressed: snap.data == null ? null : () => SharePlus.instance.share(ShareParams(text: snap.data!))),
              ]),
            ),
          ),
        );
      }),
    );
  }
}

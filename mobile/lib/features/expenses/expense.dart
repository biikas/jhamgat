import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/photo_viewer.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../money/money_common.dart';

/// E07 · Bill detail for every role, with E09 version history and the payment timeline.
/// People only see actions they can actually take.
class ExpenseScreen extends StatefulWidget {
  const ExpenseScreen({super.key, required this.expenseId});
  final int expenseId;

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  final key = GlobalKey<LoaderState<Map>>();
  bool busy = false;

  Api get api => apiOf(context);
  Future<void> _reload() async => key.currentState?.reload(silent: true);

  Future<void> _call(Future Function() f, {String? done}) async {
    setState(() => busy = true);
    try {
      final r = await f();
      await _reload();
      if (mounted) showMoneyResult(context, r, fallback: done);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _menu(Map e) {
    final actions = (e['actions'] as List).cast<String>();
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (actions.contains('EDIT'))
            ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit bill'), subtitle: const Text('No payments yet, so you can edit directly'), onTap: () {
              Navigator.pop(c);
              context.push('/expenses/${widget.expenseId}/edit').then((_) => _reload());
            }),
          if (actions.contains('ADJUST'))
            ListTile(leading: const Icon(Icons.tune), title: const Text('Suggest a change'), subtitle: const Text('Some people have paid, so they need to accept'), onTap: () {
              Navigator.pop(c);
              context.push('/expenses/${widget.expenseId}/adjust').then((_) => _reload());
            }),
          if (actions.contains('VOID'))
            ListTile(
              leading: const Icon(Icons.delete_outline, color: C.errInk),
              title: const Text('Remove bill', style: TextStyle(color: C.errInk)),
              subtitle: const Text('It stays in history, marked removed'),
              onTap: () async {
                Navigator.pop(c);
                final reason = await askText(context, title: 'Remove ${e['title']}?', body: 'Everyone on it is told and won\'t need to pay for it. It stays in the history.', hint: 'Reason', action: 'Remove bill');
                if (reason != null) _call(() => api.post('/api/expenses/${widget.expenseId}/void', {'reason': reason}), done: 'Bill removed');
              },
            ),
          ListTile(leading: const Icon(Icons.support_agent), title: const Text('Get help with this bill'), onTap: () {
            Navigator.pop(c);
            context.push('/profile/support?expense=${widget.expenseId}');
          }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Loader<Map>(
      key: key,
      load: () async => await api.get('/api/expenses/${widget.expenseId}') as Map,
      builder: (context, e, reload) {
        final role = e['myRole'];
        final actions = (e['actions'] as List).cast<String>();
        return Scaffold(
          appBar: AppBar(
            title: Text(e['title']),
            actions: [
              if (actions.any((a) => ['EDIT', 'ADJUST', 'VOID'].contains(a)) || role != 'VIEWER')
                IconButton(tooltip: 'More options', icon: const Icon(Icons.more_vert), onPressed: () => _menu(e)),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              ..._statusNotes(e),
              if (role == 'PAYER' || role == 'AUTHOR') ..._payerHeader(e) else if (e['me'] != null) ..._participantHeader(e) else ..._viewerHeader(e),
              ..._adjustments(e),
              const Gap(16),
              // The person who raised the bill sees who has paid, even when a friend paid and they have a share.
              if (role == 'PAYER' || role == 'AUTHOR' || e['isAuthor'] == true) ..._repayments(e),
              ..._splitBreakdown(e),
              ..._questions(e),
              ..._myClaims(e),
              ..._receipt(e),
              ..._timeline(e),
            ]),
          ),
          bottomNavigationBar: _footer(e),
        );
      },
    );
  }

  // ------------------------------------------------------------ sections

  List<Widget> _statusNotes(Map e) {
    final s = e['status'];
    final out = <Widget>[];
    if (s == 'AWAITING_PAYER_APPROVAL') {
      out.add(Note(
        tone: Tone.wait,
        icon: Icons.how_to_reg_outlined,
        title: e['myRole'] == 'PAYER' ? 'Awaiting your approval.' : 'Awaiting ${firstName(e['payer'])}\'s approval.',
        text: e['myRole'] == 'PAYER'
            ? '${firstName(e['author'])} added a bill saying you paid. Nobody pays anything until you accept.'
            : 'Nobody pays anything until ${firstName(e['payer'])} accepts this bill.',
      ));
    } else if (s == 'PAYER_DECLINED') {
      out.add(Note(tone: Tone.err, title: 'Declined by ${firstName(e['payer'])}.', text: e['statusReason'] ?? 'Nobody needs to pay for it.'));
    } else if (s == 'VOIDED') {
      out.add(Note(icon: Icons.delete_outline, title: 'Removed.', text: '${e['statusReason'] ?? ''} Nobody needs to pay for it. History is kept below.'));
    }
    if (e['reviewFlag'] == 'NEEDS_REVIEW') {
      out.add(const Padding(padding: EdgeInsets.only(top: 8), child: Note(tone: Tone.wait, icon: Icons.help_outline, text: 'Someone asked about this split. You can still pay while it\'s sorted out.')));
    }
    if (out.isNotEmpty) out.add(const Gap(12));
    return out;
  }

  String _context(Map e) => [fmtDate(e['expenseDate']), e['outing']?['title'] ?? 'General expenses', if (e['merchant'] != null) e['merchant']].join(' · ');

  List<Widget> _participantHeader(Map e) {
    final me = e['me'] as Map;
    final payer = firstName(e['payer']);
    final settled = me['state'] == 'SETTLED';
    return [
      AmountHero(
        label: settled ? 'You\'ve paid your share' : 'You need to pay $payer',
        paisa: settled ? me['share'] : me['outstanding'],
        sub: 'Your share of ${npr(e['total'])} · ${_context(e)}',
        color: settled ? C.owed : C.owe,
        icon: settled ? Icons.check_rounded : Icons.north_east_rounded,
      ),
      const Gap(12),
      // Only the lines that say something: nothing paid yet means the big number above says it all.
      if ((me['confirmed'] as num) > 0 || (me['pending'] as num) > 0 || (me['overpaid'] as num) > 0)
      AppCard(gap: 2, children: [
        if ((me['confirmed'] as num) > 0) AmountRow('Paid', me['confirmed']),
        if ((me['pending'] as num) > 0) AmountRow('Waiting for $payer to confirm', me['pending']),
        AmountRow('Left to pay', me['available'], strong: true),
        if ((me['pending'] as num) > 0 && (me['outstanding'] as num) > 0)
          Text(
              'You won\'t get reminders for the ${npr(me['pending'])} waiting for $payer to confirm.',
              style: T.cap),
        if ((me['overpaid'] as num) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Note(tone: Tone.wait, text: 'You paid ${npr(me['overpaid'])} more than your share. $payer will send it back.'),
          ),
      ]),
    ];
  }

  List<Widget> _payerHeader(Map e) {
    final ps = e['payerSummary'] as Map;
    final payerIsMe = e['myRole'] == 'PAYER';
    return [
      AmountHero(
        label: 'Paid by ${payerIsMe ? 'you' : e['payer']['name']}',
        paisa: e['total'],
        sub: '${_context(e)}\n${payerIsMe ? 'Your' : '${firstName(e['payer'])}\'s'} own share ${npr(ps['ownCost'])} · Friends pay back ${npr(ps['recoverable'])}',
        color: C.accent,
        icon: Icons.receipt_long_rounded,
      ),
      const Gap(12),
      AppCard(gap: 2, children: [
        AmountRow('Paid back', ps['confirmed'], color: C.owedInk),
        AmountRow('Not paid yet', ps['outstanding'], strong: true, color: (ps['outstanding'] as num) > 0 ? C.oweInk : null),
        if ((ps['pending'] as num) > 0) Text('${npr(ps['pending'])} of this is paid, waiting for ${payerIsMe ? 'you' : 'them'} to confirm.', style: T.cap),
        if ((ps['refundsDue'] as num) > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Note(tone: Tone.wait, text: 'Someone paid ${npr(ps['refundsDue'])} too much. It needs to be sent back.')),
      ]),
    ];
  }

  List<Widget> _viewerHeader(Map e) => [
        AmountHero(
          label: 'Paid by ${e['payer']['name']}',
          paisa: e['total'],
          sub: '${_context(e)}\nYou weren\'t included in this bill.',
          color: C.groups,
          icon: Icons.receipt_long_rounded,
        ),
      ];

  List<Widget> _repayments(Map e) {
    final rows = (e['shares'] as List).where((s) => s['isPayer'] != true).toList();
    final claims = (e['claims'] as List);
    if (rows.isEmpty) return [];
    final isPayer = e['myRole'] == 'PAYER';
    return [
      SectionLabel(isPayer ? 'Who has paid' : 'Who has paid ${firstName(e['payer'])}'),
      AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Hr(),
          _repaymentRow(e, rows[i], claims, isPayer),
        ],
      ]),
      const Gap(16),
    ];
  }

  Widget _repaymentRow(Map e, Map row, List claims, bool isPayer) {
    final p = row['position'] as Map?;
    final user = row['user'];
    final waiting = claims.where((c) => c['sender']['id'] == user['id'] && c['status'] == 'AWAITING_CONFIRMATION' && c['kind'] == 'PAYMENT').toList();
    String line;
    if (p == null) {
      line = npr(row['amount']);
    } else if (row['removedFromSplit'] == true) {
      line = 'No longer on this bill · ${npr(p['confirmed'])} paid';
    } else if (p['state'] == 'SETTLED') {
      line = 'Paid ${npr(p['confirmed'])}${(p['overpaid'] as num) > 0 ? ' · ${npr(p['overpaid'])} too much' : ''}';
    } else if (waiting.isNotEmpty) {
      line = 'Says they paid ${npr(waiting.first['amount'])} · check it';
    } else if ((p['confirmed'] as num) > 0) {
      line = 'Paid ${npr(p['confirmed'])} · ${npr(p['outstanding'])} left';
    } else {
      line = '${npr(p['outstanding'])} to pay';
    }
    final tag = waiting.isNotEmpty && isPayer ? const Tag('Check it', tone: Tone.wait) : shareTag(p?['state']);
    return InkWell(
      onTap: isPayer ? () => _personSheet(e, row, waiting) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Avatar.of(user),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(firstName(user), style: T.body.copyWith(fontWeight: FontWeight.w600)),
              Text(line, style: T.cap),
            ]),
          ),
          tag,
          if (isPayer) const Icon(Icons.chevron_right, color: C.text2),
        ]),
      ),
    );
  }

  void _personSheet(Map e, Map row, List waiting) {
    final user = row['user'];
    final p = row['position'] as Map? ?? {};
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: Avatar.of(user), title: Text(user['name'], style: T.t2), subtitle: Text('Share ${npr(row['amount'])} · ${npr(p['outstanding'])} not paid yet')),
          const Divider(),
          for (final w in waiting)
            ListTile(leading: const Icon(Icons.fact_check_outlined, color: C.accent), title: Text('Check their ${npr(w['amount'])} payment'), onTap: () {
              Navigator.pop(c);
              context.push('/claims/${w['id']}').then((_) => _reload());
            }),
          if (row['canRemind'] == true)
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Send a friendly reminder'),
              subtitle: const Text('Private to them. At most once a day per outing, never at night.'),
              onTap: () {
                Navigator.pop(c);
                _call(() => api.post('/api/expenses/${widget.expenseId}/remind', {'userId': user['id']}), done: 'Reminder sent to ${firstName(user)}');
              },
            ),
          if ((p['outstanding'] as num? ?? 0) > 0 && e['status'] != 'VOIDED')
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: const Text('They paid me (cash or other)'),
              subtitle: const Text('Mark money you got from them. They\'re told and can say if it\'s wrong.'),
              onTap: () {
                Navigator.pop(c);
                context.push('/expenses/${widget.expenseId}/record?user=${user['id']}').then((_) => _reload());
              },
            ),
          if ((p['overpaid'] as num? ?? 0) > (p['refundPending'] as num? ?? 0))
            ListTile(leading: const Icon(Icons.undo), title: Text('I sent back ${npr((p['overpaid'] as num) - (p['refundPending'] as num))}'), onTap: () {
              Navigator.pop(c);
              context.push('/expenses/${widget.expenseId}/refund?user=${user['id']}').then((_) => _reload());
            }),
        ]),
      ),
    );
  }

  List<Widget> _splitBreakdown(Map e) {
    final shares = (e['shares'] as List).where((s) => s['removedFromSplit'] != true).toList();
    final equal = e['splitMode'] == 'EQUAL';
    final canQuestion = (e['actions'] as List).contains('QUESTION');
    final amounts = shares.map((s) => s['amount']).toSet();
    return [
      const SectionLabel('How it was split'),
      AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
        if (equal && amounts.length == 1)
          AmountRow('Equal split between ${shares.length}', 0, trailingText: '${npr(shares.first['amount'])} each', minHeight: 44)
        else
          for (final s in shares) AmountRow('${s['isMe'] == true ? 'You' : firstName(s['user'])}${s['isPayer'] == true ? ' (paid)' : ''}', s['amount'], minHeight: 40),
        const Hr(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(shares.map((s) => s['isMe'] == true ? 'you' : firstName(s['user'])).join(', '), style: T.cap)),
            if (canQuestion)
              TextButton(onPressed: () => context.push('/expenses/${widget.expenseId}/question').then((_) => _reload()), child: const Text('Ask about this split')),
          ]),
        ),
        if (equal && amounts.length > 1)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('It doesn\'t divide exactly, so a few people pay 1 paisa more.', style: T.cap)),
      ]),
      const Gap(16),
    ];
  }

  List<Widget> _adjustments(Map e) {
    final pending = (e['adjustments'] as List).where((a) => a['status'] == 'PENDING').toList();
    return [
      for (final a in pending) ...[
        const Gap(12),
        AppCard(children: [
          Row(children: [Expanded(child: Text('Suggested change', style: T.t2)), const Tag('Waiting for responses', tone: Tone.wait)]),
          Text('By ${firstName(a['proposer'])} · "${a['reason']}"', style: T.cap),
          if (a['oldTotal'] != a['newTotal']) AmountRow('Total', 0, trailingText: '${npr(a['oldTotal'])} → ${npr(a['newTotal'])}'),
          for (final s in a['shares'])
            if (s['oldAmount'] != s['newAmount'] || s['ack'] != 'NOT_REQUIRED')
              Row(children: [
                Expanded(child: Text(firstName(s['user']), style: T.body)),
                Text('${npr(s['oldAmount'])} → ${npr(s['newAmount'])}', style: T.amt),
                const SizedBox(width: 8),
                if (s['ack'] == 'PENDING') const Tag('Waiting') else if (s['ack'] == 'ACCEPTED') const Tag('Accepted', tone: Tone.ok) else if (s['ack'] == 'REJECTED') const Tag('Declined', tone: Tone.err),
              ]),
          Text('Payments already made are kept. If someone paid too much, they get the difference back.', style: T.cap),
          if (a['awaitingMe'] == true)
            Row(children: [
              Expanded(
                child: Btn('Decline', kind: BtnKind.danger, onPressed: busy ? null : () async {
                  final note = await askText(context, title: 'Decline this change?', hint: 'Why? (optional)', action: 'Decline', required: false);
                  if (note != null) _call(() => api.post('/api/adjustments/${a['id']}/respond', {'accept': false, 'note': note}), done: 'Declined. The bill stays as it was.');
                }),
              ),
              const SizedBox(width: 8),
              Expanded(child: Btn('Accept', busy: busy, onPressed: () => _call(() => api.post('/api/adjustments/${a['id']}/respond', {'accept': true}), done: 'Accepted'))),
            ]),
          if (a['mine'] == true) Btn('Withdraw proposal', kind: BtnKind.text, onPressed: () => _call(() => api.post('/api/adjustments/${a['id']}/cancel'), done: 'Proposal withdrawn')),
        ]),
      ],
    ];
  }

  List<Widget> _questions(Map e) {
    final qs = (e['questions'] as List);
    if (qs.isEmpty) return [];
    final responder = e['myRole'] == 'PAYER' || e['myRole'] == 'AUTHOR';
    return [
      const SectionLabel('Questions about the split'),
      for (final q in qs)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: AppCard(children: [
            Row(children: [
              Avatar.of(q['asker'], size: 28),
              const SizedBox(width: 8),
              Expanded(child: Text('${q['mine'] == true ? 'You' : firstName(q['asker'])} asked about v${q['versionNo']}', style: T.body.copyWith(fontWeight: FontWeight.w600))),
              q['status'] == 'OPEN' ? const Tag('Needs review', tone: Tone.wait) : const Tag('Resolved'),
            ]),
            Text('"${q['reason']}"', style: T.body),
            if (q['suggestedAmount'] != null) Text('Suggests their share should be ${npr(q['suggestedAmount'])}', style: T.cap),
            if (q['response'] != null) Note(title: 'Reply:', text: q['response']),
            if (q['outcome'] == 'ADJUSTED') Text('Resolved by an adjustment to the bill.', style: T.cap),
            if (q['status'] == 'OPEN' && responder)
              Wrap(spacing: 8, children: [
                TextButton(
                  onPressed: () async {
                    final r = await askText(context, title: 'Reply to ${firstName(q['asker'])}', hint: 'The total included the shared starter', action: 'Reply');
                    if (r != null) _call(() => api.post('/api/questions/${q['id']}/respond', {'response': r, 'resolve': false}), done: 'Reply sent');
                  },
                  child: const Text('Reply'),
                ),
                TextButton(onPressed: () => context.push('/expenses/${widget.expenseId}/${(e['actions'] as List).contains('ADJUST') ? 'adjust' : 'edit'}?question=${q['id']}').then((_) => _reload()), child: const Text('Change the split')),
                TextButton(
                  onPressed: () async {
                    final r = await askText(context, title: 'Keep the split as it is?', body: 'Explain why, so ${firstName(q['asker'])} understands.', hint: 'Explanation', action: 'Resolve');
                    if (r != null) _call(() => api.post('/api/questions/${q['id']}/respond', {'response': r, 'resolve': true}), done: 'Marked resolved');
                  },
                  child: const Text('Explain and resolve'),
                ),
              ]),
            if (q['status'] == 'OPEN' && q['mine'] == true)
              TextButton(onPressed: () => _call(() => api.post('/api/questions/${q['id']}/respond', {'resolve': true}), done: 'Marked resolved'), child: const Text('I\'m happy now, mark resolved')),
          ]),
        ),
      const Gap(8),
    ];
  }

  List<Widget> _myClaims(Map e) {
    final claims = (e['claims'] as List);
    final isPayer = e['myRole'] == 'PAYER';
    if (claims.isEmpty || isPayer) return [];
    return [
      const SectionLabel('Your payments'),
      AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
        for (var i = 0; i < claims.length; i++) ...[
          if (i > 0) const Hr(),
          RowTile(
            title: '${claims[i]['kind'] == 'REFUND' ? 'Refund ' : ''}${npr(claims[i]['amount'])} · ${methodLabel(claims[i]['method'])}',
            subtitle: fmtAgo(claims[i]['createdAt']),
            trailing: claimTag(claims[i]['status'], origin: claims[i]['origin'], recipient: claims[i]['kind'] == 'REFUND' ? null : firstName(e['payer'])),
            onTap: () => context.push('/claims/${claims[i]['id']}').then((_) => _reload()),
          ),
        ],
      ]),
      const Gap(16),
    ];
  }

  List<Widget> _receipt(Map e) {
    final id = e['receiptFileId'];
    return [
      const SectionLabel('Receipt'),
      if (id == null)
        Text('No receipt attached.', style: T.cap)
      else
        AppCard(onTap: () => _viewReceipt(id), children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(api.fileUrl(id), headers: api.authHeaders, height: 120, fit: BoxFit.cover, errorBuilder: (c, x, s) => Text('Receipt unavailable offline', style: T.cap)),
          ),
          Text('Tap to view. Visible to people on this bill.', style: T.cap),
        ]),
      const Gap(16),
    ];
  }

  void _viewReceipt(dynamic id) => openPhoto(context, api.fileUrl(id), headers: api.authHeaders, title: 'Receipt');

  List<Widget> _timeline(Map e) {
    final t = (e['timeline'] as List);
    return [
      SectionLabel('History · version ${e['versionNo']}'),
      AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), children: [
        for (final ev in t)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(ev['type'] == 'PAYMENT' ? Icons.payments_outlined : Icons.receipt_long_outlined, size: 18, color: C.text2),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(ev['text'], style: T.body.copyWith(fontSize: 14)),
                  if (ev['note'] != null) Text('"${ev['note']}"', style: T.cap),
                  Text(fmtAgo(ev['at']), style: T.cap.copyWith(fontSize: 12)),
                ]),
              ),
            ]),
          ),
      ]),
      const Gap(8),
      Text('History is never rewritten. Once people have paid, changes need everyone affected to accept.', style: T.cap),
    ];
  }

  Widget? _footer(Map e) {
    final actions = (e['actions'] as List).cast<String>();
    final claims = (e['claims'] as List);
    final buttons = <Widget>[];
    if (actions.contains('APPROVE_AS_PAYER')) {
      buttons.add(Btn('Accept: I paid ${npr(e['total'])}', busy: busy, onPressed: () async {
        // With My Money on, accepting can also record which of your accounts paid (optional).
        final (ok, account) = await askMoneyAccount(context,
            title: 'You paid ${npr(e['total'])}?',
            body: 'Once you accept, everyone on the bill sees what they owe you.',
            action: 'Accept the bill',
            direction: 'OUT');
        if (ok) {
          _call(() => api.post('/api/expenses/${widget.expenseId}/approve', {'lockVersion': e['lockVersion'], 'moneyAccountId': ?account}),
              done: 'Accepted. Everyone on the bill is notified.');
        }
      }));
      buttons.add(Btn('This isn\'t right', kind: BtnKind.text, onPressed: () async {
        final r = await askText(context, title: 'Decline this bill?', hint: 'I didn\'t pay for this', action: 'Decline');
        if (r != null) _call(() => api.post('/api/expenses/${widget.expenseId}/decline', {'reason': r}), done: 'Declined');
      }));
    } else if (e['myRole'] == 'PAYER' && actions.contains('CONFIRM_CLAIMS')) {
      final c = claims.firstWhere((c) => c['status'] == 'AWAITING_CONFIRMATION' && c['recipient']['id'] == sessionOf(context).myId);
      buttons.add(Btn('Check ${firstName(c['sender'])}\'s payment', onPressed: () => context.push('/claims/${c['id']}').then((_) => _reload())));
    } else if (actions.contains('PAY')) {
      final me = e['me'] as Map;
      buttons.add(Btn((me['confirmed'] as num) > 0 || (me['pending'] as num) > 0 ? 'Pay the ${npr(me['available'])} left' : 'Pay ${npr(me['available'])}',
          onPressed: () => context.push('/expenses/${widget.expenseId}/pay').then((_) => _reload())));
      if (actions.contains('VIEW_PENDING')) {
        final c = claims.firstWhere((c) => c['status'] == 'AWAITING_CONFIRMATION' || c['status'] == 'NOT_RECEIVED' || c['status'] == 'AMOUNT_DIFFERS', orElse: () => null);
        if (c != null) buttons.add(Btn('See my payment', kind: BtnKind.text, onPressed: () => context.push('/claims/${c['id']}').then((_) => _reload())));
      }
    } else if (actions.contains('VIEW_PENDING')) {
      final c = claims.firstWhere((c) => c['status'] == 'AWAITING_CONFIRMATION' || c['status'] == 'NOT_RECEIVED' || c['status'] == 'AMOUNT_DIFFERS', orElse: () => null);
      if (c != null) buttons.add(Btn('See my payment', kind: BtnKind.secondary, onPressed: () => context.push('/claims/${c['id']}').then((_) => _reload())));
    } else if (actions.contains('VIEW_SETTLEMENT')) {
      final c = claims.lastWhere((c) => c['status'] == 'CONFIRMED', orElse: () => null);
      if (c != null) buttons.add(Btn('See payment', kind: BtnKind.secondary, onPressed: () => context.push('/claims/${c['id']}')));
    }
    if (buttons.isEmpty) return null;
    return Footer(children: buttons);
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'money_common.dart';

/// Connect one group bill or payment to your own cash, explicitly: record it in an account, match a record
/// you already entered, say it's already in an opening balance, or say the account isn't tracked.
/// Also where a changed group record is reviewed. Only your side; the other person's never.
class PlaceMoneyScreen extends StatefulWidget {
  const PlaceMoneyScreen({super.key, required this.type, required this.id, required this.role, this.taskId});
  final String type;
  final int id;
  final String role;
  final int? taskId;

  @override
  State<PlaceMoneyScreen> createState() => _PlaceMoneyScreenState();
}

class _PlaceMoneyScreenState extends State<PlaceMoneyScreen> {
  final requestId = const Uuid().v4();
  Map? ctx;
  Map? task;
  List<Map> accounts = [];
  Object? loadError;
  String choice = 'RECORDED_NEW';
  int? account;
  int? match;
  int? matchVersion;
  DateTime? when;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    try {
      final c = await api.get('/api/me/money/sources/${widget.type}/${widget.id}/${widget.role}') as Map;
      final s = await MoneyStatus.load(api, force: true);
      Map? t;
      if (c['link'] != null) {
        final tasks = (await api.get('/api/me/money/tasks') as List).cast<Map>();
        t = tasks.where((x) => x['source']['sourceType'] == widget.type && x['source']['sourceId'] == c['source']['sourceId'] && x['source']['role'] == widget.role).firstOrNull;
      }
      if (!mounted) return;
      setState(() {
        ctx = c;
        task = t;
        accounts = ((s['accounts'] as List?) ?? []).cast<Map>();
        final ids = accounts.map((a) => (a['id'] as num).toInt()).toList();
        final def = (c['defaultAccountId'] as num?)?.toInt();
        account ??= ids.contains(def) ? def : ids.firstOrNull;
        // Same-amount records are offered, closest in time first. One is only pre-selected when it's within two
        // days of the group record: an old record that merely has the same amount must never be matched by default.
        final when = DateTime.tryParse(c['source']['occurredAt'].toString()) ?? DateTime.now();
        final ms = (c['matches'] as List).cast<Map>().toList()
          ..sort((a, b) => (DateTime.parse(a['occurredAt']).difference(when).abs()).compareTo(DateTime.parse(b['occurredAt']).difference(when).abs()));
        c['matches'] = ms;
        if (ms.isNotEmpty && choice == 'RECORDED_NEW' && c['link'] == null &&
            DateTime.parse(ms.first['occurredAt']).difference(when).abs() <= const Duration(days: 2)) {
          choice = 'MATCHED_EXISTING';
          match = (ms.first['id'] as num).toInt();
          matchVersion = (ms.first['lockVersion'] as num).toInt();
        } else if (ms.isNotEmpty && match == null) {
          match = (ms.first['id'] as num).toInt();
          matchVersion = (ms.first['lockVersion'] as num).toInt();
        }
        if (c['before'] == true && c['link'] == null) choice = 'INCLUDED_IN_OPENING';
        loadError = null;
      });
    } catch (e) {
      if (mounted) setState(() => loadError = e);
    }
  }

  Map get src => ctx!['source'] as Map;
  bool get out => src['direction'] == 'OUT';

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await apiOf(context).post('/api/me/money/source-links', {
        'clientRequestId': requestId,
        'sourceType': widget.type,
        'sourceId': src['sourceId'],
        'role': widget.role,
        'resolution': choice,
        if (choice == 'RECORDED_NEW' || choice == 'INCLUDED_IN_OPENING') 'accountId': account,
        if (choice == 'MATCHED_EXISTING') ...{'transactionId': match, 'transactionVersion': matchVersion},
        if (choice == 'RECORDED_NEW' && when != null) 'occurredAt': when!.toUtc().toIso8601String(),
      });
      MoneyStatus.invalidate();
      if (!mounted) return;
      toast(context, switch (choice) {
        'RECORDED_NEW' => 'Recorded in ${_name(account)}.',
        'MATCHED_EXISTING' => 'Matched. It now counts as a group payment, not extra spending.',
        _ => 'Done. No new money movement was added.',
      });
      context.pop(true);
    } on ApiError catch (e) {
      setState(() {
        error = e.message;
        if (e.code == 'BASELINE_BOUNDARY') choice = 'INCLUDED_IN_OPENING';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _name(int? id) => accounts.where((a) => (a['id'] as num).toInt() == id).map((a) => a['name'].toString()).firstOrNull ?? 'your account';

  Future<void> _taskAction(String a) async {
    final link = ctx!['link'] as Map;
    final api = apiOf(context);
    try {
      switch (a) {
        case 'KEEP':
        case 'COUNT_AS_EXPENSE':
          await api.post('/api/me/money/tasks/${task!['id']}/acknowledge', {'countAsExpense': a == 'COUNT_AS_EXPENSE'});
          if (mounted) toast(context, a == 'KEEP' ? 'Kept as it is.' : 'Now counted as your own expense.');
        case 'UNDO_RECORD':
          final ok = await confirmDialog(context,
              title: 'Remove the cash record?',
              body: 'Do this if the money never left (or came back). The record stays in history as reversed.',
              confirm: 'Remove it');
          if (!ok) return;
          await api.post('/api/me/money/source-links/${link['id']}/unlink', {'clientRequestId': const Uuid().v4(), 'reason': 'Payment cancelled'});
          if (mounted) toast(context, 'Removed from ${link['accountName'] ?? 'your account'}.');
        case 'CORRECT_AMOUNT':
          await context.push('/money/add?correct=${link['transactionId']}');
        case 'OPEN_RECORD':
          await context.push('/money/tx/${link['transactionId']}');
      }
      MoneyStatus.invalidate();
      await _load();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _change() async {
    final link = ctx!['link'] as Map;
    final ok = await confirmDialog(context,
        title: 'Record it differently?',
        body: link['resolution'] == 'RECORDED_NEW'
            ? 'The cash record in ${link['accountName']} is reversed (kept in history), then you choose again.'
            : 'The current choice is cleared, then you choose again.',
        confirm: 'Continue');
    if (!ok || !mounted) return;
    try {
      await apiOf(context).post('/api/me/money/source-links/${link['id']}/unlink', {'clientRequestId': const Uuid().v4(), 'reason': 'Changed how it is recorded'});
      MoneyStatus.invalidate();
      await _load();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ctx;
    if (c == null) {
      return Scaffold(appBar: AppBar(), body: loadError != null ? ErrorPanel(error: loadError!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    }
    final link = c['link'] as Map?;
    final needs = c['needsCash'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(link == null ? (out ? 'Where did it come from?' : 'Where did it arrive?') : 'In My Money')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _sourceCard(),
        const Gap(14),
        if (link != null) ..._linked(link) else if (!needs)
          Note(icon: Icons.info_outline, text: out ? 'This payment was cancelled, so nothing left your account.' : 'Confirm you received this payment first; then choose where it arrived.')
        else ..._choices(),
        if (error != null) ...[const Gap(12), Note(tone: Tone.err, text: error)],
      ]),
      bottomNavigationBar: link == null && needs
          ? Footer(children: [
              Btn(switch (choice) { 'RECORDED_NEW' => 'Record in ${_name(account)}', 'MATCHED_EXISTING' => 'Match this record', _ => 'Save' },
                  color: MC.brand, busy: busy, onPressed: _valid ? _save : null),
            ])
          : null,
    );
  }

  bool get _valid => switch (choice) {
        'RECORDED_NEW' => account != null,
        'MATCHED_EXISTING' => match != null,
        _ => true,
      };

  Widget _sourceCard() {
    final s = src;
    final own = s['ownShare'] as num?;
    return AppCard(accent: C.groups, children: [
      Row(children: [
        IconBadge(out ? Icons.north_east_rounded : Icons.south_west_rounded, color: out ? C.owe : C.owed),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s['title'], style: T.t2),
            Text(s['detail'], style: T.cap),
          ]),
        ),
      ]),
      AmountRow(out ? 'Left your account' : 'Reached your account', s['amount'], strong: true),
      if (own != null && own > 0) AmountRow('Your own share (counts as spending)', own, muted: true),
      Text(whenLabel(s['occurredAt']), style: T.cap),
      Btn('Open the group record', kind: BtnKind.text, onPressed: () => context.push(s['claimId'] != null ? '/claims/${s['claimId']}' : '/expenses/${s['expenseId']}')),
    ]);
  }

  List<Widget> _linked(Map link) {
    final res = link['resolution'];
    final t = task;
    return [
      AppCard(children: [
        Row(children: [
          const Icon(Icons.check_circle_rounded, color: C.owed, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(switch (res) {
              'RECORDED_NEW' => 'Recorded in ${link['accountName']}',
              'MATCHED_EXISTING' => 'Matched to a record in ${link['accountName']}',
              'INCLUDED_IN_OPENING' => 'Already in ${link['accountName'] ?? 'an'} opening balance',
              _ => 'From an account you don\'t track',
            }, style: T.body.copyWith(fontWeight: FontWeight.w800)),
          ),
        ]),
        if (res == 'ACCOUNT_NOT_TRACKED') Text('Your totals only cover the accounts you track.', style: T.cap),
        if (link['transactionId'] != null) Btn('Open the record', kind: BtnKind.text, onPressed: () => _taskAction('OPEN_RECORD')),
      ]),
      if (t != null) ...[
        const Gap(12),
        AppCard(accent: C.err, children: [
          Text(t['title'], style: T.body.copyWith(fontWeight: FontWeight.w800)),
          Text(t['body'], style: T.cap),
          for (final a in (t['actions'] as List).cast<String>().where((a) => a != 'OPEN_RECORD'))
            Btn(switch (a) {
              'UNDO_RECORD' => 'Money didn\'t move: remove the record',
              'CORRECT_AMOUNT' => 'Correct the amount',
              'COUNT_AS_EXPENSE' => 'Count it as my own expense',
              _ => 'Keep my record as it is',
            }, kind: a == 'KEEP' ? BtnKind.text : BtnKind.secondary, onPressed: () => _taskAction(a)),
        ]),
      ],
      const Gap(12),
      Btn('Record it differently', kind: BtnKind.text, icon: Icons.swap_horiz_rounded, onPressed: _change),
    ];
  }

  List<Widget> _choices() {
    final matches = (ctx!['matches'] as List).cast<Map>();
    final s = src;
    final own = s['ownShare'] as num?;
    Widget option(String value, IconData icon, String title, String body, {Widget? extra}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            color: choice == value ? const Color(0xFFF0F3FF) : null,
            onTap: () => setState(() {
              choice = value;
              error = null;
            }),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(choice == value ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: choice == value ? MC.brand : C.text2),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [Icon(icon, size: 17, color: MC.brand), const SizedBox(width: 6), Expanded(child: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w800)))]),
                    Text(body, style: T.cap),
                  ]),
                ),
              ]),
              if (choice == value && extra != null) extra,
            ],
          ),
        );
    return [
      if (ctx!['before'] == true)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Note(tone: Tone.wait, icon: Icons.history_rounded, text: 'This happened before you started My Money. It\'s probably already in your opening balance.'),
        ),
      option('RECORDED_NEW', Icons.add_card_rounded, 'Record it in an account',
          out
              ? '${money(s['amount'])} left your account.${own != null && own > 0 ? ' Your own cost is ${money(own)}; only that counts as spending.' : ' Paying back a share isn\'t new spending.'}'
              : 'You confirmed receiving ${money(s['amount'])}. A repayment isn\'t income.',
          extra: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Gap(10),
            if (accounts.isEmpty)
              Btn('Add an account first', kind: BtnKind.secondary, onPressed: () async {
                await context.push('/money/accounts/new');
                _load();
              })
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in accounts)
                  ChoiceChip(
                    avatar: AccountIcon(a, size: 22),
                    label: Text(a['name']),
                    selected: account == (a['id'] as num).toInt(),
                    onSelected: (_) => setState(() => account = (a['id'] as num).toInt()),
                  ),
              ]),
            RowTile(
              title: 'When',
              subtitle: when == null ? whenLabel(s['occurredAt']) : whenLabel(when),
              chevron: false,
              trailing: TextButton(
                onPressed: () async {
                  final d = await pickDateTime(context, when ?? DateTime.tryParse(s['occurredAt'].toString())?.toLocal() ?? DateTime.now());
                  if (d != null) setState(() => when = d);
                },
                child: const Text('Change'),
              ),
            ),
          ])),
      if (matches.isNotEmpty)
        option('MATCHED_EXISTING', Icons.link_rounded, 'I already entered it',
            'Use a record you added yourself. Its cash stays; it stops counting as ${out ? 'spending' : 'income'}.',
            extra: Column(children: [
              for (final m in matches)
                RowTile(
                  chevron: false,
                  leading: Icon(match == (m['id'] as num).toInt() ? Icons.check_circle_rounded : Icons.circle_outlined,
                      color: match == (m['id'] as num).toInt() ? MC.brand : C.text2),
                  title: '${money(m['amount'])} · ${m['accountName']}',
                  subtitle: [if ((m['payee'] as String).isNotEmpty) m['payee'], whenLabel(m['occurredAt'])].join(' · '),
                  onTap: () => setState(() {
                    match = (m['id'] as num).toInt();
                    matchVersion = (m['lockVersion'] as num).toInt();
                  }),
                ),
            ])),
      option('INCLUDED_IN_OPENING', Icons.flag_rounded, 'Already in my opening balance',
          'It happened before the balance you entered, so nothing new is added.'),
      option('ACCOUNT_NOT_TRACKED', Icons.visibility_off_rounded, 'From an account I don\'t track',
          'Nothing is added. Your totals only cover the accounts you track.'),
    ];
  }
}

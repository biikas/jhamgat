import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/money_vault.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../profile/receiving.dart' show withReauth;
import 'money_common.dart';

const _loanColor = Color(0xFFD97706);

// ---------------------------------------------------------------- loans

/// Private loans with people outside group bills. Principal only; nobody else is told or shown.
class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  final key = GlobalKey<LoaderState<List>>();

  Future<void> _go(String p) async {
    await context.push(p);
    MoneyStatus.invalidate();
    key.currentState?.reload(silent: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Loans')),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: _loanColor,
          onPressed: () => _go('/money/loans/new'),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add a loan'),
        ),
        body: Loader<List>(
          key: key,
          load: () async => await apiOf(context).get('/api/me/money/debts') as List,
          builder: (context, loans, reload) {
            final open = loans.where((d) => d['settled'] != true).toList();
            final done = loans.where((d) => d['settled'] == true).toList();
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                const Note(icon: Icons.lock_rounded, text: 'Money you borrowed or lent outside group bills. Only you see these; nobody is notified. Principal only, no interest maths.'),
                const Gap(14),
                if (loans.isEmpty)
                  const EmptyState(icon: Icons.handshake_rounded, color: _loanColor, title: 'No loans recorded', body: 'Add money you borrowed from or lent to someone.'),
                for (final d in open) Padding(padding: const EdgeInsets.only(bottom: 10), child: _loanCard(d)),
                if (done.isNotEmpty) ...[
                  const SectionLabel('Settled', color: C.text2),
                  const Gap(6),
                  for (final d in done) Padding(padding: const EdgeInsets.only(bottom: 10), child: _loanCard(d)),
                ],
              ]),
            );
          },
        ),
      );

  Widget _loanCard(Map d) {
    final borrowed = d['direction'] == 'BORROWED';
    return AppCard(onTap: () => _go('/money/loans/${d['id']}'), children: [
      Row(children: [
        IconBadge(borrowed ? Icons.call_received_rounded : Icons.call_made_rounded, color: borrowed ? C.owe : C.owed),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(borrowed ? 'You owe ${d['counterpartyLabel']}' : '${d['counterpartyLabel']} owes you', style: T.body.copyWith(fontWeight: FontWeight.w800)),
            Text([
              if (d['dueDate'] != null) 'Due ${DateFormat('d MMM y').format(DateTime.parse(d['dueDate']))}',
              if (d['settled'] == true) 'Settled',
            ].join(' · '), style: T.cap),
          ]),
        ),
        Text(money(d['outstanding']), style: T.amt.copyWith(fontSize: 17, color: borrowed ? C.oweInk : C.owedInk)),
      ]),
      if (d['overdue'] == true) const Tag('Past due date', tone: Tone.wait, icon: Icons.event_busy_rounded),
    ]);
  }
}

class LoanFormScreen extends StatefulWidget {
  const LoanFormScreen({super.key});

  @override
  State<LoanFormScreen> createState() => _LoanFormScreenState();
}

class _LoanFormScreenState extends State<LoanFormScreen> {
  final requestId = const Uuid().v4();
  final label = TextEditingController();
  final amount = TextEditingController();
  final note = TextEditingController();
  String direction = 'BORROWED';
  String mode = 'NEW';
  int? account;
  DateTime? due;
  List<Map> accounts = [];
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    MoneyStatus.load(apiOf(context)).then((s) {
      if (!mounted) return;
      setState(() {
        accounts = ((s['accounts'] as List?) ?? []).cast<Map>();
        account = (s['profile']?['defaultAccountId'] as num?)?.toInt() ?? (accounts.isEmpty ? null : (accounts.first['id'] as num).toInt());
      });
    });
  }

  bool get valid => label.text.trim().isNotEmpty && (parse(amount.text) ?? 0) > 0 && (mode == 'EXISTING' || account != null);
  int? parse(String t) => AmountField.parse(t);

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await apiOf(context).post('/api/me/money/debts', {
        'clientRequestId': requestId,
        'direction': direction,
        'counterpartyLabel': label.text.trim(),
        'note': note.text.trim(),
        'dueDate': due == null ? null : DateFormat('yyyy-MM-dd').format(due!),
        'amountMinor': parse(amount.text),
        'mode': mode,
        if (mode == 'NEW') 'accountId': account,
      });
      MoneyStatus.invalidate();
      if (mounted) context.pushReplacement('/money/loans/${r['id']}');
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final borrowed = direction == 'BORROWED';
    return Scaffold(
      appBar: AppBar(title: const Text('Add a loan')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Seg<String>(color: _loanColor, options: const [('BORROWED', 'I borrowed'), ('LENT', 'I lent')], value: direction, onChanged: (v) => setState(() => direction = v)),
        const Gap(16),
        TextField(controller: label, maxLength: 80, textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: borrowed ? 'Borrowed from' : 'Lent to', hintText: 'A name only you will see'), onChanged: (_) => setState(() {})),
        AmountField(controller: amount, label: 'Amount', onChanged: (_) => setState(() {})),
        const Gap(16),
        Text('WHEN DID THE MONEY MOVE?', style: T.lab),
        const Gap(8),
        Seg<String>(color: _loanColor, options: const [('NEW', 'Now'), ('EXISTING', 'Before My Money')], value: mode, onChanged: (v) => setState(() => mode = v)),
        const Gap(8),
        Text(mode == 'NEW'
            ? (borrowed ? 'The money arrives in one of your accounts now.' : 'The money leaves one of your accounts now.')
            : 'It\'s already reflected in the balances you entered, so no money moves now. Only the amount owed is tracked.', style: T.cap),
        if (mode == 'NEW') ...[
          const Gap(10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in accounts)
              ChoiceChip(avatar: AccountIcon(a, size: 22), label: Text(a['name']), selected: account == (a['id'] as num).toInt(), onSelected: (_) => setState(() => account = (a['id'] as num).toInt())),
          ]),
        ],
        const Gap(12),
        RowTile(
          title: 'Due date (optional)',
          subtitle: due == null ? 'Not set' : DateFormat('EEE d MMM y').format(due!),
          chevron: false,
          trailing: TextButton(
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(context: context, initialDate: due ?? now, firstDate: now.subtract(const Duration(days: 365)), lastDate: now.add(const Duration(days: 3650)));
              if (d != null) setState(() => due = d);
            },
            child: Text(due == null ? 'Set' : 'Change'),
          ),
        ),
        TextField(controller: note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note (optional)')),
        if (valid)
          Note(tone: Tone.ok, icon: Icons.visibility_rounded, text: mode == 'EXISTING'
              ? 'Tracks ${money(parse(amount.text))} ${borrowed ? 'you owe' : 'owed to you'}. No cash change.'
              : '${money(parse(amount.text))} ${borrowed ? 'into' : 'out of'} your account. A loan isn\'t income or spending.'),
        if (error != null) ...[const Gap(8), Note(tone: Tone.err, text: error)],
      ]),
      bottomNavigationBar: Footer(children: [Btn('Save loan', color: _loanColor, busy: busy, onPressed: valid ? _save : null)]),
    );
  }
}

class LoanScreen extends StatefulWidget {
  const LoanScreen({super.key, required this.id});
  final int id;

  @override
  State<LoanScreen> createState() => _LoanScreenState();
}

class _LoanScreenState extends State<LoanScreen> {
  final key = GlobalKey<LoaderState<Map>>();

  Future<void> _move(Map d, bool repay) async {
    final s = await MoneyStatus.load(apiOf(context));
    if (!mounted) return;
    final accounts = ((s['accounts'] as List?) ?? []).cast<Map>();
    final amount = TextEditingController(text: repay ? '' : '');
    int? account = (s['profile']?['defaultAccountId'] as num?)?.toInt();
    bool untracked = false;
    final borrowed = d['direction'] == 'BORROWED';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, setS) {
        final v = AmountField.parse(amount.text);
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(repay ? (borrowed ? 'You paid back' : 'You got back') : (borrowed ? 'You borrowed more' : 'You lent more'), style: T.t2),
            if (repay) Text('Up to ${money(d['outstanding'])} is left.', style: T.cap),
            const Gap(10),
            AmountField(controller: amount, label: 'Amount', autofocus: true, onChanged: (_) => setS(() {})),
            const Gap(10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in accounts)
                ChoiceChip(avatar: AccountIcon(a, size: 22), label: Text(a['name']), selected: !untracked && account == (a['id'] as num).toInt(),
                    onSelected: (_) => setS(() {
                          account = (a['id'] as num).toInt();
                          untracked = false;
                        })),
              ChoiceChip(label: const Text('Account I don\'t track'), selected: untracked, onSelected: (_) => setS(() => untracked = true)),
            ]),
            const Gap(12),
            Btn('Save', color: _loanColor, onPressed: (v ?? 0) > 0 && (untracked || account != null) ? () => Navigator.pop(c, true) : null),
          ]),
        );
      }),
    );
    if (ok != true || !mounted) return;
    try {
      await apiOf(context).post('/api/me/money/debts/${widget.id}/${repay ? 'repayments' : 'advances'}', {
        'clientRequestId': const Uuid().v4(),
        'amountMinor': AmountField.parse(amount.text),
        'accountId': untracked ? null : account,
        'untrackedAccount': untracked,
      });
      MoneyStatus.invalidate();
      key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _adjust(Map d) async {
    final amount = TextEditingController();
    final reason = TextEditingController();
    String change = 'REDUCE';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, setS) => Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Change the amount owed', style: T.t2),
              Text('For a forgiven part, agreed interest or a mistake. No money moves.', style: T.cap),
              const Gap(10),
              Seg<String>(color: _loanColor, options: const [('REDUCE', 'Reduce'), ('INCREASE', 'Increase')], value: change, onChanged: (v) => setS(() => change = v)),
              const Gap(10),
              AmountField(controller: amount, label: 'Amount', onChanged: (_) => setS(() {})),
              TextField(controller: reason, maxLength: 200, decoration: const InputDecoration(labelText: 'Reason (required)'), onChanged: (_) => setS(() {})),
              Btn('Save', color: _loanColor, onPressed: (AmountField.parse(amount.text) ?? 0) > 0 && reason.text.trim().isNotEmpty ? () => Navigator.pop(c, true) : null),
            ]),
          )),
    );
    if (ok != true || !mounted) return;
    try {
      await apiOf(context).post('/api/me/money/debts/${widget.id}/adjustments',
          {'clientRequestId': const Uuid().v4(), 'change': change, 'amountMinor': AmountField.parse(amount.text), 'reason': reason.text.trim()});
      key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Loan')),
        body: Loader<Map>(
          key: key,
          load: () async => await apiOf(context).get('/api/me/money/debts/${widget.id}') as Map,
          builder: (context, d, reload) {
            final borrowed = d['direction'] == 'BORROWED';
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              AmountHero(
                label: borrowed ? 'You owe ${d['counterpartyLabel']}' : '${d['counterpartyLabel']} owes you',
                paisa: d['outstanding'],
                color: borrowed ? C.owe : C.owed,
                icon: Icons.handshake_rounded,
                sub: d['settled'] == true ? 'Settled' : d['dueDate'] != null ? 'Due ${DateFormat('d MMM y').format(DateTime.parse(d['dueDate']))}' : 'Private · principal only',
              ),
              const Gap(14),
              if (d['settled'] != true)
                Row(children: [
                  Expanded(child: Btn(borrowed ? 'I paid some back' : 'I got some back', color: _loanColor, onPressed: () => _move(d, true))),
                  const SizedBox(width: 10),
                  Expanded(child: Btn(borrowed ? 'Borrowed more' : 'Lent more', kind: BtnKind.secondary, onPressed: () => _move(d, false))),
                ])
              else
                Btn(borrowed ? 'Borrowed again' : 'Lent again', kind: BtnKind.secondary, onPressed: () => _move(d, false)),
              Btn('Change the amount owed', kind: BtnKind.text, onPressed: () => _adjust(d)),
              const Gap(8),
              const SectionLabel('History', color: _loanColor),
              const Gap(6),
              AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
                for (final e in (d['events'] as List).reversed) ...[
                  RowTile(
                    leading: IconBadge(switch (e['kind']) { 'REPAYMENT' => Icons.payments_rounded, 'ADJUSTMENT' => Icons.tune_rounded, 'REVERSAL' => Icons.undo_rounded, _ => Icons.handshake_rounded },
                        color: _loanColor, size: 36),
                    title: switch (e['kind']) {
                      'OPENING' => 'Owed when you started',
                      'ADVANCE' => borrowed ? 'Borrowed' : 'Lent',
                      'REPAYMENT' => borrowed ? 'Paid back' : 'Got back',
                      'ADJUSTMENT' => 'Amount changed',
                      _ => 'Reversed',
                    },
                    subtitle: [whenLabel(e['occurredAt']), if (e['accountName'] != null) e['accountName'], if ((e['reason'] ?? '').toString().isNotEmpty) e['reason'], if (e['reversed'] == true) 'reversed']
                        .join(' · '),
                    trailing: Text(signed(e['principalDelta']), style: T.amt.copyWith(fontSize: 14, decoration: e['reversed'] == true ? TextDecoration.lineThrough : null)),
                    onTap: e['transactionId'] == null ? null : () async {
                      await context.push('/money/tx/${e['transactionId']}');
                      reload();
                    },
                  ),
                ],
              ]),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------- owe / get back

/// What you owe, or will get back, kept by source: group bills, refunds and private loans. Never netted.
class ObligationsScreen extends StatelessWidget {
  const ObligationsScreen({super.key, required this.owe});
  final bool owe;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(owe ? 'You owe' : 'You\'ll get back')),
        body: Loader<Map>(
          load: () async => await apiOf(context).get('/api/me/money/obligations') as Map,
          builder: (context, o, reload) {
            final side = (owe ? o['youOwe'] : o['youGetBack']) as Map;
            final totals = (owe ? o['oweTotals'] : o['getBackTotals']) as Map;
            final color = owe ? C.owe : C.owed;
            final shared = (side['shared'] as List).cast<Map>();
            final refunds = (side['refunds'] as List).cast<Map>();
            final loans = (side['loans'] as List).cast<Map>();
            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                AmountHero(
                  label: owe ? 'You owe in total' : 'Coming back to you',
                  paisa: totals['total'],
                  color: color,
                  sub: (totals['pending'] as num) > 0 ? '${money(totals['pending'])} reported, awaiting confirmation' : owe ? 'Not netted against what you\'re owed' : 'Expected money; not spendable yet',
                ),
                const Gap(14),
                _section(context, 'Group bills', totals['shared'], shared, (r) => RowTile(
                      leading: const IconBadge(Icons.receipt_long_rounded, color: C.groups, size: 38),
                      title: r['title'],
                      subtitle: '${owe ? 'To' : 'From'} ${r['person']} · ${r['group']}${(r['pending'] as num) > 0 ? ' · ${money(r['pending'])} awaiting confirmation' : ''}',
                      trailing: Text(money(r['amount']), style: T.amt.copyWith(fontSize: 15)),
                      onTap: () => context.push('/expenses/${r['expenseId']}'),
                    )),
                _section(context, owe ? 'Refunds you owe' : 'Refunds owed to you', totals['refunds'], refunds, (r) => RowTile(
                      leading: const IconBadge(Icons.undo_rounded, color: C.activity, size: 38),
                      title: r['title'],
                      subtitle: '${owe ? 'To' : 'From'} ${r['person']} · overpaid',
                      trailing: Text(money(r['amount']), style: T.amt.copyWith(fontSize: 15)),
                      onTap: () => context.push('/expenses/${r['expenseId']}'),
                    )),
                _section(context, 'Private loans', totals['loans'], loans, (d) => RowTile(
                      leading: const IconBadge(Icons.handshake_rounded, color: _loanColor, size: 38),
                      title: d['counterpartyLabel'],
                      subtitle: d['dueDate'] == null ? 'Only you see this' : 'Due ${DateFormat('d MMM y').format(DateTime.parse(d['dueDate']))}',
                      trailing: Text(money(d['outstanding']), style: T.amt.copyWith(fontSize: 15)),
                      onTap: () => context.push('/money/loans/${d['id']}'),
                    )),
              ]),
            );
          },
        ),
      );

  Widget _section(BuildContext context, String title, num total, List<Map> rows, Widget Function(Map) row) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionLabel(title, color: owe ? C.owe : C.owed, trailing: Text(money(total), style: T.amt.copyWith(fontSize: 14))),
          const Gap(6),
          if (rows.isEmpty)
            AppCard(children: [Text('Nothing here.', style: T.cap)])
          else
            AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
              for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Hr(), row(rows[i])],
            ]),
        ]),
      );
}

// ---------------------------------------------------------------- monthly report

/// Own spending by month: your expenses (less refunds) by category, plus your shares of group bills.
class SpendingReportScreen extends StatefulWidget {
  const SpendingReportScreen({super.key});

  @override
  State<SpendingReportScreen> createState() => _SpendingReportScreenState();
}

class _SpendingReportScreenState extends State<SpendingReportScreen> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  final key = GlobalKey<LoaderState<Map>>();

  void _shift(int by) {
    final next = DateTime(month.year, month.month + by);
    if (next.isAfter(DateTime.now())) return;
    setState(() => month = next);
    key.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Monthly spending')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              IconButton(tooltip: 'Previous month', icon: const Icon(Icons.chevron_left_rounded), onPressed: () => _shift(-1)),
              Expanded(child: Text(DateFormat('MMMM y').format(month), textAlign: TextAlign.center, style: T.t2)),
              IconButton(tooltip: 'Next month', icon: const Icon(Icons.chevron_right_rounded), onPressed: () => _shift(1)),
            ]),
          ),
          Expanded(
            child: Loader<Map>(
              key: key,
              load: () async => await apiOf(context).get('/api/me/money/reports/spending', {'month': DateFormat('yyyy-MM').format(month)}) as Map,
              builder: (context, r, reload) {
                final cats = (r['categories'] as List).cast<Map>();
                final shares = (r['groupShares'] as List).cast<Map>();
                final total = (r['ownSpending'] as num);
                return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
                  AmountHero(label: 'Your own spending', paisa: total, color: MC.brand, icon: Icons.pie_chart_rounded,
                      sub: 'Since ${DateFormat('d MMM').format(DateTime.parse(r['from']))} · paying for friends isn\'t counted'),
                  const Gap(14),
                  if (total > 0) _bar(r),
                  const Gap(14),
                  SectionLabel('Your expenses', color: MC.brand, trailing: Text(money(r['personalSpending']), style: T.amt.copyWith(fontSize: 14))),
                  const Gap(6),
                  AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), gap: 0, children: [
                    if (cats.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('No personal expenses this month.', style: T.cap)),
                    for (final c in cats)
                      RowTile(
                        leading: IconBadge(categoryOf(c['categoryId']).$2, color: categoryOf(c['categoryId']).$3, size: 36),
                        title: categoryOf(c['categoryId']).$1,
                        trailing: Text(money(c['amount']), style: T.amt.copyWith(fontSize: 15)),
                      ),
                  ]),
                  const Gap(14),
                  SectionLabel('Your shares of group bills', color: C.groups, trailing: Text(money(r['groupShareTotal']), style: T.amt.copyWith(fontSize: 14))),
                  const Gap(6),
                  AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), gap: 0, children: [
                    if (shares.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text('No group bills this month.', style: T.cap)),
                    for (final s in shares)
                      RowTile(
                        leading: const IconBadge(Icons.groups_rounded, color: C.groups, size: 36),
                        title: s['title'],
                        subtitle: [
                          s['group'],
                          if (s['youPaid'] == true) 'you paid ${money(s['billTotal'])}',
                          if (s['updatedAfterAdjustment'] == true) 'updated after adjustment',
                        ].join(' · '),
                        trailing: Text(money(s['share']), style: T.amt.copyWith(fontSize: 15)),
                        onTap: () => context.push('/expenses/${s['expenseId']}'),
                      ),
                  ]),
                  const Gap(14),
                  AppCard(children: [
                    Text('Cash flow (not spending)', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                    AmountRow('Money in', r['cashIn'], color: C.owedInk),
                    AmountRow('Money out', r['cashOut']),
                    AmountRow('Income', r['income'], muted: true),
                    Text('Cash flow includes paying whole bills, repayments and loans. Transfers between your own accounts are left out.', style: T.cap),
                  ]),
                ]);
              },
            ),
          ),
        ]),
      );

  /// One stacked bar: categories plus group shares, so the split is visible at a glance.
  Widget _bar(Map r) {
    final total = (r['ownSpending'] as num).toDouble();
    final parts = <(String, num, Color)>[
      for (final c in (r['categories'] as List).cast<Map>().where((c) => (c['amount'] as num) > 0))
        (categoryOf(c['categoryId']).$1, c['amount'] as num, categoryOf(c['categoryId']).$3),
      if ((r['groupShareTotal'] as num) > 0) ('Group bills', r['groupShareTotal'] as num, C.groups),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 14,
          child: Row(children: [
            for (final (_, v, c) in parts) Expanded(flex: (v / total * 1000).round().clamp(1, 1000), child: Container(color: c)),
          ]),
        ),
      ),
      const Gap(8),
      Wrap(spacing: 12, runSpacing: 6, children: [
        for (final (l, v, c) in parts)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 5),
            Text('$l ${(v / total * 100).round()}%', style: T.cap.copyWith(fontSize: 12)),
          ]),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- settings

class MoneySettingsScreen extends StatelessWidget {
  const MoneySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('My Money settings')),
        body: Loader<Map>(
          load: () async => Map<String, dynamic>.from(await MoneyStatus.load(apiOf(context), force: true)),
          builder: (context, s, reload) {
            final p = (s['profile'] as Map?) ?? {};
            return ListView(padding: const EdgeInsets.all(16), children: [
              AppCard(children: [
                AmountRow('Reports start', null, trailingText: p['reportingStartDate']?.toString() ?? ''),
                AmountRow('Time zone', null, trailingText: p['timezone']?.toString() ?? ''),
                Text('Group bills and payments from before this date stay visible as dues, but aren\'t added to your reports or cash.', style: T.cap),
              ]),
              const Gap(12),
              SwitchListTile(
                value: p['hideAmounts'] == true,
                onChanged: (v) async {
                  await apiOf(context).patch('/api/me/money/settings', {'hideAmounts': v});
                  MoneyStatus.invalidate();
                  reload();
                },
                title: Text('Hide amounts on screen', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                subtitle: Text('For using the app around others. Your data is private either way.', style: T.cap),
              ),
              const Gap(8),
              RowTile(
                leading: const IconBadge(Icons.table_view_rounded, color: Color(0xFF16A34A)),
                title: 'Export to Excel (CSV)',
                subtitle: 'Every record with date, category, account and amount',
                onTap: () async {
                  try {
                    final csv = await apiOf(context).getText('/api/me/money/export.csv');
                    final dir = await getTemporaryDirectory();
                    final f = File('${dir.path}/my-money-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv');
                    await f.writeAsString(csv);
                    await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'text/csv')], subject: 'My Money export'));
                  } catch (e) {
                    if (context.mounted) showErr(context, e);
                  }
                },
              ),
              RowTile(
                leading: const IconBadge(Icons.download_rounded, color: MC.brand),
                title: 'Export My Money',
                subtitle: 'Accounts, every record, loans and checks as a file',
                onTap: () async {
                  try {
                    final data = await apiOf(context).get('/api/me/money/export');
                    await SharePlus.instance.share(ShareParams(text: const JsonEncoder.withIndent('  ').convert(data), subject: 'My Money export'));
                  } catch (e) {
                    if (context.mounted) showErr(context, e);
                  }
                },
              ),
              const Gap(20),
              Btn('Turn off and delete My Money', kind: BtnKind.danger, icon: Icons.delete_forever_rounded, onPressed: () async {
                final typed = await askText(context,
                    title: 'Delete everything in My Money?',
                    body: 'Your accounts, records, loans and checks are deleted. Groups, bills and payments with friends stay exactly as they are. Type DELETE to confirm.',
                    hint: 'DELETE',
                    action: 'Delete',
                    maxLines: 1);
                if (typed == null || !context.mounted) return;
                try {
                  final api = apiOf(context);
                  final done = await withReauth(context, () => api.delete('/api/me/money', {'confirm': typed.trim()}));
                  if (done == null) return;
                  await MoneyVault.clear();
                  MoneyStatus.invalidate();
                  if (!context.mounted) return;
                  toast(context, 'My Money is off and its records are deleted.');
                  context.go('/dashboard');
                } on ApiError catch (e) {
                  if (context.mounted) showErr(context, e);
                }
              }),
            ]);
          },
        ),
      );
}

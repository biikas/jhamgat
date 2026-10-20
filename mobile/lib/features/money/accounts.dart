import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'money_common.dart';

/// Add an account: name, type, current balance and the exact time that balance is "as of".
/// The account and its opening entry are created together.
class AccountFormScreen extends StatefulWidget {
  const AccountFormScreen({super.key, this.step = 0});

  /// 0 = normal; 1 = first-time setup, cash in hand; 2 = first-time setup, optional bank or wallet.
  final int step;
  bool get first => step > 0;

  @override
  State<AccountFormScreen> createState() => _AccountFormScreenState();
}

class _AccountFormScreenState extends State<AccountFormScreen> {
  final requestId = const Uuid().v4();
  late final name = TextEditingController(text: widget.step == 1 ? 'Cash in hand' : '');
  final balance = TextEditingController();
  late String type = widget.step == 1 ? 'CASH' : 'BANK';
  DateTime asOf = DateTime.now();
  bool asOfNow = true;
  bool spendable = true;
  bool busy = false;
  String? error;

  int? get paisa => balance.text.trim().isEmpty ? 0 : AmountField.parse(balance.text, allowNegative: true);
  bool get valid => name.text.trim().isNotEmpty && paisa != null;

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await apiOf(context).post('/api/me/money/accounts', {
        'clientRequestId': requestId,
        'name': name.text.trim(),
        'type': type,
        // A bank or wallet from the list gets its logo; anything typed by hand is kept as the name.
        'institution': [...nepalBanks, ...nepalWallets].where((x) => x.toLowerCase() == name.text.trim().toLowerCase()).firstOrNull,
        'openingBalanceMinor': paisa,
        // "Now" means the server's clock, so a phone clock that's off can't misplace the starting point.
        'openingAt': asOfNow ? null : asOf.toUtc().toIso8601String(),
        'spendable': spendable,
      });
      MoneyStatus.invalidate();
      if (!mounted) return;
      if (widget.step == 1) {
        // Cash first, then offer the bank or wallet (optional).
        final more = await confirmDialog(context,
            title: 'Cash in hand added',
            body: 'Add your bank or wallet too? You can also do it later from Accounts.',
            confirm: 'Add bank or wallet',
            cancel: 'Later');
        if (!mounted) return;
        if (more) {
          context.pushReplacement('/money/accounts/new?first=2');
        } else {
          context.pop(r['id']);
        }
        return;
      }
      toast(context, '${r['name']} added. Its opening balance isn\'t income.');
      context.pop(r['id']);
    } on ApiError catch (e) {
      setState(() => error = e.uncertain ? "We couldn't confirm it saved. Tap again; it won't be added twice." : e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.step == 1 ? 'Start with your cash' : widget.step == 2 ? 'Add a bank or wallet' : 'Add an account')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.step == 1) ...[
          const Note(icon: Icons.lock_rounded, text: 'Only you can see this. Start with the cash in your wallet or pocket; add your bank or wallet next.'),
          const Gap(16),
        ],
        Seg<String>(
          color: MC.brand,
          options: [for (final (v, l, _) in accountTypes) (v, l == 'Cash' ? 'Cash in hand' : l)],
          value: type,
          onChanged: (v) => setState(() {
            type = v;
            name.text = v == 'CASH' ? 'Cash in hand' : '';
          }),
        ),
        const Gap(16),
        InstitutionField(
          key: ValueKey(type),
          type: type,
          controller: name,
          label: type == 'CASH' ? 'Name' : null,
          onChanged: (_) => setState(() {}),
        ),
        const Gap(8),
        AmountField(
          controller: balance,
          label: type == 'CASH' ? 'Cash you have right now' : 'Balance right now',
          allowNegative: true,
          helper: 'What your bank, wallet or pocket shows. Zero is fine; use a minus sign if overdrawn.',
          onChanged: (_) => setState(() {}),
        ),
        const Gap(12),
        AppCard(children: [
          RowTile(
            leading: const IconBadge(Icons.schedule_rounded, color: MC.brand),
            title: 'Balance as of',
            subtitle: asOfNow ? 'Now · ${TimeOfDay.now().format(context)}' : whenLabel(asOf),
            chevron: false,
            trailing: TextButton(
              onPressed: () async {
                final d = await pickDateTime(context, asOfNow ? DateTime.now() : asOf);
                if (d != null) {
                  setState(() {
                    asOf = d;
                    asOfNow = false;
                  });
                }
              },
              child: const Text('Change'),
            ),
          ),
          Text('Everything that happened up to this time is already in the balance, so older group payments won\'t be subtracted again.', style: T.cap),
        ]),
        const Gap(12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: spendable,
          onChanged: (v) => setState(() => spendable = v),
          title: Text('Count as spendable money', style: T.body.copyWith(fontWeight: FontWeight.w700)),
          subtitle: Text('Turn off for savings you don\'t want to touch. It still counts in your total.', style: T.cap),
        ),
        if (valid) ...[
          const Gap(8),
          Note(
            tone: Tone.ok,
            icon: Icons.visibility_rounded,
            text: '${name.text.trim()} will start at ${money(paisa)} as of ${asOfNow ? 'now' : whenLabel(asOf)}. A starting balance isn\'t income.',
          ),
        ],
      ]),
      bottomNavigationBar: Footer(children: [
        if (error != null) Note(tone: Tone.err, text: error),
        Btn('Add account', color: MC.brand, busy: busy, onPressed: valid ? _save : null),
      ]),
    );
  }
}

/// One account: balance, freshness, history with the balance after each record, and its checks.
class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({super.key, required this.accountId});
  final int accountId;

  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  Map? a;
  final rows = <Map>[];
  Map? cursor;
  Object? error;
  bool more = false;
  bool hide = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = apiOf(context);
      final s = await MoneyStatus.load(api);
      final r = await api.get('/api/me/money/accounts/${widget.accountId}') as Map;
      if (!mounted) return;
      setState(() {
        hide = MoneyStatus.hide(s);
        a = r;
        rows
          ..clear()
          ..addAll((r['transactions'] as List).cast<Map>());
        cursor = r['nextCursor'] as Map?;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _more() async {
    if (cursor == null || more) return;
    setState(() => more = true);
    try {
      final r = await apiOf(context).get('/api/me/money/accounts/${widget.accountId}', {'before': cursor!['before'], 'beforeId': cursor!['beforeId']}) as Map;
      if (!mounted) return;
      setState(() {
        rows.addAll((r['transactions'] as List).cast<Map>());
        cursor = r['nextCursor'] as Map?;
      });
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => more = false);
    }
  }

  Future<void> _patch(Map<String, dynamic> body, String done) async {
    try {
      await apiOf(context).patch('/api/me/money/accounts/${widget.accountId}', {'lockVersion': a!['lockVersion'], ...body});
      MoneyStatus.invalidate();
      if (mounted) toast(context, done);
      await _load();
    } catch (e) {
      if (mounted) showErr(context, e);
      await _load();
    }
  }

  Future<void> _go(String path) async {
    await context.push(path);
    MoneyStatus.invalidate();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final acc = a;
    if (acc == null) {
      return Scaffold(appBar: AppBar(), body: error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    }
    final archived = acc['archived'] == true;
    final bal = acc['balance'] as num;
    final checks = (acc['checks'] as List).cast<Map>();
    return Scaffold(
      appBar: AppBar(title: Text(acc['name']), actions: [
        PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'rename':
                final n = await askText(context, title: 'Rename account', action: 'Save', initial: acc['name'], maxLines: 1);
                if (n != null) _patch({'name': n}, 'Renamed');
              case 'spendable':
                _patch({'spendable': acc['spendable'] != true}, acc['spendable'] == true ? 'No longer counted as spendable' : 'Counted as spendable again');
              case 'archive':
                final ok = await confirmDialog(context,
                    title: 'Archive ${acc['name']}?',
                    body: bal == 0
                        ? 'It will be hidden from pickers. Its history stays readable and you can unarchive it.'
                        : 'Its ${money(bal)} stays in your total money but leaves spendable money, and it won\'t be offered for new records. '
                            'History stays readable; you can unarchive it.',
                    confirm: 'Archive');
                if (ok) _patch({'archived': true}, 'Archived');
              case 'unarchive':
                _patch({'archived': false}, 'Unarchived');
            }
          },
          itemBuilder: (c) => [
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            if (!archived) PopupMenuItem(value: 'spendable', child: Text(acc['spendable'] == true ? 'Don\'t count as spendable' : 'Count as spendable')),
            PopupMenuItem(value: archived ? 'unarchive' : 'archive', child: Text(archived ? 'Unarchive' : 'Archive')),
          ],
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _more();
            return false;
          },
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
            AppCard(children: [
              Row(children: [
                AccountIcon(acc, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Recorded balance', style: T.cap),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(money(bal, hide: hide), style: T.big.copyWith(color: bal < 0 ? C.errInk : C.text)),
                    ),
                  ]),
                ),
              ]),
              Wrap(spacing: 6, runSpacing: 6, children: [
                Tag(acc['lastCheckedAt'] == null ? 'Never checked' : 'Checked ${agoLabel(acc['lastCheckedAt'])}',
                    tone: acc['needsCheck'] == true ? Tone.wait : acc['lastCheckedAt'] == null ? Tone.neutral : Tone.ok, icon: Icons.fact_check_outlined),
                if (acc['spendable'] != true) const Tag('Not in spendable', icon: Icons.savings_outlined),
                if (archived) const Tag('Archived'),
                if (bal < 0) const Tag('Below zero', tone: Tone.err),
              ]),
              Text('Based on your records since ${whenLabel(acc['openingAt'])}. Not a live bank balance.', style: T.cap.copyWith(fontSize: 12)),
              if (!archived)
                Row(children: [
                  Expanded(child: Btn('Check balance', icon: Icons.fact_check_rounded, color: MC.brand, onPressed: () => _go('/money/check/${acc['id']}'))),
                  const SizedBox(width: 10),
                  Expanded(child: Btn('Add record', icon: Icons.add_rounded, kind: BtnKind.secondary, onPressed: () => _go('/money/add?account=${acc['id']}'))),
                ]),
            ]),
            const Gap(16),
            const SectionLabel('History', color: MC.brand),
            const Gap(6),
            AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
              for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Hr(), _row(rows[i])],
            ]),
            if (more) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
            if (checks.isNotEmpty) ...[
              const Gap(16),
              const SectionLabel('Balance checks', color: C.activity),
              const Gap(6),
              AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
                for (var i = 0; i < checks.length; i++) ...[
                  if (i > 0) const Hr(),
                  RowTile(
                    leading: IconBadge(checks[i]['difference'] == 0 ? Icons.check_circle_rounded : Icons.tune_rounded,
                        color: checks[i]['stale'] == true ? C.wait : C.owed, size: 36),
                    title: checks[i]['difference'] == 0
                        ? 'Matched at ${money(checks[i]['observed'], hide: hide)}'
                        : 'Corrected by ${signed(checks[i]['difference'], hide: hide)}',
                    subtitle: [
                      whenLabel(checks[i]['cutoffAt']),
                      if (checks[i]['reason'] != null) checks[i]['reason'],
                      if (checks[i]['stale'] == true) 'An older record changed since; check again',
                    ].join(' · '),
                  ),
                ],
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _row(Map t) {
    final (icon, color) = kindLook(t);
    final effect = (t['effect'] as num?) ?? 0;
    final reversed = t['reversed'] == true;
    final title = (t['payee'] as String?)?.isNotEmpty == true ? t['payee'] : t['label'];
    return RowTile(
      leading: IconBadge(icon, color: reversed ? C.text2 : color, size: 38),
      title: title.toString(),
      subtitle: [if (title != t['label']) t['label'], whenLabel(t['occurredAt'])].join(' · '),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Text(signed(effect, hide: hide),
            style: T.amt.copyWith(fontSize: 15, color: reversed ? C.text2 : effect > 0 && t['kind'] != 'OPENING' ? C.owedInk : C.text, decoration: reversed ? TextDecoration.lineThrough : null)),
        Text(reversed ? 'Reversed' : t['balanceAfter'] == null ? '' : 'Balance ${money(t['balanceAfter'], hide: hide)}', style: T.cap.copyWith(fontSize: 11)),
      ]),
      onTap: () => _go('/money/tx/${t['id']}'),
    );
  }
}

/// Check an account against what the bank or wallet actually shows. Nothing changes until you confirm;
/// a difference becomes a clearly labelled correction with your reason, and the check keeps both numbers.
class ReconcileScreen extends StatefulWidget {
  const ReconcileScreen({super.key, required this.accountId});
  final int accountId;

  @override
  State<ReconcileScreen> createState() => _ReconcileScreenState();
}

class _ReconcileScreenState extends State<ReconcileScreen> {
  final requestId = const Uuid().v4();
  final observed = TextEditingController();
  final reason = TextEditingController();
  Map? account;
  Map? preview;
  DateTime? cutoff;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    apiOf(context).get('/api/me/money/accounts/${widget.accountId}').then((r) {
      if (mounted) setState(() => account = r as Map);
    }).catchError((e) {
      if (mounted) setState(() => error = e.toString());
    });
  }

  Future<void> _compare() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await apiOf(context).post('/api/me/money/accounts/${widget.accountId}/reconciliation-preview', {
        'observedMinor': AmountField.parse(observed.text, allowNegative: true),
        'cutoffAt': cutoff?.toUtc().toIso8601String(),
      });
      setState(() => preview = r as Map);
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    final p = preview!;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await apiOf(context).post('/api/me/money/accounts/${widget.accountId}/reconciliations', {
        'clientRequestId': requestId,
        'cutoffAt': p['cutoffAt'],
        'observedMinor': p['observed'],
        'journalVersion': p['journalVersion'],
        'reason': reason.text.trim().isEmpty ? null : reason.text.trim(),
      });
      MoneyStatus.invalidate();
      if (!mounted) return;
      toast(context, p['difference'] == 0 ? 'Checked. Your records match.' : 'Checked and corrected. The correction isn\'t spending or income.');
      context.pop(true);
    } on ApiError catch (e) {
      if (e.code == 'STALE') {
        setState(() {
          preview = null;
          error = 'Something changed in this account while you were checking. Compare again to see the new figures.';
        });
      } else {
        setState(() => error = e.message);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final acc = account;
    final p = preview;
    final diff = (p?['difference'] as num?) ?? 0;
    final canCompare = AmountField.parse(observed.text, allowNegative: true) != null;
    return Scaffold(
      appBar: AppBar(title: Text(acc == null ? 'Check balance' : 'Check ${acc['name']}')),
      body: acc == null
          ? Center(child: error != null ? Text(error!) : const CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text('Open your banking or wallet app (or count your cash) and enter what it shows.', style: T.body),
              const Gap(14),
              AmountField(
                controller: observed,
                label: 'What ${acc['name']} actually shows',
                allowNegative: true,
                autofocus: true,
                onChanged: (_) => setState(() => preview = null),
              ),
              const Gap(8),
              RowTile(
                leading: const IconBadge(Icons.schedule_rounded, color: MC.brand, size: 36),
                title: 'As of',
                subtitle: cutoff == null ? 'Now' : whenLabel(cutoff),
                chevron: false,
                trailing: TextButton(
                  onPressed: () async {
                    final d = await pickDateTime(context, cutoff ?? DateTime.now(), first: DateTime.tryParse(acc['openingAt'].toString())?.toLocal());
                    if (d != null) {
                      setState(() {
                        cutoff = d;
                        preview = null;
                      });
                    }
                  },
                  child: const Text('Change'),
                ),
              ),
              if (p != null) ...[
                const Gap(12),
                AppCard(children: [
                  AmountRow('Recorded in Jhamgat', p['recorded']),
                  AmountRow('What the account shows', p['observed']),
                  const Hr(),
                  AmountRow('Difference', diff, strong: true, color: diff == 0 ? C.owedInk : C.errInk),
                  Note(tone: diff == 0 ? Tone.ok : Tone.wait, icon: diff == 0 ? Icons.check_circle : Icons.search_rounded, text: p['message']),
                ]),
                if (diff != 0) ...[
                  if ((p['possibleCauses'] as List).isNotEmpty) ...[
                    const Gap(12),
                    Text('Could one of these be recorded twice or on the wrong account?', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                    const Gap(6),
                    AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
                      for (final t in (p['possibleCauses'] as List).cast<Map>())
                        RowTile(
                          leading: IconBadge(kindLook(t).$1, color: kindLook(t).$2, size: 36),
                          title: (t['payee'] as String?)?.isNotEmpty == true ? t['payee'] : t['label'],
                          subtitle: '${signed(t['effect'])} · ${whenLabel(t['occurredAt'])}',
                          onTap: () => context.push('/money/tx/${t['id']}'),
                        ),
                    ]),
                  ],
                  const Gap(12),
                  Btn('Add a missing record first', icon: Icons.add_rounded, kind: BtnKind.secondary, onPressed: () async {
                    await context.push('/money/add?account=${widget.accountId}');
                    if (mounted) _compare();
                  }),
                  const Gap(16),
                  Text('Or save a correction for the difference', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  const Gap(8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final r in const ['Bank fee', 'Interest earned', 'Cash spent, not recorded', 'Don\'t know'])
                      ActionChip(label: Text(r), onPressed: () => setState(() => reason.text = r)),
                  ]),
                  const Gap(8),
                  TextField(controller: reason, maxLength: 200, decoration: const InputDecoration(labelText: 'Reason (required)'), onChanged: (_) => setState(() {})),
                ],
              ],
              if (error != null) ...[const Gap(12), Note(tone: Tone.err, text: error)],
            ]),
      bottomNavigationBar: acc == null
          ? null
          : Footer(children: [
              if (p == null)
                Btn('Compare', color: MC.brand, busy: busy, onPressed: canCompare ? _compare : null)
              else
                Btn(diff == 0 ? 'Save check' : 'Save check with correction', color: MC.brand, busy: busy,
                    onPressed: diff == 0 || reason.text.trim().isNotEmpty ? _save : null),
            ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money_vault.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'money_common.dart';

/// My Money: a private view of your own accounts next to your group dues. Overview, Accounts and
/// Transactions. Every total says what it's based on; nothing here is ever visible to friends.
class MyMoneyScreen extends StatefulWidget {
  const MyMoneyScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<MyMoneyScreen> createState() => _MyMoneyScreenState();
}

class _MyMoneyScreenState extends State<MyMoneyScreen> {
  late int tab = widget.initialTab;
  Map<String, dynamic>? status;
  Map<String, dynamic>? overview;
  DateTime? cachedAt; // set when showing the saved copy because the network failed
  Object? error;
  bool loading = true;

  // Transactions tab paging.
  final txRows = <Map>[];
  Map? txCursor;
  bool txLoading = false;
  bool txLoaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int get me => sessionOf(context).myId;
  bool get hide => overview?['profile']?['hideAmounts'] == true;

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    final api = apiOf(context);
    try {
      final s = await MoneyStatus.load(api, force: true);
      Map<String, dynamic>? o;
      if (s['enabled'] == true) {
        o = Map<String, dynamic>.from(await api.get('/api/me/money/overview') as Map);
        await MoneyVault.saveOverview(me, o);
      }
      if (!mounted) return;
      setState(() {
        status = s;
        overview = o;
        cachedAt = null;
        error = null;
        loading = false;
      });
      if (tab == 2) _loadTx(reset: true);
    } catch (e) {
      final cached = await MoneyVault.cachedOverview(me);
      if (!mounted) return;
      setState(() {
        error = e;
        loading = false;
        if (overview == null && cached != null) {
          overview = cached.$1;
          cachedAt = cached.$2;
          status ??= {'enabled': true};
        }
      });
    }
  }

  Future<void> _loadTx({bool reset = false}) async {
    if (txLoading) return;
    setState(() => txLoading = true);
    try {
      final q = <String, dynamic>{};
      if (!reset && txCursor != null) {
        q['before'] = txCursor!['before'];
        q['beforeId'] = txCursor!['beforeId'];
      }
      final r = await apiOf(context).get('/api/me/money/transactions', q) as Map;
      if (!mounted) return;
      setState(() {
        if (reset) txRows.clear();
        txRows.addAll((r['transactions'] as List).cast<Map>());
        txCursor = r['nextCursor'] as Map?;
        txLoaded = true;
      });
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => txLoading = false);
    }
  }

  Future<void> _open(String path) async {
    await context.push(path);
    MoneyStatus.invalidate();
    _load(silent: true);
  }

  Future<void> _toggleHide() async {
    try {
      await apiOf(context).patch('/api/me/money/settings', {'hideAmounts': !hide});
      MoneyStatus.invalidate();
      await _load(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = status?['enabled'] == true;
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Text('My Money', style: T.screen),
          const SizedBox(width: 10),
          const Tag('Private to you', icon: Icons.lock_rounded, color: MC.brand),
        ]),
        actions: [
          if (enabled && overview != null) ...[
            IconButton(
              tooltip: hide ? 'Show amounts' : 'Hide amounts',
              icon: Icon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
              onPressed: _toggleHide,
            ),
            PopupMenuButton<String>(
              onSelected: (v) => _open(v),
              itemBuilder: (c) => const [
                PopupMenuItem(value: '/money/loans', child: Text('Loans (borrowed and lent)')),
                PopupMenuItem(value: '/money/report', child: Text('Monthly spending')),
                PopupMenuItem(value: '/money/settings', child: Text('Settings, export and turn off')),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: enabled && overview != null && (overview!['funds']['hasAccounts'] == true) && cachedAt == null
          ? FloatingActionButton.extended(
              backgroundColor: MC.brand,
              onPressed: () => _open('/money/add'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add money record'),
            )
          : null,
      body: _body(enabled),
    );
  }

  Widget _body(bool enabled) {
    if (loading && status == null) return const Skeleton();
    if (status == null) return ListView(children: [ErrorPanel(error: error ?? 'Unknown error', onRetry: _load)]);
    if (!enabled) return _intro();
    final o = overview;
    if (o == null) return ListView(children: [ErrorPanel(error: error ?? 'Unknown error', onRetry: _load)]);
    return Column(children: [
      if (cachedAt != null)
        Material(
          color: C.waitBg,
          child: InkWell(
            onTap: _load,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                const Icon(Icons.cloud_off, size: 16, color: C.waitInk),
                const SizedBox(width: 8),
                Expanded(child: Text('May be out of date · saved ${whenLabel(cachedAt)}. Tap to retry.', style: T.cap.copyWith(color: C.waitInk))),
              ]),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Seg<int>(
          color: MC.brand,
          options: const [(0, 'Overview'), (1, 'Accounts'), (2, 'Transactions')],
          value: tab,
          onChanged: (v) {
            setState(() => tab = v);
            if (v == 2 && !txLoaded) _loadTx(reset: true);
          },
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async {
            await _load(silent: true);
            if (tab == 2) await _loadTx(reset: true);
          },
          child: switch (tab) { 1 => _accounts(o), 2 => _transactions(), _ => _overview(o) },
        ),
      ),
    ]);
  }

  // ---------------------------------------------------------------- intro

  Widget _intro() => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: staggered([
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(gradient: MC.gradient, borderRadius: BorderRadius.circular(26), boxShadow: S.glow(MC.brand)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 34),
            const Gap(12),
            Text('Know what you have, what you owe and what\'s coming back.',
                style: T.t1.copyWith(color: Colors.white, fontSize: 22)),
            const Gap(8),
            Text('Add your cash, bank and wallet balances. Group bills you already split here connect to them, so you never enter a dinner twice.',
                style: T.body.copyWith(color: Colors.white.withValues(alpha: 0.9))),
          ]),
        ),
        const Gap(14),
        _point(Icons.lock_rounded, 'Only you can see it', 'Friends and group admins never see your accounts, balances, loans or notes.'),
        _point(Icons.edit_note_rounded, 'You enter the numbers', 'Jhamgat never asks for a bank login and never moves money. Balances are what you record, with the date you last checked them.'),
        _point(Icons.groups_rounded, 'Group money stays honest', 'When you pay a whole bill, only your own share counts as your spending. A repayment from a friend isn\'t income.'),
        _point(Icons.delete_outline_rounded, 'Turn it off any time', 'Export or delete everything in My Money without touching your groups.'),
        const Gap(8),
        Btn('Turn on My Money', icon: Icons.lock_open_rounded, color: MC.brand, onPressed: _enable),
        const Gap(6),
        Text('Optional. Your groups work exactly the same without it.', textAlign: TextAlign.center, style: T.cap),
      ]));

  Widget _point(IconData i, String t, String b) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(i, color: MC.brand),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                Text(b, style: T.cap),
              ]),
            ),
          ]),
        ]),
      );

  Future<void> _enable() async {
    try {
      await apiOf(context).post('/api/me/money/enable', {});
      MoneyStatus.invalidate();
      if (!mounted) return;
      await context.push('/money/accounts/new?first=1');
      await _load();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  // ---------------------------------------------------------------- overview

  Widget _overview(Map o) {
    final funds = o['funds'] as Map;
    final owe = o['youOwe'] as Map, back = o['youGetBack'] as Map;
    final month = o['month'] as Map;
    final attention = (o['attention'] as List).cast<Map>();
    final recent = (o['recent'] as List).cast<Map>();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: staggered([
      _fundsCard(funds),
      const Gap(12),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _dueCard('You owe', owe, C.owe, Icons.north_east_rounded,
              (owe['pending'] as num) > 0 ? '${money(owe['pending'], hide: hide)} awaiting confirmation' : 'Bills, refunds and loans')),
          const SizedBox(width: 10),
          Expanded(child: _dueCard('You\'ll get back', back, C.owed, Icons.south_west_rounded, 'Expected money; not spendable yet')),
        ]),
      ),
      if (attention.isNotEmpty) ...[
        const Gap(18),
        SectionLabel('Needs attention', color: C.activity, trailing: _count(attention.length)),
        const Gap(6),
        AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
          for (var i = 0; i < attention.length; i++) ...[if (i > 0) const Hr(), _attention(attention[i])],
        ]),
      ],
      const Gap(18),
      const SectionLabel('This month', color: MC.brand),
      const Gap(6),
      AppCard(onTap: () => _open('/money/report'), children: [
        Row(children: [
          const IconBadge(Icons.pie_chart_rounded, color: MC.brand),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Your own spending', style: T.cap),
              Text(money(month['ownSpending'], hide: hide), style: T.amt.copyWith(fontSize: 22)),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0B7C6)),
        ]),
        Text('Your expenses ${money(month['personalSpending'], hide: hide)} + your shares of group bills ${money(month['groupShares'], hide: hide)}. '
            'Paying for friends and repayments aren\'t counted.', style: T.cap),
        if ((month['income'] as num) > 0) AmountRow('Income recorded', month['income'], muted: true, trailingText: hide ? 'NPR ••••' : null),
      ]),
      const Gap(18),
      SectionLabel('Recent', color: MC.brand, trailing: recent.isEmpty ? null : TextButton(onPressed: () {
        setState(() => tab = 2);
        if (!txLoaded) _loadTx(reset: true);
      }, child: const Text('See all'))),
      const Gap(6),
      if (recent.isEmpty)
        AppCard(children: [Text('Nothing recorded yet. Add an expense, income or a transfer between your accounts.', style: T.cap)])
      else
        AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
          for (var i = 0; i < recent.length; i++) ...[if (i > 0) const Hr(), _txRow(recent[i])],
        ]),
      const Gap(12),
      AppCard(onTap: () => _open('/money/loans'), children: [
        Row(children: [
          const IconBadge(Icons.handshake_rounded, color: Color(0xFFD97706)),
          const SizedBox(width: 12),
          Expanded(child: Text('Loans with people outside your groups', style: T.body.copyWith(fontWeight: FontWeight.w700))),
          const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0B7C6)),
        ]),
      ]),
    ]));
  }

  Widget _count(int n) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: C.activity, borderRadius: BorderRadius.circular(20)),
        child: Text('$n', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      );

  Widget _fundsCard(Map funds) {
    final has = funds['hasAccounts'] == true;
    final total = funds['total'] as num?;
    final spendable = funds['spendable'] as num?;
    final n = funds['accountCount'] as num;
    final checked = funds['oldestCheckAt'];
    return GestureDetector(
      onTap: has ? () => setState(() => tab = 1) : () => _open('/money/accounts/new'),
      child: Container(
        decoration: BoxDecoration(gradient: MC.gradient, borderRadius: BorderRadius.circular(26), boxShadow: S.glow(MC.brand)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Positioned(right: -40, top: -50, child: _circle(150, Colors.white.withValues(alpha: 0.10))),
          Positioned(left: -30, bottom: -60, child: _circle(130, Colors.white.withValues(alpha: 0.06))),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('RECORDED MONEY IN ACCOUNTS', style: T.lab.copyWith(color: Colors.white.withValues(alpha: 0.8))),
              const Gap(6),
              if (!has) ...[
                Text('Add an account', style: T.big.copyWith(color: Colors.white)),
                const Gap(4),
                Text('Start with the cash in your wallet or your main bank. Your group dues below already work.',
                    style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.85))),
              ] else ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: hide
                      ? Text('NPR ••••', style: T.big.copyWith(color: Colors.white, fontSize: 34))
                      : MoneyText(total ?? 0, style: T.big.copyWith(color: Colors.white, fontSize: 34)),
                ),
                const Gap(4),
                Text('$n account${n == 1 ? '' : 's'} · ${checked == null ? 'Not checked yet' : 'Last checked ${agoLabel(checked)}'} · View accounts',
                    style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.88))),
                if (spendable != null && spendable != total)
                  Text('Spendable ${money(spendable, hide: hide)} · savings you set aside aren\'t counted',
                      style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
                if ((total ?? 0) < 0) ...[
                  const Gap(6),
                  const Tag('Below zero: check your records', icon: Icons.warning_amber_rounded, color: Colors.white),
                ],
              ],
              const Gap(8),
              Text('Based on your records, not a live bank balance.', style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.7), fontSize: 11.5)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _circle(double d, Color c) => Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

  Widget _dueCard(String label, Map totals, Color color, IconData icon, String sub) => AppCard(
        onTap: () => _open('/money/owe?side=${label.startsWith('You owe') ? 'owe' : 'back'}'),
        padding: const EdgeInsets.all(14),
        gap: 6,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, size: 13, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label.toUpperCase(), style: T.lab.copyWith(fontSize: 11))),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(money(totals['total'], hide: hide), style: T.amt.copyWith(fontSize: 21, color: Color.lerp(color, Colors.black, 0.2))),
          ),
          Text(sub, style: T.cap.copyWith(fontSize: 12)),
        ],
      );

  Widget _attention(Map a) {
    final type = a['type'];
    final (icon, color) = switch (type) {
      'LINK' => (Icons.account_balance_wallet_outlined, MC.brand),
      'REVIEW' => (Icons.rule_rounded, C.err),
      'NEGATIVE_BALANCE' => (Icons.warning_amber_rounded, C.err),
      _ => (Icons.fact_check_outlined, C.activity),
    };
    return RowTile(
      leading: IconBadge(icon, color: color, size: 40),
      title: a['title'],
      subtitle: a['body'],
      onTap: () {
        if (type == 'LINK' || type == 'REVIEW') {
          final s = a['source'];
          _open('/money/place?type=${s['sourceType']}&id=${s['sourceId']}&role=${s['role']}&task=${a['id']}');
        } else if (type == 'CHECK_ACCOUNT') {
          _open('/money/check/${a['accountId']}');
        } else {
          _open('/money/accounts/${a['accountId']}');
        }
      },
    );
  }

  Widget _txRow(Map t) {
    final (icon, color) = kindLook(t);
    final effect = (t['effect'] as num?) ?? 0;
    final reversed = t['reversed'] == true;
    final title = (t['payee'] as String?)?.isNotEmpty == true ? t['payee'] : t['kind'] == 'EXPENSE' || t['kind'] == 'INCOME' ? categoryOf(t['categoryId']).$1 : t['label'];
    final sub = [
      t['label'],
      if (t['kind'] == 'TRANSFER') '${t['accountName']} → ${t['toAccountName']}' else t['accountName'],
      whenLabel(t['occurredAt']),
    ].whereType<String>().where((x) => x != title).join(' · ');
    return RowTile(
      leading: IconBadge(icon, color: reversed ? C.text2 : color, size: 40),
      title: title.toString(),
      subtitle: sub,
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Text(t['direction'] == 'MOVE' ? money(t['amount'], hide: hide) : signed(effect, hide: hide),
            style: T.amt.copyWith(
                fontSize: 15,
                color: reversed ? C.text2 : effect > 0 && t['kind'] != 'OPENING' ? C.owedInk : C.text,
                decoration: reversed ? TextDecoration.lineThrough : null)),
        if (reversed) Text('Reversed', style: T.cap.copyWith(fontSize: 11)),
      ]),
      onTap: () => _open('/money/tx/${t['id']}'),
    );
  }

  // ---------------------------------------------------------------- accounts

  Widget _accounts(Map o) {
    final accounts = ((o['funds'] as Map)['accounts'] as List).cast<Map>();
    final active = accounts.where((a) => a['archived'] != true).toList();
    final archived = accounts.where((a) => a['archived'] == true).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
      for (final a in active) Padding(padding: const EdgeInsets.only(bottom: 10), child: _accountCard(a)),
      Btn('Add an account', icon: Icons.add_rounded, kind: BtnKind.secondary, onPressed: () => _open('/money/accounts/new')),
      if (archived.isNotEmpty) ...[
        const Gap(18),
        const SectionLabel('Archived', color: C.text2),
        const Gap(6),
        for (final a in archived) Padding(padding: const EdgeInsets.only(bottom: 10), child: _accountCard(a)),
      ],
    ]);
  }

  Widget _accountCard(Map a) {
    final bal = a['balance'] as num;
    return AppCard(onTap: () => _open('/money/accounts/${a['id']}'), children: [
      Row(children: [
        AccountIcon(a, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a['name'], style: T.body.copyWith(fontWeight: FontWeight.w800)),
            Text(a['lastCheckedAt'] == null ? 'Not checked yet' : 'Checked ${agoLabel(a['lastCheckedAt'])}', style: T.cap),
          ]),
        ),
        Text(money(bal, hide: hide), style: T.amt.copyWith(fontSize: 17, color: bal < 0 ? C.errInk : C.text)),
      ]),
      if (a['needsCheck'] == true || a['spendable'] != true || bal < 0)
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (bal < 0) const Tag('Below zero', tone: Tone.err, icon: Icons.warning_amber_rounded),
          if (a['lastCheckStale'] == true) const Tag('Older record changed', tone: Tone.wait),
          if (a['needsCheck'] == true && a['archived'] != true) const Tag('Check balance', tone: Tone.wait, icon: Icons.fact_check_outlined),
          if (a['spendable'] != true && a['archived'] != true) const Tag('Not in spendable', icon: Icons.savings_outlined),
        ]),
    ]);
  }

  // ---------------------------------------------------------------- transactions

  Widget _transactions() {
    if (!txLoaded) return const Skeleton(count: 5);
    if (txRows.isEmpty) {
      return ListView(padding: const EdgeInsets.all(16), children: [
        const EmptyState(icon: Icons.receipt_long_rounded, color: MC.brand, title: 'No records yet', body: 'Your expenses, income and transfers show up here.'),
      ]);
    }
    final groups = <String, List<Map>>{};
    for (final t in txRows) {
      final d = DateTime.tryParse(t['occurredAt'].toString())?.toLocal();
      final key = d == null ? '' : whenLabel(DateTime(d.year, d.month, d.day, 12)).split(',').first;
      groups.putIfAbsent(key, () => []).add(t);
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels > n.metrics.maxScrollExtent - 300 && txCursor != null && !txLoading) _loadTx();
        return false;
      },
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
        for (final e in groups.entries) ...[
          Padding(padding: const EdgeInsets.fromLTRB(4, 10, 4, 6), child: Text(e.key, style: T.lab)),
          AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
            for (var i = 0; i < e.value.length; i++) ...[if (i > 0) const Hr(), _txRow(e.value[i])],
          ]),
        ],
        if (txLoading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      ]),
    );
  }
}

/// Dashboard entry point: recorded funds and anything waiting, or a gentle invitation.
class MyMoneyCard extends StatefulWidget {
  const MyMoneyCard({super.key});

  @override
  State<MyMoneyCard> createState() => MyMoneyCardState();
}

class MyMoneyCardState extends State<MyMoneyCard> {
  Map<String, dynamic>? s;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final r = await MoneyStatus.load(apiOf(context), force: true);
      if (mounted) setState(() => s = r);
    } on ApiError {
      // Optional feature: the Dashboard stays as it was.
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = s;
    if (st == null) return const SizedBox.shrink();
    final enabled = st['enabled'] == true;
    final hide = MoneyStatus.hide(st);
    final tasks = (st['openTasks'] as num?)?.toInt() ?? 0;
    final total = st['total'] as num?;
    return AppCard(
      onTap: () async {
        await context.push('/money');
        reload();
      },
      color: const Color(0xFFF0F3FF),
      children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(gradient: MC.gradient, borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('My Money', style: T.body.copyWith(fontWeight: FontWeight.w800, color: MC.brandDeep)),
                const SizedBox(width: 6),
                const Icon(Icons.lock_rounded, size: 13, color: MC.brand),
              ]),
              Text(
                !enabled
                    ? 'Track your own cash, bank and wallets privately'
                    : total == null
                        ? 'Add your first account'
                        : '${money(total, hide: hide)} recorded${tasks > 0 ? ' · $tasks to sort out' : ''}',
                style: T.cap,
              ),
            ]),
          ),
          if (enabled && tasks > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(color: C.activity, borderRadius: BorderRadius.circular(20)),
              child: Text('$tasks', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0B7C6)),
        ]),
      ],
    );
  }
}

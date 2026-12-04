import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money_vault.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/bs.dart';
import 'diary.dart';
import 'money_common.dart';

/// My Money: a private view of your own accounts next to your group dues. Overview, Accounts and
/// Transactions. Every total says what it's based on; nothing here is ever visible to friends.
class MyMoneyScreen extends StatefulWidget {
  const MyMoneyScreen({super.key, this.initialTab = 0, this.embedded = false, this.onReady});
  final int initialTab;

  /// Tells the Money tab when My Money is set up, so it can show search and the menu.
  final ValueChanged<bool>? onReady;

  /// Inside the Money tab (Personal): the Money tab's own bar carries search and the menu.
  final bool embedded;

  @override
  State<MyMoneyScreen> createState() => MyMoneyScreenState();
}

class MyMoneyScreenState extends State<MyMoneyScreen> {
  /// Opens one of My Money's pages from the Money tab's bar, then refreshes.
  Future<void> open(String path) => _open(path);

  bool get ready => status?['enabled'] == true && overview != null;
  bool? _toldReady;

  late int tab = widget.initialTab;
  Map<String, dynamic>? status;
  Map<String, dynamic>? overview;
  DateTime? cachedAt; // set when showing the saved copy because the network failed
  Object? error;
  bool loading = true;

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
        // "This month" is the current Nepali month.
        o = Map<String, dynamic>.from(await api.get('/api/me/money/overview', BsMonth.current().range) as Map);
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

  final recordsKey = GlobalKey<RecordsViewState>();
  final statsKey = GlobalKey<StatsViewState>();

  Future<void> _open(String path) async {
    await context.push(path);
    MoneyStatus.invalidate();
    _load(silent: true);
    recordsKey.currentState?.reload();
    statsKey.currentState?.reload();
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
    if (widget.onReady != null && _toldReady != ready) {
      _toldReady = ready;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onReady?.call(ready));
    }
    return Scaffold(
      backgroundColor: widget.embedded ? Colors.transparent : null,
      appBar: widget.embedded ? null : AppBar(
        title: Text('My Money', style: T.screen),
        actions: [
          if (enabled && overview != null) ...[
            IconButton(tooltip: 'Search', icon: const Icon(Icons.search_rounded), onPressed: () => _open('/money/search')),
            PopupMenuButton<String>(
              onSelected: (v) => _open(v),
              itemBuilder: (c) => const [
                PopupMenuItem(value: '/money/loans', child: Text('Loans (borrowed and lent)')),
                PopupMenuItem(value: '/money/settings', child: Text('Settings, export and turn off')),
              ],
            ),
          ],
        ],
      ),
      floatingActionButton: enabled && overview != null && cachedAt == null
          ? FloatingActionButton.extended(
              backgroundColor: MC.brand,
              onPressed: () => _open('/money/add'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add money'),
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
          options: const [(0, 'Overview'), (1, 'Records'), (2, 'Stats'), (3, 'Accounts')],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
      ),
      Expanded(
        child: switch (tab) {
          1 => RecordsView(key: recordsKey, hide: hide, open: _open),
          2 => StatsView(key: statsKey, hide: hide, open: _open),
          3 => RefreshIndicator(onRefresh: () => _load(silent: true), child: _accounts(o)),
          _ => RefreshIndicator(onRefresh: () => _load(silent: true), child: _overview(o)),
        },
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
        Btn('Start with my cash in hand', icon: Icons.payments_rounded, color: MC.brand, onPressed: _enable),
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
      if (o['budget'] != null) ...[_budgetCard(o['budget'] as Map), const Gap(10)],
      AppCard(onTap: () => setState(() => tab = 2), children: [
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
      SectionLabel('Recent', color: MC.brand, trailing: recent.isEmpty ? null : TextButton(onPressed: () => setState(() => tab = 1), child: const Text('See all'))),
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

  Widget _budgetCard(Map b) {
    final t = b['total'] as Map;
    final f = ((t['spent'] as num) / (t['budget'] as num)).clamp(0.0, 1.0).toDouble();
    final today = (b['monthProgress'] as num).toDouble();
    final over = t['over'] == true;
    return AppCard(onTap: () => setState(() => tab = 2), children: [
      Row(children: [
        const IconBadge(Icons.savings_rounded, color: MC.brand, size: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Text(over ? '${money(-(t['remaining'] as num), hide: hide)} over this month\'s budget' : '${money(t['remaining'], hide: hide)} left in this month\'s budget',
              style: T.body.copyWith(fontWeight: FontWeight.w800, color: over ? C.errInk : C.text)),
        ),
      ]),
      LayoutBuilder(builder: (context, box) => Stack(children: [
            Container(height: 10, decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(10))),
            Container(height: 10, width: box.maxWidth * f, decoration: BoxDecoration(color: over ? C.err : f > today + 0.1 ? C.wait : C.owed, borderRadius: BorderRadius.circular(10))),
            if (today > 0 && today < 1) Positioned(left: box.maxWidth * today, child: Container(width: 2, height: 10, color: C.text3)),
          ])),
      Text('Spent ${money(t['spent'], hide: hide)} of ${money(t['budget'], hide: hide)} · the line marks today', style: T.cap.copyWith(fontSize: 12)),
    ]);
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
      onTap: has ? () => setState(() => tab = 3) : () => _open('/money/accounts/new?first=1'),
      child: Container(
        decoration: BoxDecoration(gradient: MC.gradient, borderRadius: BorderRadius.circular(26), boxShadow: S.glow(MC.brand)),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Positioned(right: -40, top: -50, child: _circle(150, Colors.white.withValues(alpha: 0.10))),
          Positioned(left: -30, bottom: -60, child: _circle(130, Colors.white.withValues(alpha: 0.06))),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('MONEY IN YOUR ACCOUNTS', style: T.lab.copyWith(color: Colors.white.withValues(alpha: 0.8)))),
                if (has)
                  Semantics(
                    button: true,
                    label: hide ? 'Show amounts' : 'Hide amounts',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _toggleHide,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: Colors.white.withValues(alpha: 0.9)),
                      ),
                    ),
                  ),
              ]),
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
              Row(children: [
                Icon(Icons.lock_outline_rounded, size: 13, color: Colors.white.withValues(alpha: 0.7)),
                const SizedBox(width: 5),
                Expanded(
                  child: Text('Only you can see this · based on your records', style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.75), fontSize: 11.5)),
                ),
              ]),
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
    final assets = accounts.fold<num>(0, (s, a) => s + (a['balance'] as num));
    final owe = (o['youOwe'] as Map)['total'] as num, back = (o['youGetBack'] as Map)['total'] as num;
    Widget col(String l, num v, Color c, VoidCallback tap) => Expanded(
          child: InkWell(
            onTap: tap,
            child: Column(children: [
              Text(l, style: T.cap.copyWith(fontSize: 12)),
              FittedBox(child: Text(money(v, hide: hide), style: T.amt.copyWith(fontSize: 15, color: c))),
            ]),
          ),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
      AppCard(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12), children: [
        Row(children: [
          col('Assets', assets, const Color(0xFF2F6BFF), () {}),
          col('You owe', owe, C.oweInk, () => _open('/money/owe?side=owe')),
          col('Coming back', back, C.owedInk, () => _open('/money/owe?side=back')),
        ]),
      ]),
      const Gap(12),
      for (final (type, label, _) in accountTypes)
        if (active.any((a) => a['type'] == type)) ...[
          SectionLabel(label == 'Bank' ? 'Bank accounts' : label == 'Wallet' ? 'Wallets' : 'Cash', color: MC.brand,
              trailing: Text(money(active.where((a) => a['type'] == type).fold<num>(0, (s, a) => s + (a['balance'] as num)), hide: hide), style: T.amt.copyWith(fontSize: 14))),
          const Gap(6),
          for (final a in active.where((a) => a['type'] == type)) Padding(padding: const EdgeInsets.only(bottom: 10), child: _accountCard(a)),
        ],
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

}

/// Dashboard entry point: recorded funds and anything waiting, or a gentle invitation.
class MyMoneyCard extends StatefulWidget {
  const MyMoneyCard({super.key});

  @override
  State<MyMoneyCard> createState() => MyMoneyCardState();
}

/// The Dashboard's main card: your own money across cash, bank and wallets (private to you).
class MyMoneyCardState extends State<MyMoneyCard> {
  Map<String, dynamic>? s;
  bool failed = false;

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
      if (mounted) setState(() => failed = true); // Optional feature: the Dashboard still works.
    }
  }

  Future<void> _open([String? path]) async {
    if (path == null) {
      // My Money is the Personal side of the Money tab.
      context.go('/money?view=personal');
      return;
    }
    await context.push(path);
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final st = s;
    if (st == null) {
      return failed
          ? const SizedBox.shrink()
          : Container(height: 190, decoration: BoxDecoration(gradient: MC.gradient, borderRadius: BorderRadius.circular(26)));
    }
    final enabled = st['enabled'] == true;
    final hide = MoneyStatus.hide(st);
    final tasks = (st['openTasks'] as num?)?.toInt() ?? 0;
    final total = st['total'] as num?;
    final accounts = (st['accounts'] as List? ?? const []);
    final white70 = Colors.white.withValues(alpha: 0.78);
    return Semantics(
      button: true,
      label: 'My Money',
      child: Pressable(
        scale: 0.985,
        child: GestureDetector(
          onTap: _open,
          child: Container(
            decoration: BoxDecoration(gradient: MC.gradient, borderRadius: BorderRadius.circular(26), boxShadow: S.glow(MC.brand)),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned(right: -50, top: -60, child: _dot(170, Colors.white.withValues(alpha: 0.08))),
              Positioned(left: -40, bottom: -70, child: _dot(150, const Color(0xFF91A7FF).withValues(alpha: 0.18))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)),
                      child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Text('My Money', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.lock_rounded, size: 11, color: Colors.white),
                        const SizedBox(width: 4),
                        Text('Only you', style: T.cap.copyWith(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                    const Spacer(),
                    if (enabled && tasks > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: C.activity, borderRadius: BorderRadius.circular(20)),
                        child: Text('$tasks to sort', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  if (!enabled) ...[
                    Text('Know where your money is', style: T.t1.copyWith(color: Colors.white, fontSize: 24)),
                    const SizedBox(height: 6),
                    Text('Track your cash, bank and wallets privately, next to your group bills.', style: T.body.copyWith(color: white70)),
                    const SizedBox(height: 14),
                    _pill('Set up My Money', Icons.arrow_forward_rounded, _open),
                  ] else if (total == null) ...[
                    Text('Add your first account', style: T.t1.copyWith(color: Colors.white, fontSize: 24)),
                    const SizedBox(height: 6),
                    Text('Start with the cash in your pocket.', style: T.body.copyWith(color: white70)),
                    const SizedBox(height: 14),
                    _pill('Add an account', Icons.add_rounded, _open),
                  ] else ...[
                    Text('Money in your accounts', style: T.cap.copyWith(color: white70, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(money(total, hide: hide), style: T.amt.copyWith(fontSize: 34, color: Colors.white, letterSpacing: -0.6)),
                    ),
                    if (accounts.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 52,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: accounts.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (c, i) {
                            final a = accounts[i];
                            final icon = accountTypes.firstWhere((t) => t.$1 == a['type'], orElse: () => accountTypes.first).$3;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(icon, size: 18, color: Colors.white),
                                const SizedBox(width: 8),
                                Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${a['name']}', style: T.cap.copyWith(color: white70, fontSize: 11.5)),
                                  Text(money(a['balance'] as num, hide: hide),
                                      style: T.amt.copyWith(color: Colors.white, fontSize: 13.5)),
                                ]),
                              ]),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      _pill('Add money', Icons.add_rounded, () => _open('/money/add')),
                      const SizedBox(width: 8),
                      _pill('Open', Icons.arrow_forward_rounded, _open, ghost: true),
                    ]),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _dot(double d, Color c) => Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

  Widget _pill(String label, IconData icon, VoidCallback onTap, {bool ghost = false}) => Material(
        color: ghost ? Colors.white.withValues(alpha: 0.14) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 17, color: ghost ? Colors.white : MC.brandDeep),
              const SizedBox(width: 6),
              Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: ghost ? Colors.white : MC.brandDeep, fontSize: 13.5)),
            ]),
          ),
        ),
      );
}

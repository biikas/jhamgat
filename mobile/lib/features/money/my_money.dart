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
      floatingActionButton: enabled && overview != null && cachedAt == null && !(widget.embedded && tab == 0)
          ? FloatingActionButton.extended(
              backgroundColor: MC.brand,
              onPressed: () => _open('/money/add'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add money'),
            )
          : null,
      body: PopScope(
        canPop: !(widget.embedded && tab != 0),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => tab = 0);
        },
        child: _body(enabled),
      ),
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
      if (widget.embedded && tab != 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
          child: Row(children: [
            IconButton(tooltip: 'Back to overview', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => setState(() => tab = 0)),
            Expanded(
              child: Seg<int>(
                color: _teal,
                options: const [(1, 'Records'), (2, 'Stats'), (3, 'Accounts')],
                value: tab,
                onChanged: (v) => setState(() => tab = v),
              ),
            ),
          ]),
        )
      else if (!widget.embedded)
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

  // ---------------------------------------------------------------- overview (as the Personal mock)

  static const _teal = Color(0xFF0A8F78);
  static const _spendInk = Color(0xFFB93815);

  Widget _box({required Widget child, VoidCallback? onTap, EdgeInsets padding = const EdgeInsets.all(14)}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(color: Color(0x0D101828), blurRadius: 3, offset: Offset(0, 1)),
            BoxShadow(color: Color(0x0A101828), blurRadius: 18, offset: Offset(0, 6)),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      );

  Widget _lbl(String text, {String? action, VoidCallback? onAction, Widget? trailing}) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
          child: Row(children: [
            Expanded(child: Text(text, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.text2))),
            ?trailing,
            if (action != null)
              GestureDetector(
                onTap: onAction,
                child: Text(action, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: _teal)),
              ),
          ]),
        ),
      );

  Widget _overview(Map o) {
    final funds = o['funds'] as Map;
    final attention = (o['attention'] as List).cast<Map>();
    final recent = (o['recent'] as List).cast<Map>();
    final accounts = ((funds['accounts'] as List?) ?? const []).cast<Map>().where((a) => a['archived'] != true).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 32), children: staggered([
      _balanceCard(funds),
      const Gap(12),
      if (accounts.isNotEmpty)
        _box(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Column(children: [
            for (final a in accounts.take(5)) _accountRow(a),
            InkWell(
              onTap: () => setState(() => tab = 3),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Row(children: [
                  Text(accounts.length > 5 ? 'All ${accounts.length} accounts' : 'Accounts', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: _teal)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _open('/money/accounts/new'),
                    child: Text('+ Add an account', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: _teal)),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      _monthCard(o),
      if (attention.isNotEmpty) ...[
        _lbl('Needs attention', trailing: _count(attention.length)),
        _box(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            for (var i = 0; i < attention.length; i++) ...[if (i > 0) const Hr(), _attention(attention[i])],
          ]),
        ),
      ],
      _lbl('Recent', action: recent.isEmpty ? null : 'See all', onAction: () => setState(() => tab = 1)),
      _box(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: recent.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Nothing recorded yet. Add what you spend, what comes in, or a move between your accounts.', style: T.cap),
              )
            : Column(children: [for (final t in recent.take(5)) _recentRow(t)]),
      ),
      Row(children: [
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _teal,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: T.body.copyWith(fontWeight: FontWeight.w800),
            ),
            onPressed: cachedAt == null ? () => _open('/money/add') : null,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add record'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: _teal,
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFE6E9F2)),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: T.body.copyWith(fontWeight: FontWeight.w800),
            ),
            onPressed: cachedAt == null ? () => _open('/money/add?scan=1') : null,
            icon: const Icon(Icons.document_scanner_outlined),
            label: const Text('Scan a bill'),
          ),
        ),
      ]),
      const Gap(16),
      _lbl('More'),
      Row(children: [
        for (final (i, l, go) in [
          (Icons.receipt_long_rounded, 'Records', () => setState(() => tab = 1)),
          (Icons.pie_chart_rounded, 'Stats', () => setState(() => tab = 2)),
          (Icons.account_balance_rounded, 'Accounts', () => setState(() => tab = 3)),
          (Icons.handshake_rounded, 'Loans', () => _open('/money/loans')),
        ])
          Expanded(
            child: Pressable(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: go,
                child: Column(children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(color: C.tint(_teal, 0.11), borderRadius: BorderRadius.circular(16)),
                    child: Icon(i, color: _teal, size: 24),
                  ),
                  const SizedBox(height: 5),
                  Text(l, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: C.text)),
                ]),
              ),
            ),
          ),
      ]),
    ]));
  }

  Widget _balanceCard(Map funds) {
    final has = funds['hasAccounts'] == true;
    final total = (funds['total'] as num?) ?? 0;
    final spendable = funds['spendable'] as num?;
    final white = Colors.white.withValues(alpha: 0.9);
    return GestureDetector(
      onTap: has ? () => setState(() => tab = 3) : () => _open('/money/accounts/new?first=1'),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF066B5C), Color(0xFF0A9A7E), Color(0xFF19C59A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          boxShadow: S.glow(_teal),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(children: [
          Positioned(right: -40, top: -50, child: _circle(150, Colors.white.withValues(alpha: 0.08))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Recorded balance · entered by you', style: T.cap.copyWith(color: white, fontWeight: FontWeight.w700, fontSize: 13))),
                if (has)
                  Semantics(
                    button: true,
                    label: hide ? 'Show amounts' : 'Hide amounts',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _toggleHide,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: white),
                      ),
                    ),
                  ),
              ]),
              if (!has) ...[
                Text('Add your first account', style: T.screen.copyWith(color: Colors.white, fontSize: 26)),
                const Gap(2),
                Text('Start with the cash in your wallet or your main bank.', style: T.cap.copyWith(color: white)),
              ] else ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: hide
                      ? Text('NPR ••••', style: T.screen.copyWith(color: Colors.white, fontSize: 34))
                      : MoneyText(total, style: T.screen.copyWith(color: Colors.white, fontSize: 34, letterSpacing: -1)),
                ),
                if (spendable != null && spendable != total)
                  Text('Spendable ${money(spendable, hide: hide)} · savings you set aside aren\'t counted', style: T.cap.copyWith(color: white, fontSize: 12)),
                if (total < 0) ...[
                  const Gap(6),
                  const Tag('Below zero: check your records', icon: Icons.warning_amber_rounded, color: Colors.white),
                ],
              ],
              const Gap(4),
              Row(children: [
                Icon(Icons.lock_rounded, size: 15, color: white),
                const SizedBox(width: 5),
                Text('Only you can see this', style: T.cap.copyWith(color: white, fontSize: 13)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _accountRow(Map a) {
    final bal = a['balance'] as num;
    final checked = a['lastCheckedAt'];
    final needs = a['needsCheck'] == true;
    return InkWell(
      onTap: () => _open('/money/accounts/${a['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          AccountIcon(a, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${a['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5)),
              Text(checked == null ? 'never checked' : 'checked ${agoLabel(checked)}',
                  style: T.cap.copyWith(fontSize: 12.5, color: needs ? C.waitInk : C.text2, fontWeight: needs ? FontWeight.w700 : null)),
            ]),
          ),
          Text(money(bal, hide: hide), style: T.amt.copyWith(fontSize: 15, fontWeight: FontWeight.w800, color: bal < 0 ? C.errInk : C.text)),
        ]),
      ),
    );
  }

  Widget _monthCard(Map o) {
    final month = o['month'] as Map;
    final spent = (month['ownSpending'] as num?) ?? 0;
    final b = o['budget'] as Map?;
    final t = b?['total'] as Map?;
    final budget = t?['budget'] as num?;
    final over = t?['over'] == true;
    final f = budget == null || budget == 0 ? 0.0 : (spent / budget).clamp(0.0, 1.0).toDouble();
    return _box(
      onTap: () => setState(() => tab = 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text('${BsMonth.current().name} spending', style: T.body.copyWith(fontWeight: FontWeight.w800))),
          Text(money(spent, hide: hide), style: T.amt.copyWith(fontSize: 15, fontWeight: FontWeight.w800, color: over ? C.errInk : C.text)),
          if (budget != null) Text(' of ${hide ? '••••' : money(budget).replaceFirst('NPR ', '')}', style: T.cap.copyWith(fontSize: 12.5)),
        ]),
        if (budget != null) ...[
          const Gap(8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: f),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                backgroundColor: C.neutralBg,
                color: over ? C.err : _teal,
              ),
            ),
          ),
        ],
        const Gap(8),
        Text(
          budget == null
              ? 'Includes your shares of group bills, not what you paid for friends. Set a monthly budget in Stats.'
              : 'Includes your shares of group bills, not what you paid for friends.',
          style: T.cap.copyWith(fontSize: 12.5),
        ),
      ]),
    );
  }

  Widget _recentRow(Map t) {
    final (icon, _) = kindLook(t);
    final effect = (t['effect'] as num?) ?? 0;
    final reversed = t['reversed'] == true;
    final cat = t['kind'] == 'EXPENSE' || t['kind'] == 'INCOME' ? categoryOf(t['categoryId']).$1 : t['label'];
    final title = (t['payee'] as String?)?.isNotEmpty == true ? t['payee'] : cat;
    final sub = [if (cat != title) cat, if (t['kind'] == 'TRANSFER') '${t['accountName']} → ${t['toAccountName']}' else t['accountName']]
        .whereType<Object>()
        .map((x) => '$x')
        .where((x) => x.isNotEmpty)
        .join(' · ');
    final moving = t['direction'] == 'MOVE';
    return InkWell(
      onTap: () => _open('/money/tx/${t['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 18, color: C.text2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$title', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5)),
            ]),
          ),
          Text(
            moving ? money(t['amount'], hide: hide) : signed(effect, hide: hide).replaceFirst('-', '− '),
            style: T.amt.copyWith(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: reversed ? C.text2 : moving || effect == 0 ? C.text : effect < 0 ? _spendInk : C.owedInk,
              decoration: reversed ? TextDecoration.lineThrough : null,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _count(int n) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(color: C.activity, borderRadius: BorderRadius.circular(20)),
        child: Text('$n', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      );

  Widget _circle(double d, Color c) => Container(width: d, height: d, decoration: BoxDecoration(shape: BoxShape.circle, color: c));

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

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money_vault.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/bs.dart';
import 'diary.dart';
import 'money_common.dart';
import 'quick_add.dart';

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
  List<Map> cats = const [];
  Map<String, num> days = const {};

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
        // Extras for the spending view; the page works without them.
        try {
          final today = DateUtils.dateOnly(DateTime.now());
          final r = await Future.wait([
            api.get('/api/me/money/stats', {...BsMonth.current().range, 'type': 'EXPENSE'}),
            api.get('/api/me/money/daily-totals', {'from': ymd(today.subtract(const Duration(days: 13))), 'to': ymd(today.add(const Duration(days: 1)))}),
          ]);
          cats = ((r[0] as Map)['categories'] as List).cast<Map>();
          days = {for (final d in ((r[1] as Map)['days'] as List).cast<Map>()) '${d['date']}': (d['expense'] as num)};
        } catch (_) {}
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
              onPressed: () => _quick(),
              icon: const Icon(Icons.bolt_rounded),
              label: const Text('Quick add'),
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
                Icon(Icons.cloud_off, size: 16, color: C.waitInk),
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

  /// Before My Money is on: what it is in one look (a sample of the real screen), and one button to start.
  Widget _intro() => ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 32), children: [
        Text('Know where your\nmoney goes.', style: T.screen.copyWith(fontSize: 30, height: 1.12, letterSpacing: -0.8)),
        const Gap(8),
        Text('Note what you spend in 5 seconds. Your shares of group bills are added for you.',
            style: T.body.copyWith(color: C.text2, height: 1.4)),
        const Gap(20),
        // A sample of what it looks like after a few days.
        IgnorePointer(
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.lt(0xFFE7E3DA))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(BsMonth.current().label.toUpperCase(), style: T.lab.copyWith(fontSize: 11.5, letterSpacing: 1.4, color: C.text2)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: C.lt(0xFFF3F1EC), borderRadius: BorderRadius.circular(6)),
                  child: Text('Example', style: T.cap.copyWith(fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ]),
              const Gap(6),
              Text('NPR 18,450', style: T.screen.copyWith(fontSize: 32, letterSpacing: -1)),
              Text('spent this month', style: T.cap.copyWith(fontSize: 13, color: C.text2)),
              const Gap(12),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  height: 10,
                  child: Row(children: [
                    for (final (f, id) in [(46, 'FOOD'), (22, 'TRANSPORT'), (18, 'SHOPPING'), (14, 'BILLS')])
                      Expanded(flex: f, child: Container(color: categoryOf(id).$3)),
                  ]),
                ),
              ),
              const Gap(10),
              Wrap(spacing: 14, runSpacing: 6, children: [
                for (final (id, amt) in [('FOOD', '8,490'), ('TRANSPORT', '4,060'), ('SHOPPING', '3,320')])
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: categoryOf(id).$3, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text('${categoryOf(id).$1} ', style: T.cap.copyWith(fontSize: 12.5, color: C.text)),
                    Text(amt, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.text)),
                  ]),
              ]),
            ]),
          ),
        ),
        const Gap(20),
        for (final (i, t) in [
          (Icons.lock_outline_rounded, 'Only you see it. Not friends, not group admins.'),
          (Icons.link_off_rounded, 'No bank login. Jhamgat never moves money.'),
          (Icons.toggle_off_outlined, 'Turn it off or delete it any time. Groups aren\'t affected.'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              Icon(i, size: 20, color: C.text2),
              const SizedBox(width: 12),
              Expanded(child: Text(t, style: T.body.copyWith(fontSize: 14, color: C.text))),
            ]),
          ),
        const Gap(14),
        Btn('Record my first spend', icon: Icons.remove_circle_outline_rounded, color: _spendInk, onPressed: _quick),
        const Gap(4),
        TextButton(
          onPressed: _enable,
          child: Text('Start with my cash and bank balances instead', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: _teal, fontSize: 13.5)),
        ),
      ]);

  Future<void> _quick({bool income = false}) async {
    if (await showQuickAdd(context, income: income)) await _load();
  }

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

  Widget _overview(Map o) {
    final funds = o['funds'] as Map;
    final attention = (o['attention'] as List).cast<Map>();
    // Opening entries of 0 are bookkeeping, not something you did.
    final recent = (o['recent'] as List).cast<Map>().where((t) => !(t['kind'] == 'OPENING' && (t['amount'] as num) == 0)).toList();
    final accounts = ((funds['accounts'] as List?) ?? const []).cast<Map>().where((a) => a['archived'] != true).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 32), children: [
      _spendHero(o),
      const Gap(14),
      _actions(),
      const Gap(22),
      _days(),
      if (attention.isNotEmpty) ...[
        const Gap(8),
        for (final a in attention.take(2)) _nudge(a),
      ],
      const Gap(14),
      _head('Recent', action: recent.isEmpty ? null : 'All records', onAction: () => setState(() => tab = 1)),
      if (recent.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text('Nothing yet. Next time you pay for something, tap Spent: it takes 5 seconds.', style: T.cap.copyWith(fontSize: 13.5)),
        )
      else
        ..._recentByDay(recent),
      const Gap(18),
      _head('Where your money is', action: '+ Add', onAction: () => _open('/money/accounts/new')),
      if (accounts.isEmpty)
        _plainRow(Icons.account_balance_wallet_outlined, 'Add your cash, bank or wallet', 'Optional: only if you want balances too', () => _open('/money/accounts/new?first=1'))
      else
        for (final a in accounts.take(6)) _accountRow(a),
      if (accounts.length > 6) _plainRow(Icons.more_horiz_rounded, 'All ${accounts.length} accounts', null, () => setState(() => tab = 3)),
      const Gap(18),
      _head('More'),
      _plainRow(Icons.pie_chart_outline_rounded, 'Stats and budget', 'Where it goes, month by month', () => setState(() => tab = 2)),
      _plainRow(Icons.handshake_outlined, 'Loans', 'Money you borrowed or lent outside groups', () => _open('/money/loans')),
      _plainRow(Icons.call_split_rounded, 'Owe and coming back', 'From your groups, kept in step automatically', () => _open('/money/owe?side=owe')),
    ]);
  }

  /// This month's spending as the headline, with today's figure and where it went.
  Widget _spendHero(Map o) {
    final month = o['month'] as Map;
    final spent = (month['ownSpending'] as num?) ?? 0;
    final shares = (month['groupShares'] as num?) ?? 0;
    final b = o['budget'] as Map?;
    final budget = (b?['total'] as Map?)?['budget'] as num?;
    final today = days[ymd(DateTime.now())] ?? 0;
    final rows = [...cats]..sort((a, b) => (b['amount'] as num).compareTo(a['amount'] as num));
    final total = rows.fold<num>(0, (s, r) => s + (r['amount'] as num));
    final m = BsMonth.current();
    final left = m.endAd.difference(DateUtils.dateOnly(DateTime.now())).inDays;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.lt(0xFFE7E3DA))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(m.label.toUpperCase(), style: T.lab.copyWith(fontSize: 11.5, letterSpacing: 1.4, color: C.text2)),
          const Spacer(),
          Semantics(
            button: true,
            label: hide ? 'Show amounts' : 'Hide amounts',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _toggleHide,
              child: Padding(padding: const EdgeInsets.all(4), child: Icon(hide ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19, color: C.text2)),
            ),
          ),
        ]),
        const Gap(6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(money(spent, hide: hide), style: T.screen.copyWith(fontSize: 36, letterSpacing: -1.2, color: C.text, height: 1.05)),
        ),
        const Gap(2),
        Text(
          budget == null ? 'spent this month' : 'spent of ${money(budget, hide: hide)} · $left ${left == 1 ? 'day' : 'days'} left',
          style: T.cap.copyWith(fontSize: 13.5, color: C.text2),
        ),
        if (budget != null && budget > 0) ...[
          const Gap(10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (spent / budget).clamp(0, 1).toDouble(),
              minHeight: 6,
              backgroundColor: C.lt(0xFFF0EDE6),
              color: spent > budget ? C.err : _teal,
            ),
          ),
        ],
        if (total > 0) ...[
          const Gap(14),
          // Where it went: one bar split by category, and the top three named.
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 10,
              child: Row(children: [
                for (final r in rows)
                  if ((r['amount'] as num) > 0)
                    Expanded(flex: math.max(1, ((r['amount'] as num) * 1000 / total).round()), child: Container(color: categoryOf(r['categoryId']).$3)),
              ]),
            ),
          ),
          const Gap(10),
          Wrap(spacing: 14, runSpacing: 6, children: [
            for (final r in rows.take(3))
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: categoryOf(r['categoryId']).$3, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('${categoryOf(r['categoryId']).$1} ', style: T.cap.copyWith(fontSize: 12.5, color: C.text)),
                Text(money(r['amount'], hide: hide).replaceFirst('NPR ', ''), style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.text)),
              ]),
          ]),
        ],
        const Gap(14),
        Divider(height: 1, color: C.lt(0xFFEFEBE3)),
        const Gap(10),
        Row(children: [
          Expanded(child: _fact('Today', money(today, hide: hide))),
          Expanded(child: _fact('Your share of group bills', money(shares, hide: hide))),
        ]),
      ]),
    );
  }

  Widget _fact(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12, color: C.text2)),
        const SizedBox(height: 2),
        Text(value, style: T.amt.copyWith(fontSize: 15, fontWeight: FontWeight.w800)),
      ]);

  /// The three things people actually do here, one tap each.
  Widget _actions() {
    // "Spent" is what people do most: it's the solid one. The other two sit quietly beside it.
    Widget key(String label, IconData icon, VoidCallback? onTap, {bool main = false}) => Expanded(
          flex: main ? 5 : 4,
          child: Material(
            color: main ? C.text : C.raised,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: main ? BorderSide.none : BorderSide(color: C.lt(0xFFE7E3DA))),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 50,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, color: main ? C.onText : C.text, size: 19),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.cap.copyWith(fontWeight: FontWeight.w800, fontSize: 13.5, color: main ? C.onText : C.text)),
                  ),
                ]),
              ),
            ),
          ),
        );
    final live = cachedAt == null;
    return Row(children: [
      key('Spent', Icons.remove_rounded, live ? () => _quick() : null, main: true),
      const SizedBox(width: 8),
      key('Got money', Icons.add_rounded, live ? () => _quick(income: true) : null),
      const SizedBox(width: 8),
      key('Scan', Icons.document_scanner_outlined, live ? () => _open('/money/add?scan=1') : null),
    ]);
  }

  /// The last 14 days as small bars; today's is solid. Tap opens the records.
  Widget _days() {
    final today = DateUtils.dateOnly(DateTime.now());
    final list = [for (var i = 13; i >= 0; i--) today.subtract(Duration(days: i))];
    final vals = [for (final d in list) days[ymd(d)] ?? 0];
    final top = vals.fold<num>(0, (a, b) => b > a ? b : a);
    if (top == 0) return const SizedBox.shrink();
    const wk = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return GestureDetector(
      onTap: () => setState(() => tab = 1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _head('Last 14 days'),
        SizedBox(
          height: 78,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < list.length; i++)
              Expanded(
                child: Semantics(
                  label: '${list[i].day}/${list[i].month}: ${money(vals[i], hide: hide)}',
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: vals[i] == 0 ? 3 : math.max(4, 56 * vals[i] / top).toDouble(),
                      decoration: BoxDecoration(
                        color: i == list.length - 1 ? _spendInk : vals[i] == 0 ? C.lt(0xFFE7E3DA) : _spendInk.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(wk[list[i].weekday - 1],
                        style: T.cap.copyWith(fontSize: 10.5, color: i == list.length - 1 ? C.text : C.text2, fontWeight: i == list.length - 1 ? FontWeight.w800 : null)),
                  ]),
                ),
              ),
          ]),
        ),
        const Gap(6),
      ]),
    );
  }

  Widget _head(String text, {String? action, VoidCallback? onAction}) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Row(children: [
            Expanded(child: Text(text, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5))),
            if (action != null)
              InkWell(
                onTap: onAction,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(action, style: T.cap.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: _teal)),
                ),
              ),
          ]),
        ),
      );

  /// Records grouped under Today / Yesterday / the date, like a diary.
  List<Widget> _recentByDay(List<Map> recent) {
    final out = <Widget>[];
    String? last;
    final today = DateUtils.dateOnly(DateTime.now());
    for (final t in recent.take(6)) {
      final at = DateTime.tryParse('${t['occurredAt']}')?.toLocal();
      final d = at == null ? null : DateUtils.dateOnly(at);
      final label = d == null
          ? ''
          : d == today
              ? 'Today'
              : d == today.subtract(const Duration(days: 1))
                  ? 'Yesterday'
                  : '${d.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.month - 1]}';
      if (label != last) {
        out.add(Padding(
          padding: EdgeInsets.only(top: last == null ? 0 : 10, bottom: 2, left: 2),
          child: Text(label, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: C.text2)),
        ));
        last = label;
      }
      out.add(_recentRow(t));
    }
    return out;
  }

  /// A soft prompt for something worth doing (checking a balance, placing a group payment).
  Widget _nudge(Map a) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: C.lt(0xFFFFF7E8),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _attentionTap(a),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(children: [
                const Icon(Icons.lightbulb_outline_rounded, size: 20, color: Color(0xFF9A6200)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${a['title']}', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
                    Text('${a['body']}', style: T.cap.copyWith(fontSize: 12.5)),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: Color(0xFF9A6200)),
              ]),
            ),
          ),
        ),
      );

  Widget _plainRow(IconData icon, String title, String? sub, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: C.lt(0xFFF3F1EC), borderRadius: BorderRadius.circular(11)),
              child: Icon(icon, size: 20, color: C.text),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14.5)),
                if (sub != null) Text(sub, style: T.cap.copyWith(fontSize: 12.5)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: C.text2),
          ]),
        ),
      );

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
              Text(checked == null ? (bal <= 0 ? 'Spending is tracked · amount not set' : 'not checked yet') : 'checked ${agoLabel(checked)}',
                  style: T.cap.copyWith(fontSize: 12.5, color: needs ? C.waitInk : C.text2, fontWeight: needs ? FontWeight.w700 : null)),
            ]),
          ),
          if (checked == null && bal <= 0)
            TextButton(
              onPressed: () => _open('/money/check/${a['id']}'),
              child: Text('Set amount', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: _teal, fontSize: 13)),
            )
          else
            Text(money(bal, hide: hide), style: T.amt.copyWith(fontSize: 15, fontWeight: FontWeight.w800, color: bal < 0 ? C.errInk : C.text)),
        ]),
      ),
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
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(11), border: Border.all(color: C.lt(0xFFE7E3DA))),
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
            moving ? money(t['amount'], hide: hide) : signed(effect, hide: hide),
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

  void _attentionTap(Map a) {
    final type = a['type'];
    {
        if (type == 'LINK' || type == 'REVIEW') {
          final s = a['source'];
          _open('/money/place?type=${s['sourceType']}&id=${s['sourceId']}&role=${s['role']}&task=${a['id']}');
        } else if (type == 'CHECK_ACCOUNT') {
          _open('/money/check/${a['accountId']}');
        } else {
          _open('/money/accounts/${a['accountId']}');
        }
    }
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
        SectionLabel('Archived', color: C.text2),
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

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/bs.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'money_common.dart';

/// Income and expense colours for the diary (expense = your own spending, incl. your group shares).
const _inc = Color(0xFF2F6BFF);
const _exp = Color(0xFFE5484D);

String _short(num paisa) {
  final r = paisa.abs() / 100;
  if (r >= 100000) return '${(r / 100000).toStringAsFixed(r >= 1000000 ? 0 : 1)}L';
  if (r >= 1000) return '${(r / 1000).toStringAsFixed(r >= 10000 ? 0 : 1)}k';
  return r.toStringAsFixed(0);
}

/// Income / Expense / Total strip for a period.
class PeriodTotals extends StatelessWidget {
  const PeriodTotals({super.key, required this.income, required this.expense, this.hide = false});
  final num income;
  final num expense;
  final bool hide;

  @override
  Widget build(BuildContext context) {
    Widget col(String l, num v, Color c) => Expanded(
          child: Column(children: [
            Text(l, style: T.cap.copyWith(fontSize: 12)),
            const SizedBox(height: 2),
            FittedBox(child: Text(money(v, hide: hide), style: T.amt.copyWith(fontSize: 15, color: c))),
          ]),
        );
    return AppCard(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12), children: [
      Row(children: [
        col('Income', income, _inc),
        col('Expense', expense, _exp),
        col('Total', income - expense, C.text),
      ]),
    ]);
  }
}

/// One row of the diary: a record, or your share of a group bill (which is spending, not cash).
Widget diaryRow(BuildContext context, Map t, {required bool hide, required Future<void> Function(String) open}) {
  final share = t['kind'] == 'GROUP_SHARE';
  final (icon, color) = share ? (categoryOf(t['categoryId']).$2, categoryOf(t['categoryId']).$3) : kindLook(t);
  final effect = (t['effect'] as num?) ?? 0;
  final reversed = t['reversed'] == true;
  final title = (t['payee'] as String?)?.isNotEmpty == true
      ? t['payee']
      : t['kind'] == 'EXPENSE' || t['kind'] == 'INCOME'
          ? categoryOf(t['categoryId']).$1
          : t['label'];
  final sub = share
      ? 'Your share · ${t['accountName']}${t['youPaid'] == true ? ' · you paid ${money(t['billTotal'], hide: hide)}' : ''}'
      : [
          if (t['categoryId'] != null && (t['kind'] == 'EXPENSE' || t['kind'] == 'INCOME') && title != categoryOf(t['categoryId']).$1) categoryOf(t['categoryId']).$1,
          if (t['kind'] == 'TRANSFER') '${t['accountName']} → ${t['toAccountName']}' else t['accountName'],
          if (t['kind'] != 'EXPENSE' && t['kind'] != 'INCOME') t['label'],
        ].whereType<String>().where((x) => x != title).join(' · ');
  final amountColor = reversed
      ? C.text2
      : share || t['reportingClass'] == 'SPENDING'
          ? _exp
          : t['reportingClass'] == 'INCOME'
              ? _inc
              : C.text2;
  return RowTile(
    leading: IconBadge(icon, color: reversed ? C.text2 : color, size: 38),
    title: title.toString(),
    subtitle: sub,
    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      Text(t['direction'] == 'MOVE' ? money(t['amount'], hide: hide) : share ? money(t['amount'], hide: hide) : signed(effect, hide: hide),
          style: T.amt.copyWith(fontSize: 15, color: amountColor, decoration: reversed ? TextDecoration.lineThrough : null)),
      if (reversed) Text('Reversed', style: T.cap.copyWith(fontSize: 11)) else if (share) Text('share', style: T.cap.copyWith(fontSize: 11)),
    ]),
    onTap: () => open(share ? '/expenses/${t['expenseId']}' : '/money/tx/${t['id']}'),
  );
}

// ---------------------------------------------------------------- records: daily / calendar / monthly

class RecordsView extends StatefulWidget {
  const RecordsView({super.key, required this.hide, required this.open});
  final bool hide;
  final Future<void> Function(String path) open;

  @override
  State<RecordsView> createState() => RecordsViewState();
}

class RecordsViewState extends State<RecordsView> {
  BsMonth month = BsMonth.current();
  String mode = 'DAILY';
  Map? data;
  Map? year;
  Object? error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final api = apiOf(context);
      if (mode == 'MONTHLY') {
        // A Nepali year, Baisakh to Chaitra: daily totals bucketed into BS months here.
        final first = BsMonth(month.year, 1), last = BsMonth(month.year, 12);
        final t = await api.get('/api/me/money/daily-totals', {'from': ymd(first.startAd), 'to': ymd(last.endAd)}) as Map;
        final months = <BsMonth, (num, num)>{};
        for (final d in (t['days'] as List).cast<Map>()) {
          final m = BsMonth.of(DateTime.parse(d['date']));
          final (i, e) = months[m] ?? (0, 0);
          months[m] = (i + (d['income'] as num), e + (d['expense'] as num));
        }
        final now = BsMonth.current();
        final rows = [
          for (var mo = 12; mo >= 1; mo--)
            if (!BsMonth(month.year, mo).isAfter(now))
              {'bs': BsMonth(month.year, mo), 'income': months[BsMonth(month.year, mo)]?.$1 ?? 0, 'expense': months[BsMonth(month.year, mo)]?.$2 ?? 0},
        ];
        if (mounted) setState(() => year = {'income': t['income'], 'expense': t['expense'], 'months': rows});
      } else {
        final d = await api.get('/api/me/money/period', month.range) as Map;
        if (mounted) setState(() => data = d);
      }
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void _setMonth(BsMonth m) {
    setState(() {
      month = m;
      data = null;
      year = null;
    });
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final hide = widget.hide;
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
        MonthBar(
          month: month,
          yearOnly: mode == 'MONTHLY',
          onChanged: _setMonth,
          trailing: IconButton(tooltip: 'Search', icon: const Icon(Icons.search_rounded), onPressed: () => widget.open('/money/search')),
        ),
        Wrap(spacing: 8, children: [
          for (final (v, l, i) in const [('DAILY', 'Daily', Icons.view_list_rounded), ('CALENDAR', 'Calendar', Icons.calendar_month_rounded), ('MONTHLY', 'Monthly', Icons.bar_chart_rounded)])
            ChoiceChip(
              avatar: Icon(i, size: 17, color: mode == v ? Colors.white : MC.brand),
              label: Text(l),
              selected: mode == v,
              selectedColor: MC.brand,
              labelStyle: T.base.copyWith(fontWeight: FontWeight.w700, color: mode == v ? Colors.white : C.text3),
              showCheckmark: false,
              onSelected: (_) {
                setState(() => mode = v);
                reload();
              },
            ),
        ]),
        const Gap(10),
        if (error != null) ErrorPanel(error: error!, onRetry: reload),
        if (mode == 'MONTHLY') ..._monthly(hide) else if (data == null && error == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())) else if (data != null) ...[
          PeriodTotals(income: data!['income'], expense: data!['expense'], hide: hide),
          const Gap(10),
          if (mode == 'CALENDAR') _calendar(hide) else ..._daily(hide),
        ],
      ]),
    );
  }

  List<Widget> _daily(bool hide) {
    final days = (data!['days'] as List).cast<Map>();
    if (days.isEmpty) {
      return [const EmptyState(icon: Icons.receipt_long_rounded, color: MC.brand, title: 'Nothing this month', body: 'Tap "Add money record" to add an expense, income or transfer.')];
    }
    return [
      for (final d in days)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(padding: const EdgeInsets.fromLTRB(14, 10, 14, 4), gap: 0, children: [
            _dayHeader(d, hide),
            const Hr(vertical: 4),
            for (final r in (d['rows'] as List).cast<Map>()) diaryRow(context, r, hide: hide, open: widget.open),
          ]),
        ),
    ];
  }

  Widget _dayHeader(Map d, bool hide) {
    final date = DateTime.parse(d['date']);
    final bs = bsOf(date);
    return Row(children: [
      Text('${bs.day}', style: T.t1.copyWith(fontSize: 22)),
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: date.weekday == DateTime.saturday ? C.errBg : C.neutralBg, borderRadius: BorderRadius.circular(6)),
        child: Text(bsWeekday(date), style: T.cap.copyWith(fontSize: 11, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(width: 6),
      Flexible(child: Text('${bsMonthNames[bs.month - 1]} · ${DateFormat('d MMM').format(date)}', style: T.cap.copyWith(fontSize: 12), overflow: TextOverflow.ellipsis)),
      const Spacer(),
      if ((d['income'] as num) != 0) Text(money(d['income'], hide: hide), style: T.amt.copyWith(fontSize: 13, color: _inc)),
      const SizedBox(width: 10),
      if ((d['expense'] as num) != 0) Text(money(d['expense'], hide: hide), style: T.amt.copyWith(fontSize: 13, color: _exp)),
    ]);
  }

  Widget _calendar(bool hide) {
    final byDate = <String, Map>{for (final d in (data!['days'] as List).cast<Map>()) d['date'] as String: d};
    final days = month.days;
    final lead = month.startAd.weekday % 7; // Sunday first, as Nepali calendars are
    final today = DateUtils.dateOnly(DateTime.now());
    final cells = <Widget>[
      for (final w in const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'])
        Center(child: Text(w, style: T.cap.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: w == 'Sat' ? _exp : C.text2))),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var day = 1; day <= days; day++)
        Builder(builder: (context) {
          final date = month.dayAd(day);
          final d = byDate[ymd(date)];
          final isToday = date == today;
          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: d == null ? null : () => _daySheet(d, hide),
            child: Container(
              padding: const EdgeInsets.fromLTRB(3, 4, 3, 2),
              decoration: BoxDecoration(
                color: isToday ? const Color(0xFFEFF2FF) : null,
                borderRadius: BorderRadius.circular(10),
                border: isToday ? Border.all(color: MC.brand, width: 1.4) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('$day', style: T.cap.copyWith(fontSize: 13, fontWeight: FontWeight.w800, color: date.weekday == 6 ? _exp : C.text)),
                  const Spacer(),
                  Text('${date.day}', style: T.cap.copyWith(fontSize: 8.5, color: C.text2)),
                ]),
                // Amounts sit right under their own day number, so they never read as the next row's.
                const SizedBox(height: 3),
                if (d != null && (d['income'] as num) != 0)
                  Text(hide ? '••' : _short(d['income']), style: T.amt.copyWith(fontSize: 10, color: _inc), maxLines: 1),
                if (d != null && (d['expense'] as num) != 0)
                  Text(hide ? '••' : _short(d['expense']), style: T.amt.copyWith(fontSize: 10, color: _exp), maxLines: 1),
              ]),
            ),
          );
        }),
    ];
    return AppCard(padding: const EdgeInsets.all(8), children: [
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 0.72,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        children: cells,
      ),
      Text('Nepali dates (small: English date). Blue: income · Red: your spending. Tap a day.', style: T.cap.copyWith(fontSize: 11), textAlign: TextAlign.center),
    ]);
  }

  void _daySheet(Map d, bool hide) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          _dayHeader(d, hide),
          const Hr(vertical: 6),
          for (final r in (d['rows'] as List).cast<Map>())
            diaryRow(context, r, hide: hide, open: (p) async {
              Navigator.pop(c);
              await widget.open(p);
            }),
          const Gap(8),
          Btn('Add a record on this day', icon: Icons.add_rounded, kind: BtnKind.secondary, onPressed: () {
            Navigator.pop(c);
            widget.open('/money/add?date=${d['date']}');
          }),
        ]),
      ),
    );
  }

  List<Widget> _monthly(bool hide) {
    final y = year;
    if (y == null) return [const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))];
    // Months before you started (nothing recorded) are left out; the current month always shows.
    final current = BsMonth.current();
    final months = (y['months'] as List).cast<Map>().where((m) => m['bs'] == current || (m['income'] as num) != 0 || (m['expense'] as num) != 0).toList();
    final maxV = months.fold<num>(1, (a, m) => [a, m['income'] as num, m['expense'] as num].reduce((x, z) => x > z ? x : z));
    return [
      PeriodTotals(income: y['income'], expense: y['expense'], hide: hide),
      const Gap(10),
      AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), gap: 0, children: [
        for (var i = 0; i < months.length; i++) ...[
          if (i > 0) const Hr(),
          InkWell(
            onTap: () {
              setState(() {
                month = months[i]['bs'] as BsMonth;
                mode = 'DAILY';
                data = null;
              });
              reload();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                SizedBox(width: 62, child: Text((months[i]['bs'] as BsMonth).name, style: T.body.copyWith(fontWeight: FontWeight.w800))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _bar((months[i]['income'] as num) / maxV, _inc),
                    const SizedBox(height: 4),
                    _bar((months[i]['expense'] as num) / maxV, _exp),
                  ]),
                ),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(money(months[i]['income'], hide: hide), style: T.amt.copyWith(fontSize: 12.5, color: _inc)),
                  Text(money(months[i]['expense'], hide: hide), style: T.amt.copyWith(fontSize: 12.5, color: _exp)),
                ]),
              ]),
            ),
          ),
        ],
      ]),
    ];
  }

  Widget _bar(double f, Color c) => LayoutBuilder(
        builder: (context, box) => Container(
          height: 7,
          width: (box.maxWidth * f.clamp(0.0, 1.0)).clamp(3.0, box.maxWidth),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
        ),
      );
}

// ---------------------------------------------------------------- stats and budgets

class StatsView extends StatefulWidget {
  const StatsView({super.key, required this.hide, required this.open});
  final bool hide;
  final Future<void> Function(String path) open;

  @override
  State<StatsView> createState() => StatsViewState();
}

class StatsViewState extends State<StatsView> {
  BsMonth month = BsMonth.current();
  String type = 'EXPENSE';
  Map? stats;
  Map? budget;
  Object? error;

  @override
  void initState() {
    super.initState();
    reload();
  }


  Future<void> reload() async {
    try {
      final api = apiOf(context);
      if (type == 'BUDGET') {
        final b = await api.get('/api/me/money/budgets', month.range) as Map;
        if (mounted) setState(() => budget = b);
      } else {
        final s = await api.get('/api/me/money/stats', {...month.range, 'type': type, 'prevFrom': ymd(month.prev.startAd)}) as Map;
        if (mounted) setState(() => stats = s);
      }
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 100), children: [
          MonthBar(month: month, onChanged: (m) {
            setState(() {
              month = m;
              stats = null;
              budget = null;
            });
            reload();
          }),
          Seg<String>(
            color: type == 'INCOME' ? _inc : type == 'BUDGET' ? MC.brand : _exp,
            options: const [('EXPENSE', 'Spending'), ('INCOME', 'Income'), ('BUDGET', 'Budget')],
            value: type,
            onChanged: (v) {
              setState(() => type = v);
              reload();
            },
          ),
          const Gap(12),
          if (error != null) ErrorPanel(error: error!, onRetry: reload),
          if (type == 'BUDGET') ..._budget() else ..._stats(),
        ]),
      );

  List<Widget> _stats() {
    final s = stats;
    if (s == null || s['type'] != type) return [const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))];
    final rows = (s['categories'] as List).cast<Map>();
    final total = s['total'] as num;
    final prev = s['previousTotal'] as num;
    final hide = widget.hide;
    if (rows.isEmpty) {
      return [EmptyState(icon: Icons.pie_chart_rounded, color: MC.brand, title: type == 'INCOME' ? 'No income recorded' : 'No spending yet', body: 'Records you add show up here by category.')];
    }
    final change = prev == 0 ? null : ((total - prev) * 100 / prev).round();
    return [
      AppCard(children: [
        Center(
          child: Donut(
            parts: [for (final r in rows) ((r['amount'] as num).toDouble(), categoryOf(r['categoryId']).$3)],
            center: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(type == 'INCOME' ? 'Income' : 'Your spending', style: T.cap),
              Text(money(total, hide: hide), style: T.amt.copyWith(fontSize: 19)),
              if (change != null)
                Text('${change > 0 ? '▲' : '▼'} ${change.abs()}% vs ${month.prev.name}',
                    style: T.cap.copyWith(fontSize: 11, color: (change > 0) == (type == 'EXPENSE') ? _exp : C.owedInk)),
            ]),
          ),
        ),
        if (type == 'EXPENSE') Text('Includes your shares of group bills. Paying for friends and transfers aren\'t spending.', style: T.cap.copyWith(fontSize: 12), textAlign: TextAlign.center),
      ]),
      const Gap(12),
      AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Hr(),
          RowTile(
            leading: Container(
              width: 46,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(color: categoryOf(rows[i]['categoryId']).$3, borderRadius: BorderRadius.circular(8)),
              child: Text('${(rows[i]['percent'] as num).round()}%', textAlign: TextAlign.center, style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
            title: categoryOf(rows[i]['categoryId']).$1,
            subtitle: [
              '${rows[i]['count']} record${rows[i]['count'] == 1 ? '' : 's'}',
              if ((rows[i]['groupShare'] as num) > 0) '${money(rows[i]['groupShare'], hide: hide)} from group bills',
            ].join(' · '),
            trailing: Text(money(rows[i]['amount'], hide: hide), style: T.amt.copyWith(fontSize: 15)),
            onTap: () => widget.open('/money/search?category=${rows[i]['categoryId']}'),
          ),
        ],
      ]),
    ];
  }

  List<Widget> _budget() {
    final b = budget;
    if (b == null) return [const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))];
    final total = b['total'] as Map;
    final rows = (b['categories'] as List).cast<Map>();
    final progress = (b['monthProgress'] as num).toDouble();
    final hide = widget.hide;
    return [
      AppCard(children: [
        Row(children: [
          Expanded(child: Text('Monthly budget', style: T.t2)),
          TextButton(onPressed: () => _edit('TOTAL', total['budget'] as num?), child: Text(total['budget'] == null ? 'Set' : 'Edit')),
        ]),
        if (total['budget'] == null)
          Text('Set one amount for the whole month, or per category below. It\'s a plan only; no money is moved or held.', style: T.cap)
        else ...[
          _progress(total, progress, hide, big: true),
          Text(
              (total['over'] == true)
                  ? '${money(-(total['remaining'] as num), hide: hide)} over budget'
                  : '${money(total['remaining'], hide: hide)} left of ${money(total['budget'], hide: hide)}'
                      '${b['totalIsSet'] == true ? '' : ' (sum of category budgets)'}',
              style: T.body.copyWith(fontWeight: FontWeight.w700, color: total['over'] == true ? _exp : C.text)),
        ],
      ]),
      const Gap(12),
      AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), gap: 6, children: [
        Text('By category', style: T.body.copyWith(fontWeight: FontWeight.w800)),
        for (final r in rows)
          InkWell(
            onTap: () => _edit(r['categoryId'], r['budget'] as num?),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(categoryOf(r['categoryId']).$2, size: 18, color: categoryOf(r['categoryId']).$3),
                  const SizedBox(width: 8),
                  Expanded(child: Text(categoryOf(r['categoryId']).$1, style: T.body.copyWith(fontWeight: FontWeight.w700))),
                  Text(
                      r['budget'] == null
                          ? '${money(r['spent'], hide: hide)} · no budget'
                          : '${money(r['spent'], hide: hide)} / ${money(r['budget'], hide: hide)}',
                      style: T.amt.copyWith(fontSize: 13, color: r['over'] == true ? _exp : C.text2)),
                ]),
                if (r['budget'] != null) ...[const SizedBox(height: 6), _progress(r, progress, hide)],
              ]),
            ),
          ),
        Btn('Set a category budget', icon: Icons.add_rounded, kind: BtnKind.text, onPressed: _pickCategory),
      ]),
    ];
  }

  /// Bar of spent/budget with a thin "today" marker, so pace is visible at a glance.
  Widget _progress(Map r, double today, bool hide, {bool big = false}) {
    final f = ((r['spent'] as num) / ((r['budget'] as num?) ?? 1)).toDouble();
    final over = r['over'] == true;
    final color = over ? _exp : f > today + 0.1 ? C.wait : C.owed;
    return LayoutBuilder(builder: (context, box) {
      final h = big ? 14.0 : 8.0;
      return SizedBox(
        height: h + 6,
        child: Stack(children: [
          Positioned(top: 3, left: 0, right: 0, child: Container(height: h, decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(h)))),
          Positioned(
            top: 3,
            left: 0,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: f.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 600),
              builder: (context, v, _) => Container(width: box.maxWidth * v, height: h, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(h))),
            ),
          ),
          if (today > 0 && today < 1)
            Positioned(left: box.maxWidth * today - 1, top: 0, bottom: 0, child: Container(width: 2, color: C.text3)),
        ]),
      );
    });
  }

  Future<void> _pickCategory() async {
    final cat = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Wrap(children: [
          for (final id in spendingCategories)
            ListTile(
              leading: Icon(categoryOf(id).$2, color: categoryOf(id).$3),
              title: Text(categoryOf(id).$1),
              onTap: () => Navigator.pop(c, id),
            ),
        ]),
      ),
    );
    if (cat != null) _edit(cat, null);
  }

  Future<void> _edit(String cat, num? current) async {
    final ctrl = TextEditingController(text: current == null ? '' : rupeesInput(current.toInt()));
    final r = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, setS) => Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(cat == 'TOTAL' ? 'Budget for the whole month' : 'Monthly budget: ${categoryOf(cat).$1}', style: T.t2),
              const Gap(4),
              Text('Applies every month until you change it.', style: T.cap),
              const Gap(10),
              AmountField(controller: ctrl, label: 'Amount per month', autofocus: true, onChanged: (_) => setS(() {})),
              const Gap(10),
              Btn('Save', color: MC.brand, onPressed: AmountField.parse(ctrl.text) == null ? null : () => Navigator.pop(c, AmountField.parse(ctrl.text))),
              if (current != null) Btn('Remove budget', kind: BtnKind.text, onPressed: () => Navigator.pop(c, 0)),
            ]),
          )),
    );
    if (r == null || !mounted) return;
    try {
      await apiOf(context).put('/api/me/money/budgets', {'categoryId': cat, 'amountMinor': r});
      MoneyStatus.invalidate();
      reload();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }
}

// ---------------------------------------------------------------- search

class MoneySearchScreen extends StatefulWidget {
  const MoneySearchScreen({super.key, this.category});
  final String? category;

  @override
  State<MoneySearchScreen> createState() => _MoneySearchScreenState();
}

class _MoneySearchScreenState extends State<MoneySearchScreen> {
  final q = TextEditingController();
  String? category;
  List<Map>? rows;
  bool hide = false;

  @override
  void initState() {
    super.initState();
    category = widget.category;
    _run();
  }

  Future<void> _run() async {
    try {
      final api = apiOf(context);
      hide = MoneyStatus.hide(await MoneyStatus.load(api));
      final r = await api.get('/api/me/money/search', {'q': q.text.trim(), 'categoryId': ?category}) as Map;
      if (mounted) setState(() => rows = (r['transactions'] as List).cast<Map>());
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            controller: q,
            autofocus: widget.category == null,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(hintText: 'Search payee or note', border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
            onSubmitted: (_) => _run(),
            onChanged: (_) => _run(),
          ),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final c in [...spendingCategories, ...incomeCategories])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    avatar: Icon(categoryOf(c).$2, size: 16, color: categoryOf(c).$3),
                    label: Text(categoryOf(c).$1),
                    selected: category == c,
                    onSelected: (on) {
                      setState(() => category = on ? c : null);
                      _run();
                    },
                  ),
                ),
            ]),
          ),
          const Gap(8),
          if (rows == null)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
          else if (rows!.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Text('No matching records.', textAlign: TextAlign.center, style: T.cap))
          else ...[
            if (category != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Group-bill shares aren\'t listed here; see them in Records.', style: T.cap.copyWith(fontSize: 12)),
              ),
            AppCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), gap: 0, children: [
              for (var i = 0; i < rows!.length; i++) ...[
                if (i > 0) const Hr(),
                diaryRow(context, rows![i], hide: hide, open: (p) async {
                  await context.push(p);
                  _run();
                }),
              ],
            ]),
          ],
        ]),
      );
}

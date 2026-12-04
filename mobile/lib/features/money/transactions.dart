import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/money_vault.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../expenses/bill_parse.dart';
import '../expenses/bill_scan.dart';
import 'money_common.dart';

/// Add an expense, income or a transfer between your own accounts; also refund an expense or correct a
/// record. Unfinished entries are kept (encrypted) on this phone, and the request id travels with them,
/// so tapping again after a timeout can never save twice.
class AddMoneyScreen extends StatefulWidget {
  const AddMoneyScreen({super.key, this.accountId, this.refundOf, this.correctId, this.kind, this.copyId, this.date, this.scan = false});

  /// Open the camera to scan a bill as soon as the form is ready.
  final bool scan;
  final int? accountId;
  final int? refundOf;
  final int? correctId;
  final String? kind;

  /// Start from a copy of this record (same kind, account, category, payee, amount), dated now.
  final int? copyId;

  /// yyyy-MM-dd chosen in the calendar.
  final String? date;

  @override
  State<AddMoneyScreen> createState() => _AddMoneyScreenState();
}

class _AddMoneyScreenState extends State<AddMoneyScreen> {
  static int? _lastAccount;

  String requestId = const Uuid().v4();
  String kind = 'EXPENSE';
  final amount = TextEditingController();
  final payee = TextEditingController();
  final note = TextEditingController();
  final reason = TextEditingController();
  int? account;
  int? toAccount;
  String? category;
  DateTime? when; // null = now
  List<Map> accounts = [];
  Map? original; // refund target or record being corrected
  bool hide = false;
  bool ready = false;
  List<Map> recent = []; // recent payees, one tap to reuse
  bool showNote = false;

  /// LOCAL_DRAFT, SENDING, UNCERTAIN, FAILED
  String sync = 'LOCAL_DRAFT';
  String? error;

  bool get correcting => widget.correctId != null;
  bool get refund => widget.refundOf != null || (correcting && original?['kind'] == 'EXPENSE_REFUND');
  bool get opening => correcting && original?['kind'] == 'OPENING';
  bool get linked => correcting && original?['linked'] == true;

  /// Money coming in (income, refund, a repayment received) rather than going out.
  bool get inflow => correcting ? ((original?['effect'] as num?) ?? 0) > 0 : kind == 'INCOME' || refund;
  int get me => sessionOf(context).myId;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final api = apiOf(context);
    try {
      final s = await MoneyStatus.load(api, force: true);
      accounts = ((s['accounts'] as List?) ?? []).cast<Map>();
      hide = MoneyStatus.hide(s);
      final ids = accounts.map((a) => (a['id'] as num).toInt()).toList();
      final def = (s['profile']?['defaultAccountId'] as num?)?.toInt();
      account = widget.accountId ?? (ids.contains(_lastAccount) ? _lastAccount : ids.contains(def) ? def : ids.firstOrNull);
      if (widget.kind != null) kind = widget.kind!;
      if (widget.refundOf != null || correcting) {
        original = await api.get('/api/me/money/transactions/${widget.refundOf ?? widget.correctId}') as Map;
        final o = original!;
        if (correcting) {
          kind = o['kind'];
          account = (o['accountId'] as num?)?.toInt();
          toAccount = (o['toAccountId'] as num?)?.toInt();
          category = o['categoryId'];
          payee.text = o['payee'] ?? '';
          note.text = o['note'] ?? '';
          when = DateTime.tryParse(o['occurredAt'].toString())?.toLocal();
          final eff = (o['effect'] as num?)?.toInt() ?? 0;
          amount.text = _rupees(opening ? eff : (o['amount'] as num).toInt());
        } else {
          kind = 'EXPENSE_REFUND';
          account = (o['accountId'] as num?)?.toInt() ?? account;
          payee.text = o['payee'] ?? '';
        }
      } else if (widget.copyId != null) {
        final o = await api.get('/api/me/money/transactions/${widget.copyId}') as Map;
        _apply(o);
      } else {
        // An unfinished entry from before (same person only) comes back with its request id.
        final d = await MoneyVault.draft(me);
        if (d != null && widget.accountId == null && widget.kind == null) {
          requestId = d['requestId'] ?? requestId;
          kind = d['kind'] ?? kind;
          amount.text = d['amount'] ?? '';
          payee.text = d['payee'] ?? '';
          note.text = d['note'] ?? '';
          category = d['category'];
          // Only restore accounts that still exist (one may have been archived or deleted since).
          if (ids.contains(d['account'])) account = d['account'];
          toAccount = ids.contains(d['toAccount']) ? d['toAccount'] : null;
          when = d['when'] == null ? null : DateTime.tryParse(d['when']);
          sync = d['sync'] ?? 'LOCAL_DRAFT';
        }
      }
      if (widget.date != null) {
        final d = DateTime.tryParse(widget.date!);
        final now = DateTime.now();
        if (d != null && DateUtils.dateOnly(d) != DateUtils.dateOnly(now)) when = DateTime(d.year, d.month, d.day, 12);
      }
      if (mounted) setState(() => ready = true);
      if (!correcting && !refund) _loadRecent(api);
      if (widget.scan && mounted && !correcting && !refund) WidgetsBinding.instance.addPostFrameCallback((_) => _scan(true));
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  /// Fills the form from an earlier record (amount, account, category, payee), keeping "now" as the time.
  void _apply(Map o) {
    if (o['kind'] == 'EXPENSE' || o['kind'] == 'INCOME' || o['kind'] == 'TRANSFER') kind = o['kind'];
    final a = (o['accountId'] as num?)?.toInt();
    if (accounts.any((x) => (x['id'] as num).toInt() == a)) account = a;
    toAccount = (o['toAccountId'] as num?)?.toInt();
    category = o['reportingClass'] == 'CASH_ONLY' ? null : o['categoryId'];
    payee.text = o['payee'] ?? '';
    amount.text = _rupees((o['amount'] as num).toInt());
  }

  Future<void> _loadRecent(Api api) async {
    try {
      final r = await api.get('/api/me/money/search') as Map;
      final seen = <String>{};
      final out = <Map>[];
      for (final t in (r['transactions'] as List).cast<Map>()) {
        final p = (t['payee'] as String?)?.trim() ?? '';
        if (p.isEmpty || t['reversed'] == true || (t['kind'] != 'EXPENSE' && t['kind'] != 'INCOME') || t['reportingClass'] == 'CASH_ONLY') continue;
        if (seen.add('${t['kind']}|${p.toLowerCase()}')) out.add(t);
        if (out.length >= 8) break;
      }
      if (mounted) setState(() => recent = out);
    } catch (_) {}
  }

  static String _rupees(int paisa) {
    final neg = paisa < 0;
    final a = paisa.abs();
    final r = a ~/ 100, p = a % 100;
    return '${neg ? '-' : ''}$r${p == 0 ? '' : '.${p.toString().padLeft(2, '0')}'}';
  }

  void _changed() {
    setState(() {});
    if (correcting || widget.refundOf != null) return;
    MoneyVault.saveDraft(me, {
      'requestId': requestId,
      'kind': kind,
      'amount': amount.text,
      'payee': payee.text,
      'note': note.text,
      'category': category,
      'account': account,
      'toAccount': toAccount,
      'when': when?.toIso8601String(),
      'sync': sync,
    });
  }

  int? get paisa => AmountField.parse(amount.text, allowNegative: opening);

  bool get valid {
    final p = paisa;
    if (p == null || (!opening && p <= 0)) return false;
    if (!opening && account == null) return false;
    if (kind == 'TRANSFER' && (toAccount == null || toAccount == account)) return false;
    if (correcting && reason.text.trim().isEmpty) return false;
    return true;
  }

  Map? _acc(int? id) => accounts.where((a) => (a['id'] as num).toInt() == id).firstOrNull;

  Future<void> _save({bool another = false}) async {
    setState(() {
      sync = 'SENDING';
      error = null;
    });
    final api = apiOf(context);
    try {
      final Map r;
      if (correcting) {
        r = await api.post('/api/me/money/transactions/${widget.correctId}/correct', {
          'clientRequestId': requestId,
          'expectedVersion': original!['lockVersion'],
          'reason': reason.text.trim(),
          'replacement': {
            if (opening) 'openingBalanceMinor': paisa else 'amountMinor': paisa,
            if (!opening) 'accountId': account,
            if (kind == 'TRANSFER') 'toAccountId': toAccount,
            if (category != null) 'categoryId': category,
            'payee': payee.text.trim(),
            'note': note.text.trim(),
            if (!opening) 'occurredAt': (when ?? DateTime.now()).toUtc().toIso8601String(),
          },
        }) as Map;
      } else {
        r = await api.post('/api/me/money/transactions', {
          // "Now" is left to the server's clock, so a phone with a wrong clock never shifts the record.
          'clientRequestId': requestId,
          'kind': kind,
          'accountId': account,
          if (kind == 'TRANSFER') 'toAccountId': toAccount,
          'amountMinor': paisa,
          'currency': 'NPR',
          if (kind == 'EXPENSE' || kind == 'INCOME') 'categoryId': category,
          if (refund) 'refundOfId': widget.refundOf,
          'payee': payee.text.trim(),
          'note': note.text.trim(),
          'occurredAt': when?.toUtc().toIso8601String(),
        }) as Map;
        _lastAccount = account;
      }
      await MoneyVault.clearDraft();
      MoneyStatus.invalidate();
      if (!mounted) return;
      toast(context, r['replayed'] == true ? 'Already saved earlier. Nothing was added twice.' : correcting ? 'Corrected. The old record is kept in history.' : another ? 'Saved. Add the next one.' : 'Saved.');
      if (another) {
        // Same kind, account and day; fresh amount and a new request id for the next record.
        setState(() {
          requestId = const Uuid().v4();
          amount.clear();
          payee.clear();
          note.clear();
          category = null;
          sync = 'LOCAL_DRAFT';
        });
        _loadRecent(api);
        return;
      }
      context.pop(r['id']);
    } on ApiError catch (e) {
      setState(() {
        sync = e.uncertain || e.isNetwork ? 'UNCERTAIN' : 'FAILED';
        error = e.uncertain || e.isNetwork
            ? "We couldn't confirm it saved. It's kept on this phone; tap again and it won't be saved twice."
            : e.code == 'STALE'
                ? 'This record changed while you were editing. Go back and open it again.'
                : e.message;
      });
      _changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = correcting
        ? 'Correct record'
        : refund
            ? 'Record a refund'
            : widget.copyId != null
                ? 'Add again'
                : 'Add money';
    if (!ready) {
      return Scaffold(appBar: AppBar(title: Text(title)), body: Center(child: error != null ? Padding(padding: const EdgeInsets.all(16), child: Text(error!)) : const CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!correcting && !refund) ...[
          Seg<String>(
            color: MC.brand,
            options: const [('EXPENSE', 'Expense'), ('INCOME', 'Income'), ('TRANSFER', 'Transfer')],
            value: kind,
            onChanged: (v) {
              kind = v;
              category = null;
              _changed();
            },
          ),
          const Gap(16),
        ],
        if (!correcting && !refund && kind == 'EXPENSE' && !platform.isWeb) ...[
          Row(children: [
            Expanded(child: Btn('Scan a bill', icon: Icons.document_scanner_outlined, kind: BtnKind.secondary, onPressed: () => _scan(true))),
            const SizedBox(width: 8),
            Expanded(child: Btn('From gallery', icon: Icons.photo_library_outlined, kind: BtnKind.secondary, onPressed: () => _scan(false))),
          ]),
          const Gap(14),
        ],
        if (refund && original != null) ...[
          Note(icon: Icons.undo_rounded, tone: Tone.ok,
              text: 'Refund of ${original!['payee'] ?? 'an expense'} (${money(original!['amount'])}). Up to ${money(original!['refundable'] ?? original!['amount'])} can be refunded. It lowers your spending; it isn\'t income.'),
          const Gap(14),
        ],
        if (opening) ...[
          Note(icon: Icons.flag_rounded, text: 'Change the starting balance of ${original!['accountName']}. The time it\'s "as of" stays the same.'),
          const Gap(14),
        ],
        if (linked) ...[
          const Note(icon: Icons.groups_rounded, text: 'This record is connected to a group bill or payment. Correct it only if the cash that actually moved was different.'),
          const Gap(14),
        ],
        AmountField(
          controller: amount,
          label: opening ? 'Starting balance' : 'Amount',
          allowNegative: opening,
          autofocus: !correcting,
          onChanged: (_) => _changed(),
        ),
        if (!opening) ...[
          const Gap(8),
          CalcKeys(controller: amount, onChanged: _changed),
        ],
        if (recent.isNotEmpty && kind != 'TRANSFER') ...[
          const Gap(12),
          Text('RECENT', style: T.lab),
          const Gap(6),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final t in recent.where((t) => t['kind'] == kind))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    avatar: Icon(categoryOf(t['categoryId']).$2, size: 16, color: categoryOf(t['categoryId']).$3),
                    label: Text('${t['payee']} · ${money(t['amount'])}'),
                    onPressed: () {
                      _apply(t);
                      _changed();
                    },
                  ),
                ),
            ]),
          ),
        ],
        if (!opening) ...[
          const Gap(14),
          AccountPickerField(
            label: kind == 'TRANSFER' ? 'From' : inflow ? 'Into' : 'Paid from',
            accounts: accounts,
            selected: account,
            hide: hide,
            onPicked: (v) {
              account = v;
              if (toAccount == v) toAccount = null;
              _changed();
            },
            onCreated: (a) => _created(a, (id) => account = id),
          ),
          if (kind == 'TRANSFER') ...[
            const Gap(10),
            AccountPickerField(
              label: 'To',
              accounts: accounts,
              selected: toAccount,
              exclude: account,
              hide: hide,
              onPicked: (v) {
                toAccount = v;
                _changed();
              },
              onCreated: (a) => _created(a, (id) => toAccount = id),
            ),
            const Gap(6),
            Text('A transfer moves money between your own accounts: not spending, not income. Add any fee as a separate expense.', style: T.cap),
          ],
        ],
        if ((kind == 'EXPENSE' || kind == 'INCOME') && !opening && original?['reportingClass'] != 'CASH_ONLY') ...[
          const Gap(16),
          Text('CATEGORY', style: T.lab),
          const Gap(8),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
            children: [
              for (final c in kind == 'EXPENSE' ? spendingCategories : incomeCategories)
                Builder(builder: (context) {
                  final on = (category ?? (kind == 'EXPENSE' ? 'OTHER' : 'OTHER_INCOME')) == c;
                  final (label, icon, color) = categoryOf(c);
                  return Semantics(
                    selected: on,
                    button: true,
                    label: label,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        category = c;
                        _changed();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          color: on ? C.tint(color, 0.18) : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: on ? color : C.border, width: on ? 2 : 1),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(icon, color: color, size: 24),
                          const SizedBox(height: 4),
                          Text(label, textAlign: TextAlign.center, maxLines: 2, style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700, color: C.text3, height: 1.1)),
                        ]),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ],
        if (kind != 'TRANSFER' && !opening) ...[
          const Gap(16),
          TextField(
            controller: payee,
            maxLength: 120,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: kind == 'INCOME' ? 'From (optional)' : 'Where or who (optional)', hintText: kind == 'INCOME' ? 'e.g. Office' : 'e.g. Bhat-Bhateni'),
            onChanged: (_) => _changed(),
          ),
        ],
        if (!opening) ...[
          if (showNote || note.text.isNotEmpty)
            TextField(controller: note, maxLength: 300, decoration: const InputDecoration(labelText: 'Note (optional)'), onChanged: (_) => _changed())
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(onPressed: () => setState(() => showNote = true), icon: const Icon(Icons.notes_rounded, size: 18), label: const Text('Add a note')),
            ),
          Text('WHEN', style: T.lab),
          const Gap(6),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ChoiceChip(
              label: Text('Now · ${DateFormat('h:mm a').format(DateTime.now())}'),
              selected: when == null,
              onSelected: (_) {
                when = null;
                _changed();
              },
            ),
            ChoiceChip(
              label: const Text('Yesterday'),
              selected: when != null && DateUtils.dateOnly(when!) == DateUtils.dateOnly(DateTime.now().subtract(const Duration(days: 1))),
              onSelected: (_) {
                final y = DateTime.now().subtract(const Duration(days: 1));
                when = DateTime(y.year, y.month, y.day, DateTime.now().hour, DateTime.now().minute);
                _changed();
              },
            ),
            ActionChip(
              avatar: const Icon(Icons.event_rounded, size: 18),
              label: Text(when == null || DateUtils.dateOnly(when!) == DateUtils.dateOnly(DateTime.now().subtract(const Duration(days: 1)))
                  ? 'Pick date & time'
                  : whenLabel(when)),
              onPressed: () async {
                final d = await pickDateTime(context, when ?? DateTime.now());
                if (d != null) {
                  when = d;
                  _changed();
                }
              },
            ),
          ]),
          const Gap(12),
        ],
        if (correcting) ...[
          const Gap(8),
          TextField(controller: reason, maxLength: 200, decoration: const InputDecoration(labelText: 'What was wrong? (required)', hintText: 'e.g. Wrong amount'), onChanged: (_) => setState(() {})),
        ],
        if (!opening && accounts.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Note(icon: Icons.info_outline, text: 'Tap "Choose an account" to add your cash in hand or a bank account; it takes a few seconds.'),
          ),
        if (valid) ...[const Gap(12), _preview()],
      ]),
      bottomNavigationBar: Footer(children: [
        if (error != null) Note(tone: sync == 'UNCERTAIN' ? Tone.wait : Tone.err, text: error),
        if (correcting || refund || sync == 'UNCERTAIN')
          Btn(sync == 'UNCERTAIN' ? 'Check and save' : correcting ? 'Save correction' : 'Save', color: MC.brand, busy: sync == 'SENDING', onPressed: valid ? _save : null)
        else
          Row(children: [
            Expanded(child: Btn('Save & add another', kind: BtnKind.secondary, onPressed: valid && sync != 'SENDING' ? () => _save(another: true) : null)),
            const SizedBox(width: 10),
            Expanded(child: Btn('Save', color: MC.brand, busy: sync == 'SENDING', onPressed: valid ? _save : null)),
          ]),
      ]),
    );
  }

  /// Scan a shop or restaurant bill: the amount (only what was yours), the place, a category and the items fill in.
  Future<void> _scan(bool camera) async {
    final r = await Navigator.push<ScanResult>(context, MaterialPageRoute(builder: (_) => BillScanScreen(camera: camera, personal: true)));
    if (r == null || !mounted) return;
    final mine = r.shares[me] ?? r.total;
    amount.text = _rupees(mine);
    if (payee.text.trim().isEmpty && r.merchant != null) payee.text = r.merchant!.length > 120 ? r.merchant!.substring(0, 120) : r.merchant!;
    category ??= guessCategory(r.bill);
    final items = r.itemsNote;
    if (note.text.trim().isEmpty && items.isNotEmpty) note.text = items.length > 300 ? '${items.substring(0, 297)}…' : items;
    _changed();
    toast(context, 'Filled in from the bill. Check it, then Save.');
  }

  /// A just-created account joins the list and is selected.
  Future<void> _created(Map a, void Function(int id) select) async {
    try {
      final s = await MoneyStatus.load(apiOf(context), force: true);
      accounts = ((s['accounts'] as List?) ?? []).cast<Map>();
    } catch (_) {
      accounts = [...accounts, a];
    }
    select((a['id'] as num).toInt());
    _changed();
  }

  /// What will happen, before saving: the account balance after, and how it counts.
  Widget _preview() {
    final p = paisa!;
    final lines = <String>[];
    if (opening) {
      lines.add('${original!['accountName']} starts at ${money(p)} instead of ${money(original!['effect'])}.');
    } else {
      final a = _acc(account);
      final bal = (a?['balance'] as num?) ?? 0;
      final undo = correcting ? ((original!['effect'] as num?) ?? 0) : 0; // the old effect is reversed first
      final sign = inflow ? 1 : -1;
      if (a != null && (!correcting || account == (original!['accountId'] as num?)?.toInt())) {
        lines.add('${a['name']}: ${money(bal, hide: hide)} → ${money(bal - undo + sign * p, hide: hide)}');
      } else if (a != null) {
        lines.add('${a['name']}: ${money(bal, hide: hide)} → ${money(bal + sign * p, hide: hide)}');
      }
      if (kind == 'TRANSFER') {
        final b = _acc(toAccount);
        if (b != null) lines.add('${b['name']}: ${money(b['balance'], hide: hide)} → ${money((b['balance'] as num) + p, hide: hide)}');
      }
      lines.add(switch (kind) {
        'EXPENSE' when original?['reportingClass'] == 'CASH_ONLY' => 'Cash only; your share of the group bill counts as spending.',
        'EXPENSE' => 'Counts as your ${categoryOf(category ?? 'OTHER').$1.toLowerCase()} spending.',
        'INCOME' when original?['reportingClass'] == 'CASH_ONLY' => 'Cash only; a repayment isn\'t income.',
        'INCOME' => 'Counts as income.',
        'TRANSFER' => 'Not spending or income.',
        'EXPENSE_REFUND' => 'Lowers your spending by ${money(p)}.',
        _ => 'Cash only.',
      });
    }
    return Note(tone: Tone.ok, icon: Icons.visibility_rounded, child: Text(lines.join('\n'), style: T.base.copyWith(fontSize: 13.5, color: C.okInk, height: 1.45)));
  }
}

/// One record: what it did to which account, how it counts, where it came from, and its history.
class MoneyTxScreen extends StatefulWidget {
  const MoneyTxScreen({super.key, required this.id});
  final int id;

  @override
  State<MoneyTxScreen> createState() => _MoneyTxScreenState();
}

class _MoneyTxScreenState extends State<MoneyTxScreen> {
  final key = GlobalKey<LoaderState<Map>>();

  Future<void> _go(String path) async {
    final r = await context.push(path);
    MoneyStatus.invalidate();
    if (!mounted) return;
    if (r is int && r != widget.id && path.contains('correct=')) {
      context.pushReplacement('/money/tx/$r');
      return;
    }
    key.currentState?.reload(silent: true);
  }

  Future<void> _reverse(Map t) async {
    final why = await askText(context,
        title: 'Remove this record?',
        body: 'It stays in history, marked as reversed, and its effect on ${t['accountName']} is undone. Use this for a duplicate or something that never happened.',
        hint: 'e.g. Recorded twice',
        action: 'Remove record');
    if (why == null || !mounted) return;
    try {
      await apiOf(context).post('/api/me/money/transactions/${t['id']}/reverse',
          {'clientRequestId': const Uuid().v4(), 'expectedVersion': t['lockVersion'], 'reason': why});
      MoneyStatus.invalidate();
      if (mounted) toast(context, 'Removed. You can still see it in history.');
      key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Record')),
        body: Loader<Map>(
          key: key,
          load: () async => await apiOf(context).get('/api/me/money/transactions/${widget.id}') as Map,
          builder: (context, t, reload) {
            final (icon, color) = kindLook(t);
            final actions = (t['actions'] as List).cast<String>();
            final reversed = t['reversed'] == true;
            final link = t['link'] as Map?;
            final effect = (t['effect'] as num?) ?? 0;
            return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              if (reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Note(tone: Tone.wait, icon: Icons.history_rounded, title: 'Reversed.', text: '${t['reversal']?['reason'] ?? ''} It no longer affects your balances or reports.'),
                ),
              AppCard(children: [
                Row(children: [
                  IconBadge(icon, color: reversed ? C.text2 : color, size: 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t['label'], style: T.cap),
                      Text((t['payee'] as String?)?.isNotEmpty == true ? t['payee'] : t['kind'] == 'EXPENSE' || t['kind'] == 'INCOME' ? categoryOf(t['categoryId']).$1 : t['label'],
                          style: T.t2),
                    ]),
                  ),
                ]),
                Text(t['direction'] == 'MOVE' ? money(t['amount']) : signed(effect),
                    style: T.big.copyWith(color: reversed ? C.text2 : effect > 0 ? C.owedInk : C.text, decoration: reversed ? TextDecoration.lineThrough : null)),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  Tag(t['countsAs'], color: MC.brand, icon: Icons.insights_rounded),
                  if (t['categoryId'] != null && t['reportingClass'] != 'CASH_ONLY') Tag(categoryOf(t['categoryId']).$1, color: categoryOf(t['categoryId']).$3),
                ]),
                Text(whenLabel(t['occurredAt']), style: T.cap),
                if ((t['note'] as String?)?.isNotEmpty == true) Text(t['note'], style: T.body),
              ]),
              const Gap(12),
              AppCard(children: [
                Text('What it did', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                for (final e in (t['effects'] as List)) Text('• $e', style: T.body),
                Text(t['spendingEffect'], style: T.cap),
              ]),
              if (link != null) ...[const Gap(12), _linkCard(t, link)],
              if (t['debt'] != null) ...[
                const Gap(12),
                AppCard(onTap: () => _go('/money/loans/${t['debt']['id']}'), children: [
                  RowTile(
                    leading: const IconBadge(Icons.handshake_rounded, color: Color(0xFFD97706)),
                    title: t['debt']['direction'] == 'BORROWED' ? 'Loan from ${t['debt']['label']}' : 'Loan to ${t['debt']['label']}',
                    subtitle: 'Principal only. Reversing this also reverses it on the loan.',
                  ),
                ]),
              ],
              if (t['refundOf'] != null) ...[
                const Gap(12),
                AppCard(onTap: () => _go('/money/tx/${t['refundOf']['id']}'), children: [
                  RowTile(leading: const IconBadge(Icons.undo_rounded, color: C.owed), title: 'Refund of ${money(t['refundOf']['amount'])} expense', subtitle: whenLabel(t['refundOf']['occurredAt'])),
                ]),
              ],
              if ((t['refunds'] as List?)?.isNotEmpty == true) ...[
                const Gap(12),
                AppCard(children: [
                  Text('Refunds', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                  for (final r in (t['refunds'] as List))
                    RowTile(leading: const IconBadge(Icons.undo_rounded, color: C.owed, size: 34), title: '+ ${money(r['amount'])}', subtitle: whenLabel(r['occurredAt']), onTap: () => _go('/money/tx/${r['id']}')),
                ]),
              ],
              if (t['replacedById'] != null) ...[
                const Gap(12),
                Btn('Open the corrected record', kind: BtnKind.secondary, icon: Icons.arrow_forward_rounded, onPressed: () => _go('/money/tx/${t['replacedById']}')),
              ],
              if (t['replacesId'] != null) ...[
                const Gap(8),
                Btn('See the record this replaced', kind: BtnKind.text, onPressed: () => _go('/money/tx/${t['replacesId']}')),
              ],
              const Gap(12),
              AppCard(children: [
                Text('History', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                for (final h in (t['history'] as List))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Padding(padding: EdgeInsets.only(top: 5), child: Icon(Icons.circle, size: 8, color: MC.brand)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(TextSpan(style: T.cap, children: [
                          TextSpan(text: _historyLabel(h['action']), style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text3)),
                          if ((h['detail'] as String).isNotEmpty) TextSpan(text: ' · ${h['detail']}'),
                          TextSpan(text: ' · ${whenLabel(h['at'])}'),
                        ])),
                      ),
                    ]),
                  ),
              ]),
              if (actions.isNotEmpty) ...[
                const Gap(16),
                if (t['kind'] == 'EXPENSE' || t['kind'] == 'INCOME' || t['kind'] == 'TRANSFER')
                  Padding(padding: const EdgeInsets.only(bottom: 8), child: Btn('Add again', icon: Icons.copy_rounded, kind: BtnKind.secondary, onPressed: () => _go('/money/add?copy=${t['id']}'))),
                if (actions.contains('REFUND')) Btn('Record a refund', icon: Icons.undo_rounded, kind: BtnKind.secondary, onPressed: () => _go('/money/add?refundOf=${t['id']}')),
                if (actions.contains('CORRECT')) ...[const Gap(8), Btn('Correct', icon: Icons.edit_rounded, kind: BtnKind.secondary, onPressed: () => _go('/money/add?correct=${t['id']}'))],
                if (actions.contains('REVERSE')) ...[const Gap(8), Btn('Remove (reverse)', icon: Icons.delete_outline_rounded, kind: BtnKind.danger, onPressed: () => _reverse(t))],
              ],
            ]);
          },
        ),
      );

  static String _historyLabel(String a) => switch (a) {
        'CREATED' => 'Recorded',
        'RECLASSIFIED' => 'Counts differently',
        'REVERSED' => 'Reversed',
        'UNLINKED' => 'Unlinked',
        _ => a,
      };

  Widget _linkCard(Map t, Map link) {
    final available = link['available'] == true;
    final s = link['source'] as Map?;
    return AppCard(accent: C.groups, children: [
      Row(children: [
        const Icon(Icons.groups_rounded, color: C.groups, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text('Connected to a group record', style: T.body.copyWith(fontWeight: FontWeight.w800))),
      ]),
      if (!available)
        Text(link['message'], style: T.cap)
      else ...[
        Text(s!['detail'], style: T.body),
        Text('Shared amount ${money(s['amount'])} · ${_sharedStatus(s['sharedStatus'])}', style: T.cap),
        if (link['review'] != null) Note(tone: Tone.wait, icon: Icons.rule_rounded, text: 'The group record changed since you recorded this. Review it from My Money.'),
        Row(children: [
          Expanded(
            child: Btn('Open', kind: BtnKind.secondary, onPressed: () => _go(s['claimId'] != null ? '/claims/${s['claimId']}' : '/expenses/${s['expenseId']}')),
          ),
          const SizedBox(width: 10),
          Expanded(child: Btn('Change', kind: BtnKind.text, onPressed: () => _go('/money/place?type=${s['sourceType']}&id=${s['sourceId']}&role=${s['role']}'))),
        ]),
      ],
    ]);
  }

  static String _sharedStatus(String? s) => switch (s ?? '') {
        'CONFIRMED' => 'confirmed',
        'AWAITING_CONFIRMATION' => 'waiting to be confirmed',
        'NOT_RECEIVED' => 'not received yet',
        'WITHDRAWN' => 'cancelled',
        'REVERSED' => 'confirmation undone',
        'POSTED' => 'posted',
        'VOIDED' => 'bill cancelled',
        final x when x.startsWith('AMOUNT_DIFFERS') => 'a different amount arrived',
        final x => x.toLowerCase().replaceAll('_', ' '),
      };
}

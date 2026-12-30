import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'money_common.dart';

/// "Quick add": the fastest way to record money. One sheet: Spent or Got, the amount on a big keypad, a category,
/// Save. No setup first: if My Money is off or has no account yet, it is switched on with a "Cash in hand" account
/// (balance not asked; it can be set later). Everything stays private to the person.
///
/// Returns true when something was saved.
Future<bool> showQuickAdd(BuildContext context, {bool income = false}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: false,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (c) => _QuickAddSheet(income: income),
  );
  return saved == true;
}

class _QuickAddSheet extends StatefulWidget {
  const _QuickAddSheet({required this.income});
  final bool income;

  @override
  State<_QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<_QuickAddSheet> {
  static const _lastAccountKey = 'money.quick.account';
  late bool income = widget.income;
  String digits = ''; // rupees typed, as digits with at most one dot
  String? category;
  final note = TextEditingController();
  bool noteOpen = false;
  List<Map> accounts = [];
  int? account;
  bool busy = false;
  String? error;
  final requestId = const Uuid().v4();

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final s = await MoneyStatus.load(apiOf(context));
      final list = ((s['accounts'] as List?) ?? const []).cast<Map>();
      final last = (await SharedPreferences.getInstance()).getInt(_lastAccountKey);
      if (!mounted) return;
      setState(() {
        accounts = list;
        account = list.any((a) => a['id'] == last) ? last : (list.isEmpty ? null : (list.first['id'] as num).toInt());
      });
    } catch (_) {
      // Offline or off: saving will set things up.
    }
  }

  int? get paisa {
    if (digits.isEmpty) return null;
    final v = double.tryParse(digits);
    if (v == null || v <= 0) return null;
    return (v * 100).round();
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      error = null;
      if (k == '⌫') {
        if (digits.isNotEmpty) digits = digits.substring(0, digits.length - 1);
      } else if (k == '.') {
        if (!digits.contains('.')) digits = digits.isEmpty ? '0.' : '$digits.';
      } else {
        final dot = digits.indexOf('.');
        if (dot >= 0 && digits.length - dot > 2) return; // two decimals at most
        if (dot < 0 && digits.replaceAll('.', '').length >= 9) return; // up to 99,99,99,999
        digits = digits == '0' ? k : '$digits$k';
      }
    });
  }

  String get _shown {
    if (digits.isEmpty) return '0';
    final parts = digits.split('.');
    final whole = int.tryParse(parts[0]) ?? 0;
    final w = rupeesInput(whole * 100).split('.').first;
    return parts.length > 1 ? '$w.${parts[1]}' : w;
  }

  Future<void> _save() async {
    final p = paisa;
    if (p == null) {
      setState(() => error = 'Type an amount');
      return;
    }
    final cat = category ?? (income ? 'OTHER_INCOME' : 'OTHER');
    setState(() {
      busy = true;
      error = null;
    });
    final api = apiOf(context);
    try {
      var acc = account;
      if (acc == null) {
        // First time: switch My Money on with a simple cash account. The balance can be set later.
        final s = await MoneyStatus.load(api, force: true);
        if (s['enabled'] != true) await api.post('/api/me/money/enable', {});
        final existing = ((s['accounts'] as List?) ?? const []).cast<Map>();
        if (existing.isNotEmpty) {
          acc = (existing.first['id'] as num).toInt();
        } else {
          final a = await api.post('/api/me/money/accounts', {
            'clientRequestId': '$requestId-cash',
            'name': 'Cash in hand',
            'type': 'CASH',
            'spendable': true,
          }) as Map;
          acc = (a['id'] as num).toInt();
        }
      }
      await api.post('/api/me/money/transactions', {
        'clientRequestId': requestId,
        'kind': income ? 'INCOME' : 'EXPENSE',
        'accountId': acc,
        'amountMinor': p,
        'currency': 'NPR',
        'categoryId': cat,
        'payee': '',
        'note': note.text.trim(),
      });
      (await SharedPreferences.getInstance()).setInt(_lastAccountKey, acc);
      MoneyStatus.invalidate();
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      toast(context, '${income ? 'Got' : 'Spent'} ${npr(p)} · ${categoryOf(cat).$1}');
      Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = 'Couldn\'t save. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = income ? const Color(0xFF12B76A) : const Color(0xFFE5484D);
    final cats = income ? incomeCategories : spendingCategories;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Container(
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 12),
            // Spent | Got
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  for (final (v, label) in [(false, 'Spent'), (true, 'Got money')])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          income = v;
                          category = null;
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: income == v ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: income == v ? const [BoxShadow(color: Color(0x14101828), blurRadius: 8, offset: Offset(0, 2))] : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(label, style: T.body.copyWith(fontWeight: FontWeight.w800, color: income == v ? (v ? const Color(0xFF12B76A) : const Color(0xFFE5484D)) : C.text2)),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            // The amount
            Semantics(
              label: 'Amount $_shown rupees',
              child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text('रू ', style: T.t2.copyWith(color: accent)),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 90),
                  child: Text(_shown, key: ValueKey(_shown), style: T.amt.copyWith(fontSize: 44, fontWeight: FontWeight.w800, color: digits.isEmpty ? C.text3 : C.text, letterSpacing: -0.5)),
                ),
              ]),
            ),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(error!, style: T.cap.copyWith(color: C.err, fontWeight: FontWeight.w700))),
            const SizedBox(height: 10),
            // Categories
            SizedBox(
              height: 78,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: cats.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (c, i) {
                  final id = cats[i];
                  final (label, icon, color) = categoryOf(id);
                  final on = category == id;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => category = on ? null : id);
                    },
                    child: SizedBox(
                      width: 66,
                      child: Column(children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: on ? color : C.tint(color, 0.12),
                            shape: BoxShape.circle,
                            boxShadow: on ? [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))] : null,
                          ),
                          child: Icon(icon, size: 22, color: on ? Colors.white : color),
                        ),
                        const SizedBox(height: 4),
                        Text(label.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 11.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? C.text : C.text2)),
                      ]),
                    ),
                  );
                },
              ),
            ),
            // Account (only when there's a choice) and note
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Row(children: [
                if (accounts.length > 1)
                  Expanded(
                    child: SizedBox(
                      height: 36,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final a in accounts)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              label: Text('${a['name']}'),
                              selected: account == a['id'],
                              selectedColor: C.tint(MC.brand, 0.15),
                              labelStyle: T.cap.copyWith(fontWeight: FontWeight.w800, color: account == a['id'] ? MC.brand : C.text2),
                              onSelected: (_) => setState(() => account = (a['id'] as num).toInt()),
                            ),
                          ),
                      ]),
                    ),
                  )
                else
                  Expanded(child: Text(accounts.isEmpty ? 'Saved to Cash in hand · only you can see it' : 'From ${accounts.first['name']} · only you can see it', style: T.cap.copyWith(fontSize: 12))),
                TextButton.icon(
                  onPressed: () => setState(() => noteOpen = !noteOpen),
                  icon: Icon(noteOpen ? Icons.notes_rounded : Icons.edit_note_rounded, size: 18),
                  label: const Text('Note'),
                ),
              ]),
            ),
            if (noteOpen)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: TextField(
                  controller: note,
                  autofocus: true,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'e.g. Momo with Ram', counterText: '', isDense: true),
                ),
              ),
            // Keypad (hidden while typing a note, so the keyboard has room)
            if (bottom == 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Column(children: [
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                    ['.', '0', '⌫'],
                  ])
                    Row(children: [
                      for (final k in row)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Material(
                              color: C.bg,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _key(k),
                                onLongPress: k == '⌫' ? () => setState(() => digits = '') : null,
                                child: SizedBox(
                                  height: 52,
                                  child: Center(
                                    child: k == '⌫'
                                        ? Icon(Icons.backspace_outlined, size: 22, color: C.text2)
                                        : Text(k, style: T.t2.copyWith(fontSize: 24, fontWeight: FontWeight.w700)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ]),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(children: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context, false);
                    context.push('/money/add');
                  },
                  child: const Text('More options'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: accent, minimumSize: const Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                    onPressed: busy ? null : _save,
                    child: busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                        : Text(paisa == null ? 'Save' : 'Save ${npr(paisa)}', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

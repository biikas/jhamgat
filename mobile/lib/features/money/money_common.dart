import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// My Money's own hue: deep indigo, so private screens never look like shared group money.
class MC {
  static const brand = Color(0xFF3B5BDB);
  static const brandDeep = Color(0xFF243B9C);
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1E2F86), Color(0xFF3B5BDB), Color(0xFF5C7CFA)],
  );
}

/// Cached "is My Money on, and which accounts" for pickers and the Dashboard card.
class MoneyStatus {
  static Map<String, dynamic>? _cached;
  static DateTime? _at;

  static Future<Map<String, dynamic>> load(Api api, {bool force = false}) async {
    if (!force && _cached != null && _at != null && DateTime.now().difference(_at!) < const Duration(seconds: 20)) return _cached!;
    _cached = Map<String, dynamic>.from(await api.get('/api/me/money') as Map);
    _at = DateTime.now();
    return _cached!;
  }

  /// Call after any My Money write so pickers and the Dashboard show fresh balances.
  static void invalidate() => _cached = null;

  static bool hide(Map? status) => status?['profile']?['hideAmounts'] == true;
}

/// Amount text that respects "hide amounts" (a display preference only).
String money(num? paisa, {bool hide = false}) => hide ? 'NPR ••••' : npr(paisa);

/// Signed amount: "+ NPR 500" / "− NPR 500".
String signed(num paisa, {bool hide = false}) {
  if (hide) return 'NPR ••••';
  if (paisa == 0) return npr(0);
  return paisa > 0 ? '+ ${npr(paisa)}' : '− ${npr(-paisa)}';
}

// ---------------------------------------------------------------- vocabulary

const accountTypes = [('CASH', 'Cash', Icons.payments_rounded), ('BANK', 'Bank', Icons.account_balance_rounded), ('WALLET', 'Wallet', Icons.account_balance_wallet_rounded)];

/// (label, icon, colour) for spending and income categories. Ids are stable on the server.
const categories = <String, (String, IconData, Color)>{
  'FOOD': ('Food', Icons.restaurant_rounded, Color(0xFFFF6B3D)),
  'TRANSPORT': ('Transport', Icons.directions_bus_rounded, Color(0xFF0BA5EC)),
  'SHOPPING': ('Shopping', Icons.shopping_bag_rounded, Color(0xFFE6399B)),
  'BILLS': ('Bills', Icons.receipt_rounded, Color(0xFF2F6BFF)),
  'HOME': ('Rent & home', Icons.home_rounded, Color(0xFF7A5AF8)),
  'HEALTH': ('Health', Icons.favorite_rounded, Color(0xFFE5174B)),
  'EDUCATION': ('Education', Icons.school_rounded, Color(0xFF0A8F78)),
  'ENTERTAINMENT': ('Fun & outings', Icons.celebration_rounded, Color(0xFFF5A300)),
  'TRAVEL': ('Travel', Icons.flight_takeoff_rounded, Color(0xFF16A34A)),
  'GIFT': ('Gifts', Icons.card_giftcard_rounded, Color(0xFFD946EF)),
  'PERSONAL': ('Personal care', Icons.spa_rounded, Color(0xFF14B8A6)),
  'OTHER': ('Other', Icons.more_horiz_rounded, Color(0xFF5B6475)),
  'SALARY': ('Salary', Icons.work_rounded, Color(0xFF12B76A)),
  'BUSINESS': ('Business', Icons.storefront_rounded, Color(0xFF0BA5EC)),
  'ALLOWANCE': ('Allowance', Icons.volunteer_activism_rounded, Color(0xFF7A5AF8)),
  'BONUS': ('Bonus', Icons.emoji_events_rounded, Color(0xFFF5A300)),
  'OTHER_INCOME': ('Other income', Icons.savings_rounded, Color(0xFF0A8F78)),
};

const spendingCategories = ['FOOD', 'TRANSPORT', 'SHOPPING', 'BILLS', 'HOME', 'HEALTH', 'EDUCATION', 'ENTERTAINMENT', 'TRAVEL', 'GIFT', 'PERSONAL', 'OTHER'];
const incomeCategories = ['SALARY', 'BUSINESS', 'ALLOWANCE', 'BONUS', 'OTHER_INCOME'];

(String, IconData, Color) categoryOf(String? id) => categories[id] ?? categories['OTHER']!;

/// Wallet and bank names offered when adding an account (logos for the wallets people use in Nepal).
const institutionSuggestions = {
  'WALLET': ['eSewa', 'Khalti', 'IME Pay'],
  'BANK': ['Nabil Bank', 'NIC Asia', 'Global IME', 'NMB Bank', 'Himalayan Bank', 'Everest Bank'],
  'CASH': <String>[],
};

/// Icon and colour for one row of the journal.
(IconData, Color) kindLook(Map t) {
  final kind = t['kind'];
  if (t['linked'] == true) {
    return t['direction'] == 'IN' ? (Icons.call_received_rounded, C.owed) : (Icons.groups_rounded, C.groups);
  }
  return switch (kind) {
    'EXPENSE' => (categoryOf(t['categoryId']).$2, categoryOf(t['categoryId']).$3),
    'INCOME' => (categoryOf(t['categoryId']).$2, C.owed),
    'TRANSFER' => (Icons.swap_horiz_rounded, MC.brand),
    'OPENING' => (Icons.flag_rounded, C.text2),
    'BORROW' || 'LEND' || 'DEBT_REPAYMENT' => (Icons.handshake_rounded, const Color(0xFFD97706)),
    'EXPENSE_REFUND' => (Icons.undo_rounded, C.owed),
    'BALANCE_ADJUSTMENT' => (Icons.tune_rounded, C.text2),
    'GROUP_FUNDING' || 'GROUP_REPAYMENT' || 'GROUP_REFUND' => (Icons.groups_rounded, C.groups),
    _ => (Icons.receipt_long_rounded, C.text2),
  };
}

String whenLabel(dynamic iso) {
  final d = iso is DateTime ? iso : DateTime.tryParse(iso?.toString() ?? '');
  if (d == null) return '';
  final l = d.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(l.year, l.month, l.day);
  final time = DateFormat('h:mm a').format(l);
  if (day == today) return 'Today, $time';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $time';
  return DateFormat(l.year == now.year ? 'd MMM, h:mm a' : 'd MMM y').format(l);
}

/// "today", "3 days ago": how fresh a balance check is.
String agoLabel(dynamic iso) {
  final d = DateTime.tryParse(iso?.toString() ?? '');
  if (d == null) return 'never';
  final days = DateTime.now().difference(d.toLocal()).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  return '$days days ago';
}

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial, {DateTime? first}) async {
  final now = DateTime.now();
  final d = await showDatePicker(context: context, initialDate: initial, firstDate: first ?? now.subtract(const Duration(days: 366)), lastDate: now);
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  final v = DateTime(d.year, d.month, d.day, t?.hour ?? initial.hour, t?.minute ?? initial.minute);
  return v.isAfter(now) ? now : v;
}

/// Tells the person what happened in My Money after a shared bill or payment action, if anything.
void showMoneyResult(BuildContext context, dynamic result, {String? fallback}) {
  final r = result is Map ? result['myMoney'] : null;
  if (r is Map && r['message'] != null) {
    MoneyStatus.invalidate();
    toast(context, [?fallback, r['message'].toString()].join(' '));
  } else if (fallback != null) {
    toast(context, fallback);
  }
}

// ---------------------------------------------------------------- widgets

/// Account badge: the wallet's own logo when known, otherwise a coloured icon for the account type.
class AccountIcon extends StatelessWidget {
  const AccountIcon(this.account, {super.key, this.size = 40});
  final Map account;
  final double size;

  @override
  Widget build(BuildContext context) {
    final inst = account['institution']?.toString();
    if (inst != null && PayProvider.of(inst).asset != null) return ProviderLogo(inst, size: size);
    final (icon, color) = switch (account['type']) {
      'CASH' => (Icons.payments_rounded, const Color(0xFF16A34A)),
      'WALLET' => (Icons.account_balance_wallet_rounded, const Color(0xFF9333EA)),
      _ => (Icons.account_balance_rounded, MC.brand),
    };
    return IconBadge(icon, color: color, size: size, filled: true);
  }
}

/// "NPR" amount input with strict parsing (commas allowed, at most two decimals).
class AmountField extends StatelessWidget {
  const AmountField({super.key, required this.controller, required this.label, this.helper, this.onChanged, this.allowNegative = false, this.autofocus = false});
  final TextEditingController controller;
  final String label;
  final String? helper;
  final ValueChanged<String>? onChanged;
  final bool allowNegative;
  final bool autofocus;

  /// Plain amounts ("1,250.50") or simple sums like "120+80×2" (a built-in calculator).
  static int? parse(String text, {bool allowNegative = false}) {
    final t = text.trim();
    if (RegExp(r'[0-9.,][+\-×÷*/xX]').hasMatch(t)) return calc(t);
    if (allowNegative && (t.startsWith('-') || t.startsWith('−'))) {
      final v = parsePaisa(t.substring(1));
      return v == null ? null : -v;
    }
    return parsePaisa(t);
  }

  /// Evaluates + − × ÷ with normal precedence; numbers are rupees, the result is paisa. Null if malformed.
  static int? calc(String text) {
    final src = text.replaceAll(',', '').replaceAll(' ', '').replaceAll('x', '×').replaceAll('X', '×').replaceAll('*', '×').replaceAll('/', '÷').replaceAll('−', '-');
    final m = RegExp(r'^(\d+(?:\.\d+)?)((?:[+\-×÷]\d+(?:\.\d+)?)*)$').firstMatch(src);
    if (m == null) return null;
    final tokens = RegExp(r'([+\-×÷])(\d+(?:\.\d+)?)').allMatches(m.group(2)!).map((x) => (x.group(1)!, double.parse(x.group(2)!))).toList();
    double total = 0, term = double.parse(m.group(1)!);
    for (final (op, v) in tokens) {
      switch (op) {
        case '×':
          term *= v;
        case '÷':
          if (v == 0) return null;
          term /= v;
        default:
          total += term;
          term = op == '-' ? -v : v;
      }
    }
    total += term;
    if (total.isNaN || total.isInfinite || total <= 0 || total > 99999999999) return null;
    return (total * 100).round();
  }

  static bool isExpression(String t) => RegExp(r'[0-9.,][+\-×÷*/xX]').hasMatch(t.trim());

  @override
  Widget build(BuildContext context) {
    final v = parse(controller.text, allowNegative: allowNegative);
    final invalid = controller.text.trim().isNotEmpty && v == null;
    final expr = isExpression(controller.text) && v != null;
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: TextInputType.numberWithOptions(decimal: true, signed: allowNegative),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,+\-×÷*/xX −]'))],
      style: T.amt.copyWith(fontSize: 24),
      decoration: InputDecoration(
        labelText: label,
        prefixText: 'NPR ',
        helperText: expr ? '= ${npr(v)}' : helper,
        helperStyle: expr ? T.amt.copyWith(fontSize: 14, color: MC.brandDeep) : null,
        helperMaxLines: 3,
        errorText: invalid ? 'Use numbers like 1,250 or 1250.50' : null,
      ),
      onChanged: onChanged,
    );
  }
}

/// Optional "Record in My Money" choice inside a shared bill or payment screen. Invisible unless the
/// person has turned My Money on. Their choice affects only their own private records.
class MoneyAccountField extends StatefulWidget {
  const MoneyAccountField({super.key, required this.onChanged, required this.direction, this.amount, this.ownShare});

  /// Selected account id, or null for "don't record".
  final ValueChanged<int?> onChanged;

  /// 'OUT' (money leaving you) or 'IN' (money reaching you).
  final String direction;
  final int? amount;

  /// For a bill you paid: your own part of it (the only part that counts as your spending).
  final int? ownShare;

  @override
  State<MoneyAccountField> createState() => _MoneyAccountFieldState();
}

class _MoneyAccountFieldState extends State<MoneyAccountField> {
  Map<String, dynamic>? status;
  int? selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await MoneyStatus.load(apiOf(context));
      if (!mounted || s['enabled'] != true) return;
      final accounts = (s['accounts'] as List?) ?? [];
      if (accounts.isEmpty) return;
      final def = (s['profile']?['defaultAccountId'] as num?)?.toInt();
      final ids = accounts.map((a) => (a['id'] as num).toInt()).toList();
      setState(() {
        status = s;
        selected = ids.contains(def) ? def : ids.first;
      });
      widget.onChanged(selected);
    } catch (_) {
      // My Money is optional: if it can't load, the shared action works exactly as before.
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = status;
    if (s == null) return const SizedBox.shrink();
    final accounts = (s['accounts'] as List).cast<Map>();
    final out = widget.direction == 'OUT';
    return AppCard(color: const Color(0xFFF0F3FF), children: [
      Row(children: [
        const Icon(Icons.lock_rounded, size: 17, color: MC.brand),
        const SizedBox(width: 8),
        Expanded(child: Text('Record in My Money', style: T.body.copyWith(fontWeight: FontWeight.w800, color: MC.brandDeep))),
        Text('Private to you', style: T.cap.copyWith(fontSize: 12)),
      ]),
      Text(out ? 'Which of your accounts did it leave?' : 'Which of your accounts did it reach?', style: T.cap),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final a in accounts)
          ChoiceChip(
            avatar: AccountIcon(a, size: 22),
            label: Text(a['name']),
            selected: selected == (a['id'] as num).toInt(),
            onSelected: (_) {
              setState(() => selected = (a['id'] as num).toInt());
              widget.onChanged(selected);
            },
          ),
        ChoiceChip(
          label: const Text('Don\'t record'),
          selected: selected == null,
          onSelected: (_) {
            setState(() => selected = null);
            widget.onChanged(null);
          },
        ),
      ]),
      if (selected == null)
        Text('It will wait in My Money until you place it.', style: T.cap.copyWith(fontSize: 12))
      else if (widget.amount != null && widget.amount! > 0)
        Text(
            '${money(widget.amount)} ${out ? 'leaves' : 'reaches'} ${accounts.firstWhere((a) => (a['id'] as num).toInt() == selected)['name']}.'
            '${widget.ownShare != null ? ' Your own cost is ${money(widget.ownShare)}; only that counts as spending.' : ''}',
            style: T.cap.copyWith(fontSize: 12, color: MC.brandDeep)),
    ]);
  }
}

/// Bottom sheet: pick one of your accounts (or "don't record"). Returns (chosen, accountId).
Future<(bool, int?)> askMoneyAccount(BuildContext context, {required String title, required String body, required String action, required String direction}) async {
  Map<String, dynamic>? s;
  try {
    s = await MoneyStatus.load(apiOf(context));
  } catch (_) {}
  if (!context.mounted) return (false, null);
  final enabled = s?['enabled'] == true && ((s?['accounts'] as List?) ?? []).isNotEmpty;
  if (!enabled) {
    final ok = await confirmDialog(context, title: title, body: body, confirm: action);
    return (ok, null);
  }
  int? chosen;
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (c) => StatefulBuilder(builder: (c, setS) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: T.t2),
          const Gap(6),
          Text(body, style: T.cap),
          const Gap(14),
          MoneyAccountField(direction: direction, onChanged: (v) => setS(() => chosen = v)),
          const Gap(14),
          Btn(action, onPressed: () => Navigator.pop(c, true)),
          Btn('Cancel', kind: BtnKind.text, onPressed: () => Navigator.pop(c, false)),
        ]),
      );
    }),
  );
  return (r == true, chosen);
}


/// Calculator keys under an amount field: + − × ÷ and clear.
class CalcKeys extends StatelessWidget {
  const CalcKeys({super.key, required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;

  void _put(String k) {
    if (k == 'C') {
      controller.clear();
    } else if (k == '=') {
      final v = AmountField.parse(controller.text);
      if (v != null) controller.text = rupeesInput(v);
    } else {
      controller.text = controller.text.trim() + k;
    }
    controller.selection = TextSelection.collapsed(offset: controller.text.length);
    onChanged();
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final k in const ['+', '−', '×', '÷', '=', 'C'])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Material(
                color: k == '=' ? MC.brand : const Color(0xFFEFF2FF),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _put(k),
                  child: SizedBox(
                    height: 40,
                    child: Center(child: Text(k, style: T.t2.copyWith(color: k == '=' ? Colors.white : MC.brandDeep))),
                  ),
                ),
              ),
            ),
          ),
      ]);
}

/// ‹ October 2026 › with future months disabled.
class MonthBar extends StatelessWidget {
  const MonthBar({super.key, required this.month, required this.onChanged, this.yearOnly = false, this.trailing});
  final DateTime month;
  final ValueChanged<DateTime> onChanged;
  final bool yearOnly;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final next = yearOnly ? DateTime(month.year + 1) : DateTime(month.year, month.month + 1);
    return Row(children: [
      IconButton(
        tooltip: yearOnly ? 'Previous year' : 'Previous month',
        icon: const Icon(Icons.chevron_left_rounded),
        onPressed: () => onChanged(yearOnly ? DateTime(month.year - 1) : DateTime(month.year, month.month - 1)),
      ),
      Expanded(child: Text(yearOnly ? '${month.year}' : DateFormat('MMMM y').format(month), textAlign: TextAlign.center, style: T.t2)),
      IconButton(
        tooltip: yearOnly ? 'Next year' : 'Next month',
        icon: const Icon(Icons.chevron_right_rounded),
        onPressed: next.isAfter(now) ? null : () => onChanged(next),
      ),
      ?trailing,
    ]);
  }
}

/// Donut of (value, colour) parts with a label in the middle.
class Donut extends StatelessWidget {
  const Donut({super.key, required this.parts, required this.center, this.size = 190});
  final List<(double, Color)> parts;
  final Widget center;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => CustomPaint(size: Size.square(size), painter: _DonutPainter(parts, t)),
          ),
          center,
        ]),
      );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.parts, this.t);
  final List<(double, Color)> parts;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<double>(0, (a, p) => a + p.$1);
    final stroke = size.width * 0.16;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = const Color(0xFFEEF0F6);
    canvas.drawArc(rect, 0, math.pi * 2, false, bg);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final (v, c) in parts) {
      final sweep = (v / total) * math.pi * 2 * t;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = c;
      canvas.drawArc(rect, start, math.max(0, sweep - 0.02), false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.t != t || old.parts != parts;
}

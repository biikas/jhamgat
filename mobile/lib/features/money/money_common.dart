import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/bs.dart';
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

/// Signed amount: "+NPR 500" / "−NPR 500" (a true minus sign, close up, like a bank statement).
String signed(num paisa, {bool hide = false}) {
  if (hide) return 'NPR ••••';
  if (paisa == 0) return npr(0);
  return paisa > 0 ? '+${npr(paisa)}' : '−${npr(-paisa)}';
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

/// Banks and wallets in Nepal, offered in the account-name dropdown. Anything else can be typed in.
const nepalBanks = [
  'Nabil Bank', 'NIC Asia Bank', 'Global IME Bank', 'Nepal Investment Mega Bank', 'NMB Bank', 'Himalayan Bank', 'Everest Bank',
  'Standard Chartered Bank Nepal', 'Nepal SBI Bank', 'Machhapuchchhre Bank', 'Kumari Bank', 'Laxmi Sunrise Bank', 'Siddhartha Bank',
  'Citizens Bank International', 'Prime Commercial Bank', 'Prabhu Bank', 'Sanima Bank', 'Agricultural Development Bank',
  'Rastriya Banijya Bank', 'Nepal Bank', 'Garima Bikas Bank', 'Muktinath Bikas Bank', 'Jyoti Bikas Bank', 'Shangrila Development Bank',
  'Lumbini Bikas Bank', 'Kamana Sewa Bikas Bank', 'Mahalaxmi Bikas Bank', 'Shine Resunga Development Bank', 'Excel Development Bank',
  'Green Development Bank', 'Corporate Development Bank', 'Saptakoshi Development Bank', 'Sindhu Bikas Bank',
  'Cooperative (Sahakari)', 'Microfinance',
];
const nepalWallets = ['eSewa', 'Khalti', 'IME Pay', 'ConnectIPS', 'Fonepay', 'Namaste Pay', 'MyPay', 'CellPay', 'Prabhu Pay', 'QPay'];

List<String> institutionsFor(String type) => type == 'WALLET' ? nepalWallets : type == 'BANK' ? nepalBanks : const [];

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

/// "Today, 11:34 AM", "Yesterday, 9:02 PM", "4 Kartik, 11:34 AM" (Nepali calendar; year shown when different).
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
  final sameYear = bsOf(l).year == bsOf(now).year;
  return sameYear ? '${bsDate(l)}, $time' : bsDate(l, withYear: true);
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

/// Date (Nepali calendar) then time; never in the future.
Future<DateTime?> pickDateTime(BuildContext context, DateTime initial, {DateTime? first}) => pickBsDateTime(context, initial, first: first);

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
    if (RegExp(r'[0-9.,][+\-−×÷*/xX]').hasMatch(t)) return calc(t);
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

  static bool isExpression(String t) => RegExp(r'[0-9.,][+\-−×÷*/xX]').hasMatch(t.trim());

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
  const MoneyAccountField({super.key, required this.onChanged, required this.direction, this.amount, this.ownShare, this.method});

  /// Selected account id, or null for "don't record".
  final ValueChanged<int?> onChanged;

  /// 'OUT' (money leaving you) or 'IN' (money reaching you).
  final String direction;
  final int? amount;

  /// For a bill you paid: your own part of it (the only part that counts as your spending).
  final int? ownShare;

  /// How the money moved ('CASH', 'QR', 'WALLET', 'BANK_TRANSFER'…), when known: picks a matching account
  /// (cash for cash, not cash for a QR) until the person picks one themselves.
  final String? method;

  @override
  State<MoneyAccountField> createState() => _MoneyAccountFieldState();
}

class _MoneyAccountFieldState extends State<MoneyAccountField> {
  Map<String, dynamic>? status;
  int? selected;
  bool touched = false; // the person picked an account themselves

  /// The account to suggest for [method]: the default if it fits, else the first that fits, else none
  /// ("Don't record") rather than recording a QR payment as cash leaving your pocket.
  int? _suggest(List accounts, int? def) {
    final m = widget.method;
    final ids = accounts.map((a) => (a['id'] as num).toInt()).toList();
    final fallback = ids.contains(def) ? def : ids.first;
    if (m == null || m == 'OTHER') return fallback;
    bool fits(Map a) => m == 'CASH' ? a['type'] == 'CASH' : a['type'] != 'CASH';
    final defAcc = accounts.cast<Map>().where((a) => (a['id'] as num).toInt() == def).firstOrNull;
    if (defAcc != null && fits(defAcc)) return def;
    final any = accounts.cast<Map>().where(fits).firstOrNull;
    return any == null ? null : (any['id'] as num).toInt();
  }

  @override
  void didUpdateWidget(MoneyAccountField old) {
    super.didUpdateWidget(old);
    final s = status;
    if (s == null || touched || old.method == widget.method) return;
    final next = _suggest((s['accounts'] as List), (s['profile']?['defaultAccountId'] as num?)?.toInt());
    if (next == selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => selected = next);
      widget.onChanged(next);
    });
  }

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
      setState(() {
        status = s;
        selected = _suggest(accounts, def);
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
    return AppCard(color: C.lt(0xFFF0F3FF), children: [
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
              setState(() {
              touched = true;
              selected = (a['id'] as num).toInt();
            });
              widget.onChanged(selected);
            },
          ),
        ActionChip(
          avatar: const Icon(Icons.add_rounded, size: 18),
          label: const Text('New account'),
          onPressed: () async {
            final a = await showNewAccountSheet(context);
            if (a == null || !mounted) return;
            MoneyStatus.invalidate();
            await _load();
            setState(() {
              touched = true;
              selected = (a['id'] as num).toInt();
            });
            widget.onChanged(selected);
          },
        ),
        ChoiceChip(
          label: const Text('Don\'t record'),
          selected: selected == null,
          onSelected: (_) {
            setState(() {
              touched = true;
              selected = null;
            });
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
                color: k == '=' ? MC.brand : C.lt(0xFFEFF2FF),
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

/// ‹ Kartik 2083 › (Nepali months; future months disabled). In year mode: ‹ 2083 ›.
class MonthBar extends StatelessWidget {
  const MonthBar({super.key, required this.month, required this.onChanged, this.yearOnly = false, this.trailing});
  final BsMonth month;
  final ValueChanged<BsMonth> onChanged;
  final bool yearOnly;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final now = BsMonth.current();
    final next = yearOnly ? BsMonth(month.year + 1, 1) : month.next;
    return Row(children: [
      IconButton(
        tooltip: yearOnly ? 'Previous year' : 'Previous month',
        icon: const Icon(Icons.chevron_left_rounded),
        onPressed: () => onChanged(yearOnly ? BsMonth(month.year - 1, 1) : month.prev),
      ),
      Expanded(
        child: Column(children: [
          Text(yearOnly ? '${month.year} BS' : month.label, textAlign: TextAlign.center, style: T.t2),
          Text(yearOnly ? '${BsMonth(month.year, 1).startAd.year}–${BsMonth(month.year, 12).endAd.year}' : month.adSpan,
              style: T.cap.copyWith(fontSize: 11.5)),
        ]),
      ),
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
      ..color = C.lt(0xFFEEF0F6);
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


// ---------------------------------------------------------------- accounts: name dropdown, quick create, picker

/// Bank or wallet name: pick from the list or type your own.
class InstitutionField extends StatefulWidget {
  const InstitutionField({super.key, required this.type, required this.controller, this.onChanged, this.label});
  final String type;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String? label;

  @override
  State<InstitutionField> createState() => _InstitutionFieldState();
}

class _InstitutionFieldState extends State<InstitutionField> {
  final focus = FocusNode();

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type, onChanged = widget.onChanged, label = widget.label;
    final options = institutionsFor(type);
    return RawAutocomplete<String>(
      textEditingController: widget.controller,
      focusNode: focus,
      optionsBuilder: (v) {
        final q = v.text.trim().toLowerCase();
        if (options.isEmpty) return const [];
        return q.isEmpty ? options : options.where((o) => o.toLowerCase().contains(q));
      },
      onSelected: (v) => onChanged?.call(v),
      fieldViewBuilder: (context, ctrl, focus, onSubmit) => TextField(
        controller: ctrl,
        focusNode: focus,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: label ?? (type == 'WALLET' ? 'Wallet' : type == 'BANK' ? 'Bank' : 'Name'),
          hintText: type == 'WALLET' ? 'Choose or type, e.g. eSewa' : type == 'BANK' ? 'Choose or type your bank' : 'e.g. Cash in hand',
          suffixIcon: options.isEmpty ? null : const Icon(Icons.arrow_drop_down_rounded),
        ),
        onChanged: onChanged,
      ),
      optionsViewBuilder: (context, onSelect, opts) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: 260, maxWidth: MediaQuery.of(context).size.width - 32),
            child: ListView(padding: const EdgeInsets.symmetric(vertical: 6), shrinkWrap: true, children: [
              for (final o in opts)
                ListTile(
                  dense: true,
                  leading: AccountIcon({'institution': o, 'type': type}, size: 28),
                  title: Text(o),
                  onTap: () => onSelect(o),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Quick "new account" sheet used wherever an account is chosen. Returns the created account, or null.
Future<Map?> showNewAccountSheet(BuildContext context, {String type = 'BANK', bool cashFirst = false}) {
  return showModalBottomSheet<Map>(
    context: context,
    isScrollControlled: true,
    builder: (c) => _NewAccountSheet(type: cashFirst ? 'CASH' : type),
  );
}

class _NewAccountSheet extends StatefulWidget {
  const _NewAccountSheet({required this.type});
  final String type;

  @override
  State<_NewAccountSheet> createState() => _NewAccountSheetState();
}

class _NewAccountSheetState extends State<_NewAccountSheet> {
  late String type = widget.type;
  late final name = TextEditingController(text: widget.type == 'CASH' ? 'Cash in hand' : '');
  final balance = TextEditingController();
  final requestId = const Uuid().v4();
  bool busy = false;
  String? error;

  int? get paisa => balance.text.trim().isEmpty ? 0 : AmountField.parse(balance.text, allowNegative: true);

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final n = name.text.trim();
      final known = [...nepalBanks, ...nepalWallets].where((x) => x.toLowerCase() == n.toLowerCase()).firstOrNull;
      final r = await apiOf(context).post('/api/me/money/accounts', {
        'clientRequestId': requestId,
        'name': n,
        'type': type,
        'institution': known,
        'openingBalanceMinor': paisa,
        'spendable': true,
      });
      MoneyStatus.invalidate();
      if (mounted) Navigator.pop(context, r as Map);
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('New account', style: T.t2),
            const SizedBox(height: 10),
            Seg<String>(
              color: MC.brand,
              options: [for (final (v, l, _) in accountTypes) (v, l == 'Cash' ? 'Cash in hand' : l)],
              value: type,
              onChanged: (v) => setState(() {
                type = v;
                name.text = v == 'CASH' ? 'Cash in hand' : '';
              }),
            ),
            const SizedBox(height: 12),
            InstitutionField(key: ValueKey(type), type: type, controller: name, onChanged: (_) => setState(() {})),
            AmountField(
              controller: balance,
              label: type == 'CASH' ? 'Cash you have right now' : 'Balance right now',
              allowNegative: true,
              helper: 'Zero is fine. This is your starting point, not income.',
              onChanged: (_) => setState(() {}),
            ),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Note(tone: Tone.err, text: error)),
            const SizedBox(height: 12),
            Btn('Add account', color: MC.brand, busy: busy, onPressed: name.text.trim().isNotEmpty && paisa != null ? _save : null),
          ]),
        ),
      );
}

/// "From: [logo] Nabil Bank · NPR 73,450 ▾": choose one of your accounts, or add one on the spot.
class AccountPickerField extends StatelessWidget {
  const AccountPickerField({super.key, required this.label, required this.accounts, required this.selected, required this.onPicked,
      this.exclude, this.hide = false, required this.onCreated});
  final String label;
  final List<Map> accounts;
  final int? selected;
  final int? exclude;
  final bool hide;
  final ValueChanged<int> onPicked;

  /// Called with a newly created account so the parent can refresh its list.
  final ValueChanged<Map> onCreated;

  @override
  Widget build(BuildContext context) {
    final a = accounts.where((x) => (x['id'] as num).toInt() == selected).firstOrNull;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => _open(context),
      children: [
        Row(children: [
          if (a != null) AccountIcon(a, size: 40) else const IconBadge(Icons.account_balance_wallet_outlined, color: MC.brand, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label.toUpperCase(), style: T.lab.copyWith(fontSize: 11)),
              Text(a == null ? 'Choose an account' : a['name'], style: T.body.copyWith(fontWeight: FontWeight.w800)),
              if (a != null) Text('Balance ${money(a['balance'], hide: hide)}', style: T.cap.copyWith(fontSize: 12)),
            ]),
          ),
          Icon(Icons.expand_more_rounded, color: C.text2),
        ]),
      ],
    );
  }

  Future<void> _open(BuildContext context) async {
    final hasCash = accounts.any((x) => x['type'] == 'CASH');
    final r = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(label, style: T.t2)),
          for (final x in accounts.where((x) => (x['id'] as num).toInt() != exclude))
            ListTile(
              leading: AccountIcon(x, size: 36),
              title: Text(x['name'], style: T.body.copyWith(fontWeight: FontWeight.w700)),
              subtitle: Text(money(x['balance'], hide: hide), style: T.cap),
              trailing: (x['id'] as num).toInt() == selected ? const Icon(Icons.check_circle_rounded, color: MC.brand) : null,
              onTap: () => Navigator.pop(c, (x['id'] as num).toInt()),
            ),
          if (!hasCash)
            ListTile(
              leading: const IconBadge(Icons.payments_rounded, color: Color(0xFF16A34A), size: 36),
              title: const Text('Add cash in hand'),
              subtitle: const Text('Track the cash in your wallet or pocket'),
              onTap: () => Navigator.pop(c, 'CASH'),
            ),
          ListTile(
            leading: const IconBadge(Icons.add_rounded, color: MC.brand, size: 36),
            title: const Text('Add a bank or wallet account'),
            onTap: () => Navigator.pop(c, 'NEW'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (!context.mounted || r == null) return;
    if (r is int) {
      onPicked(r);
    } else {
      final created = await showNewAccountSheet(context, type: 'BANK', cashFirst: r == 'CASH');
      if (created != null) onCreated(created);
    }
  }
}

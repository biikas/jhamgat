import '../../core/money.dart';

/// Turns the text lines read from a bill photo (on the phone, by ML Kit) into items and totals,
/// and splits a scanned bill by who had what. Pure Dart, so it is unit-tested with sample bills.

/// One line of text as the recogniser found it, with its position on the photo.
class OcrLine {
  const OcrLine(this.text, this.left, this.top, this.right, this.bottom, {this.slope = 0});
  final String text;
  final double left, top, right, bottom;

  /// How much the line rises or falls per pixel across (from its corner points); a tilted photo tilts every line.
  final double slope;
  double get mid => (top + bottom) / 2;
  double get centre => (left + right) / 2;
  double get height => bottom - top;
}

class ScanItem {
  ScanItem(this.name, this.amount, {this.qty = 1, Set<int>? people}) : people = people ?? {};
  String name;
  int qty;

  /// Paisa, for the whole line (qty × rate).
  int amount;

  /// Who had it; shared items are split equally between them.
  final Set<int> people;
}

class ScannedBill {
  final items = <ScanItem>[];
  int serviceCharge = 0, vat = 0, discount = 0, roundOff = 0;
  int? subtotal, total;
  String? merchant;

  int get itemsTotal => items.fold(0, (a, i) => a + i.amount);

  /// The VAT and service charge printed are already inside the prices (common on Nepali shop bills): the items
  /// less any discount make the total, and adding the charges again would not.
  bool get chargesIncluded {
    final t = total;
    if (t == null || serviceCharge + vat == 0) return false;
    return (itemsTotal - discount + roundOff - t).abs() <= 100 && (itemsTotal + serviceCharge + vat - discount + roundOff - t).abs() > 100;
  }

  int get extras => (chargesIncluded ? 0 : serviceCharge + vat) - discount + roundOff;

  /// The bill total: as printed, else worked out from the parts.
  int get grandTotal => total ?? (subtotal ?? itemsTotal) + extras;

  /// How far the items and charges are from the printed total (0 when they agree).
  int get mismatch => grandTotal - (itemsTotal + extras);
}

// Amounts: 360, 1,200, 1,20,000, 64.35. Not part of a word or percentage (500ml, 7UP, 13%).
final _amount = RegExp(r'(?<![\w.,])(\d{1,3}(?:,\d{2,3})+|\d+)(?:\.(\d{1,2}))?(?![\w%]|[.,]\d)');
final _letters = RegExp(r'[A-Za-z]{2,}');
// Line numbers before an item: "1 Momo", "1. Momo", "1). DORITOS".
final _serial = RegExp(r'^\s*\d{1,3}(?:\s*[.)\]:-]{1,3}\s*|\s+)(?=[A-Za-z])');

final _ignore = RegExp(
    r'\b(pan|vat\s*(no|reg|number)|reg(d|istration)?\.?\s*no|bill\s*(no|number|#)|invoice|inv\.?\s*no|date|time|'
    r'table|tbl|phone|ph\.?|tel|mobile|mob|cashier|waiter|steward|guest|pax|covers?|thank|visit|again|tender(ed)?|cash|change|'
    r'card|balance|in\s*words|rupees|only|counter|order\s*no|kot|bot|user|terminal|abbreviated|customer|address|e-?mail|www|'
    r'hs\s*code|hsn|barcode|sku|crm)\b',
    caseSensitive: false);
final _header = RegExp(r'\b(qty|quantity|rate|price|particulars?|description|items?|s\.?\s*n\.?)\b', caseSensitive: false);
final _discount = RegExp(r'\b(disc(ount)?|less)\b', caseSensitive: false);
final _service = RegExp(r'\b(service|svc|s\.?\s?c\.?)\b', caseSensitive: false);
final _vat = RegExp(r'\b(vat|tax|gst)\b', caseSensitive: false);
final _round = RegExp(r'\bround', caseSensitive: false);
final _subtotal = RegExp(r'\b(sub\s*-?\s*total|gross|taxable|total\s*before)\b', caseSensitive: false);
final _grand = RegExp(r'\b(grand\s*total|net\s*(amount|total|payable)|total\s*(amount|payable|due)|payable|amount\s*due)\b', caseSensitive: false);
final _total = RegExp(r'\btotal\b', caseSensitive: false);

/// Groups lines that sit at the same height into rows (a bill's name and amount columns are often read
/// as separate lines), left to right.
List<String> rowsOf(List<OcrLine> lines) {
  final kept = lines.where((l) => l.text.trim().isNotEmpty).toList();
  // Straighten a tilted photo: measure heights along the bill's own slope (the median of the longer lines).
  final slopes = [for (final l in kept) if (l.right - l.left > l.height * 3) l.slope]..sort();
  final tilt = slopes.isEmpty ? 0.0 : slopes[slopes.length ~/ 2];
  double level(OcrLine l) => l.mid - tilt * l.centre;
  final sorted = kept..sort((a, b) => level(a).compareTo(level(b)));
  final rows = <List<OcrLine>>[];
  for (final l in sorted) {
    final row = rows.isEmpty ? null : rows.last;
    if (row != null) {
      final h = row.map((x) => x.height).reduce((a, b) => a < b ? a : b);
      final mid = row.map(level).reduce((a, b) => a + b) / row.length;
      if ((level(l) - mid).abs() < h * 0.6) {
        row.add(l);
        continue;
      }
    }
    rows.add([l]);
  }
  return [
    for (final r in rows) (r..sort((a, b) => a.left.compareTo(b.left))).map((l) => l.text.trim()).join('  '),
  ];
}

bool _summary(String row) =>
    _discount.hasMatch(row) || _service.hasMatch(row) || _round.hasMatch(row) || _subtotal.hasMatch(row) || _grand.hasMatch(row) || _vat.hasMatch(row) || _total.hasMatch(row);

int _paisa(RegExpMatch m) => (parsePaisa(m.group(0)!) ?? 0);

ScannedBill parseBill(List<OcrLine> lines) => parseRows(rowsOf(lines));

const _nepaliDigits = '०१२३४५६७८९';

/// "३ १५०" → "3 150".
String _westernDigits(String s) => s.split('').map((c) {
      final i = _nepaliDigits.indexOf(c);
      return i < 0 ? c : '$i';
    }).join();

// Not charges: "Non Taxable Amount", "Tax Free", "Total Qty: 3.500", "Total Items 4".
final _notCharge = RegExp(r'\b(non[\s-]*taxable|tax[\s-]*free|exempt(ed)?|total\s*(qty|quantity|items?|item\s*count|pcs))\b', caseSensitive: false);

ScannedBill parseRows(List<String> input) {
  final rows = input.map(_westernDigits).toList();
  final bill = ScannedBill();
  final items = <ScanItem>[];
  var summaryStarted = false;
  // Lines above a "Qty / Rate / Amount" header are the address and phone, not items.
  final headerRow = rows.indexWhere((r) => _header.hasMatch(r) && !_amount.hasMatch(r));
  // With Qty / Rate columns every real item line has at least a quantity and an amount, so a line with one number
  // is the rest of a name that the camera misread ("CHILLI 75G," read as "CHILLI 758,").
  final columns = headerRow >= 0 && RegExp(r'\b(qty|quantity|rate)\b', caseSensitive: false).hasMatch(rows[headerRow]);
  for (var i = 0; i < rows.length; i++) {
    final raw = rows[i];
    final row = raw
        .replaceAll(RegExp(r'\b(rs|nrs|npr)\.?\s*', caseSensitive: false), '')
        .replaceAllMapped(RegExp(r'(?<=\s)[x×*]\s*(\d{1,2})\b', caseSensitive: false), (m) => ' ${m[1]}') // "Momo x2"
        // The camera sometimes reads a space into a number: "2,988. 85" or "2, 988.85" (a serial "1. 25" stays apart).
        .replaceAllMapped(RegExp(r'(\d{2,}|\d,\d{3})\.\s+(\d{2})(?=\s|$)'), (m) => '${m[1]}.${m[2]}')
        .replaceAllMapped(RegExp(r'(\d),\s+(\d{3}(?:\.\d{1,2})?)(?=\s|$)'), (m) => '${m[1]},${m[2]}')
        .trim();
    final nums = _amount.allMatches(row).toList();
    if (bill.merchant == null && nums.isEmpty && items.isEmpty && !summaryStarted && _letters.hasMatch(row) && !_ignore.hasMatch(row)) {
      bill.merchant = row.replaceAll(RegExp(r'\s{2,}'), ' ');
      continue;
    }
    if (nums.isEmpty || (columns && nums.length == 1 && !summaryStarted && i > headerRow && !_summary(row))) {
      // A long item name wraps onto the next line ("DORITOS SWEET" / "CHILLI 75G,").
      if (items.isNotEmpty && !summaryStarted && i > headerRow && _letters.hasMatch(row) && !_ignore.hasMatch(row) && !_header.hasMatch(row)) {
        final last = items.last;
        if (last.name.length < 40) last.name = '${last.name} ${row.replaceAll(RegExp(r'[\s,.;:]+$'), '').trim()}';
      }
      continue;
    }
    final last = _paisa(nums.last);
    final negative = row.substring(0, nums.last.start).trimRight().endsWith('-');

    // Totals and charges, checked before the ignore list ("VAT 13%" is a charge, "VAT No" is not).
    final isVatNumber = RegExp(r'\b(pan|vat\s*(no|reg|number))\b', caseSensitive: false).hasMatch(row);
    if (_notCharge.hasMatch(row)) {
      summaryStarted = summaryStarted || items.isNotEmpty;
      continue;
    }
    if (!isVatNumber) {
      if (_discount.hasMatch(row)) {
        bill.discount += last;
        summaryStarted = true;
        continue;
      }
      if (_service.hasMatch(row)) {
        bill.serviceCharge = last;
        summaryStarted = true;
        continue;
      }
      if (_round.hasMatch(row)) {
        bill.roundOff = negative ? -last : last;
        summaryStarted = true;
        continue;
      }
      if (_subtotal.hasMatch(row)) {
        // "Gross Amount" first; a later "Taxable Amount" is the same bill after discount and service charge.
        bill.subtotal ??= last;
        summaryStarted = true;
        continue;
      }
      if (_grand.hasMatch(row)) {
        bill.total = last;
        summaryStarted = true;
        continue;
      }
      if (_vat.hasMatch(row) && !_ignore.hasMatch(row)) {
        bill.vat = last;
        summaryStarted = true;
        continue;
      }
      if (_total.hasMatch(row)) {
        // A plain "Total" before any charges is the subtotal; after them it's the bill total.
        if (bill.serviceCharge == 0 && bill.vat == 0 && bill.subtotal == null && bill.total == null) {
          bill.subtotal = last;
        } else {
          bill.total = last;
        }
        summaryStarted = true;
        continue;
      }
    }
    if (summaryStarted || i < headerRow || _ignore.hasMatch(row) || isVatNumber) continue;

    // An item: a name, then numbers (qty, rate, amount); the last number is the line's amount.
    final cleaned = row.replaceFirst(_serial, '');
    final cNums = _amount.allMatches(cleaned).toList();
    if (cNums.isEmpty) continue;
    final name = cleaned.substring(0, cNums.first.start).replaceAll(RegExp(r'[\s.:\-x×*]+$'), '').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (!_letters.hasMatch(name) || last <= 0) continue;
    var qty = 1;
    final values = cNums.map(_paisa).toList();
    if (values.length >= 3) {
      final q = values[values.length - 3], r = values[values.length - 2];
      if (q % 100 == 0 && q > 0 && q <= 9900 && ((q ~/ 100) * r - last).abs() <= 100) qty = q ~/ 100;
    } else if (values.length == 2) {
      final q = values[0];
      if (q % 100 == 0 && q > 0 && q <= 2000 && q != last && last % (q ~/ 100) == 0) qty = q ~/ 100;
    }
    items.add(ScanItem(name, last, qty: qty));
  }
  bill.items.addAll(items);
  return bill;
}

/// What each person pays: their items (shared items split equally, in [order]), plus a share of the
/// service charge, VAT, discount and rounding in proportion to their items. Always adds up to [total] exactly.
Map<int, int> splitScanned(List<ScanItem> items, int total, List<int> order) {
  final base = <int, int>{};
  int pos(int id) {
    final i = order.indexOf(id);
    return i < 0 ? order.length + id : i;
  }

  for (final item in items) {
    final people = item.people.toList()..sort((a, b) => pos(a).compareTo(pos(b)));
    final parts = equalSplit(item.amount, people.length);
    for (var i = 0; i < people.length; i++) {
      base[people[i]] = (base[people[i]] ?? 0) + parts[i];
    }
  }
  final ids = base.keys.toList()..sort((a, b) => pos(a).compareTo(pos(b)));
  final itemsTotal = base.values.fold(0, (a, b) => a + b);
  if (itemsTotal <= 0) return {};
  final extra = allocate(total - itemsTotal, [for (final id in ids) base[id]!]);
  return {for (var i = 0; i < ids.length; i++) ids[i]: base[ids[i]]! + extra[i]};
}

/// My Money: what I spent when only the ticked items ([ScanItem.people] not empty) were mine, with my part of the
/// charges. Everything ticked → the bill total.
int personalShare(ScannedBill b) {
  final all = b.itemsTotal;
  final mine = b.items.where((i) => i.people.isNotEmpty).fold(0, (a, i) => a + i.amount);
  if (all <= 0 || mine <= 0) return 0;
  if (mine == all) return b.grandTotal;
  return mine + allocate(b.grandTotal - all, [mine, all - mine])[0];
}

/// A spending category from the shop name and items, or null when unsure.
String? guessCategory(ScannedBill b) {
  final text = '${b.merchant ?? ''} ${b.items.map((i) => i.name).join(' ')}'.toLowerCase();
  if (RegExp(r'restro|restaurant|cafe|café|coffee|momo|khaja|bakery|kitchen|bar\b|pizza|burger|tea|chiya|food|dining|sekuwa').hasMatch(text)) return 'FOOD';
  if (RegExp(r'pharma|medic|clinic|hospital|drug').hasMatch(text)) return 'HEALTH';
  if (RegExp(r'petrol|fuel|diesel|taxi|parking').hasMatch(text)) return 'TRANSPORT';
  if (RegExp(r'mart|store|supermarket|bhat-?bhateni|shop|traders|suppliers|kirana').hasMatch(text)) return 'SHOPPING';
  return null;
}

/// Splits [amount] paisa in proportion to [weights]; leftover paisa go to the largest remainders.
List<int> allocate(int amount, List<int> weights) {
  if (amount < 0) return allocate(-amount, weights).map((v) => -v).toList();
  final w = weights.fold(0, (a, b) => a + b);
  if (w <= 0 || amount == 0) return List.filled(weights.length, 0);
  final out = [for (final x in weights) amount * x ~/ w];
  final rems = [for (var i = 0; i < weights.length; i++) (i, amount * weights[i] % w)]..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : a.$1.compareTo(b.$1));
  var left = amount - out.fold(0, (a, b) => a + b);
  for (final (i, _) in rems) {
    if (left == 0) break;
    out[i]++;
    left--;
  }
  return out;
}

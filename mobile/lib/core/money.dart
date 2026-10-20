import 'package:intl/intl.dart';

/// Amounts travel as integer paisa (1 NPR = 100 paisa); never floating point.
/// Display uses Nepali lakh grouping (1,00,000).
final _grouping = NumberFormat('#,##,##0', 'en_IN');

String npr(num? paisa) {
  final p = (paisa ?? 0).toInt();
  final negative = p < 0;
  final abs = p.abs();
  final rupees = abs ~/ 100;
  final rest = abs % 100;
  final s = rest == 0 ? 'NPR ${_grouping.format(rupees)}' : 'NPR ${_grouping.format(rupees)}.${rest.toString().padLeft(2, '0')}';
  return negative ? '−$s' : s;
}

/// Plain rupee text for input fields: 80000 → "800", 3334 → "33.34".
String rupeesInput(int paisa) {
  final r = paisa ~/ 100, p = paisa % 100;
  return p == 0 ? '$r' : '$r.${p.toString().padLeft(2, '0')}';
}

/// Parses user text like "1,200.5" to paisa without floating point. Returns null if invalid.
int? parsePaisa(String raw) {
  final s = raw.replaceAll(',', '').replaceAll(' ', '').trim();
  if (s.isEmpty) return null;
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{0,2}))?$').firstMatch(s);
  if (m == null) return null;
  final rupees = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return rupees * 100 + (frac.isEmpty ? 0 : int.parse(frac));
}

/// Mirrors the server: remainder paisa go to the first people. NPR 100 / 3 → 33.34, 33.33, 33.33.
List<int> equalSplit(int total, int n) {
  if (n <= 0) return [];
  final base = total ~/ n, rem = total % n;
  return List.generate(n, (i) => base + (i < rem ? 1 : 0));
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:nepali_utils/nepali_utils.dart';

/// Bikram Sambat (Nepali calendar) helpers. Stored dates stay AD/UTC on the server; people see and pick
/// BS dates, and a BS month is sent to the server as its exact AD date range.
const bsMonthNames = ['Baisakh', 'Jestha', 'Asar', 'Shrawan', 'Bhadra', 'Asoj', 'Kartik', 'Mangsir', 'Poush', 'Magh', 'Falgun', 'Chaitra'];
const bsWeekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/// One Nepali month, e.g. Kartik 2083.
@immutable
class BsMonth {
  const BsMonth(this.year, this.month);
  final int year;
  final int month; // 1 = Baisakh

  static BsMonth of(DateTime ad) {
    final n = DateUtils.dateOnly(ad.toLocal()).toNepaliDateTime();
    return BsMonth(n.year, n.month);
  }

  static BsMonth current() => of(DateTime.now());

  NepaliDateTime get first => NepaliDateTime(year, month, 1);
  int get days => first.totalDays;

  /// First AD day of this month (inclusive) and of the next month (exclusive).
  DateTime get startAd => DateUtils.dateOnly(first.toDateTime());
  DateTime get endAd => next.startAd;

  BsMonth get next => month == 12 ? BsMonth(year + 1, 1) : BsMonth(year, month + 1);
  BsMonth get prev => month == 1 ? BsMonth(year - 1, 12) : BsMonth(year, month - 1);

  String get name => bsMonthNames[month - 1];
  String get label => '$name $year';

  /// "Oct–Nov 2026": the AD months this BS month spans, for orientation.
  String get adSpan {
    final a = startAd, b = endAd.subtract(const Duration(days: 1));
    return a.month == b.month ? DateFormat('MMM y').format(a) : '${DateFormat('MMM').format(a)}–${DateFormat('MMM y').format(b)}';
  }

  bool isAfter(BsMonth o) => year > o.year || (year == o.year && month > o.month);

  /// Query parameters for the My Money API.
  Map<String, String> get range => {'from': ymd(startAd), 'to': ymd(endAd)};

  /// Day [d] (1-based) of this month as an AD date.
  DateTime dayAd(int d) => DateUtils.dateOnly(NepaliDateTime(year, month, d).toDateTime());

  @override
  bool operator ==(Object other) => other is BsMonth && other.year == year && other.month == month;

  @override
  int get hashCode => year * 13 + month;
}

String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

NepaliDateTime bsOf(DateTime ad) => DateUtils.dateOnly(ad.toLocal()).toNepaliDateTime();

/// "4 Kartik" or "4 Kartik 2083".
String bsDate(DateTime ad, {bool withYear = false}) {
  final n = bsOf(ad);
  return '${n.day} ${bsMonthNames[n.month - 1]}${withYear ? ' ${n.year}' : ''}';
}

/// Sun–Sat for an AD date (Saturday is the weekly holiday in Nepal).
String bsWeekday(DateTime ad) => bsWeekdays[ad.weekday % 7];

/// Picks a date on the Nepali calendar (no future days), then a time. Returns local AD time.
Future<DateTime?> pickBsDateTime(BuildContext context, DateTime initial, {DateTime? first, bool withTime = true}) async {
  final day = await showDialog<DateTime>(
    context: context,
    builder: (c) => _BsPickerDialog(initial: DateUtils.dateOnly(initial), first: first == null ? null : DateUtils.dateOnly(first)),
  );
  if (!context.mounted) return null;
  return _withTime(context, day, initial, withTime);
}

/// A Nepali-calendar date that may be in the future (due dates). Returns the AD date.
Future<DateTime?> pickBsDueDate(BuildContext context, DateTime initial) => showDialog<DateTime>(
      context: context,
      builder: (c) => _BsPickerDialog(initial: DateUtils.dateOnly(initial), allowFuture: true),
    );

Future<DateTime?> _withTime(BuildContext context, DateTime? day, DateTime initial, bool withTime) async {
  if (day == null) return null;
  final now = DateTime.now();
  TimeOfDay? t;
  if (withTime && context.mounted) t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  final v = DateTime(day.year, day.month, day.day, t?.hour ?? initial.hour, t?.minute ?? initial.minute);
  return v.isAfter(now) ? now : v;
}

class _BsPickerDialog extends StatefulWidget {
  const _BsPickerDialog({required this.initial, this.first, this.allowFuture = false});
  final DateTime initial;
  final DateTime? first;
  final bool allowFuture;

  @override
  State<_BsPickerDialog> createState() => _BsPickerDialogState();
}

class _BsPickerDialogState extends State<_BsPickerDialog> {
  late BsMonth month = BsMonth.of(widget.initial);
  late DateTime selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final lead = month.startAd.weekday % 7;
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(bsDate(selected, withYear: true), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('${bsWeekday(selected)} · ${DateFormat('d MMM y').format(selected)}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(children: [
            IconButton(tooltip: 'Previous month', icon: const Icon(Icons.chevron_left_rounded), onPressed: () => setState(() => month = month.prev)),
            Expanded(
              child: Column(children: [
                Text(month.label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(month.adSpan, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
            IconButton(
              tooltip: 'Next month',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: !widget.allowFuture && month.next.startAd.isAfter(today) ? null : () => setState(() => month = month.next),
            ),
          ]),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.05,
            children: [
              for (final w in bsWeekdays)
                Center(child: Text(w, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: w == 'Sat' ? Colors.red.shade700 : null))),
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (var d = 1; d <= month.days; d++)
                Builder(builder: (context) {
                  final ad = month.dayAd(d);
                  final disabled = (!widget.allowFuture && ad.isAfter(today)) || (widget.first != null && ad.isBefore(widget.first!));
                  final on = ad == selected;
                  return InkWell(
                    customBorder: const CircleBorder(),
                    onTap: disabled ? null : () => setState(() => selected = ad),
                    child: Container(
                      margin: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: on ? scheme.primary : null,
                        border: ad == today && !on ? Border.all(color: scheme.primary) : null,
                      ),
                      alignment: Alignment.center,
                      child: Text('$d',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: on ? Colors.white : disabled ? Colors.black26 : ad.weekday == DateTime.saturday ? Colors.red.shade700 : null)),
                    ),
                  );
                }),
            ],
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, selected), style: FilledButton.styleFrom(minimumSize: const Size(90, 44)), child: const Text('OK')),
          ]),
        ]),
      ),
    );
  }
}

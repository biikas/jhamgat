import 'package:intl/intl.dart';

DateTime? parseTime(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

String fmtWhen(dynamic v) {
  final d = parseTime(v);
  if (d == null) return '';
  return DateFormat('EEE d MMM, h:mm a').format(d);
}

String fmtDate(dynamic v) {
  final d = v is DateTime ? v : DateTime.tryParse(v?.toString() ?? '');
  if (d == null) return '';
  return DateFormat('EEE d MMM yyyy').format(d.toLocal());
}

String fmtRange(dynamic start, dynamic end) {
  final s = parseTime(start);
  final e = parseTime(end);
  if (s == null) return '';
  if (e == null || (e.year == s.year && e.month == s.month && e.day == s.day)) return fmtWhen(start);
  return '${DateFormat('EEE d MMM').format(s)} – ${DateFormat('EEE d MMM').format(e)}';
}

String fmtAgo(dynamic v) {
  final d = parseTime(v);
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  // A phone clock a few minutes behind the server shouldn't turn "now" into a date.
  if (diff.isNegative && diff.inMinutes > -10) return 'Just now';
  if (diff.isNegative) return DateFormat('d MMM, h:mm a').format(d);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inHours < 1) return '${diff.inMinutes} min ago';
  if (diff.inDays < 1 && d.day == DateTime.now().day) return 'Today, ${DateFormat('h:mm a').format(d)}';
  if (diff.inDays < 2) return 'Yesterday, ${DateFormat('h:mm a').format(d)}';
  return DateFormat('d MMM, h:mm a').format(d);
}

String fmtClock(dynamic v) {
  final d = parseTime(v);
  return d == null ? '' : DateFormat('h:mm a').format(d);
}

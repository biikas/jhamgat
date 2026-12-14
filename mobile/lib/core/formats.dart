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

/// Chat-list time, one short style like WhatsApp: "12:35 PM" today, "Yesterday", the weekday this week, else "6 Dec"
/// (with the year once it's not this year).
String fmtChatTime(dynamic v) {
  final d = parseTime(v);
  if (d == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final days = today.difference(day).inDays;
  if (days <= 0) return DateFormat('h:mm a').format(d);
  if (days == 1) return 'Yesterday';
  if (days < 7) return DateFormat('EEEE').format(d);
  if (d.year == now.year) return DateFormat('d MMM').format(d);
  return DateFormat('d MMM yyyy').format(d);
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

/// WhatsApp-style presence: "online", "last seen today at 3:40 PM", "last seen yesterday at …", "last seen Mon at …",
/// "last seen 12 Oct". [p] is {online, lastSeenAt} from the server.
String fmtPresence(dynamic p) {
  if (p == null) return '';
  if (p['online'] == true) return 'online';
  final d = parseTime(p['lastSeenAt']);
  if (d == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final t = DateFormat('h:mm a').format(d);
  final days = today.difference(day).inDays;
  if (days <= 0) return 'last seen today at $t';
  if (days == 1) return 'last seen yesterday at $t';
  if (days < 7) return 'last seen ${DateFormat('EEE').format(d)} at $t';
  return 'last seen ${DateFormat(d.year == now.year ? 'd MMM' : 'd MMM yyyy').format(d)}';
}

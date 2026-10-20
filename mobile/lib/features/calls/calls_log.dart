import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/semantics.dart';

import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Calls tab (next to Chats), like WhatsApp: every voice call, newest first. Back-to-back calls with the same
/// person, in the same direction and on the same day, share one row with a count. Tap the phone to call back,
/// tap the row for each call's time and length.
class CallsLog extends StatelessWidget {
  const CallsLog({super.key, required this.calls, required this.reload});
  final List calls;
  final Future<void> Function() reload;

  /// The row a call belongs to.
  static List<List<Map>> grouped(List calls) {
    final out = <List<Map>>[];
    for (final c in calls.cast<Map>()) {
      final last = out.isEmpty ? null : out.last.first;
      final same =
          last != null &&
          last['peer']?['id'] == c['peer']?['id'] &&
          last['outgoing'] == c['outgoing'] &&
          last['missed'] == c['missed'] &&
          _day(last['createdAt']) == _day(c['createdAt']);
      if (same) {
        out.last.add(c);
      } else {
        out.add([c]);
      }
    }
    return out;
  }

  static String _day(dynamic v) {
    final d = parseTime(v);
    return d == null ? '' : '${d.year}-${d.month}-${d.day}';
  }

  /// "Today, 10:21 AM", "Yesterday, 6:05 PM", "Mon 13 Oct, 9:00 AM".
  static String when(dynamic v) {
    final d = parseTime(v);
    if (d == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final clock = DateFormat('h:mm a').format(d);
    if (day == today) return 'Today, $clock';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $clock';
    if (today.difference(day).inDays < 7) return '${DateFormat('EEEE').format(d)}, $clock';
    return '${DateFormat(d.year == now.year ? 'd MMM' : 'd MMM yyyy').format(d)}, $clock';
  }

  /// 0:42, 12:05, 1:02:33.
  static String length(num? seconds) {
    if (seconds == null) return '';
    final s = seconds.toInt();
    final m = s ~/ 60;
    return s >= 3600
        ? '${s ~/ 3600}:${(m % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}'
        : '$m:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// "2 min 5 sec" for screen readers and call info.
  static String lengthWords(num? seconds) {
    if (seconds == null) return '';
    final s = seconds.toInt();
    if (s < 60) return '$s sec';
    final h = s ~/ 3600, m = s ~/ 60 % 60, r = s % 60;
    return [if (h > 0) '$h hr', if (m > 0) '$m min', if (r > 0 && h == 0) '$r sec'].join(' ');
  }

  static String outcome(Map c) {
    final out = c['outgoing'] == true;
    if (c['durationSeconds'] != null) return out ? 'Outgoing' : 'Incoming';
    return switch (c['status']) {
      'RINGING' => out ? 'Ringing…' : 'Ringing',
      'ACCEPTED' => 'On call now',
      'DECLINED' => out ? 'Declined' : 'You declined',
      'MISSED' => out ? 'No answer' : 'Missed',
      'CANCELLED' => out ? 'Cancelled' : 'Missed',
      _ => out ? 'Outgoing' : 'Incoming',
    };
  }

  static (IconData, Color) arrow(Map c) {
    if (c['missed'] == true) return (Icons.call_missed_rounded, C.err);
    final answered = c['durationSeconds'] != null || c['status'] == 'ACCEPTED';
    if (c['outgoing'] == true) return (answered ? Icons.call_made_rounded : Icons.call_missed_outgoing_rounded, answered ? C.owed : C.text2);
    return (Icons.call_received_rounded, c['status'] == 'DECLINED' ? C.text2 : C.owed);
  }

  static void callBack(BuildContext context, Map c) => context.push('/call?groupId=${c['groupId']}', extra: c['peer']).then((_) => null);

  @override
  Widget build(BuildContext context) {
    if (calls.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            EmptyState(
              icon: Icons.call_rounded,
              color: C.chat,
              title: 'No calls yet',
              body: 'Voice calls with your friends show up here. Tap the call button to ring someone from your contacts.',
              actionLabel: 'Make a call',
              onAction: () => context.push('/calls/new').then((_) => reload()),
            ),
          ],
        ),
      );
    }
    final rows = grouped(calls);
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            gap: 0,
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const Padding(padding: EdgeInsets.only(left: 64), child: Hr()),
                Appear(index: i, child: _row(context, rows[i])),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, List<Map> group) {
    final c = group.first;
    final peer = (c['peer'] as Map?) ?? const {};
    final name = '${peer['name'] ?? 'Someone'}';
    final missed = c['missed'] == true;
    final (icon, color) = arrow(c);
    final count = group.length;
    final secs = c['durationSeconds'] as num?;
    final detail = [when(c['createdAt']), if (secs != null) length(secs) else if (missed || c['outgoing'] == true) outcome(c)].join(' · ');
    return Semantics(
      label:
          '${outcome(c)} call${count > 1 ? 's' : ''}, $name${count > 1 ? ', $count calls' : ''}, ${when(c['createdAt'])}'
          '${secs != null ? ', ${lengthWords(secs)}' : ''}',
      excludeSemantics: true,
      customSemanticsActions: {
        CustomSemanticsAction(label: 'Call $name back'): () => callBack(context, c),
        CustomSemanticsAction(label: 'Remove from call log'): () => _remove(context, group),
      },
      child: InkWell(
        onTap: () => _info(context, group),
        onLongPress: () => _remove(context, group),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Avatar.of(peer, size: 50),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count > 1 ? '$name ($count)' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16, color: missed ? C.err : C.text),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Call $name',
                icon: const Icon(Icons.call_rounded, color: C.chat),
                onPressed: () => callBack(context, c),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _remove(BuildContext context, List<Map> group) async {
    final n = group.length;
    final ok = await confirmDialog(
      context,
      title: n > 1 ? 'Remove these $n calls?' : 'Remove this call?',
      body: 'They\'re removed from your call log only.',
      confirm: 'Remove',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final api = apiOf(context);
    try {
      for (final c in group) {
        await api.delete('/api/calls/${c['id']}');
      }
      await reload();
    } catch (e) {
      if (context.mounted) showErr(context, e);
    }
  }

  /// Call info: who, and each call in this row with its time, outcome and length.
  void _info(BuildContext context, List<Map> group) {
    final c = group.first;
    final peer = (c['peer'] as Map?) ?? const {};
    showModalBottomSheet(
      context: context,
      useRootNavigator: true, // above the bottom tabs
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Avatar.of(peer, size: 52),
                  const SizedBox(width: 14),
                  Expanded(child: Text('${peer['name'] ?? ''}', style: T.t2)),
                  IconButton.filledTonal(
                    tooltip: 'Message',
                    icon: const Icon(Icons.chat_rounded, color: C.chat),
                    onPressed: () {
                      Navigator.pop(sheet);
                      context.push('/groups/${c['groupId']}');
                    },
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Voice call',
                    style: IconButton.styleFrom(backgroundColor: C.chat),
                    icon: const Icon(Icons.call_rounded, color: Colors.white),
                    onPressed: () {
                      Navigator.pop(sheet);
                      callBack(context, c);
                    },
                  ),
                ],
              ),
              const Gap(14),
              Text(fmtDate(c['createdAt']), style: T.lab),
              const Gap(6),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final x in group)
                      Builder(
                        builder: (_) {
                          final (icon, color) = arrow(x);
                          final secs = x['durationSeconds'] as num?;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Icon(icon, size: 20, color: color),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(outcome(x), style: T.body.copyWith(fontWeight: FontWeight.w700)),
                                      Text(fmtClock(x['createdAt']), style: T.cap),
                                    ],
                                  ),
                                ),
                                Text(secs != null ? lengthWords(secs) : (x['missed'] == true ? 'Not answered' : ''), style: T.cap),
                              ],
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Missed calls not yet seen on the Calls tab (a badge on the tab, like WhatsApp).
class MissedCalls {
  static const _key = 'callsSeenUpTo';

  static Future<int> unseen(List calls) async {
    final seen = await _seen();
    return calls.where((c) => c['missed'] == true && ((c['id'] as num?)?.toInt() ?? 0) > seen).length;
  }

  static Future<void> markSeen(List calls) async {
    if (calls.isEmpty) return;
    final top = calls.map((c) => (c['id'] as num?)?.toInt() ?? 0).reduce((a, b) => a > b ? a : b);
    try {
      final p = await SharedPreferences.getInstance();
      if ((p.getInt(_key) ?? 0) < top) await p.setInt(_key, top);
    } catch (_) {}
  }

  static Future<int> _seen() async {
    try {
      return (await SharedPreferences.getInstance()).getInt(_key) ?? 0;
    } catch (_) {
      return 0;
    }
  }
}

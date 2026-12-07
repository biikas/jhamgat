import 'package:flutter/material.dart';

import '../../core/frames.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'trek_data.dart';

/// Points leaderboards: friends (everyone you share a chat with), one group, or everyone on Jhamgat.
/// Counted from points earned, so spending points never moves anyone down.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key, this.groupId});
  final int? groupId;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  late String scope = widget.groupId != null ? 'group' : 'friends';
  String period = 'week';
  int? groupId;
  List groups = [];
  Map? data;
  Object? error;

  @override
  void initState() {
    super.initState();
    groupId = widget.groupId;
    _groups();
    _load();
  }

  Future<void> _groups() async {
    try {
      final g = await apiOf(context).get('/api/groups') as List;
      if (!mounted) return;
      setState(() {
        groups = g.where((x) => x['kind'] != 'DIRECT' && x['archived'] != true).toList();
        groupId ??= groups.isEmpty ? null : (groups.first['id'] as num).toInt();
      });
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() => error = null);
    if (scope == 'group' && groupId == null) return;
    try {
      final d = await apiOf(context).get('/api/games/leaderboard', {'scope': scope, 'period': period, if (scope == 'group') 'groupId': groupId});
      if (mounted) setState(() => data = d as Map);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = (data?['rows'] as List?) ?? [];
    final me = data?['me'] as Map?;
    return Scaffold(
      body: Column(children: [
        Container(
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF151A2E), Color(0xFF2B2565)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 16, 18),
              child: Column(children: [
                Row(children: [
                  const BackButton(color: Colors.white),
                  Expanded(child: Text('Leaderboard', style: T.t2.copyWith(color: Colors.white, fontSize: 19))),
                  const PointsChip(dark: true),
                ]),
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Column(children: [
                    const SizedBox(height: 6),
                    _darkSeg<String>([('friends', 'Friends'), ('group', 'A group'), ('all', 'All Jhamgat')], scope, (v) {
                      setState(() => scope = v);
                      _load();
                    }),
                    if (scope == 'group' && groups.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 34,
                        child: ListView(scrollDirection: Axis.horizontal, children: [
                          for (final g in groups)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(g['name']),
                                selected: groupId == (g['id'] as num).toInt(),
                                onSelected: (_) {
                                  setState(() => groupId = (g['id'] as num).toInt());
                                  _load();
                                },
                              ),
                            ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (rows.isNotEmpty) _podium(rows),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        Expanded(
          child: error != null
              ? ErrorPanel(error: error!, onRetry: _load)
              : data == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
                        Seg<String>(options: const [('week', 'This week'), ('all', 'All time')], value: period, onChanged: (v) {
                          setState(() => period = v);
                          _load();
                        }),
                        if (period == 'week')
                          Padding(padding: const EdgeInsets.only(top: 6), child: Text('The weekly board starts again every Sunday. Finish a week as #1 in a group to win the Champion frame.', style: T.cap.copyWith(fontSize: 12))),
                        const SizedBox(height: 12),
                        for (final r in rows.skip(3)) Padding(padding: const EdgeInsets.only(bottom: 8), child: _card(LeaderRow(row: r))),
                        if (rows.length <= 3) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('Invite friends to a game to fill the board.', style: T.cap, textAlign: TextAlign.center)),
                        const SizedBox(height: 10),
                        AppCard(children: [
                          Text('How to earn points', style: T.section),
                          for (final (a, b) in [
                            ('Win a game with friends', '+50'),
                            ('Win a Callbreak table', '+60'),
                            ('Play a game with friends', '+10'),
                            ('Clear a Mela Match level', '+40 to +60'),
                            ('Beat the computer (Easy / Medium / Hard)', '+10 / 20 / 40'),
                            ('Open Games each day (streak)', '+10'),
                            ('Daily quests', '+20 to +60'),
                          ])
                            Row(children: [
                              Expanded(child: Text(a, style: T.body.copyWith(fontSize: 14))),
                              Text(b, style: T.amt.copyWith(color: const Color(0xFFB54708), fontWeight: FontWeight.w800)),
                            ]),
                        ]),
                      ]),
                    ),
        ),
        if (me != null)
          Container(
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: C.border))),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SafeArea(top: false, child: LeaderRow(row: me, me: true, ahead: _ahead(rows, me))),
          ),
      ]),
    );
  }

  String? _ahead(List rows, Map me) {
    final rank = (me['rank'] as num).toInt();
    if (rank <= 1 || rank - 2 >= rows.length) return rank == 1 ? 'You\'re #1!' : null;
    final a = rows[rank - 2];
    final gap = (a['points'] as num) - (me['points'] as num) + 1;
    return '${fmtPts(gap)} points to pass ${(a['user']['name'] as String).split(' ').first}';
  }

  Widget _card(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: S.card),
        child: child,
      );

  Widget _darkSeg<V>(List<(V, String)> opts, V value, ValueChanged<V> on) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          for (final (v, l) in opts)
            Expanded(
              child: GestureDetector(
                onTap: () => on(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: v == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                  child: Text(l, textAlign: TextAlign.center, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: v == value ? C.text : Colors.white70)),
                ),
              ),
            ),
        ]),
      );

  Widget _podium(List rows) {
    final order = [if (rows.length > 1) rows[1] else null, rows[0], if (rows.length > 2) rows[2] else null];
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (var i = 0; i < 3; i++)
        Expanded(
          child: order[i] == null
              ? const SizedBox()
              : Column(children: [
                  if (i == 1) const Icon(Icons.workspace_premium_rounded, color: Color(0xFFFFD66B), size: 22),
                  Avatar.of(order[i]['user'], size: i == 1 ? 66 : 52),
                  const SizedBox(height: 6),
                  styledName(order[i]['user']['nameStyle'], Text((order[i]['user']['name'] as String).split(' ').first,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800))),
                  Text(fmtPts(order[i]['points'] as num), style: T.amt.copyWith(color: const Color(0xFFFFD66B), fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(height: 4),
                  Container(
                    height: [44.0, 62.0, 32.0][i],
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                      color: Colors.white.withValues(alpha: i == 1 ? 0.24 : 0.12),
                    ),
                    alignment: Alignment.topCenter,
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('${[2, 1, 3][i]}', style: T.t2.copyWith(color: Colors.white)),
                  ),
                ]),
        ),
    ]);
  }
}

class LeaderRow extends StatelessWidget {
  const LeaderRow({super.key, required this.row, this.compact = false, this.me = false, this.ahead});
  final Map row;
  final bool compact;
  final bool me;
  final String? ahead;

  @override
  Widget build(BuildContext context) {
    final user = row['user'] as Map;
    final lvl = (row['trekLevel'] as num?)?.toInt() ?? 1;
    return Row(children: [
      SizedBox(width: 30, child: Text('${row['rank']}', textAlign: TextAlign.center, style: T.amt.copyWith(color: C.text2, fontWeight: FontWeight.w800))),
      const SizedBox(width: 6),
      Avatar.of(user, size: compact ? 34 : 40),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          styledName(user['nameStyle'], Text(me ? 'You' : user['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800))),
          Text(ahead ?? 'Trek level $lvl · ${stopName(lvl)}', style: T.cap.copyWith(fontSize: 12)),
        ]),
      ),
      Text(fmtPts(row['points'] as num), style: T.amt.copyWith(fontWeight: FontWeight.w800, fontSize: 15)),
      const SizedBox(width: 3),
      const Icon(Icons.stars_rounded, size: 16, color: Color(0xFFF5A300)),
    ]);
  }
}

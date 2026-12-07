import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/frames.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'leaderboard.dart';
import 'kaath.dart';
import 'setup.dart';
import 'skins.dart';
import 'studio.dart';
import 'trek.dart';
import 'trek_data.dart';

/// Games: the solo trek (Kaath), games against the computer, points, quests and the leaderboard.
class GamesHubScreen extends StatefulWidget {
  const GamesHubScreen({super.key});

  @override
  State<GamesHubScreen> createState() => _GamesHubScreenState();
}

class _GamesHubScreenState extends State<GamesHubScreen> {
  Map? board;
  Object? error;

  @override
  void initState() {
    super.initState();
    Skins.load();
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    try {
      await Points.load(api);
      final b = await api.get('/api/games/leaderboard', {'scope': 'friends', 'period': 'week'});
      if (mounted) setState(() => board = b as Map);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void _push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w)).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Games', style: T.screen),
        actions: [
          PointsChip(onTap: () => _push(const StudioScreen())),
          IconButton(tooltip: 'Leaderboard', onPressed: () => _push(const LeaderboardScreen()), icon: const Icon(Icons.leaderboard_rounded)),
        ],
      ),
      body: ValueListenableBuilder(
        valueListenable: Points.changes,
        builder: (context, _, __) {
          final me = Points.me;
          if (me == null) {
            return error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
              _profile(me),
              const SizedBox(height: 14),
              _trekCard(me),
              const SizedBox(height: 22),
              const SectionLabel('Play with friends'),
              const SizedBox(height: 10),
              Row(children: [
                for (final k in ['CHESS', 'LUDO', 'CALLBREAK']) ...[
                  Expanded(child: _gameTile(k, friends: true)),
                  if (k != 'CALLBREAK') const SizedBox(width: 10),
                ],
              ]),
              const SizedBox(height: 22),
              const SectionLabel('Play against the computer'),
              const SizedBox(height: 10),
              Row(children: [
                for (final k in ['CHESS', 'LUDO', 'CALLBREAK']) ...[
                  Expanded(child: _gameTile(k)),
                  if (k != 'CALLBREAK') const SizedBox(width: 10),
                ],
              ]),
              const SizedBox(height: 22),
              _quests(me),
              const SizedBox(height: 22),
              _leaderPreview(),
              const SizedBox(height: 22),
              AppCard(onTap: () => _push(const StudioScreen()), children: [
                Row(children: [
                  Avatar.of({...meAsUser(context), 'frame': me['frame']}, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Avatar studio', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                      Text('Frames, name styles, boards and card backs, unlocked with points.', style: T.cap),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: C.text2),
                ]),
              ]),
              const SizedBox(height: 16),
              Text('Points are earned by playing. They can\'t be bought, sold or exchanged for money.', style: T.cap.copyWith(fontSize: 12), textAlign: TextAlign.center),
            ]),
          );
        },
      ),
    );
  }

  Widget _profile(Map me) {
    final user = {...meAsUser(context), 'frame': me['frame'], 'nameStyle': me['nameStyle']};
    final level = (me['trekLevel'] as num).toInt();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF151A2E), Color(0xFF2B2565)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: S.card,
      ),
      child: Column(children: [
        Row(children: [
          Avatar.of(user, size: 62),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              styledName(me['nameStyle'], Text(user['name'], style: T.t2.copyWith(color: Colors.white, fontSize: 19))),
              const SizedBox(height: 2),
              Text('Trek level $level · ${stopName(level)}', style: T.cap.copyWith(color: Colors.white70)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          _stat('${fmtPts(me['balance'] as num)}', 'Points', Icons.stars_rounded, const Color(0xFFFFC94D)),
          _stat('${fmtPts(me['week'] as num)}', 'This week', Icons.trending_up_rounded, const Color(0xFF7CE3C3)),
          _stat('${me['streak']} ${me['streak'] == 1 ? 'day' : 'days'}', 'Streak', Icons.local_fire_department_rounded, const Color(0xFFFF9A62)),
        ]),
      ]),
    );
  }

  Widget _stat(String v, String l, IconData icon, Color c) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Icon(icon, color: c, size: 20),
            const SizedBox(height: 4),
            Text(v, style: T.amt.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
            Text(l, style: T.cap.copyWith(color: Colors.white60, fontSize: 11.5)),
          ]),
        ),
      );

  Widget _trekCard(Map me) {
    final level = (me['trekLevel'] as num).toInt();
    final i = stopIndex(level);
    final next = i + 1 < trekStops.length ? trekStops[i + 1] : null;
    final from = trekStops[i].$2, to = next?.$2 ?? trekMaxLevel;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFF3A2718), Color(0xFF1A110A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: S.card,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(8)),
            child: Text('SOLO · JHAMGAT TREK', style: T.lab.copyWith(color: const Color(0xFFD9A55B), fontSize: 10.5)),
          ),
          const Spacer(),
          GestureDetector(
            onTap: () => _push(const TrekScreen()),
            child: Row(children: [
              Text('Trek map', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
              const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Kaath', style: T.t1.copyWith(color: const Color(0xFFF3E6D3), fontSize: 26)),
              Text('Wooden block puzzle', style: T.cap.copyWith(color: const Color(0xB3F3E6D3))),
              const SizedBox(height: 6),
              Text('Level $level · ${trekStops[i].$1}', style: T.body.copyWith(color: const Color(0xFFD9A55B), fontWeight: FontWeight.w700)),
            ]),
          ),
          const KaathPreview(size: 84),
        ]),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: ((level - from) / (to - from)).clamp(0.0, 1.0),
            minHeight: 7,
            backgroundColor: Colors.white.withValues(alpha: 0.12),
            valueColor: const AlwaysStoppedAnimation(Color(0xFFD9A55B)),
          ),
        ),
        const SizedBox(height: 6),
        Text(next == null ? 'Top of the trek. Keep playing for points.' : '${to - level} levels to ${next.$1}${next.$3 != null ? ' · unlocks ${next.$3}' : ''}',
            style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.9))),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD9A55B), foregroundColor: const Color(0xFF2A1A0E), padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: () => _push(const KaathScreen()),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text('Play level $level', style: T.body.copyWith(fontWeight: FontWeight.w800, color: const Color(0xFF2A1A0E))),
          ),
        ),
      ]),
    );
  }

  Widget _gameTile(String kind, {bool friends = false}) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => (friends ? playWithFriends(context, kind: kind) : openGameSetup(context, kind)).then((_) => _load()),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(children: [
              IconBadge(gameIcon[kind]!, color: gameColor[kind]!, size: 48, filled: true),
              const SizedBox(height: 8),
              Text(gameTitle[kind]!, style: T.body.copyWith(fontWeight: FontWeight.w800)),
              Text(friends ? 'Win +50' : '+10 to +40', style: T.cap.copyWith(fontSize: 11.5)),
            ]),
          ),
        ),
      );

  Widget _quests(Map me) {
    final qs = (me['quests'] as List?) ?? [];
    final done = qs.where((q) => q['done'] == true).length;
    return AppCard(children: [
      Row(children: [
        Text('Daily quests', style: T.section),
        const Spacer(),
        Text('$done of ${qs.length} done', style: T.cap.copyWith(fontWeight: FontWeight.w700)),
      ]),
      for (final q in qs)
        Row(children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: q['done'] == true ? C.owed : Colors.white,
              border: Border.all(color: q['done'] == true ? C.owed : C.inputBorder, width: 2),
            ),
            child: q['done'] == true ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(q['title'], style: T.body.copyWith(fontWeight: FontWeight.w700, decoration: q['done'] == true ? TextDecoration.lineThrough : null)),
              Text((q['target'] as num) > 1 ? '${q['progress']} of ${q['target']} · ${q['where']}' : q['where'], style: T.cap.copyWith(fontSize: 12)),
            ]),
          ),
          Text('+${q['points']}', style: T.amt.copyWith(color: const Color(0xFFB54708), fontWeight: FontWeight.w800)),
        ]),
    ]);
  }

  Widget _leaderPreview() {
    final rows = (board?['rows'] as List?) ?? [];
    final mine = board?['me'] as Map?;
    return AppCard(onTap: () => _push(const LeaderboardScreen()), children: [
      Row(children: [
        Text('Friends this week', style: T.section),
        const Spacer(),
        Text('See all', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.accent)),
      ]),
      if (rows.isEmpty) Text('Play a game to get on the board.', style: T.cap),
      for (final r in rows.take(3)) LeaderRow(row: r, compact: true),
      if (mine != null && (mine['rank'] as num) > 3) ...[const Hr(), LeaderRow(row: mine, compact: true, me: true)],
    ]);
  }
}

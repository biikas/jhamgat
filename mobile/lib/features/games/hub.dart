import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/frames.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'akshar.dart';
import 'bhanchha.dart';
import 'cards.dart';
import 'common.dart';
import 'quick_match.dart';
import 'sudoku.dart';
import 'leaderboard.dart';
import 'pieces.dart';
import 'setup.dart';
import 'skins.dart';
import 'studio.dart';

/// Games: games with friends, games against the computer, points, quests and the leaderboard.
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
    precacheBhanchha();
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

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 10),
        child: Text(t, style: T.section),
      );

  /// Play a stranger: a plain row with you and a "?" seat, nothing shouting.
  Widget _quickMatchCard() {
    final me = meAsUser(context);
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openQuickMatch(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Row(children: [
            SizedBox(
              width: 62,
              height: 40,
              child: Stack(children: [
                Avatar.of(me, size: 40),
                Positioned(
                  left: 24,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: C.neutralBg, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5)),
                    alignment: Alignment.center,
                    child: Text('?', style: T.body.copyWith(fontWeight: FontWeight.w800, color: C.text2)),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Play someone now', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                Text('Chess or Ludo with another Jhamgat player', style: T.cap.copyWith(fontSize: 12.5)),
              ]),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(20)),
              child: Text('Find', style: T.cap.copyWith(color: C.onText, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ),
    );
  }

  /// A full-width solo puzzle card: deep gradient, a small tag, the name, one line, and a play button.
  Widget _puzzleCard({
    required List<Color> colors,
    required String tag,
    required String title,
    required String sub,
    required String extra,
    required VoidCallback onTap,
  }) =>
      Material(
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(8)),
                      child: Text(tag, style: T.lab.copyWith(color: Colors.white, fontSize: 10.5)),
                    ),
                    const SizedBox(height: 10),
                    Text(title, style: T.t1.copyWith(color: Colors.white, fontSize: 26)),
                    Text(sub, style: T.cap.copyWith(color: Colors.white70)),
                    const SizedBox(height: 10),
                    Text(extra, style: T.base.copyWith(color: const Color(0xFFFFD66B), fontWeight: FontWeight.w800)),
                  ]),
                ),
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: Icon(Icons.play_arrow_rounded, color: colors.first, size: 38),
                ),
              ]),
            ),
          ),
        ),
      );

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
              const SizedBox(height: 16),
              _quickMatchCard(),
              const SizedBox(height: 22),
              _label('Puzzles'),
              _puzzleCard(
                colors: const [Color(0xFF2E3A87), Color(0xFF7C5CC4), Color(0xFFF28C6A)],
                tag: 'SOLO · WORD PUZZLE',
                title: 'Akshar',
                sub: 'Slide letters, find words. 1,270 levels.',
                extra: 'Level ${me['trekLevel'] ?? 1}',
                onTap: () => _push(const AksharScreen()),
              ),
              const SizedBox(height: 12),
              _puzzleCard(
                colors: const [Color(0xFF0E3B4F), Color(0xFF0A8F78), Color(0xFF5FC29A)],
                tag: 'SOLO · NUMBER PUZZLE',
                title: 'Sudoku',
                sub: 'A new puzzle every day, plus practice.',
                extra: 'Today\'s puzzle',
                onTap: () => _push(const SudokuHome()),
              ),
              const SizedBox(height: 22),
              _label('With friends or the computer'),
              for (final row in const [['CHESS', 'LUDO'], ['CALLBREAK', 'MARRIAGE']]) ...[
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _gameCard(row[0])),
                    const SizedBox(width: 10),
                    Expanded(child: _gameCard(row[1])),
                  ]),
                ),
                const SizedBox(height: 10),
              ],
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
                  Icon(Icons.chevron_right_rounded, color: C.text2),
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

  /// You, your points and streak, on one quiet line. Tap for the avatar studio.
  Widget _profile(Map me) {
    final user = {...meAsUser(context), 'frame': me['frame'], 'nameStyle': me['nameStyle']};
    final streak = (me['streak'] as num?)?.toInt() ?? 0;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _push(const StudioScreen()),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Avatar.of(user, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              styledName(me['nameStyle'], Text(user['name'], style: T.t2.copyWith(fontSize: 18))),
              const SizedBox(height: 2),
              Text(
                '${fmtPts(me['balance'] as num)} points${streak > 1 ? '  ·  $streak-day streak' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.cap.copyWith(fontSize: 13, color: C.text2),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: C.raised, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.border)),
            child: Text('Avatar studio', style: T.cap.copyWith(fontWeight: FontWeight.w700, color: C.text, fontSize: 12.5)),
          ),
        ]),
      ),
    );
  }

  // ignore: unused_element
  Widget _bhanchhaCard() => Material(
        color: const Color(0xFF2B211B),
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _push(const BhanchhaScreen()),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0x33FFB547), borderRadius: BorderRadius.circular(8)),
                    child: Text('NEW · PROTOTYPE', style: T.lab.copyWith(color: const Color(0xFFFFB547), fontSize: 10.5)),
                  ),
                  const SizedBox(height: 10),
                  Text('Bhanchha', style: T.t1.copyWith(color: Colors.white, fontSize: 26)),
                  Text('Run a busy momo kitchen. Solo now, with friends next.', style: T.cap.copyWith(color: Colors.white70)),
                  const SizedBox(height: 12),
                  Row(children: [
                    const Icon(Icons.screen_rotation_rounded, color: Colors.white54, size: 16),
                    const SizedBox(width: 6),
                    Text('Plays sideways', style: T.cap.copyWith(color: Colors.white54, fontSize: 12)),
                  ]),
                ]),
              ),
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(color: Color(0xFFFFB547), shape: BoxShape.circle),
                child: const Icon(Icons.play_arrow_rounded, color: Color(0xFF2B211B), size: 38),
              ),
            ]),
          ),
        ),
      );

  static const _blurb = {
    'CHESS': '2 players · live or daily',
    'LUDO': '2 to 4 players',
    'CALLBREAK': '4 players · tricks',
    'MARRIAGE': '2 to 5 players · 21 cards',
  };

  /// A game tile: the pieces on a deep felt colour, then two ways to play. Tapping anywhere on it asks how to play.
  Widget _gameCard(String kind) {
    final c = gameColor[kind]!;
    final felt = Color.lerp(c, const Color(0xFF14161C), 0.45)!;
    final ink = C.dark ? Color.lerp(c, Colors.white, 0.45)! : c;
    void friends() => playWithFriends(context, kind: kind).then((_) => _load());
    void computer() => openGameSetup(context, kind).then((_) => _load());
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          _howToPlay(kind, friends, computer);
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 92,
            color: felt,
            alignment: Alignment.center,
            child: FittedBox(child: Padding(padding: const EdgeInsets.all(6), child: _GameEmblem(kind: kind))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(gameTitle[kind]!, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
              Text(_blurb[kind]!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12)),
            ]),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(children: [
              Expanded(child: _bigBtn('Friends', ink, friends)),
              const SizedBox(width: 6),
              Expanded(child: _bigBtn('Computer', ink, computer)),
            ]),
          ),
        ]),
      ),
    );
  }

  /// Big, easy targets: a tinted pill for each way to play.
  Widget _bigBtn(String label, Color c, VoidCallback onTap) => Material(
        color: c.withValues(alpha: C.dark ? 0.18 : 0.1),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: SizedBox(
            height: 38,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w800, fontSize: 13.5, color: C.dark ? c : Color.lerp(c, Colors.black, 0.3))),
              ),
            ),
          ),
        ),
      );

  /// "How do you want to play?" for a whole-card tap.
  void _howToPlay(String kind, VoidCallback friends, VoidCallback computer) {
    final c = gameColor[kind]!;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Play ${gameTitle[kind]}', style: T.t2),
            const SizedBox(height: 12),
            for (final (icon, title, sub, go) in [
              (Icons.group_rounded, 'With friends', 'Invite friends or play someone online', friends),
              (Icons.memory_rounded, 'Against the computer', 'Pick a level and start now', computer),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: C.raised,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: C.border)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.pop(sheet);
                      go();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        IconBadge(icon, color: c, size: 44, filled: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title, style: T.body.copyWith(fontWeight: FontWeight.w800, color: C.text)),
                            Text(sub, style: T.cap),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: C.text2),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _gameTile(String kind, {bool friends = false}) => Material(
        color: C.surface,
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
              color: q['done'] == true ? C.owed : C.surface,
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

/// Big drawn emblem for each game card: a king, a die, a fanned hand, a ring of cards.
class _GameEmblem extends StatelessWidget {
  const _GameEmblem({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) {
    Widget card(String face, double angle, Offset off) => Transform.translate(
          offset: off,
          child: Transform.rotate(
            angle: angle,
            child: Container(
              decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 4))]),
              child: PlayingCard(face, width: 50, height: 72),
            ),
          ),
        );
    return SizedBox(
      width: 130,
      height: 96,
      child: switch (kind) {
        'CHESS' => Stack(alignment: Alignment.center, children: [
            Transform.translate(offset: const Offset(-26, 10), child: PieceView('n', size: 64)),
            Transform.translate(offset: const Offset(22, -4), child: PieceView('K', size: 86)),
          ]),
        'LUDO' => Stack(alignment: Alignment.center, children: [
            for (final (i, col) in const [(0, Color(0xFFE5484D)), (1, Color(0xFF12A150)), (2, Color(0xFFF5B300)), (3, Color(0xFF2F6BFF))])
              Transform.translate(
                offset: Offset(-40.0 + i * 24, 18),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [Color.lerp(col, Colors.white, 0.5)!, col], center: const Alignment(-0.3, -0.4)),
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4, offset: Offset(0, 2))],
                  ),
                ),
              ),
            Transform.translate(
              offset: const Offset(18, -16),
              child: Transform.rotate(
                angle: -0.25,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 5))],
                  ),
                  child: GridView.count(
                    crossAxisCount: 3,
                    padding: const EdgeInsets.all(7),
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (var i = 0; i < 9; i++)
                        Center(child: [0, 2, 3, 5, 6, 8].contains(i) ? Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF1B1B1B), shape: BoxShape.circle)) : null),
                    ],
                  ),
                ),
              ),
            ),
          ]),
        'CALLBREAK' => Stack(alignment: Alignment.center, children: [
            card('KS', -0.35, const Offset(-30, 8)),
            card('AS', 0, const Offset(0, 0)),
            card('QS', 0.35, const Offset(30, 8)),
          ]),
        _ => Stack(alignment: Alignment.center, children: [
            card('7H', -0.3, const Offset(-28, 6)),
            card('8H', 0, const Offset(0, -2)),
            card('9H', 0.3, const Offset(28, 6)),
            Transform.translate(
              offset: const Offset(44, -34),
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(color: Color(0xFFFFC24B), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 6)]),
                child: const Icon(Icons.favorite_rounded, size: 16, color: Colors.white),
              ),
            ),
          ]),
      },
    );
  }
}



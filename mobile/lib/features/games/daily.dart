import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'akshar.dart';
import 'sudoku.dart';

/// "Aaja ko Jhamgat": the same Akshar puzzle for everyone today, a rank, a streak and a share line that brings
/// friends in. The server picks the puzzle from the date (Nepal time) and ranks by fewest hints, then fastest.

const _ink = Color(0xFF1B1F3B);
const _flame = Color(0xFFFF7A1A);
const playStore = 'https://play.google.com/store/apps/details?id=np.jhamgat.app';

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) { 1 => '${n}st', 2 => '${n}nd', 3 => '${n}rd', _ => '${n}th' };
}

String mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

String _count(num n) {
  final s = n.toInt().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String dailyShareText(Map r) {
  final hints = (r['hints'] as num?)?.toInt() ?? 0;
  final secs = (r['seconds'] as num?)?.toInt() ?? 0;
  final streak = (r['streak'] as num?)?.toInt() ?? 0;
  final rank = (r['rank'] as num?)?.toInt();
  final players = (r['players'] as num?)?.toInt() ?? 0;
  return [
    '🧩 Aaja ko Jhamgat: solved in ${mmss(secs)} with ${hints == 0 ? 'no hints ⭐' : '$hints ${hints == 1 ? 'hint' : 'hints'}'}',
    if (rank != null) '🏅 ${ordinal(rank)} of ${_count(players)} today',
    if (streak >= 2) '🔥 $streak-day streak',
    'Can you beat me? $playStore',
  ].join('\n');
}

Future<void> openDaily(BuildContext context, Map today) async {
  final a = today['AKSHAR'] as Map;
  if (a['done'] == true) {
    await showDailyResult(context, 'AKSHAR', a);
    return;
  }
  await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => AksharScreen(dailyPuzzle: (a['puzzle'] as num).toInt())));
}

Future<void> showDailyResult(BuildContext context, String game, Map r) {
  final rank = (r['rank'] as num?)?.toInt();
  final players = (r['players'] as num?)?.toInt() ?? 0;
  final streak = (r['streak'] as num?)?.toInt() ?? 0;
  final hints = (r['hints'] as num?)?.toInt() ?? 0;
  final secs = (r['seconds'] as num?)?.toInt() ?? 0;
  final top = ((r['top'] as List?) ?? const []).cast<Map>();
  HapticFeedback.mediumImpact();
  return showModalBottomSheet(
    context: context,
    showDragHandle: false,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      builder: (c, scroll) => Container(
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 10, 20, 24), children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          // The headline card
          Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF2E3A87), Color(0xFF7C5CC4), Color(0xFFF28C6A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [BoxShadow(color: const Color(0xFF7C5CC4).withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10))],
            ),
            child: Column(children: [
              Text('AAJA KO JHAMGAT', style: T.lab.copyWith(color: Colors.white70, letterSpacing: 2, fontSize: 11.5)),
              const SizedBox(height: 8),
              if (rank != null) ...[
                Text(ordinal(rank), style: T.t1.copyWith(color: Colors.white, fontSize: 52, height: 1, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('of ${_count(players)} ${players == 1 ? 'player' : 'players'} today', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
              ] else
                Text('Solved!', style: T.t1.copyWith(color: Colors.white, fontSize: 40)),
              const SizedBox(height: 16),
              Row(children: [
                _stat('⏱', mmss(secs), 'time'),
                _stat(hints == 0 ? '⭐' : '💡', hints == 0 ? 'None' : '$hints', 'hints'),
                _stat('🔥', '$streak', streak == 1 ? 'day streak' : 'days streak'),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _flame, minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                onPressed: () => SharePlus.instance.share(ShareParams(text: dailyShareText(r))),
                icon: const Icon(Icons.ios_share_rounded),
                label: Text('Challenge friends', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Center(child: Text('A new puzzle arrives at midnight. Keep your streak going!', style: T.cap)),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('TODAY\'S TOP 10', style: T.lab),
            const SizedBox(height: 6),
            for (var i = 0; i < top.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: top[i]['me'] == true ? C.tint(_flame, 0.10) : C.bg,
                  borderRadius: BorderRadius.circular(14),
                  border: top[i]['me'] == true ? Border.all(color: C.tint(_flame, 0.5)) : null,
                ),
                child: Row(children: [
                  SizedBox(
                    width: 28,
                    child: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}', style: T.body.copyWith(fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                  ),
                  const SizedBox(width: 8),
                  Avatar.of(top[i]['user'], size: 32),
                  const SizedBox(width: 10),
                  Expanded(child: Text(top[i]['me'] == true ? 'You' : '${top[i]['user']?['name'] ?? 'Player'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w700))),
                  Text('${mmss((top[i]['seconds'] as num).toInt())} · ${(top[i]['hints'] as num).toInt() == 0 ? '⭐' : '💡${top[i]['hints']}'}', style: T.cap.copyWith(fontWeight: FontWeight.w700)),
                ]),
              ),
          ],
        ]),
      ),
    ),
  );
}

Widget _stat(String icon, String value, String label) => Expanded(
      child: Column(children: [
        Text(icon, style: const TextStyle(fontSize: 20)),
        const SizedBox(height: 2),
        Text(value, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
        Text(label, style: T.cap.copyWith(color: Colors.white70, fontSize: 11.5)),
      ]),
    );

/// Today's challenge as a card: "Play" before, "12th of 340 · 🔥 3" after. Used on Home and the Games hub.
class DailyCard extends StatefulWidget {
  const DailyCard({super.key, this.compact = false});
  final bool compact;

  @override
  State<DailyCard> createState() => _DailyCardState();
}

class _DailyCardState extends State<DailyCard> {
  Map? today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await apiOf(context).get('/api/daily') as Map;
      if (mounted) setState(() => today = r);
    } catch (_) {}
  }

  Future<void> _openSudoku(Map t) async {
    final d = t['SUDOKU'] as Map?;
    if (d == null) return;
    if (d['done'] == true) {
      await showDailyResult(context, 'SUDOKU', d);
    } else {
      await Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute(builder: (_) => SudokuScreen(level: 'medium', number: (d['puzzle'] as num).toInt(), daily: true)));
    }
    _load();
  }

  /// Today's puzzles: the same word puzzle and Sudoku for everyone in Nepal, as two tiles with a little drawing each.
  @override
  Widget build(BuildContext context) {
    final t = today;
    final a = t?['AKSHAR'] as Map?, s = t?['SUDOKU'] as Map?;
    int n(Map? m, String k) => (m?[k] as num?)?.toInt() ?? 0;
    final streak = [n(a, 'streak'), n(s, 'streak')].reduce((x, y) => x > y ? x : y);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (streak > 1)
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('🔥 $streak days in a row', style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: _flame)),
        ),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: _tile(
              art: const _WordArt(),
              tint: C.lt(0xFFEEF0FF),
              title: 'Word puzzle',
              m: a,
              onTap: t == null ? null : () async {
                await openDaily(context, t);
                _load();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _tile(
              art: const _GridArt(),
              tint: C.lt(0xFFFBF1E6),
              title: 'Sudoku',
              m: s,
              onTap: t == null || s == null ? null : () => _openSudoku(t),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _tile({required Widget art, required Color tint, required String title, required Map? m, VoidCallback? onTap}) {
    final done = m?['done'] == true;
    final players = (m?['players'] as num?)?.toInt() ?? 0;
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 82,
            color: tint,
            child: Stack(children: [
              Center(child: art),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5))),
                Icon(done ? Icons.ios_share_rounded : Icons.arrow_forward_rounded, size: 17, color: done ? C.text2 : _ink),
              ]),
              const SizedBox(height: 2),
              Text(
                today == null
                    ? 'Loading…'
                    : m == null
                        ? 'Coming soon'
                        : done
                            ? '${ordinal((m['rank'] as num).toInt())} of ${_count(players)} · ${mmss((m['seconds'] as num?)?.toInt() ?? 0)}'
                            : players == 0
                                ? 'Be the first today'
                                : '${_count(players)} played today',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.cap.copyWith(fontSize: 12.5, color: done ? C.text : C.text2, fontWeight: done ? FontWeight.w700 : null),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Five letters on a wheel, the way the word puzzle is played.
class _WordArt extends StatelessWidget {
  const _WordArt();

  @override
  Widget build(BuildContext context) {
    const letters = ['J', 'H', 'A', 'M', 'G'];
    return SizedBox(
      width: 66,
      height: 66,
      child: Stack(children: [
        Center(
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: const Color(0xFFD7DBFF))),
          ),
        ),
        for (var i = 0; i < letters.length; i++)
          Positioned(
            left: 33 + 21 * math.sin(i * 2 * math.pi / letters.length) - 9,
            top: 33 - 21 * math.cos(i * 2 * math.pi / letters.length) - 9,
            child: SizedBox(
              width: 18,
              height: 18,
              child: Center(
                child: Text(letters[i], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: i < 3 ? const Color(0xFF4F46E5) : const Color(0xFF8A8FB8))),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A corner of a Sudoku grid, with the number you just placed.
class _GridArt extends StatelessWidget {
  const _GridArt();

  @override
  Widget build(BuildContext context) {
    const d = ['5', '', '3', '', '7', '', '9', '', '1'];
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF1E2433), width: 1.6)),
      child: GridView.count(
        crossAxisCount: 3,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          for (var i = 0; i < 9; i++)
            Container(
              decoration: BoxDecoration(
                color: i == 4 ? const Color(0xFFD9481C).withValues(alpha: 0.14) : null,
                border: Border(
                  right: i % 3 < 2 ? const BorderSide(color: Color(0xFFE2DBCD)) : BorderSide.none,
                  bottom: i < 6 ? const BorderSide(color: Color(0xFFE2DBCD)) : BorderSide.none,
                ),
              ),
              alignment: Alignment.center,
              child: Text(d[i], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: i == 4 ? const Color(0xFFD9481C) : const Color(0xFF1E2433))),
            ),
        ],
      ),
    );
  }
}



/// Today's Sudoku as one quiet row (Games corner at the end of Explore).
class DailySudokuRow extends StatefulWidget {
  const DailySudokuRow({super.key});
  @override
  State<DailySudokuRow> createState() => _DailySudokuRowState();
}

class _DailySudokuRowState extends State<DailySudokuRow> {
  Map? today;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await apiOf(context).get('/api/daily') as Map;
      if (mounted) setState(() => today = r);
    } catch (_) {}
  }

  Future<void> _open() async {
    final d = today?['SUDOKU'] as Map?;
    if (d == null) return;
    if (d['done'] == true) {
      await showDailyResult(context, 'SUDOKU', d);
    } else {
      await Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute(builder: (_) => SudokuScreen(level: 'medium', number: (d['puzzle'] as num).toInt(), daily: true)));
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final m = today?['SUDOKU'] as Map?;
    final done = m?['done'] == true;
    final players = (m?['players'] as num?)?.toInt() ?? 0;
    final streak = (m?['streak'] as num?)?.toInt() ?? 0;
    final sub = today == null
        ? 'Loading…'
        : m == null
            ? 'Coming soon'
            : done
                ? 'Done · ${ordinal((m['rank'] as num).toInt())} of ${_count(players)} · ${mmss((m['seconds'] as num?)?.toInt() ?? 0)}${streak > 1 ? ' · $streak days in a row' : ''}'
                : players == 0
                    ? 'Same puzzle for everyone in Nepal. Be the first.'
                    : 'Same puzzle for everyone · ${_count(players)} played';
    return InkWell(
      onTap: m == null ? null : _open,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(children: [
          Icon(Icons.grid_3x3_rounded, size: 22, color: C.text2),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Today\'s Sudoku', style: T.body.copyWith(fontWeight: FontWeight.w700)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12.5)),
            ]),
          ),
          Icon(done ? Icons.ios_share_rounded : Icons.chevron_right_rounded, color: C.text3, size: done ? 19 : 24),
        ]),
      ),
    );
  }
}

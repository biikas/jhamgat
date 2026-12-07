import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'mela.dart';
import 'trek_data.dart';

/// The trek map: every stop from Kathmandu to Kala Patthar, where you are, where your friends are.
class TrekScreen extends StatefulWidget {
  const TrekScreen({super.key});

  @override
  State<TrekScreen> createState() => _TrekScreenState();
}

class _TrekScreenState extends State<TrekScreen> {
  List friends = [];

  @override
  void initState() {
    super.initState();
    apiOf(context).get('/api/games/leaderboard', {'scope': 'friends', 'period': 'all'}).then((d) {
      if (mounted) setState(() => friends = ((d as Map)['rows'] as List).where((r) => r['user']['id'] != sessionOf(context).me?['id']).toList());
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final level = (Points.me?['trekLevel'] as num?)?.toInt() ?? 1;
    final here = stopIndex(level);
    final me = {...meAsUser(context), 'frame': Points.me?['frame']};
    return Scaffold(
      appBar: AppBar(title: Text('Jhamgat Trek', style: T.t2)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Text('Each stop on the Everest Base Camp trail is five Mela Match levels. Progress is never lost.', style: T.cap),
        const SizedBox(height: 16),
        for (var i = trekStops.length - 1; i >= 0; i--) _stop(i, here, level, me),
        const SizedBox(height: 12),
        Btn('Play level $level', icon: Icons.play_arrow_rounded, onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MelaScreen())).then((_) => setState(() {}))),
      ]),
    );
  }

  Widget _stop(int i, int here, int level, Map me) {
    final (name, from, reward) = trekStops[i];
    final done = i < here, now = i == here;
    final people = friends.where((f) => stopIndex((f['trekLevel'] as num).toInt()) == i).toList();
    final color = done ? C.owed : now ? const Color(0xFFE0582B) : C.inputBorder;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 40,
          child: Column(children: [
            Container(width: 3, height: 10, color: i == trekStops.length - 1 ? Colors.transparent : color.withValues(alpha: 0.5)),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done || now ? color : Colors.white, border: Border.all(color: color, width: 2.5)),
              child: Icon(done ? Icons.check_rounded : now ? Icons.hiking_rounded : i == trekStops.length - 1 ? Icons.flag_rounded : Icons.lock_outline_rounded,
                  size: 17, color: done || now ? Colors.white : C.text2),
            ),
            Expanded(child: Container(width: 3, color: i == 0 ? Colors.transparent : (i <= here ? C.owed : C.inputBorder).withValues(alpha: 0.5))),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: S.card,
              border: Border.all(color: now ? const Color(0xFFE0582B) : Colors.transparent, width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(name, style: T.body.copyWith(fontWeight: FontWeight.w800))),
                Text('Levels $from–${from + 4}', style: T.cap.copyWith(fontSize: 12)),
              ]),
              if (now) Text('You\'re here · level $level', style: T.cap.copyWith(color: const Color(0xFFE0582B), fontWeight: FontWeight.w700)),
              if (reward != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Icon(done ? Icons.check_circle_rounded : Icons.card_giftcard_rounded, size: 15, color: done ? C.owed : const Color(0xFFB54708)),
                    const SizedBox(width: 5),
                    Flexible(child: Text(done ? 'Unlocked: $reward' : reward, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700))),
                  ]),
                ),
              if (people.isNotEmpty || now) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  if (now) _who(me, 'You'),
                  for (final p in people.take(6)) _who(p['user'], '${(p['user']['name'] as String).split(' ').first} · ${p['trekLevel']}'),
                ]),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _who(Map user, String label) => Container(
        padding: const EdgeInsets.fromLTRB(3, 3, 9, 3),
        decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Avatar.of(user, size: 22),
          const SizedBox(width: 5),
          Text(label, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: C.text)),
        ]),
      );
}

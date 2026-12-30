import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme.dart';
import '../chats/contacts.dart';
import '../games/daily.dart';
import 'aaja.dart';
import '../games/quick_match.dart';
import '../money/quick_add.dart';

/// "Today on Jhamgat", near the top of Explore (the tab Jhamgat opens on): things worth doing even before any of
/// your friends are here. Today's puzzle, a game with a real person, a 5-second spend record, the assistant and an
/// invite. Each tile goes straight to the thing, never to a setup screen.
class TodayOnJhamgat extends StatelessWidget {
  const TodayOnJhamgat({super.key, this.showFriends = false});
  /// Also list contacts who are on Jhamgat (when the tab has nothing else to show).
  final bool showFriends;

  @override
  Widget build(BuildContext context) {
    final tiles = <(IconData, Color, String, String, VoidCallback)>[
      (Icons.remove_circle_outline_rounded, const Color(0xFFB93815), 'Log a spend', 'Takes 5 seconds, only you see it', () => showQuickAdd(context)),
      (Icons.auto_awesome_outlined, const Color(0xFF7A5AF8), 'Ask Jhamgat', 'Bills, spending, reminders', () => context.push('/assistant')),
      (Icons.luggage_rounded, const Color(0xFFC8102E), 'Visiting Nepal?', 'Rupees, phrases, help', () => context.push('/visitor')),
      (Icons.person_add_alt_rounded, const Color(0xFFD9480F), 'Invite friends', 'Jhamgat is better together', () => _invite()),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
        child: Text('Today on Jhamgat', style: T.t2.copyWith(fontSize: 18)),
      ),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: AajaCard()),

      const SizedBox(height: 10),
      SizedBox(
        height: 112,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          itemCount: tiles.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (c, i) {
            final (icon, color, title, sub, onTap) = tiles[i];
            return Material(
              color: C.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: C.lt(0xFFE7E3DA))),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Container(
                  width: 146,
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, color: color, size: 24),
                    const Spacer(),
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 2),
                    Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 11.5, height: 1.25)),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
      if (showFriends) ...[
        const SizedBox(height: 14),
        const FriendsOnJhamgat(chattingWith: {}),
      ],
    ]);
  }

  void _invite() => SharePlus.instance.share(ShareParams(
        text: 'I\'m on Jhamgat: chat, play Callbreak and chess, plan outings and split bills with friends. Join me 👉 $playStore',
      ));
}


/// Games, at the end of Explore: today's Sudoku, a match with someone, and the full list. Kept quiet and last so
/// the tab is about going out; people who play find it in one place (and from the games button in Chats).
class GamesCorner extends StatelessWidget {
  const GamesCorner({super.key});

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String title, String sub, VoidCallback onTap) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(children: [
              Icon(icon, size: 22, color: C.text2),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(sub, style: T.cap.copyWith(fontSize: 12.5)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: C.text3),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 10),
        child: Text('Games', style: T.t2.copyWith(fontSize: 18)),
      ),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.border)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          const DailySudokuRow(),
          Divider(height: 1, indent: 52, color: C.border),
          row(Icons.people_alt_outlined, 'Play someone now', 'Chess or Ludo with a real person', () => openQuickMatch(context)),
          Divider(height: 1, indent: 52, color: C.border),
          row(Icons.sports_esports_outlined, 'All games', 'Callbreak, Marriage, Akshar, chess, Ludo', () => context.push('/games')),
        ]),
      ),
    ]);
  }
}

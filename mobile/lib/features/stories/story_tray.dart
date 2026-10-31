import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'story_editor.dart';
import 'story_share.dart' show closeFriendsGreen;
import 'story_viewer.dart';

/// Is Stories on for me (early access)?
bool storiesEnabled(Map? me) => (me?['features'] as List?)?.contains('STORIES') == true;

/// The story row at the top of Home: my story (tap + to add), then people with new stories, then ones I've seen.
class StoryTray extends StatefulWidget {
  const StoryTray({super.key});

  @override
  State<StoryTray> createState() => StoryTrayState();
}

class StoryTrayState extends State<StoryTray> {
  Map? data;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = Map.from(await apiOf(context).get('/api/stories'));
      if (mounted) setState(() => data = r);
    } catch (_) {
      // The feed still works without stories.
    }
  }

  Future<void> _add() async {
    if (await startStory(context)) await load();
  }

  Future<void> _open(List<Map> people, int start) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(PageRouteBuilder(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, a, _) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(a), child: StoryViewerScreen(people: people, start: start))),
    ));
    await load();
  }

  Future<void> _unmute(Map row) async {
    final ok = await confirmDialog(context, title: 'Unmute ${firstName(row['user'])}?', body: 'Their stories go back to the front of your row.', confirm: 'Unmute');
    if (!ok || !mounted) return;
    try {
      await apiOf(context).delete('/api/stories/mute/${row['user']['id']}');
      await load();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null || d['enabled'] != true) return const SizedBox.shrink();
    final me = d['me'] as Map;
    final mine = (me['stories'] as List).cast<Map>();
    final people = (d['people'] as List).cast<Map>();
    final muted = (d['muted'] as List).cast<Map>();
    final all = [...people, ...muted];
    return SizedBox(
      height: 106,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2),
        children: [
          _Bubble(
            user: me['user'],
            label: 'Your story',
            ring: mine.isEmpty ? _Ring.none : _Ring.seen,
            add: true,
            onTap: mine.isEmpty ? _add : () => _open([me], 0),
            onAdd: _add,
          ),
          for (var i = 0; i < all.length; i++)
            Opacity(
              opacity: all[i]['muted'] == true ? 0.45 : 1,
              child: _Bubble(
                user: all[i]['user'],
                label: firstName(all[i]['user']),
                ring: all[i]['allSeen'] == true ? _Ring.seen : all[i]['closeFriends'] == true ? _Ring.close : _Ring.fresh,
                onTap: () => _open(all, i),
                onLongPress: all[i]['muted'] == true ? () => _unmute(all[i]) : null,
              ),
            ),
          if (all.isEmpty && mine.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8, top: 22),
              child: SizedBox(
                width: 210,
                child: Text('Stories from your contacts appear here for 24 hours. Add yours with +.', style: T.cap),
              ),
            ),
        ],
      ),
    );
  }
}

enum _Ring { none, fresh, close, seen }

class _Bubble extends StatelessWidget {
  const _Bubble({required this.user, required this.label, required this.ring, required this.onTap, this.add = false, this.onAdd, this.onLongPress});
  final dynamic user;
  final String label;
  final _Ring ring;
  final bool add;
  final VoidCallback onTap;
  final VoidCallback? onAdd;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final gradient = switch (ring) {
      _Ring.fresh => const SweepGradient(colors: [Color(0xFFF5A300), Color(0xFFE6399B), Color(0xFF7A5AF8), Color(0xFFF5A300)]),
      _Ring.close => const SweepGradient(colors: [closeFriendsGreen, Color(0xFF14C79A), closeFriendsGreen]),
      _Ring.seen => const SweepGradient(colors: [C.inputBorder, C.inputBorder]),
      _Ring.none => null,
    };
    return Semantics(
      button: true,
      label: add ? 'Your story' : '$label\'s story',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 72,
                height: 72,
                padding: EdgeInsets.all(ring == _Ring.seen ? 2 : 3),
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: gradient),
                child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: C.bg),
                  child: Avatar.of(user, size: 62),
                ),
              ),
              if (add)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: GestureDetector(
                    onTap: onAdd,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(color: C.community, shape: BoxShape.circle, border: Border.all(color: C.bg, width: 3)),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 17),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 5),
            SizedBox(
              width: 74,
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                  style: T.cap.copyWith(fontSize: 12, fontWeight: ring == _Ring.fresh || ring == _Ring.close ? FontWeight.w800 : FontWeight.w600, color: C.text)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Session-aware wrapper: only shows the tray when Stories is on for me.
class StoryTraySlot extends StatelessWidget {
  const StoryTraySlot({super.key, this.trayKey});
  final GlobalKey<StoryTrayState>? trayKey;

  @override
  Widget build(BuildContext context) => storiesEnabled(sessionOf(context).me) ? StoryTray(key: trayKey) : const SizedBox.shrink();
}

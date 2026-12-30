import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/buddies.dart';
import '../../core/platform.dart' as platform;
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Pick your Buddy: a character, its mood and a background. Returns the path of the finished PNG (for the
/// avatar picker to upload), or with [stickersOnly] just saves the choice so its moods show up as stickers.
class BuddyStudioScreen extends StatefulWidget {
  const BuddyStudioScreen({super.key, this.stickersOnly = false});
  final bool stickersOnly;

  @override
  State<BuddyStudioScreen> createState() => _BuddyStudioScreenState();
}

class _BuddyStudioScreenState extends State<BuddyStudioScreen> {
  late BuddyPick p = Buddies.pick.value ?? const BuddyPick('momo', 'happy', 0);
  bool saving = false;

  @override
  void initState() {
    super.initState();
    // Decode every mood of the chosen character up front, so switching moods is instant.
    WidgetsBinding.instance.addPostFrameCallback((_) => _precache(p.char));
  }

  void _precache(String char) {
    for (final m in Buddies.moods) {
      precacheImage(AssetImage(Buddies.asset(char, m.$1)), context);
    }
  }

  Future<void> _done() async {
    setState(() => saving = true);
    try {
      await Buddies.save(p);
      if (widget.stickersOnly) {
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      final bytes = await Buddies.avatarPng(p);
      final path = await platform.writeTemp(bytes, 'buddy-${p.char}-${p.mood}-${DateTime.now().millisecondsSinceEpoch}.png', mime: 'image/png');
      if (mounted) Navigator.of(context).pop(path);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cols = Buddies.backgrounds[p.bg];
    final w = MediaQuery.sizeOf(context).width;
    final big = (w * 0.62).clamp(180.0, 300.0);
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(title: const Text('Your Buddy')),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
            // the stage
            Center(
              child: Container(
                width: big,
                height: big,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(center: const Alignment(-0.16, -0.36), radius: 0.9, colors: cols),
                  boxShadow: [BoxShadow(color: cols.last.withValues(alpha: 0.45), blurRadius: 30, offset: const Offset(0, 12))],
                ),
                child: ClipOval(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(big * 0.04, big * 0.07, big * 0.04, big * 0.01),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: 0.86, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                      child: BuddyImage(p.char, p.mood, key: ValueKey('${p.char}${p.mood}'), size: big, alive: true),
                    ),
                  ),
                ),
              ),
            ),
            const Gap(10),
            Center(child: Text('${Buddies.charName(p.char)} · ${Buddies.mood(p.mood).$2}', style: T.t2.copyWith(fontSize: 18))),
            const Gap(18),
            const SectionLabel('Character'),
            const Gap(8),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: Buddies.chars.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final (key, name, _) = Buddies.chars[i];
                  final on = p.char == key;
                  return _Tile(
                    selected: on,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _precache(key);
                      setState(() => p = p.copyWith(char: key));
                    },
                    child: Column(children: [
                      BuddyImage(key, on ? p.mood : 'happy', size: 72),
                      const SizedBox(height: 4),
                      Text(name, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: on ? C.accent : C.text2)),
                    ]),
                  );
                },
              ),
            ),
            const Gap(18),
            const SectionLabel('Mood'),
            const Gap(8),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.95,
              children: [
                for (final (key, label, _) in Buddies.moods)
                  _Tile(
                    selected: p.mood == key,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => p = p.copyWith(mood: key));
                    },
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      BuddyImage(p.char, key, size: 74),
                      const SizedBox(height: 2),
                      Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: p.mood == key ? C.accent : C.text2)),
                    ]),
                  ),
              ],
            ),
            if (!widget.stickersOnly) ...[
              const Gap(18),
              const SectionLabel('Background'),
              const Gap(8),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (var i = 0; i < Buddies.backgrounds.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => p = p.copyWith(bg: i)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: Buddies.backgrounds[i], begin: Alignment.topLeft, end: Alignment.bottomRight),
                        border: Border.all(color: p.bg == i ? C.accent : C.border, width: p.bg == i ? 3 : 1),
                      ),
                    ),
                  ),
              ]),
            ],
            const Gap(12),
            Text(
              widget.stickersOnly
                  ? 'Your Buddy\'s moods become stickers you can send in any chat.'
                  : 'Your Buddy becomes your profile picture. Change its mood any time from your profile, and send its moods as stickers.',
              style: T.cap,
            ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Btn(widget.stickersOnly ? 'Use for stickers' : 'Use as my picture', icon: Icons.check_rounded, busy: saving, onPressed: _done),
          ),
        ),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 92,
        decoration: BoxDecoration(
          color: selected ? C.tint(C.accent, 0.1) : C.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? C.accent : C.border, width: selected ? 2 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: Padding(padding: const EdgeInsets.all(6), child: child)),
        ),
      );
}

/// "Today's mood": swap your Buddy's expression; the new picture replaces your profile photo straight away.
Future<void> showBuddyMoodSheet(BuildContext context) async {
  final cur = Buddies.pick.value;
  if (cur == null) return;
  final mood = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('How are you feeling?', style: T.t2.copyWith(fontSize: 19)),
          const SizedBox(height: 2),
          Text('Your ${Buddies.charName(cur.char)} changes its face for everyone.', style: T.cap),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.0,
            children: [
              for (final (key, label, _) in Buddies.moods)
                _Tile(
                  selected: cur.mood == key,
                  onTap: () => Navigator.pop(c, key),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    BuddyImage(cur.char, key, size: 70),
                    Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w800)),
                  ]),
                ),
            ],
          ),
        ]),
      ),
    ),
  );
  if (mood == null || mood == cur.mood || !context.mounted) return;
  final s = sessionOf(context);
  final next = cur.copyWith(mood: mood);
  try {
    final bytes = await Buddies.avatarPng(next);
    final path = await platform.writeTemp(bytes, 'buddy-${next.char}-$mood.png', mime: 'image/png');
    final up = await s.api.upload('/api/files', path, {'purpose': 'AVATAR'}, contentType: 'image/png');
    s.setMe(Map<String, dynamic>.from(await s.api.put('/api/me/avatar', {'fileId': up['id']})));
    await Buddies.save(next);
    if (context.mounted) toast(context, 'Feeling ${Buddies.mood(mood).$2.toLowerCase()} ${Buddies.mood(mood).$3}');
  } catch (e) {
    if (context.mounted) showErr(context, e);
  }
}

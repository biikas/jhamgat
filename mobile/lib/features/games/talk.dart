import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';

/// Chat and reactions over every table game (Chess, Ludo, Callbreak, Marriage): online, and against the computer
/// (which answers).
/// - A small chat button; its sheet has reactions, quick phrases and (with friends) a text box.
/// - What others say pops up as a bubble for a few seconds; reactions float up from the bottom.
/// Strangers in a quick match get phrases and reactions only (the server enforces this too).
const gameReactions = ['😂', '😮', '😎', '🔥', '👏', '😡', '😢', '❤️', '🎉', '🤝', '😱', '🙏'];
const gamePhrases = ['Hi 👋', 'Good luck!', 'Nice move!', 'Oops 😅', 'Well played 👏', 'Thinking… 🤔', 'Your turn!', 'Hurry up 😄', 'So close!', 'GG 🤝', 'Rematch?', 'Bye 👋'];

class GameTalkLayer extends StatefulWidget {
  const GameTalkLayer({super.key, required this.host});
  final GameHost host;

  @override
  State<GameTalkLayer> createState() => _GameTalkLayerState();
}

class _Pop {
  _Pop(this.id, this.who, this.text, this.emoji, this.mine);
  final int id;
  final String who;
  final String? text;
  final String? emoji;
  final bool mine;
}

class _GameTalkLayerState extends State<GameTalkLayer> with TickerProviderStateMixin {
  final seen = <int>{};
  final pops = <_Pop>[];
  final floats = <(int, String, AnimationController, double)>[];
  int unread = 0;
  bool open = false;
  final rng = math.Random();

  GameHost get h => widget.host;

  @override
  void initState() {
    super.initState();
    for (final t in h.talk) {
      seen.add((t['id'] as num).toInt()); // what was said before we opened the game isn't replayed
    }
    h.addListener(_changed);
  }

  @override
  void dispose() {
    h.removeListener(_changed);
    for (final f in floats) {
      f.$3.dispose();
    }
    super.dispose();
  }

  void _changed() {
    var fresh = false;
    for (final t in h.talk) {
      final id = (t['id'] as num).toInt();
      if (!seen.add(id)) continue;
      final seat = (t['seat'] as num?)?.toInt() ?? -1;
      final mine = seat == h.mySeat;
      final who = mine ? 'You' : (seat >= 0 && seat < h.seats.length ? h.seatName(seat) : 'Player');
      if (t['emoji'] != null) _float('${t['emoji']}');
      if (t['text'] != null || t['emoji'] != null) {
        final p = _Pop(id, who, t['text'] as String?, t['text'] == null ? t['emoji'] as String? : null, mine);
        pops.add(p);
        if (pops.length > 3) pops.removeAt(0);
        Future.delayed(const Duration(milliseconds: 3600), () {
          if (mounted) setState(() => pops.remove(p));
        });
      }
      if (!mine) {
        fresh = true;
        if (!open) unread++;
      }
    }
    if (fresh) HapticFeedback.selectionClick();
    if (mounted) setState(() {});
  }

  void _float(String emoji) {
    final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700), animationBehavior: AnimationBehavior.preserve);
    final f = (DateTime.now().microsecondsSinceEpoch, emoji, c, 0.15 + rng.nextDouble() * 0.7);
    floats.add(f);
    c.forward().whenComplete(() {
      if (!mounted) return;
      setState(() => floats.remove(f));
      c.dispose();
    });
  }

  Future<void> _send({String? text, String? emoji}) async {
    HapticFeedback.lightImpact();
    try {
      await h.say(text: text, emoji: emoji);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _sheet() async {
    setState(() {
      open = true;
      unread = 0;
    });
    final input = TextEditingController();
    await showModalBottomSheet(
      context: context,
      showDragHandle: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: SafeArea(
            top: false,
            child: ListenableBuilder(
              listenable: h,
              builder: (c, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SizedBox(height: 8),
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2)))),
                // The conversation so far
                if (h.talk.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: ListView(reverse: true, shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 10, 16, 4), children: [
                      for (final t in h.talk.reversed.take(20))
                        Align(
                          alignment: (t['seat'] as num?)?.toInt() == h.mySeat ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: (t['seat'] as num?)?.toInt() == h.mySeat ? C.tint(C.groups, 0.14) : C.bg,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              '${(t['seat'] as num?)?.toInt() == h.mySeat ? '' : '${h.seatName((t['seat'] as num).toInt())}: '}${[t['text'], t['emoji']].whereType<String>().join(' ')}',
                              style: T.body.copyWith(fontSize: 14),
                            ),
                          ),
                        ),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, children: [
                    for (final e in gameReactions)
                      InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => _send(emoji: e),
                        child: Padding(padding: const EdgeInsets.all(6), child: Text(e, style: const TextStyle(fontSize: 28))),
                      ),
                  ]),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), children: [
                    for (final p in gamePhrases)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(p),
                          labelStyle: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text),
                          backgroundColor: C.bg,
                          side: BorderSide.none,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          onPressed: () => _send(text: p),
                        ),
                      ),
                  ]),
                ),
                if (!h.publicMatch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          maxLength: 120,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.send,
                          decoration: const InputDecoration(hintText: 'Say something…', counterText: '', isDense: true),
                          onSubmitted: (v) {
                            if (v.trim().isEmpty) return;
                            _send(text: v.trim());
                            input.clear();
                          },
                        ),
                      ),
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: C.groups),
                        onPressed: () {
                          if (input.text.trim().isEmpty) return;
                          _send(text: input.text.trim());
                          input.clear();
                        },
                        icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                      ),
                    ]),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: Text('Quick match: friendly phrases only. Add each other as friends to chat freely.', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 12)),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
    input.dispose();
    if (mounted) setState(() => open = false);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final size = MediaQuery.sizeOf(context);
    return Stack(children: [
      // Reactions floating up
      for (final (k, e, c, x) in floats)
        Positioned(
          key: ValueKey(k),
          left: size.width * x - 24,
          bottom: 80,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: c,
              builder: (_, _) {
                final t = Curves.easeOut.transform(c.value);
                return Transform.translate(
                  offset: Offset(0, -t * size.height * 0.45),
                  child: Opacity(
                    opacity: (1 - c.value).clamp(0, 1),
                    child: Transform.scale(scale: 0.8 + 0.8 * math.sin(math.min(1, c.value * 3) * math.pi / 2), child: Text(e, style: const TextStyle(fontSize: 44))),
                  ),
                );
              },
            ),
          ),
        ),
      // Speech bubbles
      Positioned(
        top: top + 62,
        left: 60,
        right: 60,
        child: IgnorePointer(
          child: Column(children: [
            for (final p in pops)
              TweenAnimationBuilder<double>(
                key: ValueKey(p.id),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                builder: (c, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.scale(scale: 0.85 + 0.15 * v, child: child)),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.mine ? const Color(0xEE1B1F3B) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))],
                  ),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: '${p.who}  ', style: T.cap.copyWith(fontWeight: FontWeight.w900, color: p.mine ? Colors.white70 : C.groups)),
                      TextSpan(text: p.text ?? p.emoji ?? '', style: T.body.copyWith(fontWeight: FontWeight.w700, color: p.mine ? Colors.white : C.text, fontSize: p.text == null ? 22 : 14.5)),
                    ]),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ]),
        ),
      ),
      // The chat button
      Positioned(
        right: 10,
        top: top + 62,
        child: Material(
          color: Colors.transparent,
          child: Stack(clipBehavior: Clip.none, children: [
            InkWell(
              customBorder: const CircleBorder(),
              onTap: _sheet,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0x8C10141C),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.chat_bubble_outline_rounded, color: Colors.white, size: 20),
              ),
            ),
            if (unread > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: C.err, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                  child: Text('$unread', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11)),
                ),
              ),
          ]),
        ),
      ),
    ]);
  }
}

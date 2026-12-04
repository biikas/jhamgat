import 'package:flutter/material.dart';

import 'gifs.dart';
import 'nepali_emoji.dart';
import 'theme.dart';
import 'widgets.dart';

/// Nepali stickers and emoji, shown where the keyboard was. Stickers send straight away; emoji go into the text.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({super.key, required this.onSticker, required this.onGif, required this.onEmoji, required this.accent, this.initialTab = 0});
  final ValueChanged<NepaliSticker> onSticker;
  final ValueChanged<String> onGif;
  final ValueChanged<String> onEmoji;
  final Color accent;

  /// 0 = stickers, 1 = GIFs, 2+ = emoji groups.
  final int initialTab;

  @override
  State<EmojiPanel> createState() => EmojiPanelState();
}

class EmojiPanelState extends State<EmojiPanel> {
  late int tab = widget.initialTab; // 0 = stickers, 1 = GIFs, then each emoji group

  @override
  Widget build(BuildContext context) {
    final tabs = [('🎁', 'Stickers'), ('🎞️', 'GIF'), for (final (icon, label, _) in nepaliEmoji) (icon, label)];
    return Container(
      height: tab == 1 ? 340 : 290,
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.border))),
      child: Column(children: [
        SizedBox(
          height: 46,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), children: [
            for (var i = 0; i < tabs.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  avatar: Text(tabs[i].$1, style: const TextStyle(fontSize: 16)),
                  label: Text(tabs[i].$2),
                  labelStyle: T.cap.copyWith(fontWeight: FontWeight.w700, color: tab == i ? Colors.white : C.text3),
                  selectedColor: widget.accent,
                  selected: tab == i,
                  onSelected: (_) => setState(() => tab = i),
                ),
              ),
          ]),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: tab == 0
                ? GridView.count(
                    key: const ValueKey('stickers'),
                    crossAxisCount: 3,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.05,
                    children: [
                      for (final st in NepaliSticker.all)
                        Pressable(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => widget.onSticker(st),
                            child: Center(child: StickerArt(st, size: 100)),
                          ),
                        ),
                    ],
                  )
                : tab == 1
                ? GifPanel(key: const ValueKey('gifs'), onGif: widget.onGif, accent: widget.accent)
                : GridView.count(
                    key: ValueKey('emoji$tab'),
                    crossAxisCount: 8,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                    children: [
                      for (final e in nepaliEmoji[tab - 2].$3)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => widget.onEmoji(e),
                          child: Center(child: Text(e, style: const TextStyle(fontSize: 27))),
                        ),
                    ],
                  ),
          ),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';

import '../../core/chat_scenes.dart';
import '../../core/chat_themes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Pick the chat's shared theme. Returns true when it changed.
Future<bool> showThemePicker(BuildContext context, int groupId, String? current) async {
  final picked = await showModalBottomSheet<ChatTheme>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.94,
      builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Text('Chat theme', style: T.t2),
        const Gap(2),
        Text('Everyone in this chat sees the one you pick.', style: T.cap),
        for (final g in ChatTheme.groups) ...[
          const Gap(16),
          Text(g == 'Moving' ? 'Moving scenes' : g, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text, fontSize: 13.5)),
          if (g == 'Moving')
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('Live backgrounds. Messages like "happy birthday" or "love you" also light up the screen.', style: T.cap.copyWith(fontSize: 12)),
            ),
          const Gap(8),
          if (g == 'Moving')
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 10,
              childAspectRatio: 0.58,
              children: [
                for (final t in ChatTheme.all.where((t) => t.group == g)) _LiveTile(t, selected: ChatTheme.of(current).key == t.key, onTap: () => Navigator.pop(c, t)),
              ],
            )
          else
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.72,
            children: [
              for (final t in ChatTheme.all.where((t) => t.group == g)) _ThemeTile(t, selected: ChatTheme.of(current).key == t.key, onTap: () => Navigator.pop(c, t)),
            ],
          ),
        ],
      ]),
    ),
  );
  if (picked == null || picked.key == ChatTheme.of(current).key || !context.mounted) return false;
  try {
    await apiOf(context).post('/api/groups/$groupId/appearance', {'theme': picked.key});
    if (context.mounted) toast(context, '${picked.emoji} ${picked.label} theme on');
    return true;
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return false;
  }
}

/// A moving scene, playing in a little phone-shaped preview with two bubbles on top.
class _LiveTile extends StatelessWidget {
  const _LiveTile(this.t, {required this.selected, required this.onTap});
  final ChatTheme t;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${t.label} moving theme',
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          onTap: onTap,
          child: Column(children: [
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: selected ? t.accent : Colors.transparent, width: 2.5),
                ),
                padding: const EdgeInsets.all(2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Stack(children: [
                    Positioned.fill(child: LiveScene(scene: t.scene!, speed: 1.6)),
                    Positioned(
                      left: 8,
                      top: 34,
                      child: Container(width: 44, height: 14, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.95), borderRadius: BorderRadius.circular(8))),
                    ),
                    Positioned(
                      right: 8,
                      top: 54,
                      child: Container(width: 52, height: 14, decoration: BoxDecoration(color: t.bubble, borderRadius: BorderRadius.circular(8))),
                    ),
                    if (selected)
                      Positioned(
                        right: 6,
                        top: 6,
                        child: CircleAvatar(radius: 10, backgroundColor: t.accent, child: const Icon(Icons.check, size: 13, color: Colors.white)),
                      ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: C.text)),
          ]),
        ),
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile(this.t, {required this.selected, required this.onTap});
  final ChatTheme t;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${t.label} theme',
      excludeSemantics: true,
      child: Pressable(
        child: GestureDetector(
          onTap: onTap,
          child: Column(children: [
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: t.background),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: selected ? t.accent : C.border, width: selected ? 2.5 : 1),
                ),
                padding: const EdgeInsets.all(6),
                child: Column(children: [
                  Align(alignment: Alignment.topLeft, child: Text(t.emoji, style: const TextStyle(fontSize: 18))),
                  const Spacer(),
                  // A tiny conversation preview: their bubble, then mine.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(width: 34, height: 10, decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(6))),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(width: 40, height: 10, decoration: BoxDecoration(color: t.bubble, borderRadius: BorderRadius.circular(6))),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: CircleAvatar(radius: 7, backgroundColor: t.accent, child: selected ? const Icon(Icons.check, size: 10, color: Colors.white) : null),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 4),
            Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12, fontWeight: selected ? FontWeight.w800 : FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}

/// Rename a group from the chat. Anyone in the group can, like WhatsApp; the chat shows who changed it.
Future<bool> showRenameSheet(BuildContext context, int groupId, String current) async {
  final name = TextEditingController(text: current);
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Group name', style: T.t2),
        const Gap(12),
        TextField(
          controller: name,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Group name', hintText: 'e.g. Dashain Gang 🪁'),
        ),
        const Gap(8),
        ValueListenableBuilder(
          valueListenable: name,
          builder: (c, v, _) => Btn('Save', icon: Icons.check_rounded,
              onPressed: v.text.trim().length < 2 || v.text.trim() == current ? null : () => Navigator.pop(c, true)),
        ),
      ]),
    ),
  );
  if (ok != true || !context.mounted) return false;
  try {
    await apiOf(context).post('/api/groups/$groupId/appearance', {'name': name.text.trim()});
    if (context.mounted) sessionOf(context).dataChanged();
    return true;
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return false;
  }
}

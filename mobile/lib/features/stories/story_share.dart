import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chats/contacts.dart';
import '../community/new_post.dart' show PeoplePicker;

const closeFriendsGreen = Color(0xFF12B76A);

class StoryAudienceChoice {
  StoryAudienceChoice(this.audience, this.ids, this.allowReplies);
  final String audience; // CONTACTS, SELECTED, CLOSE
  final List<int> ids;
  final bool allowReplies;
}

/// Who sees the story: my contacts on Jhamgat, close friends, or people I choose. Replies on or off.
Future<StoryAudienceChoice?> showStoryShareSheet(BuildContext context, {required int count}) => showModalBottomSheet<StoryAudienceChoice>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ShareSheet(count: count),
    );

/// Pick close friends from contacts on Jhamgat and save the list. Returns the new count.
Future<int?> editCloseFriends(BuildContext context, List<PhoneContact> contacts, Set<int> current) async {
  final api = apiOf(context);
  final picked = await Navigator.of(context, rootNavigator: true).push<Set<int>>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PeoplePicker(contacts: contacts, initial: current, title: 'Close friends', color: closeFriendsGreen, allowEmpty: true),
  ));
  if (picked == null || !context.mounted) return null;
  try {
    final r = await api.put('/api/stories/close-friends', {'ids': picked.toList()});
    return (r['ids'] as List).length;
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return null;
  }
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.count});
  final int count;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  List<PhoneContact>? contacts;
  Set<int> close = {};
  final chosen = <int>{};
  String audience = 'CONTACTS';
  bool replies = true;
  bool denied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    try {
      var ok = await ContactBook.hasPermission();
      if (!ok) ok = await ContactBook.requestPermission();
      if (!ok) {
        if (mounted) setState(() => denied = true);
        return;
      }
      final (on, _) = await ContactBook.load(api);
      final cf = await api.get('/api/stories/close-friends');
      if (!mounted) return;
      setState(() {
        contacts = on;
        close = {for (final x in cf['ids'] as List) (x as num).toInt()};
      });
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  List<int> get _ids => switch (audience) {
        'CONTACTS' => [for (final c in contacts ?? <PhoneContact>[]) (c.user!['id'] as num).toInt()],
        'SELECTED' => chosen.toList(),
        _ => close.toList(),
      };

  Future<void> _editClose() async {
    final n = await editCloseFriends(context, contacts ?? const [], close);
    if (n == null || !mounted) return;
    final cf = await apiOf(context).get('/api/stories/close-friends');
    if (mounted) setState(() => close = {for (final x in cf['ids'] as List) (x as num).toInt()});
  }

  Future<void> _choose() async {
    final picked = await Navigator.of(context, rootNavigator: true).push<Set<int>>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => PeoplePicker(contacts: contacts ?? const [], initial: chosen),
    ));
    if (picked == null || !mounted) return;
    setState(() {
      chosen
        ..clear()
        ..addAll(picked);
      audience = 'SELECTED';
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = contacts != null;
    final n = contacts?.length ?? 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 2), child: Text('Share to your story', style: T.t2)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(widget.count == 1 ? 'Visible for 24 hours. You\'ll see who viewed it.' : '${widget.count} photos and videos, visible for 24 hours.', style: T.cap),
          ),
          if (denied)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Note(text: 'Allow contacts so Jhamgat can find your friends. Numbers are only compared, never stored.'),
            )
          else if (!ready)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else ...[
            _Option(
              icon: Icons.contacts_rounded,
              color: C.accent,
              title: 'My contacts',
              subtitle: '$n ${n == 1 ? 'person' : 'people'} on Jhamgat',
              selected: audience == 'CONTACTS',
              onTap: () => setState(() => audience = 'CONTACTS'),
            ),
            _Option(
              icon: Icons.star_rounded,
              color: closeFriendsGreen,
              title: 'Close friends',
              subtitle: close.isEmpty ? 'Make a list of your favourite people' : '${close.length} ${close.length == 1 ? 'person' : 'people'} · a green ring shows it\'s just for them',
              selected: audience == 'CLOSE',
              trailing: TextButton(onPressed: _editClose, child: Text(close.isEmpty ? 'Add' : 'Edit')),
              onTap: () => close.isEmpty ? _editClose().then((_) => setState(() => audience = close.isEmpty ? audience : 'CLOSE')) : setState(() => audience = 'CLOSE'),
            ),
            _Option(
              icon: Icons.people_alt_rounded,
              color: C.community,
              title: 'Only share with…',
              subtitle: chosen.isEmpty ? 'Pick people from your contacts' : '${chosen.length} chosen',
              selected: audience == 'SELECTED',
              onTap: _choose,
            ),
            SwitchListTile(
              value: replies,
              onChanged: (v) => setState(() => replies = v),
              secondary: const IconBadge(Icons.chat_bubble_rounded, color: C.chat, size: 38),
              title: Text('Replies and reactions', style: T.body.copyWith(fontWeight: FontWeight.w700)),
              subtitle: Text(replies ? 'They arrive in your chats' : 'Off for this story', style: T.cap),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Btn(
                _ids.isEmpty ? 'Nobody to share with yet' : 'Share story',
                icon: Icons.send_rounded,
                onPressed: _ids.isEmpty ? null : () => Navigator.pop(context, StoryAudienceChoice(audience, _ids, replies)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.color, required this.title, required this.subtitle, required this.selected, required this.onTap, this.trailing});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
        onTap: onTap,
        leading: IconBadge(icon, color: color, size: 40, filled: selected),
        title: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: T.cap),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          ?trailing,
          Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: selected ? color : C.text2),
        ]),
      );
}

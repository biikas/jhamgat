import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// "Mute notifications" like WhatsApp: 8 hours, 1 week or always. Muted chats don't ring, but an @mention
/// still gets through. Returns true when something changed.
Future<bool> toggleMute(BuildContext context, int groupId, Map g) async {
  final api = apiOf(context);
  if (g['muted'] == true) {
    try {
      await api.post('/api/groups/$groupId/mute', {'value': false});
      if (context.mounted) toast(context, 'Notifications are on again.');
      return true;
    } catch (e) {
      if (context.mounted) showErr(context, e);
      return false;
    }
  }
  final hours = await showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Mute notifications', style: T.t2.copyWith(fontSize: 19)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('You won\'t get message alerts from "${g['name']}". You\'ll still hear if someone @mentions you.', style: T.cap),
        ),
        ListTile(leading: const Icon(Icons.schedule_rounded), title: const Text('8 hours'), onTap: () => Navigator.pop(c, 8)),
        ListTile(leading: const Icon(Icons.date_range_rounded), title: const Text('1 week'), onTap: () => Navigator.pop(c, 24 * 7)),
        ListTile(leading: const Icon(Icons.notifications_off_rounded), title: const Text('Always'), onTap: () => Navigator.pop(c, 0)),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (hours == null || !context.mounted) return false;
  try {
    await api.post('/api/groups/$groupId/mute', {'value': true, if (hours > 0) 'hours': hours});
    if (context.mounted) toast(context, hours == 0 ? 'Muted.' : 'Muted for ${hours == 8 ? '8 hours' : '1 week'}.');
    return true;
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return false;
  }
}

/// Archive or unarchive a chat in my own list only (WhatsApp-style): it moves to "Archived" at the top of Chats,
/// stays there when new messages come, and its unread messages don't count on the Chats tab. Nobody else sees a change.
Future<bool> setArchivedForMe(BuildContext context, int groupId, bool archive) async {
  try {
    await apiOf(context).post('/api/groups/$groupId/archive-for-me', {'value': archive});
    if (context.mounted) toast(context, archive ? 'Chat archived. Find it under Archived at the top of Chats.' : 'Chat moved back to your Chats.');
    return true;
  } catch (e) {
    if (context.mounted) showErr(context, e);
    return false;
  }
}

/// Long-press menu for a chat in the list: archive and mute.
Future<bool> chatActions(BuildContext context, Map g) async {
  final id = (g['id'] as num).toInt();
  final archived = g['archivedByMe'] == true;
  final muted = g['muted'] == true;
  final pick = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('${g['name']}', style: T.t2.copyWith(fontSize: 19), maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        ListTile(
          leading: Icon(archived ? Icons.unarchive_outlined : Icons.archive_outlined),
          title: Text(archived ? 'Unarchive chat' : 'Archive chat'),
          subtitle: Text(archived ? 'Back to your Chats list' : 'Hide it from your Chats list. Only you see this.'),
          onTap: () => Navigator.pop(c, 'archive'),
        ),
        ListTile(
          leading: Icon(muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
          title: Text(muted ? 'Unmute notifications' : 'Mute notifications'),
          onTap: () => Navigator.pop(c, 'mute'),
        ),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (pick == null || !context.mounted) return false;
  return pick == 'archive' ? setArchivedForMe(context, id, !archived) : toggleMute(context, id, g);
}

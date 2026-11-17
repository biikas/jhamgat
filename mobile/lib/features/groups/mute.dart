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

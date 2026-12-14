import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// G08 · Members and join requests. Owner manages roles; admins moderate. Nobody can change another
/// person's payment details or confirm a payment on their behalf.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key, required this.groupId});
  final int groupId;

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final key = GlobalKey<LoaderState<Map>>();

  Future<void> _do(Future Function() f, String done) async {
    try {
      await f();
      key.currentState?.reload(silent: true);
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  void _menu(Map g, Map m) {
    final api = apiOf(context);
    final isOwner = g['isOwner'] == true;
    final canManage = g['canManage'] == true;
    final u = m['user'];
    final role = m['role'];
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: Avatar.of(u), title: Text(u['name'], style: T.t2), subtitle: Text(_role(role))),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: const Text('View profile'),
            subtitle: const Text('Message, call, story, groups in common'),
            onTap: () {
              Navigator.pop(c);
              context.push('/people/${u['id']}');
            },
          ),
          if (isOwner && role == 'MEMBER')
            ListTile(leading: const Icon(Icons.shield_outlined), title: const Text('Make admin'), subtitle: const Text('Can manage plans, invites and moderate chat'), onTap: () {
              Navigator.pop(c);
              _do(() => api.post('/api/groups/${widget.groupId}/members/${u['id']}/role', {'role': 'ADMIN'}), '${firstName(u)} is now an admin');
            }),
          if (isOwner && role == 'ADMIN')
            ListTile(leading: const Icon(Icons.remove_moderator_outlined), title: const Text('Remove admin role'), onTap: () {
              Navigator.pop(c);
              _do(() => api.post('/api/groups/${widget.groupId}/members/${u['id']}/role', {'role': 'MEMBER'}), '${firstName(u)} is now a member');
            }),
          if (isOwner && role != 'OWNER')
            ListTile(leading: const Icon(Icons.key_outlined), title: const Text('Make owner'), subtitle: const Text('You become an admin'), onTap: () async {
              Navigator.pop(c);
              if (await confirmDialog(context, title: 'Transfer ownership to ${firstName(u)}?', body: 'They will manage roles and can archive the group. You stay as an admin.', confirm: 'Transfer')) {
                _do(() => api.post('/api/groups/${widget.groupId}/transfer-ownership', {'userId': u['id']}), 'Ownership transferred');
              }
            }),
          if (canManage && role != 'OWNER' && !(role == 'ADMIN' && !isOwner))
            ListTile(
              leading: const Icon(Icons.person_remove_outlined, color: C.errInk),
              title: const Text('Remove from group', style: TextStyle(color: C.errInk)),
              onTap: () async {
                Navigator.pop(c);
                if (await confirmDialog(context,
                    title: 'Remove ${firstName(u)}?',
                    body: 'They lose access to the chat and plans. Bills they\'re part of stay, and they can still see and pay those.',
                    confirm: 'Remove',
                    destructive: true)) {
                  _do(() => api.post('/api/groups/${widget.groupId}/members/${u['id']}/remove'), '${firstName(u)} was removed');
                }
              },
            ),
          ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Report'), onTap: () async {
            Navigator.pop(c);
            final reason = await askText(context, title: 'Report ${firstName(u)}', hint: 'What happened?', action: 'Report');
            if (reason != null) _do(() => api.post('/api/reports', {'targetType': 'USER', 'targetId': u['id'], 'reason': reason}), 'Reported. Thanks.');
          }),
          ListTile(leading: const Icon(Icons.block), title: const Text('Block'), subtitle: const Text('Hides their messages. Shared bills stay visible.'), onTap: () {
            Navigator.pop(c);
            _do(() => api.post('/api/blocks/${u['id']}'), 'Blocked. You can unblock in Privacy.');
          }),
        ]),
      ),
    );
  }

  String _role(String r) => switch (r) { 'OWNER' => 'Owner', 'ADMIN' => 'Admin', _ => 'Member' };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Members')),
      body: Loader<Map>(
        key: key,
        load: () async => await apiOf(context).get('/api/groups/${widget.groupId}') as Map,
        builder: (context, g, reload) {
          final members = g['members'] as List;
          final requests = g['requests'] as List;
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (g['description'] != null) ...[Text(g['description'], style: T.body), const Gap(12)],
              if (requests.isNotEmpty) ...[
                SectionLabel('Join requests · ${requests.length}'),
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                  for (final r in requests)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(children: [
                        Avatar.of(r['user']),
                        const SizedBox(width: 12),
                        Expanded(child: Text(r['user']['name'], style: T.body.copyWith(fontWeight: FontWeight.w600))),
                        TextButton(
                            onPressed: () => _do(() => apiOf(context).post('/api/groups/${widget.groupId}/requests/${r['user']['id']}/deny'), 'Request declined'),
                            child: const Text('Decline', style: TextStyle(color: C.errInk))),
                        FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(80, 44)),
                            onPressed: () => _do(() => apiOf(context).post('/api/groups/${widget.groupId}/requests/${r['user']['id']}/approve'), '${firstName(r['user'])} joined'),
                            child: const Text('Approve')),
                      ]),
                    ),
                ]),
                const Gap(16),
              ],
              SectionLabel('${members.length} members', trailing: g['archived'] == true ? null : TextButton.icon(onPressed: () => context.push('/groups/${widget.groupId}/add').then((_) => reload()), icon: const Icon(Icons.person_add_alt, size: 18), label: const Text('Add'))),
              AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                for (var i = 0; i < members.length; i++) ...[
                  if (i > 0) const Hr(),
                  RowTile(
                    leading: Avatar.of(members[i]['user']),
                    title: '${members[i]['user']['name']}${members[i]['isMe'] == true ? ' (you)' : ''}',
                    subtitle: members[i]['isMe'] == true ? 'You' : (fmtPresence(members[i]).isEmpty ? 'Joined ${fmtDate(members[i]['joinedAt'])}' : fmtPresence(members[i])),
                    trailing: members[i]['role'] == 'MEMBER' ? null : Tag(_role(members[i]['role'])),
                    chevron: false,
                    onTap: members[i]['isMe'] == true ? null : () => _menu(g, members[i]),
                  ),
                ],
              ]),
              const Gap(12),
              Text('Admins manage plans, invites and chat. Only the person who received a payment can confirm it.', style: T.cap),
            ]),
          );
        },
      ),
    );
  }
}

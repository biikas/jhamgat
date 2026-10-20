import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'appearance.dart';

/// G09 · Group settings: edit, members, invite, mute, then "Leave or archive" with plain explanations.
/// An owner who leaves picks the new owner in the same flow.
class GroupSettingsScreen extends StatefulWidget {
  const GroupSettingsScreen({super.key, required this.groupId});
  final int groupId;

  @override
  State<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends State<GroupSettingsScreen> {
  final key = GlobalKey<LoaderState<Map>>();
  bool busy = false;

  Api get api => apiOf(context);

  /// One line about money still open in this group, or null when everything is paid.
  String? _moneyLine(Map g) {
    final m = g['myMoney'] as Map?;
    final owe = (m?['owe'] as num?)?.toInt() ?? 0;
    final owed = (m?['owed'] as num?)?.toInt() ?? 0;
    if (owe == 0 && owed == 0) return null;
    return [
      if (owe > 0) 'You still need to pay ${npr(owe)}.',
      if (owed > 0) 'Friends still need to pay you ${npr(owed)}.',
      'Those bills stay open after you leave, so they can still be paid.',
    ].join(' ');
  }

  Future<void> _leave(Map g) async {
    final members = (g['members'] as List).where((m) => m['isMe'] != true).toList();
    final isOwner = g['isOwner'] == true;
    Map? newOwner;
    if (isOwner && members.isNotEmpty) {
      // Admins first: they already help run the group.
      members.sort((a, b) => (a['role'] == 'ADMIN' ? 0 : 1).compareTo(b['role'] == 'ADMIN' ? 0 : 1));
      newOwner = await showModalBottomSheet<Map>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
            child: ListView(shrinkWrap: true, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text('Who will own ${g['name']}?', style: T.t2),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('You\'re the owner, so someone needs to take over before you leave.', style: T.cap),
              ),
              for (final m in members)
                ListTile(
                  leading: Avatar.of(m['user']),
                  title: Text(m['user']['name']),
                  subtitle: m['role'] == 'ADMIN' ? const Text('Admin · suggested') : null,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, m['user'] as Map),
                ),
            ]),
          ),
        ),
      );
      if (newOwner == null || !mounted) return;
    }
    final last = members.isEmpty;
    final body = [
      if (newOwner != null) '${firstName(newOwner)} becomes the owner.',
      if (last) 'You\'re the last member, so the group will be archived.',
      'You\'ll lose access to the chat and plans.',
      _moneyLine(g) ?? 'Your history stays in your records.',
    ].join(' ');
    if (!await confirmDialog(context, title: 'Leave ${g['name']}?', body: body, confirm: 'Leave group', destructive: true)) return;
    setState(() => busy = true);
    try {
      final r = await api.post('/api/groups/${widget.groupId}/leave', {if (newOwner != null) 'newOwnerId': newOwner['id']});
      if (!mounted) return;
      sessionOf(context).dataChanged();
      if (r['outstandingRecords'] == true) {
        context.go('/groups/${widget.groupId}/restricted');
      } else {
        context.go('/groups');
      }
      toast(context, 'You left ${g['name']}.');
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _archive(Map g, bool archive) async {
    if (archive &&
        !await confirmDialog(context,
            title: 'Archive ${g['name']}?',
            body: 'It moves to "Archived groups" and nobody can add new plans or bills. Nothing is deleted, unpaid bills can still be paid, and you can reopen it any time.',
            confirm: 'Archive')) {
      return;
    }
    setState(() => busy = true);
    try {
      await api.post('/api/groups/${widget.groupId}/archive', {'value': archive});
      if (!mounted) return;
      sessionOf(context).dataChanged();
      if (archive) {
        context.go('/groups');
        toast(context, '${g['name']} archived. Find it under "Archived groups".');
      } else {
        toast(context, '${g['name']} is open again.');
        key.currentState?.reload(silent: true);
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Group settings')),
      body: Loader<Map>(
        key: key,
        load: () async => await api.get('/api/groups/${widget.groupId}') as Map,
        builder: (context, g, reload) {
          final isOwner = g['isOwner'] == true;
          final archived = g['archived'] == true;
          final money = _moneyLine(g);
          return ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
              if (g['canManage'] == true)
                RowTile(leading: const Icon(Icons.edit_outlined), title: 'Edit name and description', onTap: () => context.push('/groups/${widget.groupId}/edit').then((_) => reload())),
              if (g['canManage'] == true) const Hr(),
              RowTile(leading: const Icon(Icons.people_outline), title: 'Members', subtitle: '${g['memberCount']} people', onTap: () => context.push('/groups/${widget.groupId}/members').then((_) => reload())),
              const Hr(),
              if (!archived) RowTile(leading: const Icon(Icons.person_add_alt_1_rounded), title: 'Add people', subtitle: 'From contacts or by mobile number', onTap: () => context.push('/groups/${widget.groupId}/add').then((_) => reload())),
              if (!archived) const Hr(),
              if (!archived) RowTile(leading: const Icon(Icons.link_rounded), title: 'Invite with a link', onTap: () => context.push('/groups/${widget.groupId}/invite')),
              if (!archived) const Hr(),
              RowTile(leading: const Icon(Icons.palette_outlined), title: 'Chat theme', subtitle: 'Dashain, Tihar, Himalaya and more', onTap: () async {
                if (await showThemePicker(context, widget.groupId, g['theme'])) reload();
              }),
              const Hr(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.notifications_off_outlined),
                title: Text('Mute chat', style: T.body.copyWith(fontWeight: FontWeight.w600)),
                subtitle: Text('Bills and payments still notify you.', style: T.cap),
                value: g['muted'] == true,
                onChanged: (v) async {
                  await api.post('/api/groups/${widget.groupId}/mute', {'value': v});
                  reload();
                },
              ),
            ]),
            const Gap(20),
            const SectionLabel('Leave or archive'),
            AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
              if (isOwner)
                RowTile(
                  leading: Icon(archived ? Icons.unarchive_outlined : Icons.inventory_2_outlined),
                  title: archived ? 'Reopen group' : 'Archive group',
                  subtitle: archived ? 'Plan and add bills again.' : 'Close it for new plans and bills. Nothing is deleted.',
                  onTap: busy ? null : () => _archive(g, !archived),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Only the owner${g['owner'] != null ? ', ${firstName(g['owner'])},' : ''} can archive or reopen this group.', style: T.cap),
                ),
              const Hr(),
              RowTile(
                leading: const Icon(Icons.logout, color: C.errInk),
                title: 'Leave group',
                subtitle: isOwner && (g['members'] as List).length > 1 ? 'You\'ll choose the new owner first.' : 'You can be invited back later.',
                onTap: busy ? null : () => _leave(g),
              ),
            ]),
            if (money != null) ...[const Gap(10), Note(icon: Icons.account_balance_wallet_outlined, text: money)],
            const Gap(12),
            Text('Leaving or archiving never deletes bills or payments.', style: T.cap),
          ]);
        },
      ),
    );
  }
}

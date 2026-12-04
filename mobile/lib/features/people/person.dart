import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' show Contact, FlutterContacts, Name, Phone;
import 'package:go_router/go_router.dart';

import '../../core/formats.dart';
import '../../core/photo_viewer.dart';
import '../../core/platform.dart' as platform;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chats/contacts.dart';

/// Opens someone's profile (WhatsApp's "contact info").
Future<void> openPerson(BuildContext context, dynamic user) async {
  final id = (user?['id'] as num?)?.toInt();
  if (id == null) return;
  await context.push('/people/$id');
}

/// "+9779800000001" -> "+977 980-0000001"; other formats are left as they are.
String fmtPhone(String? p) {
  if (p == null) return '';
  final m = RegExp(r'^\+977(\d{3})(\d{7})$').firstMatch(p);
  return m == null ? p : '+977 ${m[1]}-${m[2]}';
}

/// Message, call or view someone from a group, then the group-admin actions passed in [extra]
/// (like WhatsApp's tap-on-a-member menu).
Future<void> showPersonSheet(BuildContext context, Map user, {List<Widget> Function(BuildContext sheet)? extra}) {
  final first = firstName(user);
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: Avatar.of(user, size: 44), title: Text(user['name'] ?? '', style: T.t2)),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.chat_bubble_outline_rounded, color: C.accent),
            title: Text('Message $first'),
            onTap: () {
              Navigator.pop(c);
              openDirectChat(context, user);
            },
          ),
          if (!platform.isWeb)
            ListTile(
              leading: const Icon(Icons.call_outlined, color: C.accent),
              title: Text('Voice call $first'),
              onTap: () {
                Navigator.pop(c);
                callPerson(context, user);
              },
            ),
          ListTile(
            leading: const Icon(Icons.person_outline_rounded, color: C.accent),
            title: Text('View $first'),
            onTap: () {
              Navigator.pop(c);
              openPerson(context, user);
            },
          ),
          if (extra != null) ...extra(c),
        ]),
      ),
    ),
  );
}

/// Opens (or creates) the direct chat, then rings the person from it.
Future<void> callPerson(BuildContext context, Map user, {int? directChatId}) async {
  try {
    final id = directChatId ?? ((await apiOf(context).post('/api/chats/direct', {'userId': user['id']}))['id'] as num).toInt();
    if (context.mounted) context.push('/call?groupId=$id', extra: user);
  } catch (e) {
    if (context.mounted) showErr(context, e);
  }
}

class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.userId});
  final int userId;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  final key = GlobalKey<LoaderState<Map>>();

  /// The name this person is saved under in the phone's contacts, when the app may read them.
  String? savedAs;
  bool checkedContacts = false;

  Future<void> _checkContacts() async {
    checkedContacts = true;
    final api = apiOf(context);
    if (platform.isWeb || !await ContactBook.hasPermission()) return;
    try {
      final (on, _) = await ContactBook.load(api);
      final hit = on.where((c) => (c.user?['id'] as num?)?.toInt() == widget.userId).firstOrNull;
      if (mounted) setState(() => savedAs = hit?.name);
    } catch (_) {/* contacts are a nice-to-have here */}
  }

  Future<void> _addToContacts(Map p) async {
    final u = p['user'] as Map;
    final parts = (u['name'] as String).trim().split(RegExp(r'\s+'));
    String? savedId;
    try {
      // The phone's own "new contact" editor, filled in (no contacts permission needed), like WhatsApp.
      savedId = await FlutterContacts.native.showCreator(
        contact: Contact(
          displayName: u['name'],
          name: Name(first: parts.first, last: parts.length > 1 ? parts.sublist(1).join(' ') : null),
          phones: [Phone(number: p['phone'])],
        ),
      );
    } catch (e) {
      if (mounted) showErr(context, e);
      return;
    }
    if (savedId == null) return; // closed without saving
    ContactBook.reset();
    if (!mounted) return;
    setState(() => savedAs = u['name']);
    toast(context, '${firstName(u)} saved to your contacts');
    await _checkContacts(); // picks up the name they chose, when the app may read contacts
  }

  Future<void> _copyNumber(Map p) async {
    await Clipboard.setData(ClipboardData(text: p['phone']));
    if (mounted) toast(context, 'Number copied');
  }

  Future<void> _toggleBlock(Map p, Future<void> Function() reload) async {
    final u = p['user'] as Map;
    final api = apiOf(context);
    try {
      if (p['blockedByMe'] == true) {
        await api.delete('/api/blocks/${u['id']}');
        if (mounted) toast(context, '${firstName(u)} is unblocked');
      } else {
        final ok = await confirmDialog(context,
            title: 'Block ${firstName(u)}?',
            body: 'You won\'t see their messages. Bills and payments you share stay visible, so money can still be paid back.',
            confirm: 'Block',
            destructive: true);
        if (!ok) return;
        await api.post('/api/blocks/${u['id']}');
        if (mounted) toast(context, 'Blocked. You can unblock here or in Privacy.');
      }
      await reload();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _report(Map u) async {
    final reason = await askText(context, title: 'Report ${firstName(u)}', body: 'Our team reviews reports. They aren\'t told who reported them.', hint: 'What happened?', action: 'Report');
    if (reason == null || !mounted) return;
    try {
      await apiOf(context).post('/api/reports', {'targetType': 'USER', 'targetId': u['id'], 'reason': reason});
      if (mounted) toast(context, 'Reported. Thanks for letting us know.');
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contact info')),
      body: Loader<Map>(
        key: key,
        load: () async {
          final p = await apiOf(context).get('/api/people/${widget.userId}') as Map;
          if (!checkedContacts && p['phone'] != null) _checkContacts();
          return p;
        },
        builder: (context, p, reload) {
          final u = p['user'] as Map;
          final first = firstName(u);
          final phone = p['phone'] as String?;
          final presence = fmtPresence(p);
          final canMessage = p['canMessage'] == true;
          final common = (p['groupsInCommon'] as List).cast<Map>();
          final photo = (u['avatarFileId'] as num?)?.toInt();
          final api = apiOf(context);
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Center(
                child: GestureDetector(
                  onTap: photo == null ? null : () => openPhoto(context, api.fileUrl(photo), headers: api.authHeaders, title: u['name']),
                  child: Hero(tag: 'person-${widget.userId}', child: Avatar.of(u, size: 128)),
                ),
              ),
              const Gap(14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: Text(u['name'], style: T.t1, textAlign: TextAlign.center)),
                if (u['verified'] == true) ...[const SizedBox(width: 6), const Icon(Icons.verified_rounded, color: C.accent, size: 22)],
              ]),
              if (phone != null) ...[
                const Gap(4),
                GestureDetector(
                  onLongPress: () => _copyNumber(p),
                  child: Text(fmtPhone(phone), style: T.body.copyWith(color: C.text2), textAlign: TextAlign.center),
                ),
              ],
              if (presence.isNotEmpty) ...[
                const Gap(2),
                Text(presence, style: T.cap.copyWith(color: presence == 'online' ? C.accent : null), textAlign: TextAlign.center),
              ],
              const Gap(18),
              Row(children: [
                if (canMessage)
                  _Action(icon: Icons.chat_bubble_outline_rounded, label: 'Message', onTap: () => openDirectChat(context, u)),
                if (canMessage && !platform.isWeb)
                  _Action(icon: Icons.call_outlined, label: 'Call', onTap: () => callPerson(context, u, directChatId: (p['directChatId'] as num?)?.toInt())),
                if (phone != null && !platform.isWeb && savedAs == null)
                  _Action(icon: Icons.person_add_alt_1_outlined, label: 'Add to contacts', onTap: () => _addToContacts(p)),
                if (phone != null && (platform.isWeb || savedAs != null))
                  _Action(icon: Icons.copy_rounded, label: 'Copy number', onTap: () => _copyNumber(p)),
              ].expand((w) => [w, const SizedBox(width: 10)]).toList()..removeLastIfAny()),
              if (savedAs != null) ...[
                const Gap(12),
                Note(icon: Icons.contacts_outlined, text: 'Saved in your contacts as $savedAs.'),
              ],
              if (phone == null && p['phoneHidden'] == 'PRIVATE') ...[
                const Gap(12),
                Note(icon: Icons.lock_outline_rounded, text: '$first keeps their number private. You can still message and pay each other here.'),
              ],
              if (phone == null && p['phoneHidden'] == 'NOT_CONNECTED') ...[
                const Gap(12),
                Note(icon: Icons.lock_outline_rounded, text: 'Numbers are shown to people who share a chat or group. Send $first a message to connect.'),
              ],
              const Gap(20),
              if (common.isNotEmpty) ...[
                SectionLabel('${common.length} ${common.length == 1 ? 'group' : 'groups'} in common'),
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                  for (var i = 0; i < common.length; i++) ...[
                    if (i > 0) const Hr(),
                    RowTile(
                      leading: Avatar(_initials(common[i]['name']), size: 40, label: common[i]['name']),
                      title: common[i]['name'],
                      subtitle: '${common[i]['memberCount']} members${common[i]['archived'] == true ? ' · archived' : ''}',
                      onTap: () => context.push('/groups/${common[i]['id']}'),
                    ),
                  ],
                ]),
                const Gap(16),
              ],
              if (p['official'] != true)
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                  RowTile(
                    leading: Icon(Icons.block, color: p['blockedByMe'] == true ? C.accent : C.errInk),
                    title: p['blockedByMe'] == true ? 'Unblock $first' : 'Block $first',
                    chevron: false,
                    onTap: () => _toggleBlock(p, reload),
                  ),
                  const Hr(),
                  RowTile(
                    leading: const Icon(Icons.thumb_down_alt_outlined, color: C.errInk),
                    title: 'Report $first',
                    chevron: false,
                    onTap: () => _report(u),
                  ),
                ]),
            ]),
          );
        },
      ),
    );
  }

  static String _initials(String n) {
    final parts = n.trim().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.length >= 2 ? '${parts.first[0]}${parts.last[0]}' : parts.first.substring(0, parts.first.length.clamp(1, 2))).toUpperCase();
  }
}

extension on List<Widget> {
  void removeLastIfAny() {
    if (isNotEmpty) removeLast();
  }
}

/// A big square-ish action button under the name, like WhatsApp's Message / Call row.
class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: C.border)),
            child: Column(children: [
              Icon(icon, color: C.accent, size: 26),
              const Gap(6),
              Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w700, color: C.text3), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      ),
    );
  }
}

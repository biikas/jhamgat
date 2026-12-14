import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

const playLink = 'https://play.google.com/store/apps/details?id=np.jhamgat.app';

/// Someone from the phone's address book. [user] is set when they're on Jhamgat.
class PhoneContact {
  PhoneContact(this.name, this.phone, [this.user]);
  final String name;
  final String phone;
  final Map? user;
}

/// Reads the address book and asks the server which numbers are on Jhamgat (like WhatsApp).
/// Numbers are only compared on the server, never stored. Results are kept for this app session.
class ContactBook {
  static (List<PhoneContact>, List<PhoneContact>)? _cache;
  static DateTime? _at;

  /// The last result, if any, so a screen can show it at once and refresh behind it.
  static (List<PhoneContact>, List<PhoneContact>)? get cached => _cache;

  /// Results older than this are checked again, so friends who just joined appear.
  static bool get stale => _at == null || DateTime.now().difference(_at!) > const Duration(seconds: 30);

  /// Asks the server whether one number is on Jhamgat now (for someone who just installed it).
  static Future<Map?> lookup(Api api, String phone) async {
    final r = await api.post('/api/contacts/match', {'phones': [phone]}) as List;
    return r.isEmpty ? null : r.first['user'] as Map;
  }

  /// Nepali mobiles only, as 10 digits (98XXXXXXXX), so the same person isn't listed twice.
  static String? _key(String raw) {
    var d = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('977') && d.length == 13) d = d.substring(3);
    return d.length == 10 && d.startsWith('9') ? d : null;
  }

  static Future<bool> hasPermission() async => platform.isWeb || await FlutterContacts.permissions.has(PermissionType.read);

  static Future<bool> requestPermission() async {
    if (platform.isWeb) return true;
    final s = await FlutterContacts.permissions.request(PermissionType.read);
    return s == PermissionStatus.granted || s == PermissionStatus.limited;
  }

  /// (on Jhamgat, everyone else), each sorted by name.
  static Future<(List<PhoneContact>, List<PhoneContact>)> load(Api api, {bool refresh = false}) async {
    if (_cache != null && !refresh && !stale) return _cache!;
    if (platform.isWeb) {
      // A browser can't read the phone's address book: use the people already in your chats and groups.
      final r = await api.get('/api/contacts/known') as List;
      final on = [for (final m in r) PhoneContact(m['user']['name'] as String, 'u${m['user']['id']}', m['user'] as Map)]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return _cache = (on, <PhoneContact>[]);
    }
    final raw = await FlutterContacts.getAll(properties: {ContactProperty.name, ContactProperty.phone});
    final byKey = <String, PhoneContact>{};
    for (final c in raw) {
      final name = (c.displayName ?? '').trim();
      for (final p in c.phones) {
        final k = _key(p.number);
        if (k != null && !byKey.containsKey(k)) byKey[k] = PhoneContact(name.isEmpty ? p.number : name, k);
      }
    }
    final matched = <String, Map>{};
    final keys = byKey.keys.toList();
    for (var i = 0; i < keys.length; i += 2000) {
      final chunk = keys.sublist(i, i + 2000 > keys.length ? keys.length : i + 2000);
      final r = await api.post('/api/contacts/match', {'phones': chunk}) as List;
      for (final m in r) {
        matched[m['phone'] as String] = m['user'] as Map;
      }
    }
    final on = <PhoneContact>[], off = <PhoneContact>[];
    final seenUsers = <dynamic>{};
    for (final c in byKey.values) {
      final u = matched[c.phone];
      if (u == null) {
        off.add(c);
      } else if (seenUsers.add(u['id'])) {
        // Saved as just a number: use the name they gave Jhamgat.
        final named = RegExp(r'[A-Za-z\u0900-\u097F]').hasMatch(c.name);
        on.add(PhoneContact(named ? c.name : u['name'] as String, c.phone, u));
      }
    }
    int byName(PhoneContact a, PhoneContact b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());
    on.sort(byName);
    off.sort(byName);
    _at = DateTime.now();
    return _cache = (on, off);
  }
}

/// Opens (or creates) the one-to-one chat with a Jhamgat user and shows it.
Future<void> openDirectChat(BuildContext context, Map user) async {
  try {
    final g = await apiOf(context).post('/api/chats/direct', {'userId': user['id']});
    if (context.mounted) sessionOf(context).dataChanged();
    if (context.mounted) _openReplacing(context, '/groups/${g['id']}');
  } catch (e) {
    if (context.mounted) showErr(context, e);
  }
}

/// Leaves the pickers: back to the Chats tab, with the new chat open on top (Back returns to the list).
void _openReplacing(BuildContext context, String path) {
  final router = GoRouter.of(context);
  router.go('/groups');
  Future.microtask(() => router.push(path));
}

Future<void> inviteBySms(BuildContext context, PhoneContact c) async {
  // They may have joined since the list was loaded: check first and open the chat instead.
  try {
    final u = await ContactBook.lookup(apiOf(context), c.phone);
    if (u != null && context.mounted) {
      toast(context, '${c.name.split(' ').first} is on Jhamgat now');
      await openDirectChat(context, u);
      return;
    }
  } catch (_) {
    // Offline: fall through to the SMS invite.
  }
  if (!context.mounted) return;
  final body = 'Hi ${c.name.split(' ').first}! I use Jhamgat to plan, chat and split bills with friends. Join me: $playLink';
  final uri = Uri(scheme: 'sms', path: c.phone, queryParameters: {'body': body});
  if (!await launchUrl(uri)) {
    await Clipboard.setData(ClipboardData(text: body));
    if (context.mounted) toast(context, 'Invite message copied');
  }
}

/// Shared body for the contact pickers: permission ask, loading, search and the two lists.
class _ContactsBody extends StatefulWidget {
  const _ContactsBody({required this.header, required this.onAppTile, this.showInvites = true});
  final List<Widget> header;
  final Widget Function(PhoneContact c) onAppTile;
  final bool showInvites;

  @override
  State<_ContactsBody> createState() => _ContactsBodyState();
}

class _ContactsBodyState extends State<_ContactsBody> {
  bool? allowed;
  (List<PhoneContact>, List<PhoneContact>)? data;
  Object? error;
  String q = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final ok = await ContactBook.hasPermission();
    if (!mounted) return;
    setState(() => allowed = ok);
    if (ok) _load();
  }

  Future<void> _load({bool refresh = false}) async {
    // Show what we had straight away, then check again so people who just joined appear.
    final had = ContactBook.cached;
    if (had != null && data == null && mounted) setState(() => data = had);
    try {
      final d = await ContactBook.load(apiOf(context), refresh: refresh);
      if (mounted) {
        setState(() {
          data = d;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _ask() async {
    final ok = await ContactBook.requestPermission();
    if (!mounted) return;
    setState(() => allowed = ok);
    if (ok) {
      _load();
    } else {
      toast(context, 'Contacts not allowed. You can still join with a code.');
    }
  }

  bool _hit(PhoneContact c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.phone.contains(q);

  @override
  Widget build(BuildContext context) {
    final d = data;
    final on = d?.$1.where(_hit).toList() ?? [];
    final off = d?.$2.where(_hit).toList() ?? [];
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        ...widget.header,
        if (allowed == false)
          AppCard(children: [
            const Center(child: IconBadge(Icons.contacts_rounded, color: C.chat, size: 56)),
            Text('Find friends from your contacts', style: T.t2, textAlign: TextAlign.center),
            Text('See which of your contacts use Jhamgat and chat with them straight away. Numbers are only checked, never stored.',
                style: T.cap, textAlign: TextAlign.center),
            Btn('Allow contacts', icon: Icons.lock_open_rounded, onPressed: _ask),
          ])
        else if (allowed == null || (d == null && error == null))
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (error != null)
          ErrorPanel(error: error!, onRetry: _load)
        else ...[
          TextField(
            decoration: const InputDecoration(hintText: 'Search name or number', prefixIcon: Icon(Icons.search_rounded)),
            onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
          ),
          const Gap(14),
          SectionLabel('On Jhamgat', color: C.owed, trailing: Text('${on.length}', style: T.cap.copyWith(fontWeight: FontWeight.w800))),
          const Gap(4),
          if (on.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(q.isEmpty ? 'None of your contacts are on Jhamgat yet. Invite them below.' : 'No match.', style: T.cap),
            ),
          for (final c in on) widget.onAppTile(c),
          if (widget.showInvites && off.isNotEmpty) ...[
            const Gap(16),
            const SectionLabel('Invite to Jhamgat', color: C.community),
            const Gap(4),
            for (final c in off.take(q.isEmpty ? 200 : 50))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar(_initials(c.name), size: 44, label: c.name),
                title: Text(c.name, style: T.body.copyWith(fontWeight: FontWeight.w600)),
                subtitle: c.name == c.phone ? null : Text(c.phone, style: T.cap),
                trailing: TextButton(onPressed: () => inviteBySms(context, c), child: const Text('Invite')),
              ),
          ],
        ],
      ]),
    );
  }
}

String _initials(String n) {
  final p = n.split(' ').where((x) => x.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  return p.length > 1 ? (p[0][0] + p[1][0]).toUpperCase() : p[0].substring(0, p[0].length >= 2 ? 2 : 1).toUpperCase();
}

/// "New chat": WhatsApp-style. Contacts on Jhamgat get a direct chat; others get an invite.
class NewChatScreen extends StatelessWidget {
  const NewChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New chat')),
      body: _ContactsBody(
        header: [
          _action(context, Icons.group_add_rounded, C.groups, 'New group', 'Pick friends from your contacts', () => context.push('/chats/new-group')),
          _action(context, Icons.link_rounded, C.community, 'Join with a code or link', 'If someone sent you an invite', () => context.push('/join')),
          const Gap(8),
          // A friend who just installed Jhamgat may not be in the contact list yet: message them by number.
          PhoneLookup(title: 'Message a mobile number', quiet: true, onFound: (c) => openDirectChat(context, c.user!)),
          const Gap(12),
        ],
        onAppTile: (c) => ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => openDirectChat(context, c.user!),
          leading: Avatar.of(c.user, size: 44),
          title: Text(c.name, style: T.body.copyWith(fontWeight: FontWeight.w700)),
          subtitle: Text(c.user!['name'] == c.name ? c.phone : '${c.user!['name']} · ${c.phone}', style: T.cap, overflow: TextOverflow.ellipsis),
          trailing: IconButton.filled(
            tooltip: 'Chat with ${c.name}',
            style: IconButton.styleFrom(backgroundColor: C.chat),
            icon: const Icon(Icons.chat_rounded, color: Colors.white, size: 20),
            onPressed: () => openDirectChat(context, c.user!),
          ),
        ),
      ),
    );
  }

  Widget _action(BuildContext context, IconData icon, Color color, String title, String sub, VoidCallback onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        onTap: onTap,
        leading: IconBadge(icon, color: color, size: 44, filled: true),
        title: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
        subtitle: Text(sub, style: T.cap),
      );
}

/// Calls tab → "New call": pick a contact on Jhamgat and ring them (through your one-to-one chat with them).
class NewCallScreen extends StatelessWidget {
  const NewCallScreen({super.key});

  Future<void> _call(BuildContext context, Map user) async {
    try {
      final g = await apiOf(context).post('/api/chats/direct', {'userId': user['id']});
      if (!context.mounted) return;
      sessionOf(context).dataChanged();
      context.pushReplacement('/call?groupId=${g['id']}', extra: user);
    } catch (e) {
      if (context.mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New call')),
      body: _ContactsBody(
        header: const [],
        showInvites: false,
        onAppTile: (c) => ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: () => _call(context, c.user!),
          leading: Avatar.of(c.user, size: 44),
          title: Text(c.name, style: T.body.copyWith(fontWeight: FontWeight.w700)),
          subtitle: Text(c.phone, style: T.cap, overflow: TextOverflow.ellipsis),
          trailing: IconButton(
            tooltip: 'Voice call ${c.name}',
            icon: const Icon(Icons.call_rounded, color: C.chat),
            onPressed: () => _call(context, c.user!),
          ),
        ),
      ),
    );
  }
}

/// "New group": tick friends from contacts, name it, and they're in. No invite link needed.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final picked = <int, PhoneContact>{};
  final name = TextEditingController();
  bool busy = false;

  Future<void> _create() async {
    setState(() => busy = true);
    try {
      final g = await apiOf(context).post('/api/groups', {
        'name': name.text.trim(),
        'groupType': 'FRIENDS',
        'memberIds': picked.keys.toList(),
      });
      if (!mounted) return;
      sessionOf(context).dataChanged();
      _openReplacing(context, '/groups/${g['id']}');
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _nameSheet() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Name your group', style: T.t2),
          const Gap(4),
          Text('${picked.length + 1} people: you, ${picked.values.map((p) => p.name.split(' ').first).join(', ')}', style: T.cap),
          const Gap(12),
          TextField(
            controller: name,
            autofocus: true,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Group name', hintText: 'e.g. Pokhara trip, Flat 3B'),
          ),
          const Gap(8),
          ValueListenableBuilder(
            valueListenable: name,
            builder: (c, v, _) => Btn('Create group', icon: Icons.check_rounded, onPressed: v.text.trim().isEmpty ? null : () => Navigator.pop(c, true)),
          ),
        ]),
      ),
    );
    if (ok == true) _create();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(picked.isEmpty ? 'New group' : '${picked.length} selected')),
      body: _ContactsBody(
        showInvites: false,
        header: [
          if (picked.isNotEmpty)
            SizedBox(
              height: 86,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in picked.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: GestureDetector(
                      onTap: () => setState(() => picked.remove(p.user!['id'])),
                      child: Column(children: [
                        Stack(children: [
                          Avatar.of(p.user, size: 52),
                          const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 9, backgroundColor: C.text2, child: Icon(Icons.close, size: 12, color: Colors.white))),
                        ]),
                        const SizedBox(height: 4),
                        Text(p.name.split(' ').first, style: T.cap.copyWith(fontSize: 12)),
                      ]),
                    ),
                  ),
              ]),
            ),
          Text('Everyone you pick is added straight away. Others can join later with an invite link.', style: T.cap),
          const Gap(10),
          PhoneLookup(onFound: (c) => setState(() => picked[c.user!['id'] as int] = c)),
          const Gap(12),
        ],
        onAppTile: (c) {
          final id = c.user!['id'] as int;
          final on = picked.containsKey(id);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => setState(() => on ? picked.remove(id) : picked[id] = c),
            leading: Avatar.of(c.user, size: 44),
            title: Text(c.name, style: T.body.copyWith(fontWeight: FontWeight.w700)),
            subtitle: Text(c.phone, style: T.cap),
            trailing: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Icon(on ? Icons.check_circle_rounded : Icons.circle_outlined, key: ValueKey(on), color: on ? C.owed : C.inputBorder, size: 28),
            ),
          );
        },
      ),
      floatingActionButton: picked.isEmpty
          ? null
          : FloatingActionButton(
              tooltip: 'Next',
              backgroundColor: C.owed,
              foregroundColor: Colors.white,
              onPressed: busy ? null : _nameSheet,
              child: busy ? const CircularProgressIndicator(color: Colors.white) : const Icon(Icons.arrow_forward_rounded),
            ),
    );
  }
}


/// "Add by mobile number": type a number, find the Jhamgat user, or invite them by SMS if they aren't on it yet.
class PhoneLookup extends StatefulWidget {
  const PhoneLookup({super.key, required this.onFound, this.exclude = const {}, this.title = 'Add by mobile number', this.quiet = false});
  final String title;
  /// No "added to your picks" toast (the caller opens a chat instead).
  final bool quiet;
  final ValueChanged<PhoneContact> onFound;

  /// People already in the group.
  final Set<int> exclude;

  @override
  State<PhoneLookup> createState() => _PhoneLookupState();
}

class _PhoneLookupState extends State<PhoneLookup> {
  final phone = TextEditingController();
  bool busy = false;
  String? note;
  String? notOn; // a valid number that isn't on Jhamgat

  String? get _number => ContactBook._key(phone.text);

  Future<void> _find() async {
    final n = _number;
    if (n == null) {
      setState(() => note = 'Enter a 10-digit Nepali mobile number, like 98XXXXXXXX.');
      return;
    }
    setState(() {
      busy = true;
      note = null;
      notOn = null;
    });
    try {
      final r = await apiOf(context).post('/api/contacts/match', {'phones': [n]}) as List;
      if (!mounted) return;
      if (r.isEmpty) {
        setState(() => notOn = n);
      } else {
        final u = r.first['user'] as Map;
        if (widget.exclude.contains(u['id'])) {
          setState(() => note = '${u['name']} is already in this group.');
        } else {
          widget.onFound(PhoneContact(u['name'] as String, n, u));
          phone.clear();
          if (!widget.quiet) toast(context, '${u['name']} added to your picks');
        }
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(gap: 8, children: [
      Row(children: [
        const IconBadge(Icons.dialpad_rounded, color: C.groups, size: 34, filled: true),
        const SizedBox(width: 10),
        Expanded(child: Text(widget.title, style: T.body.copyWith(fontWeight: FontWeight.w800))),
      ]),
      Row(children: [
        Expanded(
          child: TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(16)],
            decoration: const InputDecoration(hintText: '98XXXXXXXX', prefixText: '+977 '),
            onChanged: (_) => setState(() {
              note = null;
              notOn = null;
            }),
            onSubmitted: (_) => _find(),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 52,
          width: 88,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.groups, minimumSize: const Size(88, 52), padding: EdgeInsets.zero),
            onPressed: busy || _number == null ? null : _find,
            child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Find'),
          ),
        ),
      ]),
      if (note != null) Text(note!, style: T.cap.copyWith(color: C.waitInk)),
      if (notOn != null)
        Row(children: [
          Expanded(child: Text('$notOn isn\'t on Jhamgat yet. Invite them, then add them once they join.', style: T.cap)),
          TextButton.icon(
            icon: const Icon(Icons.sms_outlined, size: 18),
            label: const Text('Invite'),
            onPressed: () => inviteBySms(context, PhoneContact('there', notOn!)),
          ),
        ]),
    ]);
  }
}

/// Add people to an existing group straight away, like WhatsApp: from contacts or by mobile number.
class AddMembersScreen extends StatefulWidget {
  const AddMembersScreen({super.key, required this.groupId});
  final int groupId;

  @override
  State<AddMembersScreen> createState() => _AddMembersScreenState();
}

class _AddMembersScreenState extends State<AddMembersScreen> {
  final picked = <int, PhoneContact>{};
  Set<int> existing = {};
  String groupName = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _group();
  }

  Future<void> _group() async {
    try {
      final g = await apiOf(context).get('/api/groups/${widget.groupId}') as Map;
      if (!mounted) return;
      setState(() {
        groupName = g['name'] ?? '';
        existing = {for (final m in g['members'] as List) (m['user']['id'] as num).toInt()};
      });
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _add() async {
    setState(() => busy = true);
    try {
      await apiOf(context).post('/api/groups/${widget.groupId}/members', {'userIds': picked.keys.toList()});
      if (!mounted) return;
      sessionOf(context).dataChanged();
      final names = picked.values.map((p) => p.name.split(' ').first).toList();
      toast(context, names.length == 1 ? '${names.first} added' : '${names.length} people added');
      context.pop(true);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(picked.isEmpty ? 'Add people' : '${picked.length} selected'),
          if (groupName.isNotEmpty) Text(groupName, style: T.cap.copyWith(fontSize: 12)),
        ]),
      ),
      body: _ContactsBody(
        showInvites: true,
        header: [
          if (picked.isNotEmpty)
            SizedBox(
              height: 86,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final p in picked.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: GestureDetector(
                      onTap: () => setState(() => picked.remove(p.user!['id'])),
                      child: Column(children: [
                        Stack(children: [
                          Avatar.of(p.user, size: 52),
                          const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 9, backgroundColor: C.text2, child: Icon(Icons.close, size: 12, color: Colors.white))),
                        ]),
                        const SizedBox(height: 4),
                        Text(p.name.split(' ').first, style: T.cap.copyWith(fontSize: 12)),
                      ]),
                    ),
                  ),
              ]),
            ),
          PhoneLookup(exclude: existing, onFound: (c) => setState(() => picked[c.user!['id'] as int] = c)),
          const Gap(4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => context.push('/groups/${widget.groupId}/invite'),
            leading: const IconBadge(Icons.link_rounded, color: C.community, size: 44, filled: true),
            title: Text('Invite with a link', style: T.body.copyWith(fontWeight: FontWeight.w700)),
            subtitle: Text('For people not in your contacts', style: T.cap),
          ),
          const Gap(8),
        ],
        onAppTile: (c) {
          final id = c.user!['id'] as int;
          final inGroup = existing.contains(id);
          final on = picked.containsKey(id);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: !inGroup,
            onTap: inGroup ? null : () => setState(() => on ? picked.remove(id) : picked[id] = c),
            leading: Opacity(opacity: inGroup ? 0.5 : 1, child: Avatar.of(c.user, size: 44)),
            title: Text(c.name, style: T.body.copyWith(fontWeight: FontWeight.w700)),
            subtitle: Text(inGroup ? 'Already in the group' : c.phone, style: T.cap),
            trailing: inGroup
                ? const Icon(Icons.check_rounded, color: C.text2)
                : AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Icon(on ? Icons.check_circle_rounded : Icons.circle_outlined, key: ValueKey(on), color: on ? C.owed : C.inputBorder, size: 28),
                  ),
          );
        },
      ),
      floatingActionButton: picked.isEmpty
          ? null
          : FloatingActionButton.extended(
              backgroundColor: C.owed,
              foregroundColor: Colors.white,
              onPressed: busy ? null : _add,
              icon: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check_rounded),
              label: Text(picked.length == 1 ? 'Add 1 person' : 'Add ${picked.length} people'),
            ),
    );
  }
}

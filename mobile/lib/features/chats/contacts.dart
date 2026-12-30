import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  // Typing a full mobile number looks it up on Jhamgat, saved in your contacts or not.
  String? lookedUp; // the 10-digit number the result below is for
  Map? found; // their Jhamgat profile, or null if they aren't on it
  bool looking = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _search(String v) {
    setState(() => q = v.trim().toLowerCase());
    final n = ContactBook._key(v);
    _debounce?.cancel();
    if (n == null) {
      if (lookedUp != null || looking) {
        setState(() {
          lookedUp = null;
          found = null;
          looking = false;
        });
      }
      return;
    }
    if (n == lookedUp) return;
    setState(() => looking = true);
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final u = await ContactBook.lookup(apiOf(context), n);
        if (!mounted || ContactBook._key(q) != n) return;
        setState(() {
          lookedUp = n;
          found = u;
          looking = false;
        });
      } catch (e) {
        if (mounted) setState(() => looking = false);
      }
    });
  }

  /// The number result: the person (through the screen's own tile), or "not on Jhamgat yet" with an invite.
  List<Widget> _numberResult(List<PhoneContact> on) {
    final n = ContactBook._key(q);
    if (n == null) return const [];
    if (looking || lookedUp != n) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 12),
            Text('Looking for $n on Jhamgat…', style: T.cap),
          ]),
        ),
      ];
    }
    final u = found;
    if (u != null) {
      // Already listed from contacts: that tile shows below.
      if (on.any((c) => c.user?['id'] == u['id'])) return const [];
      return [
        SectionLabel('On Jhamgat', color: C.owed, trailing: Text('Not in your contacts', style: T.cap)),
        const Gap(4),
        widget.onAppTile(PhoneContact(u['name'] as String, n, u)),
        const Gap(10),
      ];
    }
    return [
      AppCard(gap: 6, children: [
        Row(children: [
          const IconBadge(Icons.person_search_rounded, color: C.community, size: 40, filled: true),
          const SizedBox(width: 12),
          Expanded(child: Text('$n isn\'t on Jhamgat yet', style: T.body.copyWith(fontWeight: FontWeight.w700))),
        ]),
        Text('Send them an invite. Once they join, they\'ll show up here.', style: T.cap),
        Btn('Invite by SMS', icon: Icons.sms_outlined, kind: BtnKind.secondary, onPressed: () => inviteBySms(context, PhoneContact(n, n))),
      ]),
      const Gap(10),
    ];
  }

  Widget get _searchField => TextField(
        keyboardType: TextInputType.text,
        decoration: const InputDecoration(hintText: 'Search a name or mobile number', prefixIcon: Icon(Icons.search_rounded)),
        onChanged: _search,
      );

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

  bool _hit(PhoneContact c) {
    if (q.isEmpty || c.name.toLowerCase().contains(q)) return true;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 3 && c.phone.contains(digits.startsWith('977') && digits.length > 10 ? digits.substring(3) : digits);
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final on = d?.$1.where(_hit).toList() ?? [];
    final off = d?.$2.where(_hit).toList() ?? [];
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        ...widget.header,
        if (allowed == false) ...[
          _searchField,
          const Gap(12),
          ..._numberResult(const []),
          if (ContactBook._key(q) == null) AppCard(children: [
            const Center(child: IconBadge(Icons.contacts_rounded, color: C.chat, size: 56)),
            Text('Find friends from your contacts', style: T.t2, textAlign: TextAlign.center),
            Text('See which of your contacts already use Jhamgat. Numbers are only checked, never stored. Or type anyone\'s mobile number above.',
                style: T.cap, textAlign: TextAlign.center),
            Btn('Allow contacts', icon: Icons.lock_open_rounded, onPressed: _ask),
          ]),
        ] else if (allowed == null || (d == null && error == null))
          const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
        else if (error != null)
          ErrorPanel(error: error!, onRetry: _load)
        else ...[
          _searchField,
          const Gap(14),
          ..._numberResult(on),
          SectionLabel('On Jhamgat', color: C.owed, trailing: Text('${on.length}', style: T.cap.copyWith(fontWeight: FontWeight.w800))),
          const Gap(4),
          if (on.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(q.isEmpty ? 'None of your contacts are on Jhamgat yet. Invite them below, or type a mobile number above.' : 'No match in your contacts.', style: T.cap),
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
                          Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 9, backgroundColor: C.text2, child: Icon(Icons.close, size: 12, color: Colors.white))),
                        ]),
                        const SizedBox(height: 4),
                        Text(p.name.split(' ').first, style: T.cap.copyWith(fontSize: 12)),
                      ]),
                    ),
                  ),
              ]),
            ),
          Text('Everyone you pick is added straight away. Others can join later with an invite link.', style: T.cap),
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


/// Top of the Chats tab: contacts who are on Jhamgat but you haven't messaged yet, with a one-tap "Say hi".
/// Without contacts access, a small card offers to look (dismissible; it doesn't nag).
class FriendsOnJhamgat extends StatefulWidget {
  const FriendsOnJhamgat({super.key, required this.chattingWith});
  /// User ids you already have a one-to-one chat with.
  final Set<int> chattingWith;

  @override
  State<FriendsOnJhamgat> createState() => _FriendsOnJhamgatState();
}

class _FriendsOnJhamgatState extends State<FriendsOnJhamgat> {
  static const _hideKey = 'friends_strip_hidden_until';
  bool? allowed;
  bool hidden = true;
  List<PhoneContact> people = [];

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (platform.isWeb) return;
    final prefs = await SharedPreferences.getInstance();
    final until = prefs.getInt(_hideKey) ?? 0;
    final ok = await ContactBook.hasPermission();
    if (!mounted) return;
    setState(() {
      allowed = ok;
      hidden = DateTime.now().millisecondsSinceEpoch < until;
    });
    if (ok) _load();
  }

  Future<void> _load() async {
    final had = ContactBook.cached;
    if (had != null) setState(() => people = had.$1);
    try {
      final d = await ContactBook.load(apiOf(context));
      if (mounted) setState(() => people = d.$1);
    } catch (_) {}
  }

  Future<void> _hide(Duration d) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_hideKey, DateTime.now().add(d).millisecondsSinceEpoch);
    if (mounted) setState(() => hidden = true);
  }

  Future<void> _allow() async {
    final ok = await ContactBook.requestPermission();
    if (!mounted) return;
    setState(() => allowed = ok);
    if (ok) {
      _load();
    } else {
      _hide(const Duration(days: 14));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (allowed == null || platform.isWeb) return const SizedBox.shrink();
    if (allowed == false) {
      if (hidden) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [C.tint(C.chat, 0.10), C.tint(C.community, 0.10)]),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: C.tint(C.chat, 0.25)),
          ),
          child: Row(children: [
            const IconBadge(Icons.people_alt_rounded, color: C.chat, size: 40, filled: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Who\'s already here?', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                Text('See which of your contacts use Jhamgat. Numbers are checked, never stored.', style: T.cap.copyWith(fontSize: 12.5)),
              ]),
            ),
            TextButton(onPressed: _allow, child: const Text('Show me')),
            IconButton(tooltip: 'Not now', visualDensity: VisualDensity.compact, icon: Icon(Icons.close_rounded, size: 18, color: C.text3), onPressed: () => _hide(const Duration(days: 7))),
          ]),
        ),
      );
    }
    final fresh = people.where((c) => !widget.chattingWith.contains((c.user!['id'] as num).toInt()) && c.user!['official'] != true).toList();
    if (fresh.isEmpty || hidden) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 2),
          child: Row(children: [
            Expanded(
              child: Text(fresh.length == 1 ? '${fresh.first.name.split(' ').first} is on Jhamgat' : '${fresh.length} of your contacts are on Jhamgat',
                  style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5)),
            ),
            TextButton(onPressed: () => _hide(const Duration(days: 3)), child: Text('Hide', style: T.cap.copyWith(fontWeight: FontWeight.w700))),
          ]),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: fresh.length.clamp(0, 30),
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (c, i) {
              final p = fresh[i];
              return Pressable(
                child: GestureDetector(
                  onTap: () => openDirectChat(context, p.user!),
                  child: Container(
                    width: 84,
                    padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                    decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.border)),
                    child: Column(children: [
                      Avatar.of(p.user, size: 46),
                      const SizedBox(height: 6),
                      Text(p.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text)),
                      const SizedBox(height: 2),
                      Text('Say hi 👋', style: T.cap.copyWith(fontSize: 11.5, color: C.chat, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// The Chats tab search, when what's typed is a mobile number: that person on Jhamgat with a Message button,
/// or an invite if they aren't on it. Works without saving the number in your contacts.
class NumberSearchResult extends StatefulWidget {
  const NumberSearchResult({super.key, required this.query});
  final String query;

  static bool isNumber(String q) => ContactBook._key(q) != null;

  @override
  State<NumberSearchResult> createState() => _NumberSearchResultState();
}

class _NumberSearchResultState extends State<NumberSearchResult> {
  Future<Map?>? _future;
  String? _for;

  @override
  Widget build(BuildContext context) {
    final n = ContactBook._key(widget.query);
    if (n == null) return const SizedBox.shrink();
    if (_for != n) {
      _for = n;
      _future = ContactBook.lookup(apiOf(context), n);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: FutureBuilder<Map?>(
        future: _future,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return Row(children: [
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 12),
              Text('Looking for $n on Jhamgat…', style: T.cap),
            ]);
          }
          final u = s.data;
          if (s.hasError) return Text('Couldn\'t check that number. Try again.', style: T.cap);
          // A plain row, not a ListTile: the theme's full-width buttons can't sit in a ListTile's trailing slot.
          Widget row({required Widget lead, required String title, required String sub, required Widget action, VoidCallback? onTap}) => InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    lead,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    action,
                  ]),
                ),
              );
          return AppCard(gap: 0, children: [
            if (u != null)
              row(
                onTap: () => openDirectChat(context, u),
                lead: Avatar.of(u, size: 46),
                title: '${u['name']}',
                sub: '$n · on Jhamgat',
                action: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: C.chat, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                  onPressed: () => openDirectChat(context, u),
                  icon: const Icon(Icons.chat_rounded, size: 18),
                  label: const Text('Message'),
                ),
              )
            else
              row(
                lead: const IconBadge(Icons.person_search_rounded, color: C.community, size: 46, filled: true),
                title: '$n isn\'t on Jhamgat yet',
                sub: 'Invite them to chat here',
                action: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () => inviteBySms(context, PhoneContact(n, n)),
                  child: const Text('Invite'),
                ),
              ),
          ]);
        },
      ),
    );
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
                          Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 9, backgroundColor: C.text2, child: Icon(Icons.close, size: 12, color: Colors.white))),
                        ]),
                        const SizedBox(height: 4),
                        Text(p.name.split(' ').first, style: T.cap.copyWith(fontSize: 12)),
                      ]),
                    ),
                  ),
              ]),
            ),

          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => context.push('/groups/${widget.groupId}/invite'),
            leading: const IconBadge(Icons.link_rounded, color: C.community, size: 44, filled: true),
            title: Text('Invite with a link', style: T.body.copyWith(fontWeight: FontWeight.w700)),
            subtitle: Text('For friends who aren\'t on Jhamgat yet', style: T.cap),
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
                ? Icon(Icons.check_rounded, color: C.text2)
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

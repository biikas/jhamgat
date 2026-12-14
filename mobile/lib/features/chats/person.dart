import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart' hide Note;
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../stories/story_viewer.dart';
import 'contacts.dart';

/// Someone's profile, like WhatsApp's contact info: photo (with their story ring), name and number,
/// message / call / save to contacts / view story, groups in common, and block.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.userId});
  final int userId;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  Map? p;
  Map? stories; // their row in the story tray: {user, stories, allSeen}
  Object? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    try {
      final r = await api.get('/api/people/${widget.userId}') as Map;
      Map? row;
      try {
        final tray = await api.get('/api/stories') as Map;
        for (final x in (tray['people'] as List? ?? [])) {
          if (x['user']?['id'] == widget.userId) row = x as Map;
        }
        for (final x in (tray['muted'] as List? ?? [])) {
          if (x['user']?['id'] == widget.userId) row = x as Map;
        }
      } catch (_) {}
      if (mounted) {
        setState(() {
          p = r;
          stories = row;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Map get _user => p!['user'] as Map;
  String get _first => '${_user['name']}'.split(' ').first;

  Future<void> _message() async => openDirectChat(context, _user);

  Future<void> _call() async {
    var gid = p!['directChatId'];
    if (gid == null) {
      final g = await apiOf(context).post('/api/chats/direct', {'userId': _user['id']});
      gid = g['id'];
    }
    if (mounted) context.push('/call?groupId=$gid', extra: _user);
  }

  Future<void> _save() async {
    final phone = p!['phone'] as String?;
    if (phone == null) return;
    final parts = '${_user['name']}'.trim().split(RegExp(r'\s+'));
    try {
      await FlutterContacts.native.showCreator(
        contact: Contact(
          name: Name(first: parts.first, last: parts.length > 1 ? parts.sublist(1).join(' ') : null),
          phones: [Phone(number: phone)],
        ),
      );
    } catch (_) {
      if (mounted) toast(context, 'Couldn\'t open Contacts on this phone.');
    }
  }

  Future<void> _story() async {
    final row = stories;
    if (row == null) return;
    await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      pageBuilder: (_, a, _) => FadeTransition(opacity: a, child: StoryViewerScreen(people: [row], start: 0)),
    ));
    _load();
  }

  Future<void> _block() async {
    final blocked = p!['blockedByMe'] == true;
    final ok = await confirmDialog(
      context,
      title: blocked ? 'Unblock $_first?' : 'Block $_first?',
      body: blocked
          ? '$_first will be able to message and call you again.'
          : '$_first won\'t be able to call you, you won\'t see their messages, posts or stories, and they won\'t see your stories. They aren\'t told.',
      confirm: blocked ? 'Unblock' : 'Block',
      destructive: !blocked,
    );
    if (!ok || !mounted) return;
    setState(() => busy = true);
    try {
      final api = apiOf(context);
      if (blocked) {
        await api.delete('/api/blocks/${_user['id']}');
      } else {
        await api.post('/api/blocks/${_user['id']}');
      }
      if (mounted) {
        toast(context, blocked ? '$_first unblocked' : '$_first blocked');
        sessionOf(context).dataChanged();
      }
      await _load();
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()),
      );
    }
    final me = p!['me'] == true;
    final blocked = p!['blockedByMe'] == true;
    final hasStory = stories != null && (stories!['stories'] as List).isNotEmpty && !blocked;
    final unseen = hasStory && stories!['allSeen'] != true;
    final phone = p!['phone'] as String?;
    final joined = DateTime.tryParse('${p!['joinedAt']}');
    final groups = (p!['commonGroups'] as List).cast<Map>();
    return Scaffold(
      backgroundColor: C.bg,
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 300,
          backgroundColor: C.person('${_user['name']}'),
          foregroundColor: Colors.white,
          flexibleSpace: FlexibleSpaceBar(
            background: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [C.person('${_user['name']}'), Color.lerp(C.person('${_user['name']}'), Colors.black, 0.35)!],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: SafeArea(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const SizedBox(height: 30),
                  GestureDetector(
                    onTap: hasStory ? _story : null,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: hasStory
                            ? LinearGradient(colors: unseen ? const [Color(0xFFFF8A3D), Color(0xFFE6399B), Color(0xFF7A5AF8)] : const [Colors.white54, Colors.white38])
                            : null,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Hero(tag: 'person-${_user['id']}', child: Avatar.of(_user, size: 116)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('${_user['name']}', style: T.t1.copyWith(color: Colors.white, fontSize: 24), textAlign: TextAlign.center),
                  if (phone != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(phone.replaceFirst('+977', '+977 '), style: T.body.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                    ),
                  if (joined != null)
                    Text('On Jhamgat since ${DateFormat('MMMM y').format(joined.toLocal())}',
                        style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.75))),
                ]),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!me && !blocked)
                Row(children: [
                  Expanded(child: _Action(Icons.chat_rounded, 'Message', C.chat, _message)),
                  if (!kIsWeb) Expanded(child: _Action(Icons.call_rounded, 'Call', C.owed, _call)),
                  if (phone != null && !kIsWeb) Expanded(child: _Action(Icons.person_add_alt_1_rounded, 'Save', C.profile, _save)),
                  if (hasStory) Expanded(child: _Action(Icons.auto_awesome_rounded, 'Story', C.community, _story)),
                ]),
              if (blocked)
                Note(tone: Tone.err, icon: Icons.block_rounded, text: 'You blocked $_first. Unblock to message or call each other again.'),
              const Gap(16),
              if (groups.isNotEmpty) ...[
                SectionLabel('${groups.length} ${groups.length == 1 ? 'group' : 'groups'} in common'),
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), children: [
                  for (final g in groups)
                    ListTile(
                      leading: Avatar('${g['name']}'.substring(0, '${g['name']}'.length.clamp(0, 2)).toUpperCase(), size: 40, label: '${g['name']}'),
                      title: Text('${g['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                      subtitle: Text('${g['members']} members', style: T.cap),
                      trailing: const Icon(Icons.chevron_right_rounded, color: C.text2),
                      onTap: () => context.push('/groups/${g['id']}'),
                    ),
                ]),
                const Gap(16),
              ],
              if (!me)
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), children: [
                  ListTile(
                    leading: const Icon(Icons.flag_outlined, color: C.errInk),
                    title: Text('Report $_first', style: T.body.copyWith(color: C.errInk, fontWeight: FontWeight.w700)),
                    onTap: () async {
                      final api = apiOf(context);
                      final reason = await askText(context, title: 'Report $_first', hint: 'What happened?', action: 'Report');
                      if (reason == null) return;
                      try {
                        await api.post('/api/reports', {'targetType': 'USER', 'targetId': _user['id'], 'reason': reason});
                        if (context.mounted) toast(context, 'Reported. Our team will look at it.');
                      } catch (e) {
                        if (context.mounted) showErr(context, e);
                      }
                    },
                  ),
                  if (_user['official'] != true) const Divider(height: 1),
                  if (_user['official'] != true)
                  ListTile(
                    enabled: !busy,
                    leading: Icon(blocked ? Icons.lock_open_rounded : Icons.block_rounded, color: C.errInk),
                    title: Text(blocked ? 'Unblock $_first' : 'Block $_first', style: T.body.copyWith(color: C.errInk, fontWeight: FontWeight.w700)),
                    onTap: _block,
                  ),
                ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Pressable(
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(children: [
                  Icon(icon, color: color, size: 26),
                  const SizedBox(height: 4),
                  Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text)),
                ]),
              ),
            ),
          ),
        ),
      );
}

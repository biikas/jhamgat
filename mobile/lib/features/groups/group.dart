import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/chat_lock.dart';
import '../../core/drafts.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/extras.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../outings/outing.dart';
import 'appearance.dart';
import 'chat.dart';
import 'mute.dart';
import '../../desktop.dart';
import '../../router.dart' show openRef;
import 'chat_search.dart';

/// Group: Chat (G05) · Outings (G06) · Money (G07). Details, members and settings through the header.
/// Chats opened in this session, so reopening one is instant (refreshed in the background).
final groupCache = <int, Map<String, dynamic>>{};

class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key, required this.groupId, this.initialTab});
  final int groupId;
  final String? initialTab;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> with WidgetsBindingObserver {
  late String tab = widget.initialTab == 'outings' || widget.initialTab == 'money' ? widget.initialTab! : 'chat';
  Map<String, dynamic>? group;
  Object? error;

  /// Live from the open chat: first names typing, and {userId: {online, lastSeenAt}}.
  List typing = const [];
  Map presence = const {};
  final outingsKey = GlobalKey<LoaderState<List>>();
  final moneyKey = GlobalKey<LoaderState<(Map, List<ExpenseDraft>)>>();

  /// False while a locked chat waits for its PIN.
  bool unlocked = false;
  bool asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Opened before: show it at once and refresh behind it.
    group = groupCache[widget.groupId];
    _gate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// A locked chat locks again when the app goes to the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && unlocked && ChatLock.needsPin(widget.groupId)) {
      setState(() => unlocked = false);
      _gate();
    }
  }

  Future<void> _gate() async {
    if (!ChatLock.needsPin(widget.groupId)) {
      unlocked = true;
      _load();
      return;
    }
    if (asking) return;
    asking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ok = await ChatLock.askPin(context);
      asking = false;
      if (!mounted) return;
      if (!ok) {
        context.canPop() ? context.pop() : context.go('/groups');
        return;
      }
      ChatLock.opened(widget.groupId);
      setState(() => unlocked = true);
      if (group == null) _load();
    });
  }

  Future<void> _load() async {
    try {
      final g = Map<String, dynamic>.from(await apiOf(context).get('/api/groups/${widget.groupId}'));
      groupCache[widget.groupId] = g;
      if (!mounted) return;
      setState(() {
        group = g;
        error = null;
      });
      if (g['restricted'] == true && mounted) context.pushReplacement('/groups/${widget.groupId}/restricted');
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = group;
    if (!unlocked) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Icon(Icons.lock_rounded, size: 48, color: C.text2)),
      );
    }
    if (g == null) {
      return Scaffold(
        appBar: AppBar(),
        body: error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()),
      );
    }
    final archived = g['archived'] == true;
    final direct = g['kind'] == 'DIRECT';
    final official = direct && g['peer']?['official'] == true;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        // Beside the chat list on a computer there is nothing to go back to.
        automaticallyImplyLeading: !(isDesktop(context) && !context.canPop()),
        leading: context.canPop() || isDesktop(context)
            ? null
            : IconButton(tooltip: 'Chats', icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/groups')),
        title: InkWell(
          // A one-to-one chat opens the other person's profile, like WhatsApp.
          onTap: official
              ? null
              : direct
              ? (g['peer']?['id'] == null ? null : () => context.push('/people/${g['peer']['id']}').then((_) => _load()))
              : () => context.push('/groups/${widget.groupId}/members').then((_) => _load()),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                if (direct)
                  Avatar.of(g['peer'], size: 40)
                else if (_faces(g).isNotEmpty)
                  // A group shows its members' faces, so you can see who is in it at a glance.
                  FaceStack(_faces(g), size: 30, max: 3, total: (g['members'] as List?)?.length)
                else
                  Avatar(_initials(g['name']), size: 40, label: g['name']),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(g['name'], overflow: TextOverflow.ellipsis, style: T.t2),
                          ),
                          if (direct && (official || g['peer']?['verified'] == true))
                            const Padding(padding: EdgeInsets.only(left: 4), child: VerifiedTick(size: 17)),
                        ],
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          _subtitle(g),
                          key: ValueKey(_subtitle(g)),
                          style: T.cap.copyWith(
                            fontSize: 12,
                            color: typing.isNotEmpty || _peerOnline(g) ? C.accent : null,
                            fontWeight: typing.isNotEmpty ? FontWeight.w700 : null,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (direct && !official && !archived && !kIsWeb) // calls ring on the phone; Jhamgat Web has no calling
            IconButton(
              tooltip: 'Voice call',
              icon: const Icon(Icons.call_rounded),
              onPressed: () => context.push('/call?groupId=${widget.groupId}', extra: g['peer']),
            ),
          if (!direct && !archived)
            IconButton(
              tooltip: 'Add people',
              icon: const Icon(Icons.person_add_alt_1_rounded),
              onPressed: () => context.push('/groups/${widget.groupId}/add').then((_) => _load()),
            ),
          IconButton(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert),
            onPressed: () => _sheet(g, direct: direct, official: official, archived: archived),
          ),
        ],
      ),
      body: PopScope(
        // Back from Plans or Bills returns to the chat first.
        canPop: tab == 'chat',
        onPopInvokedWithResult: (did, _) {
          if (!did) setState(() => tab = 'chat');
        },
        child: Column(
          children: [
            if (archived)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Note(
                  icon: Icons.inventory_2_outlined,
                  title: 'Archived.',
                  text: g['isOwner'] == true
                      ? 'No new plans or bills. Unpaid bills can still be paid.'
                      : 'No new plans or bills. Unpaid bills can still be paid. Only ${g['owner'] != null ? firstName(g['owner']) : 'the owner'} can reopen it.',
                  child: g['isOwner'] == true
                      ? Row(
                          children: [
                            Expanded(
                              child: Text('Archived. No new plans or bills; unpaid bills can still be paid.', style: T.cap.copyWith(color: C.text3)),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.unarchive_outlined),
                              label: const Text('Reopen'),
                              onPressed: () async {
                                try {
                                  await apiOf(context).post('/api/groups/${widget.groupId}/archive', {'value': false});
                                  if (context.mounted) sessionOf(context).dataChanged();
                                  if (context.mounted) toast(context, '${g['name']} is open again.');
                                  _load();
                                } catch (e) {
                                  if (context.mounted) showErr(context, e);
                                }
                              },
                            ),
                          ],
                        )
                      : null,
                ),
              ),
            if (g['restricted'] != true) NeedsYouStrip(groupId: widget.groupId),
            // Like WhatsApp, the chat fills the screen. Plans and bills open from the menu (⋮) or the + button, with a
            // slim bar here to get back to the chat.
            if (tab != 'chat')
              Material(
                color: C.surface,
                child: InkWell(
                  onTap: () => setState(() => tab = 'chat'),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: C.border)),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 40, height: 40, child: Icon(Icons.close_rounded)),
                        const SizedBox(width: 4),
                        Icon(tab == 'outings' ? Icons.event_rounded : Icons.receipt_long_rounded, size: 20, color: tab == 'outings' ? C.plans : C.accent),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tab == 'outings' ? 'Plans' : 'Bills', style: T.t2)),
                        Text(
                          'Back to chat',
                          style: T.cap.copyWith(fontWeight: FontWeight.w700, color: C.accent),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(
              child: IndexedStack(index: ['chat', 'outings', 'money'].indexOf(tab), children: [_chatTab(g), _outingsTab(g), _moneyTab(g)]),
            ),
          ],
        ),
      ),
    );
  }

  /// Header line: "typing…", then "online" / "last seen …" in a one-to-one chat, or who's online in a group.
  String _subtitle(Map g) {
    final muted = g['muted'] == true ? ' · muted' : '';
    if (g['kind'] == 'DIRECT') {
      if (typing.isNotEmpty) return 'typing…';
      if (g['peer']?['official'] == true) return 'Official · Jhamgat team$muted';
      final peerId = '${g['peer']?['id']}';
      final p = presence[peerId] ?? g['peerPresence'];
      final line = fmtPresence(p);
      return line.isEmpty ? 'Chat, plan and split bills together$muted' : '$line$muted';
    }
    if (typing.length == 1) return '${typing.first['name']} is typing…';
    if (typing.length > 1) return '${typing.length} people are typing…';
    final online = presence.values.where((p) => p['online'] == true).length;
    final n = (g['memberCount'] as num?)?.toInt() ?? 0;
    return '$n ${n == 1 ? 'member' : 'members'}${online > 0 ? ' · $online online' : ''}$muted';
  }

  bool _peerOnline(Map g) {
    if (g['kind'] != 'DIRECT') return false;
    final p = presence['${g['peer']?['id']}'] ?? g['peerPresence'];
    return p?['online'] == true;
  }

  /// Chat options as a sheet: who this is, the everyday actions as big buttons, the rest as a list, risky last.
  Future<void> _sheet(Map g, {required bool direct, required bool official, required bool archived}) async {
    final muted = g['muted'] == true;
    final locked = ChatLock.isLocked(widget.groupId);
    final n = (g['memberCount'] as num?)?.toInt() ?? (g['members'] as List?)?.length ?? 0;
    // Close the keyboard first, so it doesn't spring back up when the sheet (or the theme picker) closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.surface,
      // Never taller than the screen allows: on small phones the list scrolls instead of being cut off.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      builder: (c) {
        Widget big(String v, IconData icon, String label) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.pop(c, v),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(16)),
              child: Column(
                children: [
                  Icon(icon, color: C.text, size: 22),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        );
        Widget row(String v, IconData icon, String label, {String? sub, bool danger = false}) => ListTile(
          onTap: () => Navigator.pop(c, v),
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: Icon(icon, color: danger ? C.errInk : C.text2),
          title: Text(
            label,
            style: T.body.copyWith(color: danger ? C.errInk : C.text, fontWeight: FontWeight.w600),
          ),
          subtitle: sub == null ? null : Text(sub, style: T.cap),
        );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Row(
                    children: [
                      direct ? Avatar.of(g['peer'], size: 48) : Avatar(_initials(g['name']), size: 48, label: g['name']),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${g['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.t2),
                            Text(direct ? (muted ? 'Chat · muted' : 'Chat') : '$n ${n == 1 ? 'member' : 'members'}${muted ? ' · muted' : ''}', style: T.cap),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      if (!official) ...[
                        big('outings', Icons.event_rounded, 'Plans'),
                        const SizedBox(width: 10),
                        big('money', Icons.receipt_long_rounded, 'Bills'),
                        const SizedBox(width: 10),
                      ],
                      big('search', Icons.search_rounded, 'Search'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                row(
                  'mute',
                  muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                  muted ? 'Unmute notifications' : 'Mute notifications',
                ),
                if (!official) row('theme', Icons.palette_outlined, 'Chat theme', sub: 'Background and colours, for everyone in the chat'),
                if (direct && !official && !archived)
                  ListTile(
                    onTap: () => Navigator.pop(c, 'nudge'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    leading: const Icon(Icons.waving_hand_rounded, color: Color(0xFFE0A526)),
                    title: Text(
                      'Send a nudge',
                      style: T.body.copyWith(color: C.text, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text('A styled message that gets their attention', style: T.cap),
                  ),
                if (!direct && !archived) row('rename', Icons.edit_outlined, 'Change group name'),
                if (!direct) row('settings', Icons.tune_rounded, 'Group settings'),
                if (!official && !archived)
                  g['archivedByMe'] == true
                      ? row('unarchive', Icons.unarchive_outlined, 'Unarchive chat')
                      : row('archivefm', Icons.archive_outlined, 'Archive chat', sub: 'Hide it from your Chats list. Only you see this.'),
                if (direct && !official)
                  locked
                      ? row('unlock', Icons.lock_open_rounded, 'Remove chat lock')
                      : row('lock', Icons.lock_outline_rounded, 'Lock with a PIN', sub: 'Hide this chat\'s messages behind a PIN'),
                if (direct && !official) ...[
                  const Divider(height: 8, indent: 20, endIndent: 20),
                  row('delete', Icons.delete_outline_rounded, 'Delete chat', danger: true),
                ],
                const SizedBox(height: 6),
              ],
            ),
          ),
        );
      },
    );
    if (v != null && mounted) _menu(v, g);
  }

  Future<void> _menu(String v, Map g) async {
    switch (v) {
      case 'outings' || 'money':
        HapticFeedback.selectionClick();
        setState(() => tab = v);
      case 'nudge':
        final peer = (g['peer']?['id'] as num?)?.toInt();
        if (peer != null) await showNudgeSheet(context, peer, '${g['peer']?['name'] ?? g['name']}');
      case 'theme':
        if (await showThemePicker(context, widget.groupId, g['theme'])) _load();
      case 'rename':
        if (await showRenameSheet(context, widget.groupId, g['name'])) _load();
      case 'mute':
        if (await toggleMute(context, widget.groupId, g)) _load();
      case 'archivefm':
        if (await setArchivedForMe(context, widget.groupId, true) && mounted) context.pop();
      case 'unarchive':
        if (await setArchivedForMe(context, widget.groupId, false)) _load();
      case 'search':
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ChatSearchScreen(groupId: widget.groupId, name: '${g['name']}'),
          ),
        );
      case 'settings':
        context.push('/groups/${widget.groupId}/settings').then((_) => _load());
      case 'lock':
        if (await ChatLock.lockWithPin(context, widget.groupId) && mounted) {
          setState(() {});
          toast(context, 'Locked. You\'ll need your PIN to open this chat, and its messages are hidden in the chat list and notifications.');
        }
      case 'unlock':
        if (await ChatLock.askPin(context, title: 'Enter your PIN to remove the lock')) {
          await ChatLock.unlock(widget.groupId);
          if (mounted) {
            setState(() {});
            toast(context, 'Chat lock removed.');
          }
        }
      case 'delete':
        final sure = await confirmDialog(
          context,
          title: 'Delete this chat?',
          body: 'All messages in this chat are deleted for you. ${firstName(g['peer'])} still has their copy. Bills and payments stay in Money.',
          confirm: 'Delete chat',
          destructive: true,
        );
        if (!sure || !mounted) return;
        try {
          await apiOf(context).post('/api/groups/${widget.groupId}/clear');
          await ChatLock.unlock(widget.groupId);
          if (!mounted) return;
          final session = sessionOf(context);
          toast(context, 'Chat deleted.');
          context.go('/groups'); // back to the chat list, where it's gone now
          session.dataChanged();
        } catch (e) {
          if (mounted) showErr(context, e);
        }
    }
  }

  /// Says plainly who can read this chat. It does not claim encryption the app doesn't have.
  Widget _privacyLine(Map g) {
    final direct = g['kind'] == 'DIRECT';
    final official = direct && g['peer']?['official'] == true;
    final text = official
        ? 'Official news and updates from Jhamgat. For help, go to Profile, then Help and support.'
        : direct
        ? 'Messages here are private to you and ${firstName(g['peer'])}. Tap to learn more.'
        : (g['memberCount'] as num? ?? 0) <= 1
        ? 'Only you can see these messages until someone joins. Tap to learn more.'
        : 'Messages here are private to the ${g['memberCount']} members of this group. Tap to learn more.';
    // Like WhatsApp's note at the top of a chat. It says only what is true: no encryption claim.
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 12),
      child: Center(
        child: Material(
          color: C.dark ? const Color(0xFF2A2616) : const Color(0xFFFFF5D6),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: official ? null : () => _privacySheet(g),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text.rich(
                TextSpan(children: [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: Icon(official ? Icons.campaign_rounded : Icons.shield_outlined, size: 13, color: C.dark ? const Color(0xFFE8C766) : const Color(0xFF8A6A12)),
                    ),
                  ),
                  TextSpan(text: text),
                ]),
                textAlign: TextAlign.center,
                style: T.cap.copyWith(fontSize: 12, height: 1.35, color: C.dark ? const Color(0xFFE8C766) : const Color(0xFF7A5C0E)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// What "private" means here, plainly. Never claims encryption the app doesn't have.
  void _privacySheet(Map g) {
    final direct = g['kind'] == 'DIRECT';
    final who = direct ? 'you and ${firstName(g['peer'])}' : 'the people in this group';
    Widget line(IconData i, String t) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, size: 20, color: C.accent),
        const SizedBox(width: 12),
        Expanded(child: Text(t, style: T.body)),
      ]),
    );
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: C.surface,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Who can see this chat', style: T.t2),
            const SizedBox(height: 16),
            line(Icons.group_outlined, 'Only $who can read these messages in Jhamgat.'),
            line(Icons.visibility_off_outlined, 'They don\'t appear in Community, Explore or search for anyone outside this chat.'),
            if (direct) line(Icons.lock_outline_rounded, 'You can lock this chat with a PIN, and delete it any time from the ⋮ menu.'),
            line(Icons.cloud_outlined, 'Messages are kept on Jhamgat\'s servers so they reach all your devices.'),
          ]),
        ),
      ),
    );
  }


  bool _official(Map g) => g['kind'] == 'DIRECT' && g['peer']?['official'] == true;

  Widget _chatTab(Map g) => Column(
    children: [
      if (GoRouterState.of(context).uri.queryParameters['new'] == '1' && g['kind'] != 'DIRECT')
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: AppCard(
            children: [
              Text('${g['name']} is ready', style: T.t2),
              Text('Add friends from your contacts or by mobile number, or plan the first outing and add them later.', style: T.cap),
              Row(
                children: [
                  Expanded(child: Btn('Add people', onPressed: () => context.push('/groups/${widget.groupId}/add').then((_) => _load()))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Btn('Plan outing', kind: BtnKind.secondary, onPressed: () => context.push('/groups/${widget.groupId}/outings/new')),
                  ),
                ],
              ),
            ],
          ),
        ),
      Expanded(
        child: ChatView(
          groupId: widget.groupId,
          groupName: g['name'],
          // The Jhamgat chat is for announcements: people read it, only the team posts.
          readOnly: g['archived'] == true || _official(g),
          readOnlyNote: _official(g) ? 'Only Jhamgat can send messages here' : null,
          visible: tab == 'chat',
          members: g['members'] as List?,
          theme: g['theme'],
          direct: g['kind'] == 'DIRECT',
          intro: _privacyLine(g),
          onLive: (t, p) {
            if (mounted)
              setState(() {
                typing = t;
                presence = p;
              });
          },
        ),
      ),
    ],
  );

  Widget _outingsTab(Map g) => Scaffold(
    floatingActionButton: g['archived'] == true
        ? null
        : FloatingActionButton.extended(
            heroTag: 'outing-fab',
            backgroundColor: C.plans,
            foregroundColor: Colors.white,
            onPressed: () => context.push('/groups/${widget.groupId}/outings/new').then((_) => outingsKey.currentState?.reload(silent: true)),
            icon: const Icon(Icons.add),
            label: const Text('Plan an outing'),
          ),
    body: Loader<List>(
      key: outingsKey,
      load: () async => await apiOf(context).get('/api/groups/${widget.groupId}/outings') as List,
      builder: (context, list, reload) {
        if (list.isEmpty) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              EmptyState(
                icon: Icons.celebration_rounded,
                color: C.plans,
                title: 'No outings yet',
                body: 'An outing is one dinner, movie or trip. Its bills stay together.',
                actionLabel: 'Create first outing',
                onAction: () => context.push('/groups/${widget.groupId}/outings/new').then((_) => reload()),
              ),
            ],
          );
        }
        final current = list.where((o) => o['status'] != 'ARCHIVED' && o['status'] != 'CANCELLED').toList();
        final past = list.where((o) => o['status'] == 'ARCHIVED' || o['status'] == 'CANCELLED').toList();
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              for (var i = 0; i < current.length; i++)
                Appear(
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: PlanCard(plan: current[i], onTap: () => context.push('/outings/${current[i]['id']}').then((_) => reload())),
                  ),
                ),
              if (past.isNotEmpty) ...[
                const SectionLabel('Archived and cancelled', color: Color(0xFF98A2B3)),
                const Gap(6),
                for (final o in past)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: PlanCard(plan: o, onTap: () => context.push('/outings/${o['id']}').then((_) => reload())),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );

  // Money tab ------------------------------------------------------------

  int? fOuting; // -1 = general expenses
  int? fPerson;
  String fStatus = 'ANY';

  Widget _moneyTab(Map g) {
    final members = (g['members'] as List);
    return Loader<(Map, List<ExpenseDraft>)>(
      key: moneyKey,
      load: () async {
        final m = Map<String, dynamic>.from(await apiOf(context).get('/api/groups/${widget.groupId}/money'));
        final outs = await apiOf(context).get('/api/groups/${widget.groupId}/outings') as List;
        m['outings'] = outs;
        return (m, await DraftStore.forGroup(widget.groupId));
      },
      builder: (context, data, reload) {
        final (m, drafts) = data;
        final outings = {for (final o in (m['outings'] as List)) o['id']: o};
        var rows = (m['expenses'] as List).where((e) {
          if (fOuting != null && (fOuting == -1 ? e['outingId'] != null : e['outingId'] != fOuting)) return false;
          if (fPerson != null && e['payer']['id'] != fPerson && !(e['participantIds'] as List).contains(fPerson)) return false;
          if (fStatus == 'OPEN' && (e['state'] == 'SETTLED' || e['state'] == 'NOT_INCLUDED' || e['status'] == 'VOIDED')) return false;
          if (fStatus == 'SETTLED' && e['state'] != 'SETTLED') return false;
          return true;
        }).toList();
        final all = m['expenses'] as List;
        final any = all.isNotEmpty;
        final byOuting = <dynamic, List>{};
        for (final e in rows) {
          byOuting.putIfAbsent(e['outingId'], () => []).add(e);
        }
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              if (any) ...[_summary(m), const Gap(12)],
              if (all.length > 3)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filter(
                        fOuting == null
                            ? 'All outings'
                            : fOuting == -1
                            ? 'General expenses'
                            : outings[fOuting]?['title'] ?? 'Outing',
                        () => _pick<int?>('Outing', [
                          (null, 'All outings'),
                          (-1, 'General expenses'),
                          for (final o in outings.values) (o['id'] as int, o['title'] as String),
                        ], (v) => setState(() => fOuting = v)),
                        Icons.celebration_rounded,
                        C.plans,
                        fOuting != null,
                      ),
                      _filter(
                        fPerson == null
                            ? 'Anyone'
                            : firstName(
                                members.firstWhere(
                                  (x) => x['user']['id'] == fPerson,
                                  orElse: () => {
                                    'user': {'name': 'Person'},
                                  },
                                )['user'],
                              ),
                        () => _pick<int?>('Person', [
                          (null, 'Anyone'),
                          for (final x in members) (x['user']['id'] as int, x['user']['name'] as String),
                        ], (v) => setState(() => fPerson = v)),
                        Icons.person_rounded,
                        C.community,
                        fPerson != null,
                      ),
                      _filter(
                        {'ANY': 'Any status', 'OPEN': 'Not paid', 'SETTLED': 'Paid'}[fStatus]!,
                        () => _pick<String>('Status', const [
                          ('ANY', 'Any status'),
                          ('OPEN', 'Not paid'),
                          ('SETTLED', 'Paid'),
                        ], (v) => setState(() => fStatus = v)),
                        Icons.check_circle_rounded,
                        C.owed,
                        fStatus != 'ANY',
                      ),
                    ],
                  ),
                ),
              const Gap(8),
              for (final d in drafts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    accent: C.wait,
                    onTap: () => context.push('/expenses/new?draft=${d.id}').then((_) => reload()),
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(d.title.isEmpty ? 'Untitled bill' : d.title, style: T.t2)),
                          Tag(d.sync == 'UNCERTAIN' ? 'Check status' : 'Draft · not published', tone: Tone.wait),
                        ],
                      ),
                      Text('Only on this phone. Nobody needs to pay for it yet.', style: T.cap),
                    ],
                  ),
                ),
              if (rows.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_rounded,
                  color: C.owe,
                  title: !any ? 'No bills yet' : 'No bills match these filters',
                  body: !any ? 'Paid for something together? Add it here and everyone sees their share, and who has paid them back.' : null,
                  actionLabel: (m['expenses'] as List).isEmpty ? 'Add a bill' : 'Clear filters',
                  onAction: (m['expenses'] as List).isEmpty
                      ? () => context.push('/expenses/new?groupId=${widget.groupId}').then((_) => reload())
                      : () => setState(() {
                          fOuting = null;
                          fPerson = null;
                          fStatus = 'ANY';
                        }),
                ),
              for (final entry in byOuting.entries) ...[
                SectionLabel(
                  entry.key == null ? 'General expenses' : '${outings[entry.key]?['title'] ?? 'Outing'} · ${fmtDate(outings[entry.key]?['startAt'])}',
                  color: entry.key == null ? C.groups : C.plans,
                ),
                const Gap(6),
                for (final e in entry.value) Padding(padding: const EdgeInsets.only(bottom: 8), child: _expenseCard(e, reload)),
                if (entry.key != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: C.plans),
                      icon: const Icon(Icons.summarize_outlined, size: 18),
                      onPressed: () => context.push('/outings/${entry.key}/summary'),
                      label: const Text('Outing summary'),
                    ),
                  ),
              ],
              const Gap(8),
              // One "Add a bill" only: the empty state has its own.
              if (g['archived'] != true && rows.isNotEmpty)
                Btn('Add a bill', icon: Icons.add_rounded, onPressed: () => context.push('/expenses/new?groupId=${widget.groupId}').then((_) => reload())),
            ],
          ),
        );
      },
    );
  }

  bool showStats = false;

  /// What's yours in this group, in one plain card: to get back, to pay, and what the group has spent.
  Widget _summary(Map m) {
    Widget side(String label, num v, Color ink, String? sub) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: T.cap.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyText(v, style: T.amt.copyWith(fontSize: 22, color: v == 0 ? C.text3 : ink, letterSpacing: -0.3)),
          ),
          if (sub != null) Text(sub, style: T.cap.copyWith(fontSize: 12)),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: C.border),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  side('You\'ll get back', m['owed'], C.owedInk, (m['owedPending'] as num) > 0 ? '${npr(m['owedPending'])} to confirm' : null),
                  Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 14), color: C.border),
                  side('You need to pay', m['owe'], C.oweInk, (m['owePending'] as num) > 0 ? '${npr(m['owePending'])} sent' : null),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: C.border),
          InkWell(
            onTap: () => setState(() => showStats = !showStats),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Group has spent',
                      style: T.cap.copyWith(color: C.text2, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(npr(m['groupSpending']), style: T.body.copyWith(fontWeight: FontWeight.w800)),
                  AnimatedRotation(
                    turns: showStats ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(Icons.expand_more_rounded, size: 20, color: C.text3),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: showStats
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Column(
                      children: [
                        AmountRow('Your own share of it', m['personalCost'], muted: true, minHeight: 28),
                        AmountRow('Paid back to you so far', m['repaymentsConfirmedToMe'], muted: true, minHeight: 28, color: C.owedInk),
                        AmountRow('You\'ve paid back so far', m['repaymentsConfirmedByMe'], muted: true, minHeight: 28, color: C.oweInk),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _expenseCard(Map e, Future<void> Function() reload) {
    final voided = e['status'] == 'VOIDED';
    final color = voided
        ? const Color(0xFF98A2B3)
        : e['status'] == 'AWAITING_PAYER_APPROVAL'
        ? C.wait
        : e['state'] == 'SETTLED'
        ? C.owed
        : e['state'] == 'UNPAID' || e['state'] == 'PARTIALLY_SETTLED'
        ? C.owe
        : C.groups;
    return AppCard(
      onTap: () => context.push('/expenses/${e['id']}').then((_) => reload()),
      gap: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(Icons.receipt_long_rounded, color: color, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e['title'], style: T.t2.copyWith(fontSize: 16, decoration: voided ? TextDecoration.lineThrough : null)),
                  if ((e['summaryLine'] ?? '').toString().isNotEmpty) Text(e['summaryLine'], style: T.cap, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(npr(e['total']), style: T.amt.copyWith(fontSize: 16)),
          ],
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (voided)
              const Tag('Removed')
            else if (e['status'] == 'AWAITING_PAYER_APPROVAL')
              const Tag('Awaiting payer', tone: Tone.wait, icon: Icons.schedule)
            else
              shareTag(e['state']),
            if (e['reviewFlag'] == 'NEEDS_REVIEW') const Tag('Needs review', tone: Tone.wait, icon: Icons.help_outline),
          ],
        ),
      ],
    );
  }

  Widget _filter(String label, VoidCallback onTap, IconData icon, Color color, bool active) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Pressable(
      child: ActionChip(
        avatar: Icon(icon, size: 17, color: active ? Colors.white : color),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: T.base.copyWith(fontWeight: FontWeight.w700, color: active ? Colors.white : C.text3),
            ),
            Icon(Icons.arrow_drop_down_rounded, size: 20, color: active ? Colors.white : C.text2),
          ],
        ),
        onPressed: onTap,
        backgroundColor: active ? color : C.surface,
        elevation: active ? 0 : 1,
        shadowColor: const Color(0x22101828),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
  );

  void _pick<V>(String title, List<(V, String)> options, ValueChanged<V> onPick) {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title, style: T.t2),
            ),
            for (final (v, l) in options)
              ListTile(
                title: Text(l),
                onTap: () {
                  Navigator.pop(c);
                  onPick(v);
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Active members' user maps, other people first and those with photos before those without.
  List _faces(Map g) {
    final ms = ((g['members'] as List?) ?? []).where((m) => m['status'] == null || m['status'] == 'ACTIVE').toList();
    ms.sort((a, b) {
      int rank(m) => (m['isMe'] == true ? 2 : 0) + (m['user']?['avatarFileId'] == null ? 1 : 0);
      return rank(a).compareTo(rank(b));
    });
    return ms.map((m) => m['user']).where((u) => u != null).toList();
  }

  String _initials(String n) {
    final p = n.split(' ').where((x) => x.isNotEmpty).toList();
    return p.length > 1 ? (p[0][0] + p[1][0]).toUpperCase() : n.substring(0, n.length >= 2 ? 2 : 1).toUpperCase();
  }
}

/// What needs me in this chat (bills to pay, payments to confirm, RSVPs…), including items I removed from the
/// Dashboard. Folded into one line; tap to see them.
class NeedsYouStrip extends StatefulWidget {
  const NeedsYouStrip({super.key, required this.groupId});
  final int groupId;

  @override
  State<NeedsYouStrip> createState() => _NeedsYouStripState();
}

class _NeedsYouStripState extends State<NeedsYouStrip> {
  List items = const [];
  bool open = false;
  dynamic _session;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = sessionOf(context);
    if (!identical(s, _session)) {
      _session?.removeListener(_onSession);
      _session = s..addListener(_onSession);
      _tick = s.changeTick;
    }
  }

  void _onSession() {
    if (_session.changeTick != _tick) {
      _tick = _session.changeTick as int;
      _load();
    }
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await apiOf(context).get('/api/groups/${widget.groupId}/needs-you') as Map;
      if (mounted) setState(() => items = r['attention'] as List);
    } catch (_) {
      // Optional; the chat works without it.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Container(
          decoration: BoxDecoration(color: C.tint(C.activity, 0.1), borderRadius: BorderRadius.circular(16)),
          child: Column(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => open = !open),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(color: C.activity, shape: BoxShape.circle),
                        child: const Icon(Icons.bolt_rounded, size: 15, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${items.first['title']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14, color: C.dark ? Color.lerp(C.activity, Colors.white, 0.35) : Color.lerp(C.activity, Colors.black, 0.45)),
                        ),
                      ),
                      if (items.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: open ? C.activity : C.surface, borderRadius: BorderRadius.circular(99)),
                            child: Text(
                              '+${items.length - 1}',
                              style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: open ? Colors.white : C.activity),
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      Material(
                        color: C.activity,
                        borderRadius: BorderRadius.circular(99),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(99),
                          onTap: () => openRef(context, items.first['refType'], items.first['refId']),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            child: Text(
                              'Open',
                              style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (open && items.length > 1)
                for (final it in items.skip(1))
                  InkWell(
                    onTap: () => openRef(context, it['refType'], it['refId']),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 12, 10),
                      child: Row(
                        children: [
                          if (it['actor'] != null)
                            Avatar.of(it['actor'], size: 30)
                          else
                            const IconBadge(Icons.priority_high_rounded, color: C.activity, size: 30),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${it['title']}', style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14)),
                                if (it['body'] != null)
                                  Text('${it['body']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: C.text2),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}


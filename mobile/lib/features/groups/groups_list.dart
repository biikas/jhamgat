import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../assistant/assistant.dart' show AssistantButton;
import '../../core/ads.dart';
import '../../core/api.dart';
import '../../core/chat_lock.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/top_bar.dart';
import '../../core/widgets.dart';
import '../chats/contacts.dart';
import '../calls/calls_log.dart';
import 'mute.dart';
import 'group.dart';
import '../../desktop.dart';

/// G01 · Chats: one-to-one chats and groups in one list, newest first (like WhatsApp), plus archived and
/// restricted groups (left with open bills). The chat button starts a chat from the phone's contacts.
/// A second tab, Calls, is the call log (badge = missed calls not seen yet).
class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> with SingleTickerProviderStateMixin {
  final key = GlobalKey<LoaderState<List>>();
  late final TabController tabs = TabController(length: 2, vsync: this)..addListener(_tabChanged);
  String filter = '';
  String kind = 'all'; // all · unread · groups · direct
  bool showArchived = false;
  bool myArchive = false; // showing the chats I archived for myself
  dynamic _session;
  int _seenTick = 0;

  List? calls;
  Object? callsError;
  int missed = 0;
  Timer? _callsTimer;

  @override
  void initState() {
    super.initState();
    _loadCalls();
    _callsTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (Api.foreground) _loadCalls();
    });
  }

  bool get _onCalls => tabs.index == 1;

  void _tabChanged() {
    if (tabs.indexIsChanging) return;
    setState(() {});
    if (_onCalls) {
      _loadCalls();
      _markCallsSeen();
    }
  }

  Future<void> _loadCalls() async {
    if (kIsWeb) {
      if (mounted) setState(() => calls = const []);
      return;
    }
    try {
      final list = await apiOf(context).get('/api/calls') as List;
      if (!mounted) return;
      final unseen = _onCalls ? 0 : await MissedCalls.unseen(list);
      if (!mounted) return;
      setState(() {
        calls = list;
        callsError = null;
        missed = unseen;
      });
      if (_onCalls) _markCallsSeen();
    } catch (e) {
      if (mounted) setState(() => callsError = e);
    }
  }

  void _markCallsSeen() {
    final list = calls;
    if (list == null) return;
    MissedCalls.markSeen(list);
    if (missed != 0) setState(() => missed = 0);
  }

  Future<void> _clearCalls() async {
    final ok = await confirmDialog(
      context,
      title: 'Clear call log?',
      body: 'All calls are removed from your call log. The people you called keep theirs.',
      confirm: 'Clear',
      destructive: true,
    );
    if (!ok || !mounted) return;
    try {
      await apiOf(context).delete('/api/calls');
      await _loadCalls();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A chat started from the contact pickers (or anything else that changes data) refreshes the list.
    final s = sessionOf(context);
    if (!identical(s, _session)) {
      _session?.removeListener(_onSession);
      _session = s..addListener(_onSession);
      _seenTick = s.changeTick;
    }
  }

  void _onSession() {
    final t = _session.changeTick as int;
    if (t != _seenTick) {
      _seenTick = t;
      key.currentState?.reload(silent: true);
      _loadCalls();
    }
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    _callsTimer?.cancel();
    tabs.dispose();
    super.dispose();
  }

  /// Jhamgat Web on a computer: the chat open next to the list, like WhatsApp Web.
  int? _openChat;

  Future<void> _go(String path) async {
    final m = RegExp(r'^/groups/(\d+)$').firstMatch(path);
    if (m != null && isDesktop(context)) {
      setState(() => _openChat = int.parse(m.group(1)!));
      key.currentState?.reload(silent: true);
      return;
    }
    await context.push(path);
    key.currentState?.reload(silent: true);
    _loadCalls();
  }

  Widget _callsTab() {
    final list = calls;
    if (list == null) {
      if (callsError == null) return const Skeleton();
      return ListView(
        children: [ErrorPanel(error: callsError!, onRetry: _loadCalls)],
      );
    }
    return CallsLog(calls: list, reload: _loadCalls);
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop(context)) return _list(context);
    final open = _openChat;
    return Row(children: [
      SizedBox(width: 390, child: _list(context)),
      VerticalDivider(width: 1, color: C.border),
      Expanded(
        child: open == null
            ? ColoredBox(
                color: C.lt(0xFFF7F8FB),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const IconBadge(Icons.forum_rounded, color: C.chat, filled: true, size: 72),
                    const SizedBox(height: 16),
                    Text('Pick a chat', style: T.t2),
                    const SizedBox(height: 6),
                    Text('Messages, bills, plans and payments for each chat open here.', style: T.cap),
                  ]),
                ),
              )
            : GroupScreen(key: ValueKey(open), groupId: open),
      ),
    ]);
  }

  Widget _list(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 56,
        leading: const MeButton(),
        titleSpacing: 12,
        title: Text(_onCalls ? 'Calls' : 'Chats', style: T.screen),
        actions: [
          if (!_onCalls) ...[
            IconButton(
              tooltip: 'Games',
              icon: const Icon(Icons.sports_esports_rounded, color: C.plans),
              onPressed: () => _go('/games'),
            ),
            IconButton(
              tooltip: 'New group',
              icon: const Icon(Icons.group_add_rounded, color: C.groups),
              onPressed: () => _go('/chats/new-group'),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert),
              onSelected: (v) => _go(v),
              itemBuilder: (_) => [
                const PopupMenuItem(value: '/join', child: Text('Join with a code or link')),
                if (!kIsWeb) const PopupMenuItem(value: '/linked-devices', child: Text('Linked devices')),
              ],
            ),
          ] else if (calls?.isNotEmpty == true)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert),
              onSelected: (_) => _clearCalls(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Clear call log'))],
            ),
          const BellButton(),
        ],
        bottom: kIsWeb ? null : TabBar(
          controller: tabs,
          labelColor: C.chat,
          indicatorColor: C.chat,
          unselectedLabelColor: C.text2,
          labelStyle: T.body.copyWith(fontWeight: FontWeight.w800),
          tabs: [
            const Tab(text: 'Chats'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Calls'),
                  if (missed > 0)
                    Semantics(
                      label: '$missed missed',
                      child: Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: C.err, borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          missed > 99 ? '99+' : '$missed',
                          style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _onCalls
          ? FloatingActionButton(
              key: const ValueKey('new-call'),
              tooltip: 'New call',
              onPressed: () => _go('/calls/new'),
              backgroundColor: C.chat,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add_call),
            )
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              // The Jhamgat assistant: reminders and things to remember.
              AssistantButton(onTap: () => _go('/assistant')),
              FloatingActionButton(
                key: const ValueKey('new-chat'),
                heroTag: 'new-chat',
                tooltip: 'New chat',
                onPressed: () => _go('/chats/new'),
                backgroundColor: C.chat,
                foregroundColor: Colors.white,
                child: const Icon(Icons.chat_rounded),
              ),
            ]),
      body: TabBarView(
        controller: tabs,
        children: [
          Loader<List>(
            key: key,
            // New messages land here without pulling to refresh.
            poll: const Duration(seconds: 15),
            load: () async => await apiOf(context).get('/api/groups') as List,
            builder: (context, groups, reload) {
              if (groups.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  children: [
                    const FriendsOnJhamgat(chattingWith: {}),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: EmptyState(
                      icon: Icons.chat_rounded,
                      color: C.chat,
                      title: 'No chats yet',
                      body: 'See which of your contacts are on Jhamgat and start chatting, or make a group to plan and split bills.',
                      actionLabel: 'Start a chat',
                      onAction: () => _go('/chats/new'),
                    )),
                  ],
                );
              }
              final q = filter.toLowerCase();
              bool kindOk(dynamic g) => switch (kind) {
                    'unread' => ((g['unreadCount'] as num?) ?? 0) > 0,
                    'groups' => g['kind'] != 'DIRECT',
                    'direct' => g['kind'] == 'DIRECT',
                    _ => true,
                  };
              final visible = groups.where((g) => (g['name'] as String).toLowerCase().contains(q)).toList();
              final active = visible.where((g) => g['archived'] != true && g['restricted'] != true && g['archivedByMe'] != true && kindOk(g)).toList();
              // Chats I archived for myself (WhatsApp-style), behind the "Archived" row.
              final mine = visible.where((g) => g['archivedByMe'] == true && g['archived'] != true && g['restricted'] != true).toList();
              final mineUnread = mine.where((g) => ((g['unreadCount'] as num?) ?? 0) > 0).length;
              if (myArchive && mine.isEmpty) {
                // the last archived chat just left: back to the chat list, like WhatsApp
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && myArchive) setState(() => myArchive = false);
                });
              }
              if (myArchive && mine.isNotEmpty) return _myArchive(mine, reload);
              final restricted = visible.where((g) => g['restricted'] == true).toList();
              final archived = visible.where((g) => g['archived'] == true && g['restricted'] != true).toList();
              final unreadChats = groups.where((g) => ((g['unreadCount'] as num?) ?? 0) > 0 && g['archived'] != true && g['archivedByMe'] != true).length;
              return RefreshIndicator(
                onRefresh: reload,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 96),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'Search chats or a mobile number',
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: true,
                          fillColor: C.surface,
                          contentPadding: const EdgeInsets.symmetric(vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: const BorderSide(color: C.chat, width: 1.5)),
                        ),
                        keyboardType: TextInputType.text,
                        onChanged: (v) => setState(() => filter = v),
                      ),
                    ),
                    if (NumberSearchResult.isNumber(filter)) NumberSearchResult(query: filter),
                    SizedBox(
                      height: 38,
                      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                        for (final (v, l) in [('all', 'All'), ('unread', unreadChats > 0 ? 'Unread · $unreadChats' : 'Unread'), ('groups', 'Groups'), ('direct', 'People')])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(l),
                              selected: kind == v,
                              showCheckmark: false,
                              selectedColor: C.tint(C.chat, 0.16),
                              backgroundColor: C.surface,
                              side: BorderSide(color: kind == v ? C.tint(C.chat, 0.5) : C.border),
                              labelStyle: T.cap.copyWith(fontWeight: FontWeight.w800, color: kind == v ? C.chat : C.text2),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              onSelected: (_) => setState(() => kind = v),
                            ),
                          ),
                      ]),
                    ),
                    const Gap(6),
                    if (mine.isNotEmpty && filter.isEmpty && kind == 'all')
                      InkWell(
                        onTap: () => setState(() => myArchive = true),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: Row(children: [
                            SizedBox(width: 57, child: Icon(Icons.archive_outlined, color: C.chat, size: 26)),
                            const SizedBox(width: 12),
                            Expanded(child: Text('Archived', style: T.t2.copyWith(fontSize: 16))),
                            Text(mineUnread > 0 ? '$mineUnread' : '${mine.length}',
                                style: T.cap.copyWith(fontWeight: FontWeight.w800, color: mineUnread > 0 ? C.chat : C.text3)),
                          ]),
                        ),
                      ),
                    if (filter.isEmpty && kind == 'all')
                      FriendsOnJhamgat(chattingWith: {
                        for (final g in groups)
                          if (g['kind'] == 'DIRECT' && g['peer']?['id'] != null) (g['peer']['id'] as num).toInt(),
                      }),
                    for (var i = 0; i < active.length; i++) ...[
                      Appear(index: i, child: _row(active[i])),
                      // One small sponsored row in the list (after the 4th chat, or under a shorter list). Never inside a chat.
                      if (filter.isEmpty && kind == 'all' && i == (active.length < 4 ? active.length - 1 : 3))
                        const NativeAdCard(place: 'chats', small: true, margin: EdgeInsets.fromLTRB(12, 6, 12, 6)),
                    ],
                    if (active.isEmpty && (filter.isNotEmpty || kind != 'all') && !NumberSearchResult.isNumber(filter))
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Center(child: Text(kind == 'unread' ? 'You\'re all caught up' : 'No chats match', style: T.cap)),
                      ),
                    if (active.isEmpty && filter.isEmpty && kind == 'all')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: EmptyState(
                          icon: Icons.groups_rounded,
                          color: C.groups,
                          title: 'No active chats',
                          body: 'Start a chat from your contacts, or open an archived group below to see its history or reopen it.',
                          actionLabel: 'Start a chat',
                          onAction: () => _go('/chats/new'),
                        ),
                      ),
                    if (restricted.isNotEmpty) ...[
                      const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: SectionLabel('Unpaid bills from old groups', color: C.owe)),
                      const Gap(6),
                      for (final g in restricted) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: _tile(g)),
                    ],
                    if (archived.isNotEmpty) ...[
                      const Gap(8),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: C.text2),
                        onPressed: () => setState(() => showArchived = !showArchived),
                        icon: Icon(showArchived || active.isEmpty ? Icons.expand_less : Icons.expand_more),
                        label: Text('Archived groups (${archived.length})'),
                      )),
                      // With nothing active, show archived groups straight away so they don't look lost.
                      if (showArchived || active.isEmpty)
                        for (final g in archived) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: _tile(g)),
                    ],
                  ],
                ),
              );
            },
          ),
          _callsTab(),
        ],
      ),
    );
  }

  /// The chats I archived for myself, with a way back to all chats.
  Widget _myArchive(List<dynamic> mine, Future<void> Function() reload) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => myArchive = false);
      },
      child: RefreshIndicator(
        onRefresh: reload,
        child: ListView(padding: const EdgeInsets.fromLTRB(0, 4, 0, 96), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 16, 4),
            child: Row(children: [
              IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => setState(() => myArchive = false)),
              Text('Archived', style: T.t2.copyWith(fontSize: 19)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text('These chats stay here when new messages arrive, and don\'t count on the Chats tab. Long-press a chat to unarchive it.',
                style: T.cap),
          ),
          for (var i = 0; i < mine.length; i++) Appear(index: i, child: _row(mine[i])),
          if (mine.isEmpty) Padding(padding: const EdgeInsets.all(32), child: Center(child: Text('No archived chats', style: T.cap))),
        ]),
      ),
    );
  }

  /// A WhatsApp-style row: photo, name, time, last message ("You: …" with a tick for mine) and unread count;
  /// money owed shows as a small tag. Unread chats get a coloured ring and bold text.
  Widget _row(dynamic g) {
    final direct = g['kind'] == 'DIRECT';
    final locked = direct && ChatLock.isLocked(g['id']);
    // A locked chat never shows its messages here.
    final last = locked && g['lastMessage'] != null ? {...(g['lastMessage'] as Map), 'text': '🔒 Locked chat', 'mine': false} : g['lastMessage'];
    final unread = (g['unreadCount'] as num?)?.toInt() ?? 0;
    final owed = (g['owed'] as num?) ?? 0;
    final owe = (g['owe'] as num?) ?? 0;
    final mineLast = last?['mine'] == true;
    final avatar = direct ? Avatar.of(g['peer'], size: 52) : Avatar(_initials(g['name']), size: 52, label: g['name']);
    return InkWell(
      onTap: () => _go('/groups/${g['id']}'),
      onLongPress: () async {
        if (await chatActions(context, g as Map)) key.currentState?.reload(silent: true);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: unread > 0 ? const LinearGradient(colors: [C.chat, Color(0xFF7A5AF8)]) : null,
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(shape: BoxShape.circle, color: C.bg),
                child: avatar,
              ),
            ),
            if (!direct)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(color: C.groups, shape: BoxShape.circle, border: Border.all(color: C.bg, width: 2)),
                  child: const Icon(Icons.group_rounded, size: 10, color: Colors.white),
                ),
              ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.only(bottom: 2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  // The name takes all the room it needs; the time keeps a fixed column on the right.
                  Expanded(
                    child: Row(children: [
                      Flexible(
                        child: Text(g['name'], overflow: TextOverflow.ellipsis, maxLines: 1,
                            style: T.body.copyWith(fontWeight: unread > 0 ? FontWeight.w900 : FontWeight.w800, fontSize: 16, letterSpacing: -0.1)),
                      ),
                      if (direct && (g['peer']?['official'] == true || g['peer']?['verified'] == true))
                        const Padding(padding: EdgeInsets.only(left: 4), child: VerifiedTick(size: 17)),
                    ]),
                  ),
                  if (last != null) ...[
                    const SizedBox(width: 8),
                    Text(fmtChatTime(last['at']),
                        textAlign: TextAlign.right,
                        style: T.cap.copyWith(
                            fontSize: 12,
                            color: unread > 0 ? C.chat : C.text2,
                            fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ],
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  if (g['muted'] == true) Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.volume_off_rounded, size: 14, color: C.text2)),
                  if (mineLast)
                    Padding(
                      padding: const EdgeInsets.only(right: 3),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: c),
                        child: KeyedSubtree(key: ValueKey(last?['tick']), child: _tick(last?['tick'] as String?)),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      last != null ? '${last['text']}' : direct ? 'Say hi 👋' : '${g['memberCount']} members',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: unread > 0 ? T.cap.copyWith(color: C.text, fontWeight: FontWeight.w700, fontSize: 13.5) : T.cap.copyWith(fontSize: 13.5),
                    ),
                  ),
                  if (owe > 0) Padding(padding: const EdgeInsets.only(left: 6), child: _money(npr(owe), C.owe, Icons.north_east_rounded)),
                  if (owed > 0) Padding(padding: const EdgeInsets.only(left: 6), child: _money(npr(owed), C.owed, Icons.south_west_rounded)),
                  if (unread > 0)
                    Container(
                      margin: const EdgeInsets.only(left: 8),
                      constraints: const BoxConstraints(minWidth: 22),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: C.chat, borderRadius: BorderRadius.circular(20)),
                      child: Text(unread > 99 ? '99+' : '$unread', textAlign: TextAlign.center,
                          style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _money(String text, Color c, IconData i) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: C.tint(c, 0.13), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 11, color: Color.lerp(c, C.dark ? Colors.white : Colors.black, 0.3)),
          const SizedBox(width: 2),
          Text(text, style: T.cap.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: Color.lerp(c, C.dark ? Colors.white : Colors.black, 0.3))),
        ]),
      );

  /// The same ticks as inside the chat: one grey = sent, two grey = delivered, two blue = seen.
  /// Older servers don't send a state, so it shows a single grey tick, as before.
  static Widget _tick(String? state) => Icon(
        state == 'SEEN' || state == 'DELIVERED' ? Icons.done_all_rounded : Icons.done_rounded,
        size: 16,
        color: state == 'SEEN' ? seenBlue : C.text2,
        semanticLabel: state == 'SEEN' ? 'Seen' : state == 'DELIVERED' ? 'Delivered' : 'Sent',
      );

  Widget _tile(dynamic g) {
    final owed = (g['owed'] as num?) ?? 0;
    final owe = (g['owe'] as num?) ?? 0;
    final restricted = g['restricted'] == true;
    final archived = g['archived'] == true;
    final last = g['lastMessage'];
    final unread = (g['unreadCount'] as num?)?.toInt() ?? 0;
    final tile = AppCard(
      onTap: () => _go(restricted ? '/groups/${g['id']}/restricted' : '/groups/${g['id']}'),
      accent: restricted ? C.owe : null,
      children: [
        Row(
          children: [
            Avatar(_initials(g['name']), size: 50, label: g['name']),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(g['name'], style: T.t2, overflow: TextOverflow.ellipsis),
                      ),
                      if (last != null)
                        Text(
                          fmtChatTime(last['at']),
                          style: T.cap.copyWith(fontSize: 12, color: unread > 0 ? C.groups : null, fontWeight: unread > 0 ? FontWeight.w800 : null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          restricted
                              ? 'You left this group · open bills only'
                              : last != null
                              ? last['text']
                              : '${g['memberCount']} members',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          // Unread chats stand out: darker, bolder preview and a count.
                          style: unread > 0 ? T.cap.copyWith(color: C.text, fontWeight: FontWeight.w700) : T.cap,
                        ),
                      ),
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: C.groups, borderRadius: BorderRadius.circular(20), boxShadow: S.glow(C.groups)),
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (owed > 0 || owe > 0 || archived)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (owed > 0) Tag('You get ${npr(owed)}', color: C.owed, icon: Icons.south_west_rounded),
              if (owe > 0) Tag('You pay ${npr(owe)}', color: C.owe, icon: Icons.north_east_rounded),
              if (archived) const Tag('Archived', icon: Icons.inventory_2_outlined),
            ],
          ),
      ],
    );
    return archived ? Opacity(opacity: 0.75, child: tile) : tile;
  }

  String _initials(String n) {
    final p = n.split(' ').where((x) => x.isNotEmpty).toList();
    return p.length > 1 ? (p[0][0] + p[1][0]).toUpperCase() : n.substring(0, n.length >= 2 ? 2 : 1).toUpperCase();
  }
}

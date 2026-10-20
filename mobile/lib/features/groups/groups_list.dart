import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../calls/calls_log.dart';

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
  bool showArchived = false;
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
    _callsTimer = Timer.periodic(const Duration(seconds: 20), (_) => _loadCalls());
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

  Future<void> _go(String path) async {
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_onCalls ? 'Calls' : 'Chats', style: T.screen),
        actions: [
          if (!_onCalls) ...[
            IconButton(
              tooltip: 'New group',
              icon: const Icon(Icons.group_add_rounded, color: C.groups),
              onPressed: () => _go('/chats/new-group'),
            ),
            IconButton(
              tooltip: 'Join with a code',
              icon: const Icon(Icons.link_rounded, color: C.groups),
              onPressed: () => _go('/join'),
            ),
          ] else if (calls?.isNotEmpty == true)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert),
              onSelected: (_) => _clearCalls(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Clear call log'))],
            ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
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
          : FloatingActionButton(
              key: const ValueKey('new-chat'),
              tooltip: 'New chat',
              onPressed: () => _go('/chats/new'),
              backgroundColor: C.chat,
              foregroundColor: Colors.white,
              child: const Icon(Icons.chat_rounded),
            ),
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
                  padding: const EdgeInsets.all(16),
                  children: [
                    EmptyState(
                      icon: Icons.chat_rounded,
                      color: C.chat,
                      title: 'No chats yet',
                      body: 'See which of your contacts are on Jhamgat and start chatting, or make a group to plan and split bills.',
                      actionLabel: 'Start a chat',
                      onAction: () => _go('/chats/new'),
                    ),
                  ],
                );
              }
              final q = filter.toLowerCase();
              final visible = groups.where((g) => (g['name'] as String).toLowerCase().contains(q)).toList();
              final active = visible.where((g) => g['archived'] != true && g['restricted'] != true).toList();
              final restricted = visible.where((g) => g['restricted'] == true).toList();
              final archived = visible.where((g) => g['archived'] == true && g['restricted'] != true).toList();
              return RefreshIndicator(
                onRefresh: reload,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  children: [
                    if (groups.length > 3)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          decoration: const InputDecoration(hintText: 'Search chats', prefixIcon: Icon(Icons.search)),
                          onChanged: (v) => setState(() => filter = v),
                        ),
                      ),
                    if (active.isNotEmpty)
                      AppCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        gap: 0,
                        children: [
                          for (var i = 0; i < active.length; i++) ...[
                            if (i > 0) const Padding(padding: EdgeInsets.only(left: 64), child: Hr()),
                            Appear(index: i, child: _row(active[i])),
                          ],
                        ],
                      ),
                    if (active.isEmpty && filter.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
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
                      const SectionLabel('Unpaid bills from old groups', color: C.owe),
                      const Gap(6),
                      for (final g in restricted) Padding(padding: const EdgeInsets.only(bottom: 8), child: _tile(g)),
                    ],
                    if (archived.isNotEmpty) ...[
                      const Gap(8),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: C.text2),
                        onPressed: () => setState(() => showArchived = !showArchived),
                        icon: Icon(showArchived || active.isEmpty ? Icons.expand_less : Icons.expand_more),
                        label: Text('Archived groups (${archived.length})'),
                      ),
                      // With nothing active, show archived groups straight away so they don't look lost.
                      if (showArchived || active.isEmpty)
                        for (final g in archived) Padding(padding: const EdgeInsets.only(bottom: 8), child: _tile(g)),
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

  /// A WhatsApp-style row: photo, name, time, last message and unread count; money owed shows as a small tag.
  Widget _row(dynamic g) {
    final direct = g['kind'] == 'DIRECT';
    final last = g['lastMessage'];
    final unread = (g['unreadCount'] as num?)?.toInt() ?? 0;
    final owed = (g['owed'] as num?) ?? 0;
    final owe = (g['owe'] as num?) ?? 0;
    return InkWell(
      onTap: () => _go('/groups/${g['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            direct
                ? Avatar.of(g['peer'], size: 50)
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Avatar(_initials(g['name']), size: 50, label: g['name']),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: C.groups,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.group_rounded, size: 11, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          g['name'],
                          style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (last != null)
                        Text(
                          fmtAgo(last['at']),
                          style: T.cap.copyWith(fontSize: 12, color: unread > 0 ? C.chat : null, fontWeight: unread > 0 ? FontWeight.w800 : null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (g['muted'] == true)
                        const Padding(
                          padding: EdgeInsets.only(right: 4),
                          child: Icon(Icons.volume_off_rounded, size: 14, color: C.text2),
                        ),
                      Expanded(
                        child: Text(
                          last != null
                              ? last['text']
                              : direct
                              ? 'Say hi 👋'
                              : '${g['memberCount']} members',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: unread > 0 ? T.cap.copyWith(color: C.text, fontWeight: FontWeight.w700) : T.cap,
                        ),
                      ),
                      if (owe > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Tag(npr(owe), color: C.owe, icon: Icons.north_east_rounded),
                        ),
                      if (owed > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Tag(npr(owed), color: C.owed, icon: Icons.south_west_rounded),
                        ),
                      if (unread > 0)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: C.chat, borderRadius: BorderRadius.circular(20)),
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
      ),
    );
  }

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
                          fmtAgo(last['at']),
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

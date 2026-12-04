import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../stories/story_tray.dart';
import 'post_card.dart';
import '../explore/explore_entry.dart';

/// Home · News feed: posts your contacts shared with you, your own, and news from the verified Jhamgat
/// account (everyone follows it). One feed, newest first.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  final List<Map> posts = [];
  Object? error;
  bool loading = true;
  bool loadingMore = false;
  int? nextBefore;
  final scroll = ScrollController();
  int _seenTick = 0;
  dynamic _session;
  final _tray = GlobalKey<StoryTrayState>();

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.pixels > scroll.position.maxScrollExtent - 400) _more();
    });
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // New comments or supports on my posts arrive as activity: refresh quietly.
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
      _load(silent: true);
      _tray.currentState?.load();
    }
  }

  @override
  void dispose() {
    _session?.removeListener(_onSession);
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => loading = true);
    try {
      final r = await apiOf(context).get('/api/feed');
      if (!mounted) return;
      setState(() {
        posts
          ..clear()
          ..addAll((r['posts'] as List).cast<Map>());
        nextBefore = (r['nextBefore'] as num?)?.toInt();
        error = null;
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        error = e;
        loading = false;
      });
    }
  }

  Future<void> _more() async {
    if (loadingMore || nextBefore == null) return;
    loadingMore = true;
    try {
      final r = await apiOf(context).get('/api/feed', {'before': nextBefore});
      if (!mounted) return;
      setState(() {
        posts.addAll((r['posts'] as List).cast<Map>());
        nextBefore = (r['nextBefore'] as num?)?.toInt();
      });
    } catch (_) {
    } finally {
      loadingMore = false;
    }
  }

  Future<void> _newPost() async {
    final created = await context.push('/posts/new');
    if (created != null && mounted) {
      _load(silent: true);
      scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  /// Greeting, a shortcut to whatever needs you on the Dashboard, and search.
  PreferredSizeWidget _header() {
    final s = context.watch<Session>();
    final me = s.me ?? {};
    final h = DateTime.now().hour;
    return AppBar(
      toolbarHeight: 68,
      titleSpacing: 16,
      title: Row(children: [
        GestureDetector(
          onTap: () => context.go('/profile'),
          child: Avatar((me['initials'] ?? '?').toString(), size: 42, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt()),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(h < 12 ? 'Good morning' : h < 17 ? 'Good afternoon' : 'Good evening', style: T.cap.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
            Text(s.firstName, style: T.screen.copyWith(fontSize: 22), overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
      actions: [
        if (s.waitingCount > 0)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ActionChip(
              avatar: const Icon(Icons.bolt_rounded, size: 18, color: Colors.white),
              label: Text('${s.waitingCount} need you'),
              labelStyle: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
              backgroundColor: C.activity,
              onPressed: () => context.go('/dashboard'),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ExploreButton(onTap: () => context.push('/explore')),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: IconButton.filledTonal(
            tooltip: 'Search',
            style: IconButton.styleFrom(backgroundColor: Colors.white),
            icon: const Icon(Icons.search_rounded, color: C.text),
            onPressed: () => context.push('/search'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _header(),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Create post',
        onPressed: _newPost,
        backgroundColor: C.community,
        foregroundColor: Colors.white,
        child: const Icon(Icons.edit_rounded),
      ),
      body: Column(children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              _tray.currentState?.load();
              await _load(silent: true);
            },
            child: loading
                ? const Skeleton()
                : error != null && posts.isEmpty
                    ? ListView(children: [ErrorPanel(error: error!, onRetry: _load)])
                    : ListView.separated(
                        controller: scroll,
                        // Pull to refresh works even when the feed is short.
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: posts.length + 2,
                        separatorBuilder: (_, _) => const Gap(14),
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Column(mainAxisSize: MainAxisSize.min, children: [
                              StoryTraySlot(trayKey: _tray),
                              const ExploreBanner(),
                              _Composer(onTap: _newPost),
                            ]);
                          }
                          i -= 1;
                          if (posts.isEmpty) {
                            return const EmptyState(
                              icon: Icons.dynamic_feed_rounded,
                              color: C.community,
                              title: 'Your news feed',
                              body: 'Posts from your contacts and news from Jhamgat show up here. Share something with your contacts to get it going.',
                            );
                          }
                          if (i == posts.length) {
                            return nextBefore == null
                                ? Padding(padding: const EdgeInsets.all(12), child: Center(child: Text('You\'re all caught up', style: T.cap)))
                                : const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
                          }
                          return _Appear(
                            key: ValueKey(posts[i]['id']),
                            child: PostCard(
                              post: posts[i],
                              onChanged: (p) => posts[i] = p,
                              onDeleted: () => _load(silent: true),
                            ),
                          );
                        },
                      ),
          ),
        ),
      ]),
    );
  }
}

/// "What's on your mind?": the way into a new post, at the top of the feed.
class _Composer extends StatelessWidget {
  const _Composer({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(children: [
            Avatar((me['initials'] ?? '?').toString(), size: 42, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt()),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(22), border: Border.all(color: C.border)),
                child: Text('Share something with your contacts…', style: T.body.copyWith(color: C.text2, fontSize: 14.5), overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: 8),
            const IconBadge(Icons.photo_library_rounded, color: C.owed, size: 38),
          ]),
        ),
      ),
    );
  }
}

/// Posts slide up gently the first time they appear.
class _Appear extends StatefulWidget {
  const _Appear({super.key, required this.child});
  final Widget child;

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300))..forward();
  late final a = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: a,
        child: SlideTransition(position: Tween(begin: const Offset(0, 0.05), end: Offset.zero).animate(a), child: widget.child),
      );
}

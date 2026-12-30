import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/saved_posts.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/ads.dart';
import '../stories/story_tray.dart';
import 'post_card.dart';
import '../../core/top_bar.dart';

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

  Future<void> _newPost([String? kind]) async {
    final created = await context.push(kind == null ? '/posts/new' : '/posts/new?kind=$kind');
    if (created != null && mounted) {
      _load(silent: true);
      scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  /// Your photo (Profile), the tab's name, search and the bell: the same bar as every main tab.
  PreferredSizeWidget _header() {
    return AppBar(
      leadingWidth: 56,
      leading: const MeButton(),
      titleSpacing: 12,
      title: Text('Community', style: T.screen),
      actions: [
        IconButton(
          tooltip: 'Search',
          icon: Icon(Icons.search_rounded, color: C.text),
          onPressed: () => context.push('/search'),
        ),
        const BellButton(),
      ],
      bottom: TabBar(
        labelStyle: T.body.copyWith(fontWeight: FontWeight.w800),
        unselectedLabelStyle: T.body.copyWith(fontWeight: FontWeight.w600),
        labelColor: C.text,
        unselectedLabelColor: C.text2,
        indicatorColor: C.community,
        indicatorWeight: 3,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: C.border,
        tabs: const [Tab(text: 'Friends'), Tab(text: 'Circles'), Tab(text: 'Saved')],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: _header(),
        body: TabBarView(children: [
          _friends(),
          const _Circles(),
          const _Saved(),
        ]),
      ),
    );
  }

  Widget _friends() => RefreshIndicator(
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
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 32),
                    itemCount: posts.length + 2,
                    separatorBuilder: (_, _) => const Gap(12),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Column(mainAxisSize: MainAxisSize.min, children: [
                          StoryTraySlot(trayKey: _tray),
                          _Composer(onTap: _newPost),
                        ]);
                      }
                      i -= 1;
                      if (posts.isEmpty) {
                        return const EmptyState(
                          icon: Icons.dynamic_feed_rounded,
                          color: C.community,
                          title: 'Nothing from friends yet',
                          body: 'Place tips, questions and photos from your contacts show up here. Share one to get it going.',
                        );
                      }
                      if (i == posts.length) {
                        return nextBefore == null
                            ? Padding(padding: const EdgeInsets.all(12), child: Center(child: Text('You\'re all caught up', style: T.cap)))
                            : const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
                      }
                      final card = _Appear(
                        key: ValueKey(posts[i]['id']),
                        child: PostCard(
                          post: posts[i],
                          onChanged: (p) => posts[i] = p,
                          onDeleted: () => _load(silent: true),
                        ),
                      );
                      // One sponsored post after the 3rd real one, then after every 8th (3, 11, 19…).
                      // A short feed still gets one, under its last post.
                      final n = i + 1;
                      final adHere = (n >= 3 && (n - 3) % 8 == 0) || (n == posts.length && n < 3);
                      if (!adHere) return card;
                      return Column(mainAxisSize: MainAxisSize.min, children: [
                        card,
                        NativeAdCard(key: ValueKey('ad$i'), place: 'community', margin: const EdgeInsets.only(top: 12)),
                      ]);
                    },
                  ),
      );
}

/// "Share with friends…" and the kinds of post, at the top of the feed.
class _Composer extends StatelessWidget {
  const _Composer({required this.onTap});
  final void Function([String? kind]) onTap;

  static Color get _pink => C.lt(0xFFFDE6F2);
  static Color get _ink => C.dark ? const Color(0xFFFF8CC8) : const Color(0xFFB0106E);

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), boxShadow: S.card),
      child: Column(children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(),
          child: Row(children: [
            Avatar((me['initials'] ?? '?').toString(), size: 36, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt()),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(20)),
                child: Text('Share with friends…', style: T.body.copyWith(color: const Color(0xFF8A93A6), fontSize: 14), overflow: TextOverflow.ellipsis),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          for (final (i, (icon, label, kind)) in [
            (Icons.location_on_rounded, 'Place tip', 'tip'),
            (Icons.help_rounded, 'Ask', 'ask'),
            (Icons.photo_library_rounded, 'Photo', 'photo'),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Pressable(
                child: Material(
                  color: _pink,
                  borderRadius: BorderRadius.circular(99),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: () => onTap(kind),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(icon, size: 15, color: _ink),
                        const SizedBox(width: 5),
                        Text(label, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: _ink)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Saved posts, kept on this phone.
class _Saved extends StatefulWidget {
  const _Saved();

  @override
  State<_Saved> createState() => _SavedState();
}

class _SavedState extends State<_Saved> {
  @override
  void initState() {
    super.initState();
    SavedPosts.load(sessionOf(context).myId);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<Map>>(
        valueListenable: SavedPosts.items,
        builder: (context, list, _) => list.isEmpty
            ? ListView(padding: const EdgeInsets.all(14), children: const [
                EmptyState(
                  icon: Icons.bookmark_rounded,
                  color: C.community,
                  title: 'Nothing saved yet',
                  body: 'Keep place tips and answers for later: tap ••• on a post, then Save post. Only you see what you save.',
                ),
              ])
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Gap(12),
                itemBuilder: (context, i) => PostCard(
                  key: ValueKey(list[i]['id']),
                  post: list[i],
                  onDeleted: () => SavedPosts.remove(sessionOf(context).myId, list[i]['id']),
                ),
              ),
      );
}

/// Circles: interest clubs, coming next. Says plainly how they will work.
class _Circles extends StatelessWidget {
  const _Circles();

  @override
  Widget build(BuildContext context) {
    Widget point(IconData i, String t, String b) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBadge(i, color: C.community, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14.5)),
                Text(b, style: T.cap.copyWith(fontSize: 12.5)),
              ]),
            ),
          ]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 32), children: staggered([
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFFE6399B), Color(0xFFFF7A59)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
          boxShadow: S.glow(C.community),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.diversity_3_rounded, color: Colors.white, size: 34),
          const Gap(8),
          Text('Circles are coming', style: T.screen.copyWith(color: Colors.white, fontSize: 24)),
          const Gap(4),
          Text('Small clubs for what you love: weekend hikes, futsal, coffee, photography. Meetups use the same plans and bills as your groups.',
              style: T.body.copyWith(color: Colors.white.withValues(alpha: 0.92), fontSize: 14)),
        ]),
      ),
      const Gap(12),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), boxShadow: S.card),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          point(Icons.verified_user_rounded, 'Every circle has a named host', 'The host sets the rules, approves members and keeps it friendly.'),
          point(Icons.lock_rounded, 'Private or public', 'Private circles are invite-only. Public ones are checked by our team before anyone can find them.'),
          point(Icons.flag_rounded, 'Report and leave any time', 'Anything paid is labelled Sponsored. Your money and bills are never shown in a circle.'),
        ]),
      ),
      const Gap(16),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text('The first circles', style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.text2)),
      ),
      for (final (i, t, b, c) in [
        (Icons.hiking_rounded, 'Valley Hikers', 'Saturday walks around Kathmandu', const Color(0xFF0A8F78)),
        (Icons.sports_soccer_rounded, 'Futsal Fridays', 'Find a team, split the court', const Color(0xFF2F6BFF)),
        (Icons.local_cafe_rounded, 'Patan Coffee Club', 'A new café every month', const Color(0xFF8B5E3C)),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), boxShadow: S.card),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: C.tint(c, 0.12), borderRadius: BorderRadius.circular(15)),
                child: Icon(i, color: c),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                  Text(b, style: T.cap.copyWith(fontSize: 12.5)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(99)),
                child: Text('Soon', style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: C.text2)),
              ),
            ]),
          ),
        ),
    ]));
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

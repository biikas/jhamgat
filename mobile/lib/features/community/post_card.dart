import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../groups/chat_media.dart' show linkSpans;
import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/photo_viewer.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/saved_posts.dart';
import 'post_video.dart';

/// What kind of post it is, as written in the card's meta line (null for a plain post).
String? postKind(Map p) => switch (p['topic']) {
      'PLAN_IDEA' => 'Place tip',
      'QUESTION' => 'Question',
      'TRIP' => 'Trip',
      'FOOD' => 'Food',
      'MONEY_TIP' => 'Money tip',
      _ => null,
    };

/// Who can see a post, as an icon and a short label.
(IconData, String) audienceOf(Map p) => switch (p['visibility']) {
      'PUBLIC' => (Icons.public_rounded, 'Everyone'),
      'CONTACTS' => (Icons.contacts_rounded, p['mine'] == true ? 'Your contacts' : 'Contacts'),
      'SELECTED' => (Icons.people_alt_rounded, p['mine'] == true ? 'Chosen people' : 'Shared with you'),
      _ => (Icons.group_rounded, '${p['groupName'] ?? 'Group'}'),
    };

/// Counts which posts were on screen and tells the server in small batches (each person counts once per post).
class PostViews {
  static final _pending = <int>{};
  static final _sent = <int>{};
  static Timer? _timer;

  static void seen(Api api, Map post) {
    final id = (post['id'] as num).toInt();
    if (post['mine'] == true || _sent.contains(id) || !_pending.add(id)) return;
    _timer ??= Timer(const Duration(milliseconds: 1500), () {
      _timer = null;
      final ids = _pending.toList();
      _pending.clear();
      _sent.addAll(ids);
      api.post('/api/posts/views', {'ids': ids}).catchError((_) {
        _sent.removeAll(ids); // try again next time they scroll past
        return null;
      });
    });
  }
}

/// One post in the news feed or at the top of its page. [onChanged] gets the post after support changes.
class PostCard extends StatefulWidget {
  const PostCard({super.key, required this.post, this.onChanged, this.onDeleted, this.full = false});
  final Map post;
  final ValueChanged<Map>? onChanged;
  final VoidCallback? onDeleted;
  final bool full;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  late Map p = Map.of(widget.post);
  bool busy = false;
  bool expanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) PostViews.seen(api, p);
    });
  }

  @override
  void didUpdateWidget(covariant PostCard old) {
    super.didUpdateWidget(old);
    if (!identical(old.post, widget.post)) p = Map.of(widget.post);
  }

  Api get api => apiOf(context);
  bool get mine => p['mine'] == true;
  bool get official => p['author']?['official'] == true;

  Future<void> _toggleSupport() async {
    if (busy) return;
    final on = p['supported'] != true;
    // Optimistic: feels instant; corrected by the server's count.
    setState(() {
      busy = true;
      p['supported'] = on;
      p['supportCount'] = (p['supportCount'] as num).toInt() + (on ? 1 : -1);
    });
    try {
      final r = on ? await api.post('/api/posts/${p['id']}/support') : await api.delete('/api/posts/${p['id']}/support');
      setState(() => p['supportCount'] = r['supportCount']);
      widget.onChanged?.call(p);
    } catch (e) {
      setState(() {
        p['supported'] = !on;
        p['supportCount'] = (p['supportCount'] as num).toInt() + (on ? -1 : 1);
      });
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _menu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine)
            ListTile(
              leading: const IconBadge(Icons.insights_rounded, color: C.community, size: 36),
              title: const Text('Views and supports'),
              onTap: () => Navigator.pop(c, 'insights'),
            ),
          ListTile(
            leading: IconBadge(SavedPosts.isSaved(p) ? Icons.bookmark_remove_rounded : Icons.bookmark_add_rounded, color: C.community, size: 36),
            title: Text(SavedPosts.isSaved(p) ? 'Remove from Saved' : 'Save post'),
            subtitle: const Text('Kept on this phone only'),
            onTap: () => Navigator.pop(c, 'save'),
          ),
          ListTile(
            leading: const IconBadge(Icons.event_available_rounded, color: C.plans, size: 36),
            title: const Text('Plan this with a group'),
            subtitle: const Text('Start a plan from this post'),
            onTap: () => Navigator.pop(c, 'plan'),
          ),
          if (mine)
            ListTile(
              leading: const IconBadge(Icons.delete_outline_rounded, color: C.err, size: 36),
              title: const Text('Delete post', style: TextStyle(color: C.errInk)),
              onTap: () => Navigator.pop(c, 'delete'),
            )
          else ...[
            ListTile(
              leading: const IconBadge(Icons.flag_outlined, color: C.activity, size: 36),
              title: const Text('Report post'),
              onTap: () => Navigator.pop(c, 'report'),
            ),
            if (!official)
              ListTile(
                leading: const IconBadge(Icons.block_rounded, color: C.text2, size: 36),
                title: Text('Hide posts from ${firstName(p['author'])}'),
                subtitle: const Text('Blocks them. You won\'t see their posts or messages.'),
                onTap: () => Navigator.pop(c, 'block'),
              ),
          ],
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      switch (choice) {
        case 'save':
          final on = await SavedPosts.toggle(sessionOf(context).myId, p);
          if (mounted) toast(context, on ? 'Saved. Find it in Community → Saved.' : 'Removed from Saved');
        case 'insights':
          await showPostInsights(context, p);
        case 'plan':
          await planFromPost(context, p);
        case 'delete':
          if (await confirmDialog(context, title: 'Delete this post?', body: 'It disappears for everyone, with its comments.', confirm: 'Delete', destructive: true)) {
            await api.delete('/api/posts/${p['id']}');
            if (mounted) toast(context, 'Post deleted');
            widget.onDeleted?.call();
          }
        case 'report':
          final reason = await askText(context, title: 'Report this post', body: 'Our team reviews it. ${firstName(p['author'])} isn\'t told who reported.', hint: 'What\'s wrong?', action: 'Report');
          if (reason != null) {
            await api.post('/api/reports', {'targetType': 'POST', 'targetId': p['id'], 'reason': reason});
            if (mounted) toast(context, 'Thanks. Our team will review it.');
          }
        case 'block':
          await api.post('/api/blocks/${p['author']['id']}');
          if (mounted) toast(context, 'You won\'t see posts from ${firstName(p['author'])}.');
          widget.onDeleted?.call();
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.full ? null : () => context.push('/posts/${p['id']}').then((r) => r is Map ? widget.onChanged?.call(r) : null);
    final supported = p['supported'] == true;
    final (audIcon, audLabel) = audienceOf(p);
    final body = p['body'] as String?;
    final long = body != null && (body.length > 280 || '\n'.allMatches(body).length > 5);
    final clamp = !widget.full && !expanded && long;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: S.card,
        border: official ? Border.all(color: C.tint(C.accent, 0.35), width: 1.2) : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: open,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (official)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                decoration: BoxDecoration(gradient: LinearGradient(colors: [C.tint(C.accent, 0.16), C.tint(C.accentBright, 0.06)])),
                child: Row(children: [
                  const Icon(Icons.campaign_rounded, size: 16, color: C.accentInk),
                  const SizedBox(width: 6),
                  Text('From the Jhamgat team', style: T.cap.copyWith(color: C.accentInk, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ]),
              ),
            // Header: who, who can see it, when.
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 0),
              child: Row(children: [
                Avatar.of(p['author'], size: 40),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    PersonName(p['author'], suffix: mine ? ' · You' : null, style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    const SizedBox(height: 2),
                    Row(children: [
                      if (postKind(p) != null) ...[
                        Text(postKind(p)!, style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.community)),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('·', style: T.cap)),
                      ],
                      Text(fmtAgo(p['createdAt']), style: T.cap.copyWith(fontSize: 12.5)),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('·', style: T.cap)),
                      Icon(audIcon, size: 13, color: C.text2),
                      const SizedBox(width: 4),
                      Flexible(child: Text(audLabel, style: T.cap.copyWith(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                    ]),
                  ]),
                ),
                IconButton(tooltip: 'More', icon: const Icon(Icons.more_horiz_rounded, color: C.text2), onPressed: _menu),
              ]),
            ),
            if (p['hidden'] == true)
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Note(tone: Tone.err, icon: Icons.visibility_off_outlined, text: 'Hidden by our team. Only you can see this post.'),
              ),
            if (body != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: linkSpans(body, C.community)),
                      style: T.body.copyWith(fontSize: body.length < 90 && p['imageFileId'] == null ? 18 : 15.5, height: 1.45,
                          fontWeight: body.length < 90 && p['imageFileId'] == null ? FontWeight.w600 : FontWeight.w400),
                      maxLines: clamp ? 6 : null,
                      overflow: clamp ? TextOverflow.ellipsis : null),
                  if (clamp)
                    GestureDetector(
                      onTap: () => setState(() => expanded = true),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('See more', style: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w800)),
                      ),
                    ),
                ]),
              ),
            if ((p['place'] as String?)?.trim().isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    color: C.bg,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => launchUrl(
                          Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent(p['place'] as String)}'),
                          mode: LaunchMode.externalApplication),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.location_on_rounded, size: 18, color: C.community),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text('${p['place']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.open_in_new_rounded, size: 14, color: C.text2),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            if (p['videoFileId'] != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: PostVideo(
                  api: api,
                  videoFileId: (p['videoFileId'] as num).toInt(),
                  posterFileId: (p['imageFileId'] as num?)?.toInt(),
                  maxHeight: widget.full ? 560 : 420,
                ),
              ),
              // A video's views are public (my own posts show them in Insights below).
              if (!mine && p['viewCount'] != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(children: [
                    const Icon(Icons.visibility_rounded, size: 16, color: C.chat),
                    const SizedBox(width: 5),
                    Text(fmtViews((p['viewCount'] as num).toInt()), style: T.cap.copyWith(fontWeight: FontWeight.w700, color: C.text3)),
                  ]),
                ),
            ] else if (p['imageFileId'] != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: Semantics(
                  button: true,
                  label: 'Photo. Tap to view full screen',
                  child: GestureDetector(
                    onTap: () => openPhoto(context, api.fileUrl(p['imageFileId']),
                        headers: api.authHeaders, title: '${p['author']?['name'] ?? ''}', subtitle: fmtAgo(p['createdAt'])),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      // The whole photo, never cropped: very tall or wide ones keep their shape on a soft background.
                      child: Container(
                        color: C.neutralBg,
                        constraints: BoxConstraints(maxHeight: widget.full ? 560 : 420, minHeight: 120),
                        child: Image.network(api.fileUrl(p['imageFileId']), headers: api.authHeaders, width: double.infinity, fit: BoxFit.contain,
                            loadingBuilder: (c, child, progress) => progress == null ? child : Container(height: 220, color: C.neutralBg),
                            errorBuilder: (c, e, s) => const SizedBox.shrink()),
                      ),
                    ),
                  ),
                ),
              ),
            if (mine) _Insights(post: p, onTap: () => showPostInsights(context, p)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(children: [
                _Action(
                  icon: supported ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  label: supported ? 'Supported' : 'Support',
                  count: (p['supportCount'] as num).toInt(),
                  active: supported,
                  onTap: _toggleSupport,
                  semantics: supported ? 'Remove your support' : 'Support this post',
                ),
                _Action(
                  icon: Icons.mode_comment_outlined,
                  label: p['topic'] == 'QUESTION' ? 'Answer' : 'Comment',
                  count: (p['commentCount'] as num).toInt(),
                  color: C.chat,
                  onTap: open ?? () {},
                  semantics: 'Comments',
                ),
                if (p['topic'] == 'PLAN_IDEA')
                  _Action(
                    icon: Icons.event_available_rounded,
                    label: 'Plan here',
                    count: 0,
                    color: C.community,
                    active: true,
                    onTap: () => planFromPost(context, p).catchError((e) {
                      if (mounted) showErr(context, e);
                    }),
                    semantics: 'Make a plan here with a group',
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// For my own posts: how many saw it and supported it, at a glance.
class _Insights extends StatelessWidget {
  const _Insights({required this.post, required this.onTap});
  final Map post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final views = (post['viewCount'] as num?)?.toInt() ?? 0;
    final supports = (post['supportCount'] as num?)?.toInt() ?? 0;
    Widget stat(IconData i, int n, String one, String many, Color c) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 16, color: c),
          const SizedBox(width: 5),
          Text('$n', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 14)),
          const SizedBox(width: 3),
          Text(n == 1 ? one : many, style: T.cap.copyWith(fontSize: 12.5)),
        ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Material(
        color: C.tint(C.community, 0.07),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              stat(Icons.visibility_rounded, views, 'view', 'views', C.chat),
              const SizedBox(width: 16),
              stat(Icons.favorite_rounded, supports, 'support', 'supports', C.community),
              const Spacer(),
              Text('Insights', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.community)),
              const Icon(Icons.chevron_right_rounded, size: 18, color: C.community),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.count, required this.onTap, required this.semantics,
      this.active = false, this.color = C.community});
  final Color color;
  final IconData icon;
  final String label;
  final int count;
  final VoidCallback onTap;
  final String semantics;
  final bool active;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          label: '$semantics, $count',
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: child),
                  child: Icon(icon, key: ValueKey(active), size: 21, color: active ? color : C.text2),
                ),
                const SizedBox(width: 7),
                Text(label, style: T.body.copyWith(fontSize: 14, fontWeight: FontWeight.w700, color: active ? color : C.text3)),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: active ? C.tint(color, 0.16) : C.neutralBg, borderRadius: BorderRadius.circular(10)),
                    child: Text('$count', style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w800, color: active ? color : C.text2)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
}

/// Views, supports and who supported: only for the post's author.
Future<void> showPostInsights(BuildContext context, Map p) async {
  final api = apiOf(context);
  await showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (c, scroll) => FutureBuilder(
        future: api.get('/api/posts/${p['id']}/insights'),
        builder: (c, snap) {
          if (snap.hasError) return Padding(padding: const EdgeInsets.all(24), child: Text('Couldn\'t load. Try again.', style: T.cap));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data as Map;
          final supporters = d['supporters'] as List;
          Widget tile(IconData i, Color col, num n, String label) => Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                  decoration: BoxDecoration(color: C.tint(col, 0.09), borderRadius: BorderRadius.circular(18)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(i, color: col, size: 22),
                    const SizedBox(height: 8),
                    Text('$n', style: T.big.copyWith(fontSize: 26)),
                    Text(label, style: T.cap),
                  ]),
                ),
              );
          return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            Text('Post insights', style: T.t2),
            if (d['audienceCount'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Shared with ${d['audienceCount']} ${d['audienceCount'] == 1 ? 'person' : 'people'} on Jhamgat', style: T.cap),
              ),
            const Gap(14),
            Row(children: [
              tile(Icons.visibility_rounded, C.chat, d['viewCount'] ?? 0, 'Views'),
              const SizedBox(width: 10),
              tile(Icons.favorite_rounded, C.community, d['supportCount'] ?? 0, 'Supports'),
              const SizedBox(width: 10),
              tile(Icons.mode_comment_rounded, C.plans, d['commentCount'] ?? 0, 'Comments'),
            ]),
            const Gap(18),
            SectionLabel(supporters.isEmpty ? 'Supported by' : 'Supported by · ${supporters.length}'),
            const Gap(4),
            if (supporters.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text('No supports yet.', style: T.cap))
            else
              for (final s in supporters)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Stack(clipBehavior: Clip.none, children: [
                    Avatar.of(s['user'], size: 40),
                    const Positioned(
                      right: -2,
                      bottom: -2,
                      child: CircleAvatar(radius: 9, backgroundColor: Colors.white, child: Icon(Icons.favorite_rounded, size: 12, color: C.community)),
                    ),
                  ]),
                  title: PersonName(s['user']),
                  trailing: Text(fmtAgo(s['at']), style: T.cap.copyWith(fontSize: 12)),
                ),
            const Gap(8),
            Text('Views count each person once. Only you can see these numbers.', style: T.cap.copyWith(fontSize: 12)),
          ]);
        },
      ),
    ),
  );
}

/// "Plan this": pick one of your groups and open a new plan pre-filled from the post.
Future<void> planFromPost(BuildContext context, Map p) async {
  final groups = (await apiOf(context).get('/api/groups') as List).where((g) => g['kind'] != 'DIRECT' && g['archived'] != true).toList();
  if (!context.mounted) return;
  if (groups.isEmpty) {
    toast(context, 'Create or join a group first, then plan it together.');
    return;
  }
  final g = groups.length == 1
      ? groups.first
      : await showModalBottomSheet<Map>(
          context: context,
          useRootNavigator: true,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Plan it with which group?', style: T.t2)),
              for (final g in groups)
                ListTile(leading: Avatar(g['name'].toString().substring(0, 1).toUpperCase(), label: g['name']), title: Text(g['name']), onTap: () => Navigator.pop(c, g as Map)),
            ]),
          ),
        );
  if (g == null || !context.mounted) return;
  final body = (p['body'] as String?) ?? '';
  final firstLine = body.split('\n').first;
  final place = (p['place'] as String?)?.trim();
  final title = place != null && place.isNotEmpty
      ? (place.length > 40 ? '${place.substring(0, 40)}…' : place)
      : firstLine.length > 40 ? '${firstLine.substring(0, 40)}…' : firstLine;
  context.push(Uri(path: '/groups/${g['id']}/outings/new', queryParameters: {
    'title': title,
    if (p['place'] != null) 'location': p['place'],
    'notes': 'From a post by ${firstName(p['author'])}: $body',
    'type': 'OTHER',
  }).toString());
}

/// "1 view", "245 views", "1.2K views".
String fmtViews(int n) {
  final s = n >= 1000000 ? '${(n / 1000000).toStringAsFixed(n < 10000000 ? 1 : 0)}M' : n >= 1000 ? '${(n / 1000).toStringAsFixed(n < 10000 ? 1 : 0)}K' : '$n';
  return '${s.replaceAll('.0', '')} ${n == 1 ? 'view' : 'views'}';
}

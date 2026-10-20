import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/photo_viewer.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Topics keep the community on what Jhamgat is for: planning outings and sharing costs.
const postTopics = [
  ('PLAN_IDEA', 'Plan idea', Icons.event_note_outlined),
  ('FOOD', 'Food spot', Icons.restaurant_outlined),
  ('TRIP', 'Trip', Icons.landscape_outlined),
  ('MONEY_TIP', 'Money tip', Icons.savings_outlined),
  ('QUESTION', 'Question', Icons.help_outline),
  ('OTHER', 'Other', Icons.chat_bubble_outline),
];

(String, String, IconData) topicOf(String? t) => postTopics.firstWhere((x) => x.$1 == t, orElse: () => postTopics.last);

/// Each topic has its own colour, so the feed is easy to scan.
Color topicColor(String? t) => switch (t) {
      'PLAN_IDEA' => C.plans,
      'FOOD' => C.owe,
      'TRIP' => const Color(0xFF0BA5EC),
      'MONEY_TIP' => C.owed,
      'QUESTION' => C.activity,
      _ => C.community,
    };

/// One post in the feed or at the top of its page. [onChanged] gets the post after support/delete changes.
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

  @override
  void didUpdateWidget(covariant PostCard old) {
    super.didUpdateWidget(old);
    if (!identical(old.post, widget.post)) p = Map.of(widget.post);
  }

  Api get api => apiOf(context);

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
    final mine = p['mine'] == true;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.event_available_outlined, color: C.accent),
            title: const Text('Plan this with a group'),
            subtitle: const Text('Start a plan from this idea'),
            onTap: () => Navigator.pop(c, 'plan'),
          ),
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline, color: C.errInk),
              title: const Text('Delete post', style: TextStyle(color: C.errInk)),
              onTap: () => Navigator.pop(c, 'delete'),
            )
          else ...[
            ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Report post'), onTap: () => Navigator.pop(c, 'report')),
            ListTile(
              leading: const Icon(Icons.block),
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
    final topic = topicOf(p['topic']);
    final open = widget.full ? null : () => context.push('/posts/${p['id']}').then((r) => r is Map ? widget.onChanged?.call(r) : null);
    final supported = p['supported'] == true;
    return AppCard(gap: 10, onTap: open, children: [
      Row(children: [
        Avatar.of(p['author'], size: 40),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p['mine'] == true ? '${p['author']['name']} (you)' : p['author']['name'], style: T.body.copyWith(fontWeight: FontWeight.w800)),
            Row(children: [
              Icon(p['visibility'] == 'PUBLIC' ? Icons.public : Icons.group_outlined, size: 13, color: C.text2),
              const SizedBox(width: 4),
              Flexible(
                child: Text('${p['visibility'] == 'PUBLIC' ? 'Everyone' : p['groupName'] ?? 'Group'} · ${fmtAgo(p['createdAt'])}',
                    style: T.cap.copyWith(fontSize: 12.5), overflow: TextOverflow.ellipsis),
              ),
            ]),
          ]),
        ),
        IconButton(tooltip: 'More', icon: const Icon(Icons.more_horiz, color: C.text2), onPressed: _menu),
      ]),
      if (p['hidden'] == true) const Note(tone: Tone.err, icon: Icons.visibility_off_outlined, text: 'Hidden by our team. Only you can see this post.'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        Tag(topic.$2, icon: topic.$3, color: topicColor(topic.$1)),
        if (p['place'] != null) Tag(p['place'], icon: Icons.place_rounded, color: C.err),
      ]),
      if (p['body'] != null)
        Text(p['body'], style: T.body.copyWith(height: 1.4), maxLines: widget.full ? null : 6, overflow: widget.full ? null : TextOverflow.ellipsis),
      if (p['imageFileId'] != null)
        Semantics(
          button: true,
          label: 'Photo. Tap to view full screen',
          child: GestureDetector(
            onTap: () => openPhoto(context, api.fileUrl(p['imageFileId']),
                headers: api.authHeaders, title: '${p['author']?['name'] ?? ''}', subtitle: fmtAgo(p['createdAt'])),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              // The whole photo in its own shape; very tall ones are trimmed in the feed and shown whole when tapped.
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: widget.full ? 560 : 420),
                child: Image.network(api.fileUrl(p['imageFileId']), headers: api.authHeaders, width: double.infinity, fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => const SizedBox.shrink()),
              ),
            ),
          ),
        ),
      Row(children: [
        _Action(
          icon: supported ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          label: '${p['supportCount']} ${p['supportCount'] == 1 ? 'support' : 'supports'}',
          active: supported,
          onTap: _toggleSupport,
          semantics: supported ? 'Remove your support' : 'Support this post',
        ),
        const SizedBox(width: 8),
        _Action(
          icon: Icons.mode_comment_rounded,
          color: C.chat,
          label: '${p['commentCount']} ${p['commentCount'] == 1 ? 'comment' : 'comments'}',
          onTap: open,
          semantics: 'Comments',
        ),
      ]),
    ]);
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap, required this.semantics, this.active = false, this.color = C.community});
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String semantics;
  final bool active;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: semantics,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: active ? color : C.tint(color, 0.1), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: child),
                child: Icon(icon, key: ValueKey(active), size: 18, color: active ? Colors.white : color),
              ),
              const SizedBox(width: 6),
              Text(label, style: T.cap.copyWith(color: active ? Colors.white : Color.lerp(color, Colors.black, 0.3), fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

/// "Plan this": pick one of your groups and open a new plan pre-filled from the post.
Future<void> planFromPost(BuildContext context, Map p) async {
  final groups = await apiOf(context).get('/api/groups') as List;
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
          builder: (c) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Plan it with which group?', style: T.t2)),
              for (final g in groups)
                ListTile(leading: const Icon(Icons.group_outlined), title: Text(g['name']), onTap: () => Navigator.pop(c, g as Map)),
            ]),
          ),
        );
  if (g == null || !context.mounted) return;
  final topic = topicOf(p['topic']);
  final body = (p['body'] as String?) ?? '';
  final title = p['place'] != null ? '${topic.$1 == 'FOOD' ? 'Eat at' : 'Go to'} ${p['place']}' : (body.length > 40 ? '${body.substring(0, 40)}…' : body);
  context.push(Uri(path: '/groups/${g['id']}/outings/new', queryParameters: {
    'title': title,
    if (p['place'] != null) 'location': p['place'],
    'notes': 'From a community post by ${firstName(p['author'])}: $body',
    'type': switch (topic.$1) { 'FOOD' => 'DINNER', 'TRIP' => 'TRIP', _ => 'OTHER' },
  }).toString());
}

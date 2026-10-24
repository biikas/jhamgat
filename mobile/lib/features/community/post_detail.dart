import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'post_card.dart';

/// A post with its comments. Anyone who can see the post can support it and comment.
class PostScreen extends StatefulWidget {
  const PostScreen({super.key, required this.postId});
  final int postId;

  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  final key = GlobalKey<LoaderState<Map>>();
  final text = TextEditingController();
  final focus = FocusNode();
  bool sending = false;
  Map? latest;

  Api get api => apiOf(context);

  Future<void> _send() async {
    final body = text.text.trim();
    if (body.isEmpty) return;
    setState(() => sending = true);
    try {
      latest = Map.from(await api.post('/api/posts/${widget.postId}/comments', {'body': body}));
      text.clear();
      focus.unfocus();
      await key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _commentMenu(Map c) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (c['canDelete'] == true)
            ListTile(leading: const Icon(Icons.delete_outline, color: C.errInk), title: const Text('Delete comment', style: TextStyle(color: C.errInk)), onTap: () => Navigator.pop(s, 'delete')),
          if (c['mine'] != true) ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Report comment'), onTap: () => Navigator.pop(s, 'report')),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      if (choice == 'delete') {
        await api.delete('/api/comments/${c['id']}');
        await key.currentState?.reload(silent: true);
      } else {
        final reason = await askText(context, title: 'Report this comment', body: 'Our team reviews it. The person isn\'t told who reported.', hint: 'What\'s wrong?', action: 'Report');
        if (reason != null) {
          await api.post('/api/reports', {'targetType': 'COMMENT', 'targetId': c['id'], 'reason': reason});
          if (mounted) toast(context, 'Thanks. Our team will review it.');
        }
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {},
      child: Loader<Map>(
        key: key,
        load: () async => latest = Map.from(await api.get('/api/posts/${widget.postId}')),
        builder: (context, p, reload) {
          final comments = (p['comments'] as List);
          return Scaffold(
            appBar: AppBar(
              leading: BackButton(onPressed: () => context.pop(latest)),
              title: const Text('Post'),
            ),
            body: RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                PostCard(post: p, full: true, onChanged: (x) => latest = x, onDeleted: () => context.pop()),
                const Gap(16),
                SectionLabel(comments.isEmpty ? 'Comments' : 'Comments · ${comments.length}'),
                if (comments.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('No comments yet. Be the first.', style: T.cap))
                else
                  for (final c in comments)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GestureDetector(
                        onLongPress: () => _commentMenu(c),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Avatar.of(c['author'], size: 32),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.only(topRight: const Radius.circular(16), bottomLeft: const Radius.circular(16), bottomRight: const Radius.circular(16), topLeft: const Radius.circular(4)), boxShadow: S.card),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Expanded(child: Align(alignment: Alignment.centerLeft, child: PersonName(c['author'], suffix: c['mine'] == true ? ' · You' : null, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text)))),
                                  Text(fmtAgo(c['createdAt']), style: T.cap.copyWith(fontSize: 11.5)),
                                  InkWell(onTap: () => _commentMenu(c), child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.more_vert, size: 16, color: C.text2))),
                                ]),
                                Text(c['body'], style: T.body.copyWith(fontSize: 14.5)),
                              ]),
                            ),
                          ),
                        ]),
                      ),
                    ),
              ]),
            ),
            bottomNavigationBar: p['hidden'] == true
                ? null
                : SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(12, 6, 8, 8 + MediaQuery.viewInsetsOf(context).bottom),
                      child: Row(children: [
                        Expanded(
                          child: TextField(
                            controller: text,
                            focusNode: focus,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 1000,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(hintText: 'Write a comment', counterText: '', isDense: true),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send comment',
                          icon: sending ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send, color: C.accent),
                          onPressed: sending || text.text.trim().isEmpty ? null : _send,
                        ),
                      ]),
                    ),
                  ),
          );
        },
      ),
    );
  }
}

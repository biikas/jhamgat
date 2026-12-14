import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../groups/chat_media.dart' show linkSpans;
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
  Map? replyTo; // the comment being answered, if any

  void _reply(Map c) {
    final first = ((c['author']?['name'] as String?) ?? '').trim().split(' ').first;
    setState(() => replyTo = c);
    // Answering a reply: name the person, since the thread holds more than one voice.
    if (c['parentId'] != null && first.isNotEmpty && !text.text.startsWith('@$first')) {
      text.text = '@$first ${text.text}';
      text.selection = TextSelection.collapsed(offset: text.text.length);
    }
    focus.requestFocus();
  }

  Api get api => apiOf(context);

  Future<void> _send() async {
    final body = text.text.trim();
    if (body.isEmpty) return;
    setState(() => sending = true);
    try {
      latest = Map.from(await api.post('/api/posts/${widget.postId}/comments', {'body': body, if (replyTo != null) 'parentId': replyTo!['id']}));
      text.clear();
      replyTo = null;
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (c['canDelete'] == true)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: C.errInk),
                title: const Text('Delete comment', style: TextStyle(color: C.errInk)),
                onTap: () => Navigator.pop(s, 'delete'),
              ),
            if (c['mine'] != true)
              ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Report comment'), onTap: () => Navigator.pop(s, 'report')),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      if (choice == 'delete') {
        await api.delete('/api/comments/${c['id']}');
        await key.currentState?.reload(silent: true);
      } else {
        final reason = await askText(
          context,
          title: 'Report this comment',
          body: 'Our team reviews it. The person isn\'t told who reported.',
          hint: 'What\'s wrong?',
          action: 'Report',
        );
        if (reason != null) {
          await api.post('/api/reports', {'targetType': 'COMMENT', 'targetId': c['id'], 'reason': reason});
          if (mounted) toast(context, 'Thanks. Our team will review it.');
        }
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  /// Top-level comments in order, each followed by its replies. A reply whose comment is gone shows on its own.
  List<Map> _threaded(List comments) {
    final all = comments.cast<Map>();
    final ids = {for (final c in all) c['id']};
    final replies = <dynamic, List<Map>>{};
    for (final c in all) {
      if (c['parentId'] != null && ids.contains(c['parentId'])) (replies[c['parentId']] ??= []).add(c);
    }
    final out = <Map>[];
    for (final c in all) {
      if (c['parentId'] != null && ids.contains(c['parentId'])) continue;
      out.add(c);
      for (final r in replies[c['id']] ?? const <Map>[]) {
        out.add({...r, '_threaded': true});
      }
    }
    return out;
  }

  Widget _comment(Map c, {required bool reply}) {
    final size = reply ? 26.0 : 32.0;
    return Padding(
      padding: EdgeInsets.only(bottom: 10, left: reply ? 42 : 0),
      child: GestureDetector(
        onLongPress: () => _commentMenu(c),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Avatar.of(c['author'], size: size),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(12, 8, 6, 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: const BorderRadius.only(
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(16),
                        topLeft: Radius.circular(4),
                      ),
                      boxShadow: S.card,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: PersonName(
                                  c['author'],
                                  suffix: c['mine'] == true ? ' · You' : null,
                                  style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text),
                                ),
                              ),
                            ),
                            Text(fmtAgo(c['createdAt']), style: T.cap.copyWith(fontSize: 11.5)),
                            InkWell(
                              onTap: () => _commentMenu(c),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.more_vert, size: 16, color: C.text2),
                              ),
                            ),
                          ],
                        ),
                        Text.rich(TextSpan(children: linkSpans(c['body'] as String, C.community)), style: T.body.copyWith(fontSize: reply ? 14 : 14.5)),
                      ],
                    ),
                  ),
                  if (latest?['hidden'] != true && c.containsKey('parentId')) // older servers can't take replies
                    InkWell(
                      onTap: () => _reply(c),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 5, 8, 2),
                        child: Text(
                          'Reply',
                          style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text2, fontSize: 12.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  PostCard(post: p, full: true, onChanged: (x) => latest = x, onDeleted: () => context.pop()),
                  const Gap(16),
                  SectionLabel(comments.isEmpty ? 'Comments' : 'Comments · ${comments.length}'),
                  if (comments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text('No comments yet. Be the first.', style: T.cap),
                    )
                  else
                    for (final c in _threaded(comments)) _comment(c, reply: c['parentId'] != null && c['_threaded'] == true),
                ],
              ),
            ),
            bottomNavigationBar: p['hidden'] == true
                ? null
                : SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(12, 6, 8, 8 + MediaQuery.viewInsetsOf(context).bottom),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (replyTo != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4, left: 4),
                              child: Row(
                                children: [
                                  const Icon(Icons.reply, size: 16, color: C.text2),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Replying to ${((replyTo!['author']?['name'] as String?) ?? 'comment').trim()}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: T.cap.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: () => setState(() => replyTo = null),
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(Icons.close, size: 18, color: C.text2),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: text,
                                  focusNode: focus,
                                  minLines: 1,
                                  maxLines: 4,
                                  maxLength: 1000,
                                  textCapitalization: TextCapitalization.sentences,
                                  decoration: InputDecoration(hintText: replyTo != null ? 'Write a reply' : 'Write a comment', counterText: '', isDense: true),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Send comment',
                                icon: sending
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                    : const Icon(Icons.send, color: C.accent),
                                onPressed: sending || text.text.trim().isEmpty ? null : _send,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
          );
        },
      ),
    );
  }
}

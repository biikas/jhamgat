import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api.dart';
import '../../core/emoji_panel.dart';
import '../../core/formats.dart';
import '../../core/gifs.dart';
import '../../core/nepali_emoji.dart';
import '../../core/photo_viewer.dart';
import '../../core/platform.dart' as platform;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../people/person.dart';
import 'post_card.dart';

/// Facebook's comment reactions: Like, Love, Care, Haha, Wow, Sad, Angry.
const commentReactions = [
  ('👍', 'Like', Color(0xFF2F6BFF)),
  ('❤️', 'Love', Color(0xFFE5174B)),
  ('🥰', 'Care', Color(0xFFF5A300)),
  ('😂', 'Haha', Color(0xFFF5A300)),
  ('😮', 'Wow', Color(0xFFF5A300)),
  ('😢', 'Sad', Color(0xFFF5A300)),
  ('😡', 'Angry', Color(0xFFE8590C)),
];

(String, String, Color) _reactionOf(String emoji) => commentReactions.firstWhere((r) => r.$1 == emoji, orElse: () => (emoji, 'Like', C.groups));

/// A post with its comments, like Facebook: replies under each comment, photos, GIFs, stickers and emoji in
/// comments, and reactions on comments (tap Like; press and hold for the others).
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

  /// The comment being answered (a top comment or a reply).
  Map? replyTo;

  /// A photo picked for the next comment, shown above the box until sent.
  XFile? photo;

  /// Emoji / GIF / sticker panel in place of the keyboard; null = closed.
  int? panelTab;

  /// Top comments whose replies are all shown.
  final expanded = <int>{};

  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (focus.hasFocus && panelTab != null) setState(() => panelTab = null);
    });
  }

  @override
  void dispose() {
    text.dispose();
    focus.dispose();
    super.dispose();
  }

  int? _topIdOf(Map c) => ((c['parentId'] ?? c['id']) as num?)?.toInt();

  Future<void> _send({String? gif, String? sticker}) async {
    final body = text.text.trim();
    if (gif == null && sticker == null && photo == null && body.isEmpty) return;
    setState(() => sending = true);
    try {
      int? imageId;
      if (photo != null && gif == null && sticker == null) {
        final f = await api.upload('/api/files', photo!.path, {'purpose': 'COMMENT_IMAGE'}, contentType: 'image/jpeg');
        imageId = (f['id'] as num).toInt();
      }
      final parent = replyTo;
      latest = Map.from(await api.post('/api/posts/${widget.postId}/comments', {
        // A GIF or sticker goes on its own; the typed text stays in the box for the next comment.
        if (gif == null && sticker == null && body.isNotEmpty) 'body': body,
        if (parent != null) 'parentId': parent['id'],
        if (imageId != null) 'imageFileId': imageId,
        if (gif != null) 'gif': gif,
        if (sticker != null) 'sticker': sticker,
      }));
      if (parent != null) expanded.add(_topIdOf(parent)!);
      if (gif == null && sticker == null) {
        text.clear();
        photo = null;
      }
      replyTo = null;
      panelTab = null;
      focus.unfocus();
      await key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void _reply(Map c) {
    setState(() {
      replyTo = c;
      panelTab = null;
    });
    focus.requestFocus();
  }

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (x != null && mounted) setState(() => photo = x);
  }

  void _togglePanel(int tab) {
    if (panelTab == tab) {
      setState(() => panelTab = null);
      focus.requestFocus();
    } else {
      focus.unfocus();
      SystemChannels.textInput.invokeMethod('TextInput.hide');
      setState(() => panelTab = tab);
    }
  }

  void _insertEmoji(String e) {
    final v = text.value;
    final at = v.selection.isValid ? v.selection.start : v.text.length;
    final end = v.selection.isValid ? v.selection.end : v.text.length;
    text.value = TextEditingValue(text: v.text.replaceRange(at, end, e), selection: TextSelection.collapsed(offset: at + e.length));
    setState(() {});
  }

  /// Sets (or with the same emoji, removes) my reaction; updates the comment in place.
  Future<void> _react(Map c, String? emoji) async {
    HapticFeedback.selectionClick();
    try {
      final v = await api.post('/api/comments/${c['id']}/react', {'emoji': emoji});
      setState(() => c['reactions'] = v['reactions']);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  /// Facebook's press-and-hold reaction bar, floating above the Like button.
  Future<void> _pickReaction(Map c, Offset at) async {
    HapticFeedback.mediumImpact();
    final size = MediaQuery.sizeOf(context);
    const barW = 7 * 46.0 + 16;
    final left = (at.dx - barW / 2).clamp(8.0, size.width - barW - 8);
    final top = (at.dy - 78).clamp(MediaQuery.paddingOf(context).top + 8, size.height - 80);
    final picked = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close reactions',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (c2, a1, a2) => Stack(children: [
        Positioned(
          left: left,
          top: top,
          child: Material(
            color: Colors.white,
            elevation: 8,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(32),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < commentReactions.length; i++)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 180 + i * 35),
                    curve: Curves.easeOutBack,
                    builder: (_, k, child) => Transform.scale(scale: k, child: child),
                    child: Tooltip(
                      message: commentReactions[i].$2,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(23),
                        onTap: () => Navigator.pop(c2, commentReactions[i].$1),
                        child: SizedBox(width: 46, height: 46, child: Center(child: Text(commentReactions[i].$1, style: const TextStyle(fontSize: 30)))),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ]),
      transitionBuilder: (c2, a, _, child) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(a), child: child)),
    );
    if (picked != null) _react(c, picked);
  }

  Future<void> _showReactors(Map c) async {
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _CommentReactorsSheet(commentId: (c['id'] as num).toInt()),
    );
  }

  Future<void> _commentMenu(Map c) async {
    final hasText = (c['body'] as String?)?.isNotEmpty == true;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (s) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.reply_rounded), title: const Text('Reply'), onTap: () => Navigator.pop(s, 'reply')),
          if (hasText) ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Copy text'), onTap: () => Navigator.pop(s, 'copy')),
          if ((c['reactions']?['total'] ?? 0) > 0)
            ListTile(leading: const Icon(Icons.emoji_emotions_outlined), title: const Text('See reactions'), onTap: () => Navigator.pop(s, 'reactions')),
          if (c['canDelete'] == true)
            ListTile(leading: const Icon(Icons.delete_outline, color: C.errInk), title: const Text('Delete comment', style: TextStyle(color: C.errInk)), onTap: () => Navigator.pop(s, 'delete')),
          if (c['mine'] != true) ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Report comment'), onTap: () => Navigator.pop(s, 'report')),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      switch (choice) {
        case 'reply':
          _reply(c);
        case 'copy':
          await Clipboard.setData(ClipboardData(text: c['body']));
          if (mounted) toast(context, 'Copied');
        case 'reactions':
          await _showReactors(c);
        case 'delete':
          final replies = (c['replies'] as List?)?.length ?? 0;
          if (replies > 0 &&
              !await confirmDialog(context, title: 'Delete comment?', body: 'Its $replies ${replies == 1 ? 'reply' : 'replies'} will be deleted too.', confirm: 'Delete', destructive: true)) {
            return;
          }
          await api.delete('/api/comments/${c['id']}');
          await key.currentState?.reload(silent: true);
        case 'report':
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
    return Loader<Map>(
      key: key,
      load: () async => latest = Map.from(await api.get('/api/posts/${widget.postId}')),
      builder: (context, p, reload) {
        final comments = (p['comments'] as List).cast<Map>();
        var total = 0;
        for (final c in comments) {
          total += 1 + ((c['replies'] as List?)?.length ?? 0);
        }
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
              SectionLabel(total == 0 ? 'Comments' : 'Comments · $total'),
              if (comments.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text('No comments yet. Be the first.', style: T.cap))
              else
                for (final c in comments) ..._thread(c),
            ]),
          ),
          bottomNavigationBar: p['hidden'] == true ? null : _composer(),
        );
      },
    );
  }

  /// A top comment, then its replies (collapsed behind "View all N replies" when there are more than one).
  List<Widget> _thread(Map c) {
    final replies = ((c['replies'] as List?) ?? const []).cast<Map>();
    final id = (c['id'] as num).toInt();
    final open = expanded.contains(id) || replies.length <= 1;
    return [
      _comment(c, reply: false),
      if (replies.isNotEmpty && !open)
        Padding(
          padding: const EdgeInsets.only(left: 46, bottom: 10),
          child: InkWell(
            onTap: () => setState(() => expanded.add(id)),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: C.text2),
                const SizedBox(width: 6),
                Avatar.of(replies.last['author'], size: 20),
                const SizedBox(width: 6),
                Text('View all ${replies.length} replies', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text3)),
              ]),
            ),
          ),
        ),
      if (open)
        for (final r in replies) Padding(padding: const EdgeInsets.only(left: 42), child: _comment(r, reply: true)),
    ];
  }

  Widget _comment(Map c, {required bool reply}) {
    final api = this.api;
    final author = c['author'];
    final body = c['body'] as String?;
    final rx = (c['reactions'] as Map?) ?? const {};
    final mine = rx['mine'] as String?;
    final total = (rx['total'] as num?)?.toInt() ?? 0;
    final top = ((rx['top'] as List?) ?? const []).cast<String>();
    final sticker = NepaliSticker.byKey(c['sticker']);
    final image = (c['imageFileId'] as num?)?.toInt();
    final gif = c['gif'] as String?;
    final r = mine == null ? null : _reactionOf(mine);

    Widget? media;
    if (image != null) {
      final url = api.fileUrl(image);
      media = GestureDetector(
        onTap: () => openPhoto(context, url, headers: api.authHeaders, title: author?['name']),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 230, maxHeight: 280),
            child: Image.network(url, headers: api.authHeaders, fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(width: 160, height: 120, color: C.neutralBg, child: const Icon(Icons.broken_image_outlined, color: C.text2))),
          ),
        ),
      );
    } else if (gif != null) {
      media = GifView(gif, size: 150);
    } else if (sticker != null) {
      media = StickerArt(sticker, size: 112);
    }

    final bubble = Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
      decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        GestureDetector(
          onTap: c['mine'] == true ? null : () => showPersonSheet(context, author),
          child: PersonName(author, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text, fontSize: 13.5)),
        ),
        if (body != null || c['replyTo'] != null)
          Text.rich(
            TextSpan(children: [
              if (c['replyTo'] != null)
                TextSpan(text: '${c['replyTo']['name']} ', style: T.body.copyWith(fontSize: 14.5, fontWeight: FontWeight.w700, color: C.groups)),
              if (body != null) TextSpan(text: body),
            ]),
            style: T.body.copyWith(fontSize: 14.5),
          ),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: c['mine'] == true ? null : () => showPersonSheet(context, author),
          child: Avatar.of(author, size: reply ? 28 : 36),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              onLongPress: () => _commentMenu(c),
              child: Stack(clipBehavior: Clip.none, children: [
                Padding(
                  // Room for the reaction pill that overlaps the bubble's corner, like Facebook.
                  padding: EdgeInsets.only(right: total > 0 && media == null ? 26 : 0),
                  child: bubble,
                ),
                if (total > 0 && media == null)
                  Positioned(right: 0, bottom: -10, child: _reactionPill(c, top, total)),
              ]),
            ),
            if (media != null) ...[
              const Gap(6),
              GestureDetector(
                onLongPress: () => _commentMenu(c),
                child: Stack(clipBehavior: Clip.none, children: [
                  media,
                  if (total > 0) Positioned(right: -8, bottom: -10, child: _reactionPill(c, top, total)),
                ]),
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 4),
              child: Row(children: [
                Text(fmtAgo(c['createdAt']), style: T.cap.copyWith(fontSize: 12)),
                const SizedBox(width: 14),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _react(c, mine ?? '👍'),
                  onLongPressStart: (d) => _pickReaction(c, d.globalPosition),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(r?.$2 ?? 'Like',
                        style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: r?.$3 ?? C.text2)),
                  ),
                ),
                const SizedBox(width: 14),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _reply(c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('Reply', style: T.cap.copyWith(fontSize: 12.5, fontWeight: FontWeight.w800, color: C.text2)),
                  ),
                ),
                if (c['mine'] == true || c['canDelete'] == true) ...[
                  const SizedBox(width: 14),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _commentMenu(c),
                    child: const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Icon(Icons.more_horiz_rounded, size: 18, color: C.text2)),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _reactionPill(Map c, List<String> top, int total) => GestureDetector(
        onTap: () => _showReactors(c),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: S.card),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final e in top) Text(e, style: const TextStyle(fontSize: 13)),
            if (total > 1) Padding(padding: const EdgeInsets.only(left: 3, right: 1), child: Text('$total', style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w700))),
          ]),
        ),
      );

  Widget _composer() {
    final canSend = !sending && (text.text.trim().isNotEmpty || photo != null);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: panelTab == null ? MediaQuery.viewInsetsOf(context).bottom : 0),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Divider(height: 1),
          if (replyTo != null)
            Container(
              color: C.noteBg,
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
              child: Row(children: [
                const Icon(Icons.reply_rounded, size: 18, color: C.text2),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    const TextSpan(text: 'Replying to '),
                    TextSpan(text: replyTo!['mine'] == true ? 'yourself' : replyTo!['author']?['name'], style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]), style: T.cap, overflow: TextOverflow.ellipsis),
                ),
                TextButton(onPressed: () => setState(() => replyTo = null), child: const Text('Cancel')),
              ]),
            ),
          if (photo != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                Stack(clipBehavior: Clip.none, children: [
                  ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(width: 72, height: 72, child: Image(image: platform.localImageProvider(photo!.path), fit: BoxFit.cover))),
                  Positioned(
                    right: -8,
                    top: -8,
                    child: InkWell(
                      onTap: () => setState(() => photo = null),
                      child: Container(
                        decoration: const BoxDecoration(color: C.text, shape: BoxShape.circle),
                        padding: const EdgeInsets.all(3),
                        child: const Icon(Icons.close_rounded, size: 16, color: Colors.white),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(tooltip: 'Photo', icon: const Icon(Icons.photo_camera_outlined, color: C.text2), onPressed: sending ? null : _pickPhoto),
              IconButton(
                tooltip: 'GIF',
                onPressed: sending ? null : () => _togglePanel(1),
                icon: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(border: Border.all(color: panelTab == 1 ? C.accent : C.text2, width: 1.6), borderRadius: BorderRadius.circular(5)),
                  child: Text('GIF', style: T.cap.copyWith(fontSize: 10.5, fontWeight: FontWeight.w900, color: panelTab == 1 ? C.accent : C.text2)),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: text,
                  focusNode: focus,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 1000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: replyTo != null ? 'Write a reply…' : 'Write a comment…',
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: C.neutralBg,
                    contentPadding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    suffixIcon: IconButton(
                      tooltip: panelTab != null && panelTab != 1 ? 'Keyboard' : 'Emoji and stickers',
                      icon: Icon(panelTab != null && panelTab != 1 ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined, color: C.text2),
                      onPressed: () => _togglePanel(2),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: 'Send',
                icon: sending ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.send_rounded, color: canSend ? C.accent : C.text2),
                onPressed: canSend ? () => _send() : null,
              ),
            ]),
          ),
          if (panelTab != null)
            EmojiPanel(
              key: ValueKey('panel$panelTab'),
              initialTab: panelTab!,
              accent: C.accent,
              onEmoji: _insertEmoji,
              onGif: (g) => _send(gif: g),
              onSticker: (s) => _send(sticker: s.key),
            ),
        ]),
      ),
    );
  }
}

/// Who reacted to a comment: All, then a tab per reaction; your own row removes it.
class _CommentReactorsSheet extends StatefulWidget {
  const _CommentReactorsSheet({required this.commentId});
  final int commentId;

  @override
  State<_CommentReactorsSheet> createState() => _CommentReactorsSheetState();
}

class _CommentReactorsSheetState extends State<_CommentReactorsSheet> {
  String? tab;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: Loader<List>(
          load: () async => await apiOf(context).get('/api/comments/${widget.commentId}/reactions') as List,
          builder: (context, data, reload) {
            final list = data.cast<Map>();
            final counts = <String, int>{};
            for (final r in list) {
              counts[r['emoji']] = (counts[r['emoji']] ?? 0) + 1;
            }
            final shown = tab == null ? list : list.where((r) => r['emoji'] == tab).toList();
            Widget chip(String? k, String label) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(label),
                    labelStyle: T.body.copyWith(fontWeight: FontWeight.w700, color: tab == k ? Colors.white : C.text3),
                    selectedColor: C.accent,
                    selected: tab == k,
                    onSelected: (_) => setState(() => tab = k),
                  ),
                );
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('${list.length} ${list.length == 1 ? 'reaction' : 'reactions'}', style: T.t2)),
              SizedBox(
                height: 48,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                  chip(null, 'All ${list.length}'),
                  for (final e in counts.entries) chip(e.key, '${e.key} ${e.value}'),
                ]),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final r in shown)
                    ListTile(
                      leading: Avatar.of(r['user'], size: 42),
                      title: Text(r['mine'] == true ? 'You' : (r['user']['name'] ?? ''), style: T.body.copyWith(fontWeight: FontWeight.w700)),
                      trailing: Text(r['emoji'], style: const TextStyle(fontSize: 26)),
                      onTap: r['mine'] == true ? null : () => openPerson(context, r['user']),
                    ),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

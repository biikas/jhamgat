import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'story_editor.dart' show PollCard;
import 'story_look.dart';
import 'story_share.dart' show closeFriendsGreen;

const storyReactions = ['❤️', '😂', '😮', '😢', '🔥', '👏', '🙏', '🥟'];

/// Full-screen stories, like Instagram: one person after another (swipe sideways), their stories in order with
/// progress bars. Tap the right side for next, left for back, hold to pause, swipe down to close.
class StoryViewerScreen extends StatefulWidget {
  const StoryViewerScreen({super.key, required this.people, required this.start});
  final List<Map> people; // {user, stories: [...]}
  final int start;

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> {
  late final pages = PageController(initialPage: widget.start);
  double _dragY = 0;
  bool changed = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    pages.dispose();
    super.dispose();
  }

  void _next(int i) {
    if (i + 1 < widget.people.length) {
      pages.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    } else {
      Navigator.pop(context, changed);
    }
  }

  void _prev(int i) {
    if (i > 0) pages.previousPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.pop(context, changed);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: GestureDetector(
          onVerticalDragUpdate: (d) => setState(() => _dragY = math.max(0, _dragY + d.delta.dy)),
          onVerticalDragEnd: (d) {
            if (_dragY > 120 || (d.primaryVelocity ?? 0) > 700) {
              Navigator.pop(context, changed);
            } else {
              setState(() => _dragY = 0);
            }
          },
          child: Transform.translate(
            offset: Offset(0, _dragY),
            child: Transform.scale(
              scale: 1 - math.min(_dragY, 300) / 1500,
              child: PageView.builder(
                controller: pages,
                itemCount: widget.people.length,
                itemBuilder: (c, i) => AnimatedBuilder(
                  animation: pages,
                  // A cube turn between people.
                  builder: (c, child) {
                    double page = i.toDouble();
                    if (pages.hasClients && pages.position.haveDimensions) page = pages.page ?? page;
                    final t = (i - page).clamp(-1.0, 1.0);
                    return Transform(
                      alignment: t > 0 ? Alignment.centerLeft : Alignment.centerRight,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY(t * math.pi / 2.6),
                      child: child,
                    );
                  },
                  child: _PersonStories(
                    key: ValueKey(widget.people[i]['user']?['id']),
                    row: widget.people[i],
                    active: () => !pages.hasClients || (pages.page ?? widget.start.toDouble()).round() == i,
                    onDone: () => _next(i),
                    onBack: () => _prev(i),
                    onChanged: () => changed = true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PersonStories extends StatefulWidget {
  const _PersonStories({super.key, required this.row, required this.active, required this.onDone, required this.onBack, required this.onChanged});
  final Map row;
  final bool Function() active;
  final VoidCallback onDone;
  final VoidCallback onBack;
  final VoidCallback onChanged;

  @override
  State<_PersonStories> createState() => _PersonStoriesState();
}

class _PersonStoriesState extends State<_PersonStories> with SingleTickerProviderStateMixin {
  late final List<Map> stories = (widget.row['stories'] as List).cast<Map>();
  late int i = math.max(0, stories.indexWhere((s) => s['seen'] != true)).clamp(0, stories.length - 1);
  // A timer, not decoration: "preserve" keeps the real length. With the default, phones that turn animations off
  // (battery saver on many Samsung/Xiaomi phones, "Remove animations") ran it 20x faster, so a 5 s story vanished
  // in a quarter of a second.
  late final progress = AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve);
  VideoPlayerController? video;
  bool loading = true;
  bool held = false;
  bool typing = false;
  bool hearts = false;
  final reply = TextEditingController();
  final focus = FocusNode();
  final _recorded = <int>{};

  Map get s => stories[i];
  bool get mine => s['mine'] == true;
  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    progress.addStatusListener((st) {
      if (st == AnimationStatus.completed) _next();
    });
    focus.addListener(() {
      setState(() => typing = focus.hasFocus);
      _pauseIfNeeded();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _show());
  }

  @override
  void dispose() {
    progress.dispose();
    video?.dispose();
    reply.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> _show() async {
    progress.stop();
    progress.value = 0;
    final old = video;
    video = null;
    await old?.dispose();
    if (!mounted) return;
    setState(() => loading = true);
    final st = s;
    // Never shorter than 2 s, so a bad value can't flash a story past.
    final ms = math.max(2000, (st['durationMs'] as num?)?.toInt() ?? 5000);
    progress.duration = Duration(milliseconds: ms);
    if (st['mediaType'] == 'VIDEO') {
      final look = StoryLook.fromJson(st['style'] as String?);
      final v = VideoPlayerController.networkUrl(Uri.parse(api.fileUrl(st['fileId'])), httpHeaders: api.authHeaders);
      try {
        await v.initialize();
        await v.setVolume(look.muted ? 0 : 1);
        await v.seekTo(Duration(milliseconds: (st['trimStartMs'] as num?)?.toInt() ?? 0));
      } catch (_) {
        v.dispose();
        if (mounted) setState(() => loading = false);
        if (mounted) toast(context, 'This video couldn\'t play.');
        return;
      }
      if (!mounted || !identical(st, s)) {
        v.dispose();
        return;
      }
      video = v;
    } else {
      try {
        await precacheImage(NetworkImage(api.fileUrl(st['fileId']), headers: api.authHeaders), context);
      } catch (_) {}
      if (!mounted || !identical(st, s)) return;
    }
    setState(() => loading = false);
    _record(st);
    _play();
  }

  void _record(Map st) {
    final id = (st['id'] as num).toInt();
    if (st['mine'] == true || _recorded.contains(id)) return;
    _recorded.add(id);
    st['seen'] = true;
    widget.onChanged();
    api.post('/api/stories/$id/view').catchError((_) => null);
  }

  void _play() {
    if (loading || held || typing || !widget.active()) return;
    progress.forward();
    video?.play();
  }

  void _pause() {
    progress.stop();
    video?.pause();
  }

  void _pauseIfNeeded() => held || typing ? _pause() : _play();

  void _next() {
    if (i + 1 < stories.length) {
      setState(() => i++);
      _show();
    } else {
      _pause();
      widget.onDone();
    }
  }

  void _back() {
    if (i > 0) {
      setState(() => i--);
      _show();
    } else {
      widget.onBack();
    }
  }

  // ---------------------------------------------------------------- actions

  Future<void> _react(String e) async {
    HapticFeedback.lightImpact();
    setState(() {
      hearts = true;
      s['myReaction'] = e;
    });
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => hearts = false);
    });
    try {
      // The burst is the confirmation; a toast would cover the reply box.
      await api.post('/api/stories/${s['id']}/react', {'emoji': e});
    } catch (err) {
      if (mounted) showErr(context, err);
    }
  }

  Future<void> _send() async {
    final text = reply.text.trim();
    if (text.isEmpty) return;
    reply.clear();
    focus.unfocus();
    try {
      await api.post('/api/stories/${s['id']}/reply', {'body': text});
      if (mounted) toast(context, 'Reply sent to ${firstName(widget.row['user'])}');
    } catch (err) {
      if (mounted) showErr(context, err);
    }
  }

  Future<void> _vote(int choice) async {
    try {
      final r = await api.post('/api/stories/${s['id']}/vote', {'choice': choice});
      HapticFeedback.selectionClick();
      if (mounted) {
        setState(() {
          s['myVote'] = r['myVote'];
          s['poll'] = r['poll'];
        });
      }
    } catch (err) {
      if (mounted) showErr(context, err);
    }
  }

  Future<void> _menu() async {
    _pause();
    held = true;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine)
            ListTile(leading: const Icon(Icons.delete_rounded, color: C.err), title: const Text('Delete this story'), onTap: () => Navigator.pop(c, 'delete'))
          else ...[
            ListTile(
              leading: const Icon(Icons.chat_rounded),
              title: Text('Message ${firstName(widget.row['user'])}'),
              onTap: () => Navigator.pop(c, 'chat'),
            ),
            ListTile(
              leading: const Icon(Icons.volume_off_rounded),
              title: Text('Mute ${firstName(widget.row['user'])}\'s stories'),
              subtitle: const Text('They won\'t be told. Their stories move to the end of the row.'),
              onTap: () => Navigator.pop(c, 'mute'),
            ),
          ],
        ]),
      ),
    );
    held = false;
    if (!mounted) return;
    if (choice == 'delete') {
      if (!await confirmDialog(context, title: 'Delete this story?', body: 'It disappears for everyone straight away.', confirm: 'Delete', destructive: true)) {
        _play();
        return;
      }
      try {
        await api.delete('/api/stories/${s['id']}');
        widget.onChanged();
        if (!mounted) return;
        stories.removeAt(i);
        if (stories.isEmpty) {
          widget.onDone();
          return;
        }
        setState(() => i = i.clamp(0, stories.length - 1));
        _show();
      } catch (e) {
        if (mounted) showErr(context, e);
      }
      return;
    }
    if (choice == 'mute') {
      try {
        await api.post('/api/stories/mute/${widget.row['user']['id']}');
        widget.onChanged();
        if (mounted) toast(context, 'Muted ${firstName(widget.row['user'])}\'s stories');
        widget.onDone();
      } catch (e) {
        if (mounted) showErr(context, e);
      }
      return;
    }
    if (choice == 'chat') {
      try {
        final g = await api.post('/api/chats/direct', {'userId': widget.row['user']['id']});
        if (!mounted) return;
        final router = GoRouter.of(context);
        Navigator.pop(context, true);
        router.push('/groups/${g['id']}');
      } catch (e) {
        if (mounted) showErr(context, e);
      }
      return;
    }
    _play();
  }

  Future<void> _viewers() async {
    _pause();
    held = true;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ViewersSheet(story: s),
    );
    held = false;
    if (mounted) _play();
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final st = s;
    final user = widget.row['user'];
    final close = st['closeFriends'] == true;
    return Stack(fit: StackFit.expand, children: [
      // The story, 9:16, centred.
      Center(
        child: AspectRatio(
          aspectRatio: 9 / 16,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: LayoutBuilder(builder: (c, box) => _media(st, box.biggest)),
          ),
        ),
      ),
      // Tap zones: left third back, the rest next. Hold anywhere to pause.
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (d) => typing ? focus.unfocus() : (d.localPosition.dx < MediaQuery.sizeOf(context).width / 3 ? _back() : _next()),
          onDoubleTap: mine || st['allowReplies'] != true ? null : () => _react('❤️'),
          onLongPressStart: (_) {
            held = true;
            _pause();
            setState(() {});
          },
          onLongPressEnd: (_) {
            held = false;
            _play();
            setState(() {});
          },
        ),
      ),
      if (_poll(st) != null) _pollLayer(st),
      // Header
      AnimatedOpacity(
        opacity: held ? 0 : 1,
        duration: const Duration(milliseconds: 150),
        child: Padding(
          padding: EdgeInsets.fromLTRB(10, pad.top + 8, 6, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              for (var k = 0; k < stories.length; k++)
                Expanded(
                  child: Container(
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(color: Colors.white30, borderRadius: BorderRadius.circular(2)),
                    child: k < i
                        ? Container(color: Colors.white)
                        : k > i
                            ? null
                            : AnimatedBuilder(
                                animation: progress,
                                builder: (c, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: progress.value, child: Container(color: Colors.white)),
                              ),
                  ),
                ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Container(
                padding: const EdgeInsets.all(1.5),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: close ? closeFriendsGreen : Colors.white, width: 1.5)),
                child: Avatar.of(user, size: 34),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Row(children: [
                  Flexible(child: PersonName(user, suffix: mine ? ' (you)' : null, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800))),
                  const SizedBox(width: 8),
                  Text(fmtAgo(st['createdAt']), style: T.cap.copyWith(color: Colors.white70)),
                  if (close) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: closeFriendsGreen, borderRadius: BorderRadius.circular(10)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.star_rounded, color: Colors.white, size: 12),
                        const SizedBox(width: 2),
                        Text('Close friends', style: T.cap.copyWith(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ],
                ]),
              ),
              if (st['mediaType'] == 'VIDEO' && video != null)
                IconButton(
                  tooltip: 'Sound',
                  onPressed: () => setState(() => video!.setVolume(video!.value.volume > 0 ? 0 : 1)),
                  icon: Icon(video!.value.volume > 0 ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: Colors.white),
                ),
              IconButton(tooltip: 'More', onPressed: _menu, icon: const Icon(Icons.more_horiz_rounded, color: Colors.white)),
              IconButton(tooltip: 'Close', onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close_rounded, color: Colors.white)),
            ]),
          ]),
        ),
      ),
      if (st['caption'] != null)
        Positioned(
          left: 20,
          right: 20,
          // Above the bottom bar: the reply box plus its row of quick reactions is taller than the owner's bar.
          bottom: pad.bottom + (!mine && st['allowReplies'] == true ? 116 : 92),
          child: Text(st['caption'], textAlign: TextAlign.center, style: T.body.copyWith(color: Colors.white, shadows: const [Shadow(blurRadius: 6)])),
        ),
      if (hearts) Center(child: _Burst(emoji: st['myReaction']?.toString() ?? '❤️')),
      if (loading) const Center(child: CircularProgressIndicator(color: Colors.white)),
      // Footer
      Positioned(
        left: 0,
        right: 0,
        bottom: kb > 0 ? kb : 0,
        child: AnimatedOpacity(
          opacity: held ? 0 : 1,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding: EdgeInsets.fromLTRB(12, 10, 12, (kb > 0 ? 8 : pad.bottom) + 8),
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xAA000000)])),
            child: mine ? _ownerBar(st) : _replyBar(st, user),
          ),
        ),
      ),
    ]);
  }

  Widget _media(Map st, Size size) {
    if (st['mediaType'] == 'VIDEO') {
      final v = video;
      final look = StoryLook.fromJson(st['style'] as String?);
      return Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Colors.black),
        if (v != null && v.value.isInitialized) LookLayer(look: look, child: Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))),
        if (st['overlayFileId'] != null) Image.network(api.fileUrl(st['overlayFileId']), headers: api.authHeaders, fit: BoxFit.fill, errorBuilder: (c, e, s) => const SizedBox()),
      ]);
    }
    return Image.network(
      api.fileUrl(st['fileId']),
      headers: api.authHeaders,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      errorBuilder: (c, e, s) => Center(child: Text('This story couldn\'t load.', style: T.cap.copyWith(color: Colors.white70))),
    );
  }

  Map? _poll(Map st) {
    final raw = st['stickers'];
    if (raw is! String || raw.isEmpty) return null;
    try {
      for (final x in jsonDecode(raw) as List) {
        if (x is Map && x['type'] == 'poll') return x;
      }
    } catch (_) {}
    return null;
  }

  Widget _pollLayer(Map st) {
    final p = _poll(st)!;
    final poll = st['poll'] as Map?;
    return Center(
      child: AspectRatio(
        aspectRatio: 9 / 16,
        child: LayoutBuilder(builder: (c, box) {
          return Stack(children: [
            Positioned(
              left: ((p['x'] as num?)?.toDouble() ?? 0.5) * box.maxWidth,
              top: ((p['y'] as num?)?.toDouble() ?? 0.6) * box.maxHeight,
              child: FractionalTranslation(
                translation: const Offset(-0.5, -0.5),
                child: Transform.scale(
                  scale: ((p['scale'] as num?)?.toDouble() ?? 1).clamp(0.5, 2.0),
                  child: PollCard(
                    question: (p['question'] ?? '').toString(),
                    options: [for (final o in p['options'] as List) o.toString()],
                    myVote: (st['myVote'] as num?)?.toInt(),
                    counts: poll == null ? null : [for (final x in poll['counts'] as List) (x as num).toInt()],
                    onVote: mine || st['allowReplies'] != true ? null : _vote,
                  ),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }

  Widget _ownerBar(Map st) {
    final n = (st['viewCount'] as num?)?.toInt() ?? 0;
    return Row(children: [
      GestureDetector(
        onTap: _viewers,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.visibility_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 6),
            Text(n == 0 ? 'No views yet' : 'Seen by $n', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white),
          ]),
        ),
      ),
      const Spacer(),
      Text(_left(st['expiresAt']), style: T.cap.copyWith(color: Colors.white70)),
      IconButton(tooltip: 'Delete', onPressed: _menu, icon: const Icon(Icons.delete_outline_rounded, color: Colors.white)),
    ]);
  }

  /// "21h left": stories disappear after a day.
  static String _left(dynamic expires) {
    final e = DateTime.tryParse(expires?.toString() ?? '');
    if (e == null) return '';
    final d = e.difference(DateTime.now());
    if (d.inMinutes < 1) return 'Ending';
    return d.inHours >= 1 ? '${d.inHours}h left' : '${d.inMinutes}m left';
  }

  Widget _replyBar(Map st, dynamic user) {
    if (st['allowReplies'] != true) {
      return Text('Replies are off for this story', textAlign: TextAlign.center, style: T.cap.copyWith(color: Colors.white60));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        height: 46,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          for (final e in storyReactions)
            GestureDetector(
              onTap: () => _react(e),
              child: AnimatedScale(
                scale: st['myReaction'] == e ? 1.3 : 1,
                duration: const Duration(milliseconds: 200),
                child: Text(e, style: const TextStyle(fontSize: 28)),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: TextField(
            controller: reply,
            focusNode: focus,
            style: T.body.copyWith(color: Colors.white),
            cursorColor: Colors.white,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              hintText: 'Reply to ${firstName(user)}…',
              hintStyle: T.body.copyWith(color: Colors.white70),
              filled: true,
              fillColor: Colors.transparent,
              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: Colors.white70)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: const BorderSide(color: Colors.white, width: 1.5)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          tooltip: 'Send',
          onPressed: _send,
          style: IconButton.styleFrom(backgroundColor: C.community),
          icon: const Icon(Icons.send_rounded, color: Colors.white),
        ),
      ]),
    ]);
  }
}

/// A reaction bursting up from the middle.
class _Burst extends StatelessWidget {
  const _Burst({required this.emoji});
  final String emoji;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1000),
        curve: Curves.easeOutBack,
        builder: (c, t, _) => Opacity(
          opacity: (1.6 - t * 1.4).clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, -60 * t), child: Transform.scale(scale: 0.4 + t * 1.6, child: Text(emoji, style: const TextStyle(fontSize: 70)))),
        ),
      );
}

/// Who viewed my story and when, with their reactions and poll answers.
class _ViewersSheet extends StatelessWidget {
  const _ViewersSheet({required this.story});
  final Map story;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Loader<Map>(
        load: () async => Map.from(await apiOf(context).get('/api/stories/${story['id']}/viewers')),
        builder: (context, d, reload) {
          final list = (d['viewers'] as List).cast<Map>();
          final poll = d['poll'] as Map?;
          final options = _pollOptions(story);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
            Row(children: [
              Expanded(child: Text(list.isEmpty ? 'No views yet' : 'Seen by ${list.length}', style: T.t2)),
              Tag('${d['audienceCount']} can see it', color: C.text2),
            ]),
            const Gap(4),
            Text(
              '${d['reactionCount']} ${d['reactionCount'] == 1 ? 'reaction' : 'reactions'} · newest first',
              style: T.cap,
            ),
            if (poll != null && options.isNotEmpty) ...[
              const Gap(12),
              AppCard(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('📊 Poll results · ${poll['total']} ${poll['total'] == 1 ? 'vote' : 'votes'}', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                  const Gap(8),
                  for (var k = 0; k < options.length; k++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(children: [
                        Expanded(child: Text(options[k], style: T.body)),
                        Text('${(poll['counts'] as List)[k]}', style: T.body.copyWith(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                ]),
              ]),
            ],
            const Gap(8),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 24),
                child: EmptyState(icon: Icons.visibility_rounded, color: C.community, title: 'Nobody yet', body: 'You\'ll see each person here, with the time they watched.'),
              ),
            for (final v in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Avatar.of(v['user'], size: 44),
                title: PersonName(v['user']),
                subtitle: Text(
                  [
                    'Viewed ${fmtAgo(v['viewedAt'])} · ${fmtClock(v['viewedAt'])}',
                    if (v['vote'] != null && options.length > (v['vote'] as num).toInt()) 'Voted "${options[(v['vote'] as num).toInt()]}"',
                  ].join('\n'),
                  style: T.cap,
                ),
                isThreeLine: v['vote'] != null,
                trailing: v['reaction'] == null ? null : Text(v['reaction'], style: const TextStyle(fontSize: 26)),
              ),
          ]);
        },
      ),
    );
  }

  static List<String> _pollOptions(Map story) {
    try {
      for (final x in jsonDecode(story['stickers'] ?? '[]') as List) {
        if (x is Map && x['type'] == 'poll') return [for (final o in x['options'] as List) o.toString()];
      }
    } catch (_) {}
    return const [];
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../games/online.dart';
import '../games/setup.dart';
import '../../core/chat_notifications.dart';
import '../../core/chat_scenes.dart';
import '../../core/chat_themes.dart';
import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/gifs.dart';
import '../../core/money.dart';
import '../../core/nepali_emoji.dart';
import '../../core/photo_viewer.dart';
import '../../core/extras.dart';
import '../../core/buddies.dart';
import '../profile/buddy_studio.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../community/post_video.dart';
import 'chat_media.dart';
import 'chat_poll.dart';

const _emoji = ['👍', '❤️', '😂', '🙏', '🎉', '😮', '😢', '🔥', '🪁', '🪔', '🥟', '🇳🇵'];

/// Group chat (G05) and outing discussion (O04). Plans and bills appear as structured cards that
/// open the real record; deleting a card never deletes the record. Payment proofs never appear here.
class ChatView extends StatefulWidget {
  const ChatView(
      {super.key, required this.groupId, this.outingId, this.groupName = '', this.readOnly = false, this.readOnlyNote, this.visible = true, this.members, this.theme, this.onLive, this.direct = false, this.intro});
  final int groupId;
  final int? outingId;
  final String groupName;
  final bool readOnly;

  /// Shown where the message box would be when [readOnly] ("Only Jhamgat can send messages here").
  final String? readOnlyNote;

  /// Group members (for @mentions); fetched when not given.
  final List? members;

  /// Shared chat theme key; null = classic.
  final String? theme;

  /// A one-to-one chat: any message can be deleted for me.
  final bool direct;

  /// Shown at the very start of the history (who can read this chat), scrolling away like any message.
  final Widget? intro;

  /// False while another tab of the group is showing: messages only count as seen when the chat is on screen.
  final bool visible;

  /// Who's typing (first names) and who's online / last seen, whenever that changes (for the header).
  final void Function(List typing, Map presence)? onLive;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _PendingMsg {
  _PendingMsg(this.clientId, this.body, this.replyTo, {this.mentionIds = const [], this.sticker, this.gif});
  final String clientId;
  final String body;
  final Map? replyTo;
  final List<int> mentionIds;
  final NepaliSticker? sticker;
  final String? gif;
  bool failed = false;
}

/// The last messages of each chat seen in this session: a reopened chat shows them at once.
final _messageCache = <int, List<Map<String, dynamic>>>{};

class _ChatViewState extends State<ChatView> {
  /// Refreshes that failed in a row; one blip is not "offline".
  int _loadFailures = 0;
  final input = TextEditingController();
  final scroll = ScrollController();
  List<Map<String, dynamic>> messages = [];

  /// The server sends the newest 100 messages; older ones load 50 at a time as you scroll up.
  bool _olderDone = false;
  bool _loadingOlder = false;

  /// Screen effects (confetti, hearts…) for messages that call for them; "kind#n" so the same kind replays.
  final _fx = ValueNotifier<String?>(null);
  int _fxN = 0;
  void _effect(String? kind) {
    if (kind != null) _fx.value = '$kind#${_fxN++}';
  }

  /// Chat effects (thunder, rain, lava…) play over the chat for everyone in it, once, when they arrive.
  final _stage = GlobalKey<EffectStageState>();
  int? _fxFloor;
  final Set<int> _fxPlayed = {};
  void _chatFx(List<Map<String, dynamic>> list) {
    final ids = list.map((m) => (m['id'] as num?)?.toInt() ?? 0);
    if (_fxFloor == null) {
      // What was already in the chat when it opened doesn't replay by itself.
      _fxFloor = ids.isEmpty ? 0 : ids.reduce((a, b) => a > b ? a : b);
      return;
    }
    for (final m in list) {
      final id = (m['id'] as num?)?.toInt() ?? 0;
      if (m['effect'] is String && id > _fxFloor! && _fxPlayed.add(id) && m['mine'] != true) {
        _stage.currentState?.play(m['effect'] as String);
      }
    }
  }

  Future<void> _sendEffect(String effect) async {
    HapticFeedback.mediumImpact();
    _stage.currentState?.play(effect);
    try {
      final r = await api.post('/api/groups/${widget.groupId}/messages',
          {'effect': effect, 'outingId': widget.outingId, 'clientId': const Uuid().v4()}) as Map;
      final id = (r['id'] as num?)?.toInt();
      if (id != null) _fxPlayed.add(id);
      await _load();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  /// Pick a chat effect (a few a day).
  Future<void> _effectsSheet() async {
    final st = await Extras.load(context);
    if (!mounted) return;
    final left = (st?['effectsLeft'] as num?)?.toInt();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('Chat effects', style: T.t2),
              const Spacer(),
              if (left != null) Text('$left left today', style: T.cap),
            ]),
            const SizedBox(height: 4),
            Text('Everyone in this chat sees it.', style: T.cap),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.15,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final e in Extras.effects)
                  Material(
                    color: C.neutralBg,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.pop(c);
                        _sendEffect(e);
                      },
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(Extras.effectEmoji[e]!, style: const TextStyle(fontSize: 30)),
                        const SizedBox(height: 6),
                        Text(Extras.effectNames[e]!, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
  }
  final List<_PendingMsg> pending = [];
  Map<String, dynamic>? replyTo;
  Map<String, dynamic>? editing;
  Object? error;
  bool loaded = false;
  Timer? poll;
  bool uploading = false;

  /// Live updates: the server holds a request open until something changes in this chat.
  int? _version;
  bool _listening = false;
  bool _foreground = true;
  AppLifecycleListener? _lifecycle;
  List typing = const [];
  Timer? _typingClear;
  DateTime _typingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _iAmTyping = false;
  int _markedRead = 0;

  /// The first message that was new when the chat opened; a "New messages" line goes above it.
  int? _newFrom;
  bool _newFromSet = false;

  // On a computer (Jhamgat Web) Enter sends and Shift+Enter starts a new line, like WhatsApp Web.
  late final focus = FocusNode(onKeyEvent: (node, e) {
    if (!kIsWeb || e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.numpadEnter) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    _send();
    return KeyEventResult.handled;
  });
  List _fetchedMembers = [];

  /// The "@name" being typed: where it starts in the text and what's typed so far.
  int? _atStart;
  String _atQuery = '';

  /// Who was picked from the @ list, by the "@Name" text that was inserted.
  final Map<String, List<int>> _picked = {};

  /// Sticker and emoji panel, shown in place of the keyboard.
  bool _panel = false;

  Api get api => apiOf(context);
  ChatTheme get _theme => ChatTheme.of(widget.theme);
  List get _members => widget.members ?? _fetchedMembers;
  bool get _iManage => _members.any((m) => m['isMe'] == true && (m['role'] == 'OWNER' || m['role'] == 'ADMIN'));

  @override
  void initState() {
    super.initState();
    final cached = widget.outingId == null ? _messageCache[widget.groupId] : null;
    if (cached != null) {
      messages = cached;
      loaded = true;
      _newFromSet = true;
    }
    _load();
    // New messages arrive through _listen at once; this slower refresh only catches card and tick updates.
    poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (Api.foreground) _load();
    });
    _listen();
    scroll.addListener(_maybeLoadOlder);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _load();
        _listen();
      },
      onPause: () {
        _foreground = false;
        _sendTyping(false);
      },
    );
    input.addListener(_watchMention);
    input.addListener(_watchTyping);
    focus.addListener(() {
      if (focus.hasFocus && _panel) setState(() => _panel = false);
    });
    if (widget.members == null) _loadMembers();
  }

  Future<void> _loadMembers() async {
    try {
      final g = await api.get('/api/groups/${widget.groupId}') as Map;
      if (mounted) setState(() => _fetchedMembers = g['members'] as List? ?? []);
    } catch (_) {}
  }

  /// Opens the @ list while an "@word" is being typed at the cursor.
  void _watchMention() {
    final text = input.text;
    final cursor = input.selection.baseOffset < 0 ? text.length : input.selection.baseOffset;
    final before = text.substring(0, cursor.clamp(0, text.length));
    final m = RegExp(r'(?:^|\s)@([^\s@]{0,20})$').firstMatch(before);
    final start = m == null ? null : before.length - m.group(1)!.length - 1;
    final q = m?.group(1) ?? '';
    if (start != _atStart || q != _atQuery) {
      setState(() {
        _atStart = start;
        _atQuery = q;
      });
    }
  }

  /// Members to suggest for the "@" being typed (never me), plus "everyone" in groups.
  List<Map> _suggestions() {
    if (_atStart == null || widget.readOnly) return [];
    final q = _atQuery.toLowerCase();
    final others = _members.where((m) => m['isMe'] != true).map((m) => m['user'] as Map).toList();
    final hits = others.where((u) {
      final n = (u['name'] ?? '').toString().toLowerCase();
      return q.isEmpty || n.startsWith(q) || n.contains(' $q');
    }).toList();
    return [
      if (others.length > 1 && 'everyone'.startsWith(q)) {'id': -1, 'name': 'everyone'},
      ...hits.take(8),
    ];
  }

  void _pickMention(Map u) {
    final start = _atStart;
    if (start == null) return;
    final everyone = u['id'] == -1;
    final label = everyone ? 'everyone' : firstName(u);
    final tag = '@$label';
    final text = input.text;
    final end = (start + 1 + _atQuery.length).clamp(0, text.length);
    final next = '${text.substring(0, start)}$tag ${text.substring(end)}';
    final ids = everyone
        ? _members.where((m) => m['isMe'] != true).map((m) => (m['user']['id'] as num).toInt()).toList()
        : [(u['id'] as num).toInt()];
    _picked.update(tag, (v) => {...v, ...ids}.toList(), ifAbsent: () => ids);
    input.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: start + tag.length + 1));
  }

  /// Everyone still tagged in the text when it's sent.
  List<int> _mentionIdsIn(String text) {
    final ids = <int>{};
    _picked.forEach((tag, v) {
      if (RegExp('${RegExp.escape(tag)}(?![\\p{L}\\p{N}])', unicode: true).hasMatch(text)) ids.addAll(v);
    });
    return ids.toList();
  }

  /// Waits for news from the server, over and over, while the chat is open and the app is in front.
  Future<void> _listen() async {
    if (_listening) return;
    _listening = true;
    var failures = 0;
    try {
      while (mounted && _foreground) {
        try {
          final r = await api.longGet('/api/groups/${widget.groupId}/events', {if (_version != null) 'since': _version}) as Map;
          if (!mounted) return;
          failures = 0;
          final first = _version == null;
          _version = (r['version'] as num).toInt();
          _showLive(r);
          if (first) continue;
          final latest = (r['latestMessageId'] as num?)?.toInt() ?? 0;
          final last = messages.isEmpty ? 0 : (messages.last['id'] as num).toInt();
          if (latest > last && widget.outingId == null) {
            await _loadNew(last);
          } else {
            await _load(); // an edit, reaction, read receipt or a card changed
          }
        } catch (e) {
          // Stopped on purpose (the app went to the background or just came back): reconnect straight away.
          if (e is ApiError && e.code == 'CANCELLED') {
            if (mounted && _foreground) await _load();
            continue;
          }
          // Offline, or the live connection isn't available: keep the chat fresh the old way meanwhile.
          failures++;
          await Future.delayed(Duration(seconds: failures > 3 ? 5 : 2));
          if (mounted && _foreground) await _load();
        }
      }
    } finally {
      _listening = false;
    }
  }

  void _showLive(Map r) {
    final t = (r['typing'] as List?) ?? const [];
    setState(() => typing = t);
    widget.onLive?.call(t, (r['presence'] as Map?) ?? const {});
    // Typing fades by itself if the "stopped" signal never comes.
    _typingClear?.cancel();
    if (t.isNotEmpty) _typingClear = Timer(const Duration(seconds: 7), () => mounted ? setState(() => typing = const []) : null);
  }

  /// Near the top of what's loaded (the list is reversed, so the top is the far end): fetch older messages.
  void _maybeLoadOlder() {
    if (_olderDone || _loadingOlder || !scroll.hasClients || messages.isEmpty) return;
    final p = scroll.position;
    if (p.pixels >= p.maxScrollExtent - 800) _loadOlder();
  }

  Future<void> _loadOlder() async {
    if (_olderDone || _loadingOlder || messages.isEmpty || widget.outingId != null) return;
    final firstId = messages.first['id'];
    if (firstId is! num) return;
    _loadingOlder = true;
    try {
      final r = await api.get('/api/groups/${widget.groupId}/messages', {'beforeId': firstId.toInt()}) as List;
      if (!mounted) return;
      final older = r.map((e) => Map<String, dynamic>.from(e)).where((m) => !messages.any((x) => x['id'] == m['id'])).toList();
      setState(() {
        if (r.length < 50) _olderDone = true;
        messages = [...older, ...messages];
      });
      if (widget.outingId == null) _messageCache[widget.groupId] = messages;
    } catch (_) {
      // Try again on the next scroll.
    } finally {
      _loadingOlder = false;
    }
  }

  /// Only the messages after [after]: quick, so a reply shows as soon as it's sent.
  Future<void> _loadNew(int after) async {
    final r = await api.get('/api/groups/${widget.groupId}/messages', {'afterId': after}) as List;
    if (!mounted || r.isEmpty) return;
    final fresh = r.map((e) => Map<String, dynamic>.from(e)).where((m) => !messages.any((x) => x['id'] == m['id'])).toList();
    if (fresh.isEmpty) return;
    if (widget.outingId == null) _messageCache[widget.groupId] = [...messages, ...fresh];
    for (final m in fresh) {
      if (m['mine'] != true && m['kind'] == 'TEXT') {
        final k = effectFor(m['body'] as String?);
        if (k != null) {
          _effect(k);
          break;
        }
      }
    }
    _chatFx([...messages, ...fresh]);
    setState(() {
      messages = [...messages, ...fresh];
      pending.removeWhere((p) => fresh.any((m) => m['clientId'] == p.clientId));
      typing = typing.where((t) => !fresh.any((m) => m['sender']?['id'] == t['id'])).toList();
    });
    _toBottom();
    _markRead();
  }

  /// Tells the others "typing…" (at most every 4 s) while there's text, and stops when it's cleared.
  void _watchTyping() {
    if (widget.readOnly || editing != null) return;
    final has = input.text.trim().isNotEmpty;
    if (has && DateTime.now().difference(_typingSent) > const Duration(seconds: 4)) {
      _sendTyping(true);
    } else if (!has && _iAmTyping) {
      _sendTyping(false);
    }
  }

  void _sendTyping(bool on) {
    if (!on && !_iAmTyping) return;
    _iAmTyping = on;
    _typingSent = on ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(0);
    api.post('/api/groups/${widget.groupId}/typing', {'typing': on}).catchError((_) => null);
  }

  @override
  void dispose() {
    _fx.dispose();
    poll?.cancel();
    _typingClear?.cancel();
    _recTick?.cancel();
    _ampSub?.cancel();
    _rec.dispose();
    _lifecycle?.dispose();
    if (_iAmTyping) _sendTyping(false);
    input.dispose();
    focus.dispose();
    if (ChatNotifications.activeGroupId == widget.groupId) ChatNotifications.activeGroupId = null;
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await api.get('/api/groups/${widget.groupId}/messages', {if (widget.outingId != null) 'outingId': widget.outingId});
      if (!mounted) return;
      final latest = (r as List).map((e) => Map<String, dynamic>.from(e)).toList();
      // Fewer than a full page: this is the whole chat.
      if (widget.outingId != null || latest.length < 100) _olderDone = true;
      // Keep the older messages already loaded by scrolling up; the refresh only covers the newest page.
      final firstId = latest.isEmpty ? null : (latest.first['id'] as num).toInt();
      final list = [
        if (firstId != null) ...messages.where((m) => m['id'] is num && (m['id'] as num).toInt() < firstId),
        ...latest,
      ];
      final changed = list.length != messages.length || (list.isNotEmpty && messages.isNotEmpty && list.last['id'] != messages.last['id']);
      if (!_newFromSet) {
        _newFromSet = true;
        final firstNew = list.where((m) => m['unread'] == true).firstOrNull;
        _newFrom = (firstNew?['id'] as num?)?.toInt();
      }
      _loadFailures = 0;
      if (widget.outingId == null) _messageCache[widget.groupId] = list;
      _chatFx(list);
      setState(() {
        messages = list;
        loaded = true;
        error = null;
        pending.removeWhere((p) => list.any((m) => m['clientId'] == p.clientId));
      });
      if (changed) _toBottom();
      _markRead();
    } catch (e) {
      _loadFailures++;
      // Keep showing what we have; only say "offline" when it keeps failing (or there's nothing to show).
      if (mounted && (!loaded || _loadFailures >= 3)) setState(() => error = e);
    }
  }

  @override
  void didUpdateWidget(covariant ChatView old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible) _markRead();
    if (!widget.visible && ChatNotifications.activeGroupId == widget.groupId) ChatNotifications.activeGroupId = null;
  }

  /// Tell the server how far we've read, only when the chat is really on screen and the app is open.
  Future<void> _markRead() async {
    if (!widget.visible || messages.isEmpty) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    // While this chat is on screen, its messages don't pop up as notifications, and any waiting one goes away.
    if (ChatNotifications.activeGroupId != widget.groupId) {
      ChatNotifications.activeGroupId = widget.groupId;
      ChatNotifications.clear(widget.groupId).catchError((_) {});
    }
    final last = (messages.last['id'] as num).toInt();
    if (last <= _markedRead) return;
    _markedRead = last;
    try {
      await api.post('/api/groups/${widget.groupId}/read', {'messageId': last});
      if (mounted) sessionOf(context).refreshBadges();
    } catch (_) {
      _markedRead = 0; // try again on the next refresh
    }
  }

  /// Who has seen one of my messages.
  Future<void> _seenBy(Map<String, dynamic> m) async {
    try {
      final r = await api.get('/api/messages/${m['id']}/seen') as Map;
      if (!mounted) return;
      final seen = r['seen'] as List, notSeen = r['notSeen'] as List;
      showModalBottomSheet(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
              Text('Message info', style: T.t2),
              const Gap(4),
              Text(m['body'] ?? (m['kind'] == 'IMAGE' ? 'Photo' : ''), maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap),
              const Gap(12),
              Row(children: [
                const Icon(Icons.done_all, size: 18, color: C.accent),
                const SizedBox(width: 6),
                Text('SEEN BY ${seen.length}', style: T.lab),
              ]),
              if (seen.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Nobody yet.', style: T.cap)),
              for (final s in seen)
                ListTile(contentPadding: EdgeInsets.zero, leading: Avatar.of(s['user']), title: Text(s['user']['name'])),
              const Gap(8),
              Row(children: [
                Icon(Icons.done, size: 18, color: C.text2),
                const SizedBox(width: 6),
                Text('NOT SEEN YET ${notSeen.length}', style: T.lab),
              ]),
              if (notSeen.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Everyone has seen it.', style: T.cap)),
              for (final s in notSeen)
                ListTile(contentPadding: EdgeInsets.zero, leading: Opacity(opacity: 0.6, child: Avatar.of(s['user'])), title: Text(s['user']['name'], style: T.body.copyWith(color: C.text2))),
            ]),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  /// ✓ sent · grey ✓✓ seen by some · teal ✓✓ seen by everyone.
  /// Viber-style ticks: one grey tick = sent; two grey = delivered (their app has it); two coloured = seen.
  /// In groups: delivered / seen once everyone has. Tap for who has seen it.
  Widget _ticks(Map<String, dynamic> m) {
    final total = (m['recipientCount'] as num?)?.toInt() ?? 0;
    final seen = (m['seenCount'] as num?)?.toInt() ?? 0;
    final delivered = (m['deliveredCount'] as num?)?.toInt() ?? seen;
    final allSeen = total > 0 && seen >= total;
    final allDelivered = total > 0 && delivered >= total;
    final state = allSeen ? 'seen' : allDelivered ? 'delivered' : 'sent';
    final label = total == 0
        ? 'Sent'
        : allSeen
            ? (total == 1 ? 'Seen' : 'Seen by everyone')
            : seen > 0
                ? 'Seen by $seen of $total'
                : allDelivered
                    ? 'Delivered'
                    : 'Sent';
    return Semantics(
      button: true,
      label: '$label. Tap for details',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _seenBy(m),
        child: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(state == 'sent' ? Icons.done_rounded : Icons.done_all_rounded,
                  key: ValueKey(state), size: 16, color: state == 'seen' ? seenBlue : C.text2),
            ),
            if (total > 1 && seen > 0 && !allSeen) Text(' $seen', style: T.cap.copyWith(fontSize: 11, color: seenBlue)),
          ]),
        ),
      ),
    );
  }


  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  Future<void> _send() async {
    _iAmTyping = false; // sending ends "typing…" on the server
    _typingSent = DateTime.fromMillisecondsSinceEpoch(0);
    final text = input.text.trim();
    if (text.isEmpty) return;
    if (editing != null) {
      final m = editing!;
      setState(() => editing = null);
      input.clear();
      try {
        await api.patch('/api/messages/${m['id']}', {'body': text});
        _load();
      } catch (e) {
        if (mounted) showErr(context, e);
      }
      return;
    }
    _effect(effectFor(text));
    final p = _PendingMsg(const Uuid().v4(), text, replyTo, mentionIds: _mentionIdsIn(text));
    setState(() {
      pending.add(p);
      replyTo = null;
    });
    input.clear();
    _picked.clear();
    _toBottom();
    await _deliver(p);
  }

  /// Put a message the server just saved into the chat (in order), replacing its "sending" bubble.
  void _addSent(dynamic r) {
    if (r is! Map || r['id'] is! num) {
      _load();
      return;
    }
    final sent = Map<String, dynamic>.from(r);
    setState(() {
      pending.removeWhere((x) => x.clientId == sent['clientId']);
      if (!messages.any((x) => x['id'] == sent['id'])) {
        messages = [...messages, sent]..sort((a, b) => ((a['id'] as num?) ?? 0).compareTo((b['id'] as num?) ?? 0));
      }
    });
    if (widget.outingId == null) _messageCache[widget.groupId] = messages;
    _toBottom();
  }

  Future<void> _deliver(_PendingMsg p) async {
    setState(() => p.failed = false);
    try {
      final r = await api.post('/api/groups/${widget.groupId}/messages',
          {'body': p.body, 'outingId': widget.outingId, 'replyToId': p.replyTo?['id'], 'clientId': p.clientId,
            if (p.mentionIds.isNotEmpty) 'mentionIds': p.mentionIds, if (p.sticker != null) 'sticker': p.sticker!.key, if (p.gif != null) 'gif': p.gif});
      if (!mounted) return;
      // The server answers with the saved message: show it straight away instead of reloading the whole chat.
      _addSent(r);
    } catch (_) {
      if (mounted) setState(() => p.failed = true);
    }
  }

  Future<void> _sendSticker(NepaliSticker s) async {
    HapticFeedback.lightImpact();
    final p = _PendingMsg(const Uuid().v4(), s.fallback, replyTo, sticker: s);
    setState(() {
      pending.add(p);
      replyTo = null;
    });
    _toBottom();
    await _deliver(p);
  }

  Future<void> _sendGif(String gif) async {
    HapticFeedback.lightImpact();
    final p = _PendingMsg(const Uuid().v4(), 'GIF', replyTo, gif: gif);
    setState(() {
      pending.add(p);
      replyTo = null;
    });
    _toBottom();
    await _deliver(p);
  }

  void _insertEmoji(String e) {
    final t = input.text;
    final sel = input.selection;
    final start = sel.start < 0 ? t.length : sel.start;
    final end = sel.end < 0 ? t.length : sel.end;
    input.value = TextEditingValue(text: t.replaceRange(start, end, e), selection: TextSelection.collapsed(offset: start + e.length));
  }

  void _togglePanel() {
    if (_panel) {
      setState(() => _panel = false);
      focus.requestFocus();
    } else {
      focus.unfocus();
      setState(() => _panel = true);
    }
  }

  Future<void> _attachPhoto({bool camera = false}) async {
    if (camera && !kIsWeb && !(await Permission.camera.request()).isGranted) {
      if (mounted) toast(context, 'Allow the camera to take a photo.');
      return;
    }
    final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (x == null) return;
    await _sendMedia(x.path, 'CHAT_IMAGE', 'image/jpeg', 'imageFileId');
  }

  Future<void> _attachVideo({bool camera = false}) async {
    if (camera && !kIsWeb) {
      // The app declares the camera (for calls), so Android only opens the video recorder once it's allowed.
      final ok = await Permission.camera.request();
      if (!ok.isGranted) {
        if (mounted) toast(context, 'Allow the camera to record a video.');
        return;
      }
    }
    final x = await ImagePicker().pickVideo(source: camera ? ImageSource.camera : ImageSource.gallery, maxDuration: const Duration(minutes: 3));
    if (x == null) return;
    final ext = x.path.split('.').last.toLowerCase();
    final type = switch (ext) { 'mov' => 'video/quicktime', '3gp' => 'video/3gpp', 'webm' => 'video/webm', _ => 'video/mp4' };
    await _sendMedia(x.path, 'CHAT_VIDEO', type, 'videoFileId');
  }

  /// Uploads a photo, video or voice note and posts it; the upload spinner shows on the + button meanwhile.
  Future<void> _sendMedia(String path, String purpose, String type, String field, {int? seconds}) async {
    setState(() => uploading = true);
    try {
      final f = await api.upload('/api/files', path, {'purpose': purpose}, contentType: type);
      await api.post('/api/groups/${widget.groupId}/messages', {
        field: f['id'],
        'outingId': widget.outingId,
        'clientId': const Uuid().v4(),
        'body': null,
        'replyToId': replyTo?['id'],
        'mediaSeconds': ?seconds,
      });
      if (mounted) setState(() => replyTo = null);
      await _load();
      _toBottom();
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  // ---- Voice messages: tap the mic to record, then send or throw away ----
  final _rec = AudioRecorder();
  DateTime? _recStart;
  Timer? _recTick;
  final List<double> _levels = [];
  StreamSubscription<Amplitude>? _ampSub;

  Future<void> _startVoice() async {
    if (!await _rec.hasPermission()) {
      if (mounted) toast(context, 'Allow the microphone to send voice messages.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: path);
    HapticFeedback.mediumImpact();
    _levels.clear();
    _ampSub = _rec.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) {
      // dBFS (about -60 quiet … 0 loud) to 0…1.
      final v = ((a.current + 50) / 50).clamp(0.05, 1.0);
      if (mounted) setState(() => _levels.add(v));
    });
    setState(() => _recStart = DateTime.now());
    _recTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (DateTime.now().difference(_recStart!).inSeconds >= 300) _stopVoice(send: true);
    });
  }

  Future<void> _stopVoice({required bool send}) async {
    final started = _recStart;
    _recTick?.cancel();
    await _ampSub?.cancel();
    _ampSub = null;
    setState(() => _recStart = null);
    if (!send) {
      await _rec.cancel();
      return;
    }
    final path = await _rec.stop();
    final secs = started == null ? 0 : DateTime.now().difference(started).inSeconds;
    if (path == null || secs < 1) {
      if (mounted) toast(context, 'Too short. Tap the mic, speak, then tap send.');
      return;
    }
    HapticFeedback.lightImpact();
    await _sendMedia(path, 'CHAT_VOICE', 'audio/mp4', 'voiceFileId', seconds: secs);
  }

  void _plusMenu() {
    void go(BuildContext c, VoidCallback f) {
      Navigator.pop(c);
      f();
    }

    final items = <(IconData, String, Color, VoidCallback)>[
      (Icons.photo_camera_rounded, 'Camera', const Color(0xFFE5484D), () => _attachPhoto(camera: true)),
      (Icons.photo_library_rounded, 'Gallery', const Color(0xFF7A5AF8), () => _attachPhoto()),
      (Icons.videocam_rounded, 'Record video', const Color(0xFFE6399B), () => _attachVideo(camera: true)),
      (Icons.video_library_rounded, 'Video', const Color(0xFF2F6BFF), () => _attachVideo()),
      (Icons.receipt_long_rounded, 'Add a bill', const Color(0xFF12B76A),
          () => context.push('/expenses/new?groupId=${widget.groupId}${widget.outingId != null ? '&outingId=${widget.outingId}' : ''}')),
      if (widget.outingId == null)
        (Icons.event_rounded, 'Plan outing', const Color(0xFFFF7A1A), () => context.push('/groups/${widget.groupId}/outings/new')),
      if (widget.outingId == null && !widget.readOnly) (Icons.poll_rounded, 'Poll', const Color(0xFF2F6BFF), () => openNewPoll(context, widget.groupId, sent: _load)),
      if (widget.outingId == null && !widget.readOnly) (Icons.sports_esports_rounded, 'Play a game', const Color(0xFF0A8F78), _pickGame),
      (Icons.bolt_rounded, 'Effects', const Color(0xFFE0A526), _effectsSheet),
    ];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Share in this chat', style: T.t2),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (_, box) {
                final w = (box.maxWidth - 3 * 8) / 4;
                return Wrap(spacing: 8, runSpacing: 14, children: [
                  for (final (icon, label, color, f) in items)
                    SizedBox(
                      width: w,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => go(c, f),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(children: [
                            Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: [Color.lerp(color, Colors.white, 0.15)!, color], begin: Alignment.topLeft, end: Alignment.bottomRight),
                                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 3))],
                              ),
                              child: Icon(icon, color: Colors.white, size: 25),
                            ),
                            const SizedBox(height: 6),
                            Text(label, textAlign: TextAlign.center, maxLines: 2, style: T.cap.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: C.text)),
                          ]),
                        ),
                      ),
                    ),
                ]);
              }),
              const SizedBox(height: 14),
              Text('Videos up to 3 minutes. Don\'t share payment screenshots here: attach them privately when you tap "I\'ve paid".',
                  style: T.cap.copyWith(fontSize: 12)),
            ]),
          ),
        ),
      ),
    );
  }

  void _pickGame() {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Play a game', style: T.t2),
            const SizedBox(height: 4),
            Text('Wins earn points for the leaderboard. No money, ever.', style: T.cap),
            const SizedBox(height: 12),
            for (final k in ['CHESS', 'LUDO', 'CALLBREAK', 'MARRIAGE'])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconBadge(gameIcon[k]!, color: gameColor[k]!, filled: true),
                title: Text(gameTitle[k]!, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                subtitle: Text(switch (k) { 'CHESS' => 'Two players · live or one move a day', 'LUDO' => '2 to 4 players · computer fills seats', 'MARRIAGE' => '2 to 5 players · 3 decks, 21 cards', _ => 'Four seats · computer fills seats' }),
                onTap: () {
                  Navigator.pop(c);
                  openGameSetup(context, k, groupId: widget.groupId, members: _members).then((_) => _load());
                },
              ),
          ]),
        ),
      ),
    );
  }

  void _actions(Map<String, dynamic> m) {
    final mine = m['mine'] == true;
    final isText = m['kind'] == 'TEXT';
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              for (final e in _emoji)
                IconButton(
                  tooltip: 'React $e',
                  onPressed: () async {
                    Navigator.pop(c);
                    await api.post('/api/messages/${m['id']}/reactions', {'emoji': e});
                    _load();
                  },
                  icon: Text(e, style: const TextStyle(fontSize: 26)),
                ),
            ]),
          ),
          const Divider(),
          if (mine && (m['recipientCount'] as num? ?? 0) > 0)
            ListTile(
              leading: const Icon(Icons.done_all, color: C.accent),
              title: const Text('Seen by'),
              subtitle: Text('${m['seenCount']} of ${m['recipientCount']} people'),
              onTap: () {
                Navigator.pop(c);
                _seenBy(m);
              },
            ),
          ListTile(leading: const Icon(Icons.reply), title: const Text('Reply'), onTap: () {
            Navigator.pop(c);
            setState(() => replyTo = m);
          }),
          if (isText && m['sticker'] == null && m['gif'] == null)
            ListTile(leading: const Icon(Icons.copy), title: const Text('Copy text'), onTap: () {
              Clipboard.setData(ClipboardData(text: m['body'] ?? ''));
              Navigator.pop(c);
            }),
          if (isText && m['sticker'] == null && m['gif'] == null && (m['body'] as String? ?? '').trim().isNotEmpty)
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined, color: Color(0xFF7A5AF8)),
              title: const Text('Ask Jhamgat about this'),
              subtitle: const Text('Make it a reminder, a note or a question'),
              onTap: () {
                Navigator.pop(c);
                final body = (m['body'] as String).trim();
                final short = body.length > 300 ? '${body.substring(0, 300)}…' : body;
                context.push('/assistant', extra: 'About this message: "$short"\n');
              },
            ),
          if (mine && isText && m['sticker'] == null && m['gif'] == null)
            ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit'), onTap: () {
              Navigator.pop(c);
              setState(() {
                editing = m;
                input.text = m['body'] ?? '';
              });
            }),
          ListTile(
            leading: Icon(m['pinned'] == true ? Icons.push_pin : Icons.push_pin_outlined),
            title: Text(m['pinned'] == true ? 'Unpin' : 'Pin'),
            onTap: () async {
              Navigator.pop(c);
              try {
                await api.post('/api/messages/${m['id']}/pin');
                _load();
              } catch (e) {
                if (mounted) showErr(context, e);
              }
            },
          ),
          if (!mine && m['sender'] != null)
            ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Report message'), onTap: () async {
              Navigator.pop(c);
              final reason = await askText(context, title: 'Report this message', body: 'Our team reviews reports. The sender isn\'t told who reported.', hint: 'What\'s wrong?', action: 'Report');
              if (reason == null) return;
              try {
                await api.post('/api/reports', {'targetType': 'MESSAGE', 'targetId': m['id'], 'reason': reason});
                if (mounted) toast(context, 'Reported. Thanks for letting us know.');
              } catch (e) {
                if (mounted) showErr(context, e);
              }
            }),
          if (widget.direct)
            ListTile(
              leading: Icon(Icons.delete_sweep_outlined, color: C.errInk),
              title: Text('Delete for me', style: TextStyle(color: C.errInk)),
              subtitle: const Text('Only you stop seeing it.'),
              onTap: () async {
                Navigator.pop(c);
                try {
                  await api.post('/api/messages/${m['id']}/hide');
                  setState(() => messages.removeWhere((x) => x['id'] == m['id']));
                } catch (e) {
                  if (mounted) showErr(context, e);
                }
              },
            ),
          if (!widget.direct || mine)
          ListTile(
            leading: Icon(Icons.delete_outline, color: C.errInk),
            title: Text(m['kind'] == 'EXPENSE' || m['kind'] == 'PLAN' ? 'Remove card from chat' : widget.direct ? 'Delete for everyone' : 'Delete', style: TextStyle(color: C.errInk)),
            subtitle: m['kind'] == 'EXPENSE' ? const Text('The bill and its payments stay in Money.') : m['kind'] == 'PLAN' ? const Text('The plan stays in Outings.') : null,
            onTap: () async {
              Navigator.pop(c);
              try {
                await api.delete('/api/messages/${m['id']}');
                _load();
              } catch (e) {
                if (mounted) showErr(context, e);
              }
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      return error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    }
    final pinned = messages.where((m) => m['pinned'] == true && m['deleted'] != true).toList();
    // Only the bubbles on screen are built: building every message on each typing tick or new message made
    // long chats slow.
    final items = <Widget Function()>[];
    DateTime? lastDay;
    if (!_olderDone) {
      items.add(() => const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))),
          ));
    } else if (widget.intro != null) {
      items.add(() => widget.intro!);
    }
    for (final m in messages) {
      final at = DateTime.tryParse('${m['createdAt']}')?.toLocal();
      if (at != null) {
        final day = DateTime(at.year, at.month, at.day);
        if (lastDay == null || day != lastDay) items.add(() => _dayChip(day));
        lastDay = day;
      }
      if (_newFrom != null && m['id'] == _newFrom) items.add(_newMessagesLine);
      items.add(() => _message(m));
    }
    final pendingWidgets = pending.reversed.map<Widget>((p) => _pendingBubble(p)).toList();
    return Column(children: [
      if (error != null)
        Container(
          width: double.infinity,
          color: C.waitBg,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text('Offline · messages will refresh when you reconnect', style: T.cap.copyWith(color: C.waitInk)),
        ),
      if (pinned.isNotEmpty)
        Material(
          color: C.noteBg,
          child: InkWell(
            onTap: () => _actions(pinned.last),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(children: [
                Icon(Icons.push_pin, size: 16, color: C.text3),
                const SizedBox(width: 8),
                Expanded(child: Text(pinned.last['body'] ?? pinned.last['kind'], maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(color: C.text3))),
              ]),
            ),
          ),
        ),
      Expanded(
        child: Stack(children: [
          Positioned.fill(child: ChatBackdrop(
        theme: _theme,
        child: messages.isEmpty && pending.isEmpty
            ? ListView(padding: const EdgeInsets.all(16), children: [
                if (_theme.scene != null)
                  Container(
                    margin: const EdgeInsets.only(top: 40),
                    decoration: BoxDecoration(color: C.surface.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(20)),
                    child: EmptyState(
                      icon: Icons.chat_bubble_outline,
                      title: widget.outingId == null ? 'Say hello to ${widget.groupName}' : 'No discussion yet',
                      body: widget.outingId == null ? 'Plans and bills will show up here as cards.' : 'Talk about timing, tickets and who\'s bringing what.',
                    ),
                  )
                else
                EmptyState(
                  icon: Icons.chat_bubble_outline,
                  title: widget.outingId == null ? 'Say hello to ${widget.groupName}' : 'No discussion yet',
                  body: widget.outingId == null ? 'Plans and bills will show up here as cards.' : 'Talk about timing, tickets and who\'s bringing what.',
                ),
              ])
            : Builder(builder: (context) {
                final head = <Widget>[
                  if (typing.isNotEmpty) _TypingBubble(names: [for (final t in typing) '${t['name']}'], group: widget.members == null || (widget.members?.length ?? 0) > 2),
                  ...pendingWidgets,
                ];
                return ListView.builder(
                  controller: scroll,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  itemCount: head.length + items.length,
                  itemBuilder: (context, i) => i < head.length ? head[i] : items[items.length - 1 - (i - head.length)](),
                );
              }),
          )),
          Positioned.fill(child: ChatEffectLayer(trigger: _fx)),
          Positioned.fill(child: EffectStage(key: _stage, child: const SizedBox.expand())),
        ]),
      ),
      if (!widget.readOnly)
        _composer()
      else if (widget.readOnlyNote != null)
        SafeArea(
          top: false,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.border))),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.campaign_outlined, size: 18, color: C.text2),
              const SizedBox(width: 8),
              Flexible(child: Text(widget.readOnlyNote!, textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600))),
            ]),
          ),
        ),
    ]);
  }

  Widget _composer() => Container(
        decoration: BoxDecoration(
          color: C.surface,
          boxShadow: [BoxShadow(color: Color(0x10101828), blurRadius: 16, offset: Offset(0, -4))],
        ),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _mentionList(),
            if (replyTo != null || editing != null)
              Container(
                color: C.noteBg,
                padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                child: Row(children: [
                  Icon(editing != null ? Icons.edit_outlined : Icons.reply, size: 16, color: C.text2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      editing != null ? 'Editing message' : 'Replying to ${firstName(replyTo!['sender'])}: ${replyTo!['body'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.cap,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cancel',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      if (editing != null) input.clear();
                      replyTo = null;
                      editing = null;
                    }),
                  ),
                ]),
              ),
            if (_recStart != null)
              VoiceRecordingBar(
                started: _recStart!,
                levels: _levels,
                accent: _theme.accent,
                onCancel: () => _stopVoice(send: false),
                onSend: () => _stopVoice(send: true),
              )
            else
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              child: Row(children: [
                IconButton(
                  tooltip: 'Add a bill, plan or photo',
                  icon: uploading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.add_circle_rounded, color: _theme.accent, size: 28),
                  onPressed: uploading ? null : _plusMenu,
                ),
                Expanded(
                  child: TextField(
                    controller: input,
                    focusNode: focus,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: widget.outingId == null ? 'Message' : 'Message about this outing',
                      hintMaxLines: 1,
                      contentPadding: const EdgeInsets.fromLTRB(16, 11, 4, 11),
                      suffixIcon: IconButton(
                        tooltip: _panel ? 'Keyboard' : 'Nepali stickers and emoji',
                        icon: Icon(_panel ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined, color: _panel ? _theme.accent : C.text2),
                        onPressed: _togglePanel,
                      ),
                      fillColor: C.bg,
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: _theme.key == 'classic' ? C.chat : _theme.accent, width: 1.5)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (input.text.trim().isEmpty && editing == null && !kIsWeb)
                  IconButton(
                    tooltip: 'Camera',
                    icon: Icon(Icons.photo_camera_rounded, color: C.text2),
                    onPressed: uploading ? null : () => _attachPhoto(camera: true),
                  ),
                const SizedBox(width: 2),
                if (input.text.trim().isEmpty && editing == null && !kIsWeb)
                  IconButton.filled(
                    tooltip: 'Record a voice message',
                    style: IconButton.styleFrom(backgroundColor: _theme.accent),
                    icon: const Icon(Icons.mic_rounded, color: Colors.white, size: 22),
                    onPressed: uploading ? null : _startVoice,
                  )
                else
                AnimatedScale(
                  scale: input.text.trim().isEmpty ? 0.85 : 1,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  child: IconButton.filled(
                    tooltip: editing != null ? 'Save edit' : 'Send',
                    style: IconButton.styleFrom(backgroundColor: _theme.accent, disabledBackgroundColor: C.neutralBg),
                    icon: Icon(editing != null ? Icons.check_rounded : Icons.send_rounded,
                        color: input.text.trim().isEmpty ? C.text2 : Colors.white, size: 20),
                    onPressed: input.text.trim().isEmpty ? null : _send,
                  ),
                ),
              ]),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: _panel ? _EmojiPanel(onSticker: _sendSticker, onGif: _sendGif, onEmoji: _insertEmoji, accent: _theme.accent) : const SizedBox(width: double.infinity),
            ),
          ]),
        ),
      );

  /// The @ list: people in this chat matching what's typed after "@".
  Widget _mentionList() {
    final list = _suggestions();
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.bottomCenter,
      child: list.isEmpty
          ? const SizedBox(width: double.infinity)
          : Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.border))),
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 4), children: [
                for (final u in list)
                  ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    leading: u['id'] == -1
                        ? IconBadge(Icons.campaign_rounded, color: _theme.accent, size: 34, filled: true)
                        : Avatar.of(u, size: 34),
                    title: Text(u['id'] == -1 ? '@everyone' : u['name'], style: T.body.copyWith(fontWeight: FontWeight.w700)),
                    subtitle: u['id'] == -1 ? Text('Notify everyone in ${widget.groupName}', style: T.cap) : null,
                    onTap: () => _pickMention(u),
                  ),
              ]),
            ),
    );
  }

  /// Message text with @mentions picked out, like WhatsApp.
  Widget _richBody(Map<String, dynamic> m, {bool jumbo = false}) {
    final body = (m['body'] ?? '').toString();
    final style = jumbo ? const TextStyle(fontSize: 44, height: 1.15) : T.body.copyWith(fontSize: 14.5);
    final tags = <String>{
      for (final x in (m['mentions'] as List? ?? [])) '@${x['name']}',
      if ((m['mentions'] as List? ?? []).isNotEmpty) '@everyone',
    };
    final linkColor = _theme.key == 'classic' ? C.chat : _theme.ink;
    if (tags.isEmpty) return linkified(body, style, linkColor);
    final re = RegExp(tags.map(RegExp.escape).join('|'));
    final spans = <InlineSpan>[];
    var i = 0;
    for (final hit in re.allMatches(body)) {
      if (hit.start > i) spans.addAll(linkSpans(body.substring(i, hit.start), linkColor));
      spans.add(TextSpan(
        text: hit.group(0),
        style: TextStyle(color: _theme.key == 'classic' ? C.chat : _theme.ink, fontWeight: FontWeight.w800),
      ));
      i = hit.end;
    }
    if (i < body.length) spans.addAll(linkSpans(body.substring(i), linkColor));
    return Text.rich(TextSpan(style: style, children: spans));
  }

  Widget _newMessagesLine() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          const Expanded(child: Divider(color: C.accent)),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(20)),
            child: Text('New messages', style: T.cap.copyWith(color: C.accentInk, fontWeight: FontWeight.w700, fontSize: 12)),
          ),
          const Expanded(child: Divider(color: C.accent)),
        ]),
      );

  Widget _pendingBubble(_PendingMsg p) => Align(
        alignment: Alignment.centerRight,
        child: p.sticker != null || p.gif != null
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  p.gif != null ? GifView(p.gif!, opacity: 0.7) : Opacity(opacity: 0.7, child: StickerArt(p.sticker!)),
                  p.failed
                      ? TextButton(onPressed: () => _deliver(p), child: Text('Not sent · tap to retry', style: T.cap.copyWith(color: C.errInk, fontSize: 12)))
                      : Text('Sending…', style: T.cap.copyWith(fontSize: 12)),
                ]),
              )
            : Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _theme.bubble.withValues(alpha: 0.6),
            borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(5)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(p.body, style: T.body.copyWith(fontSize: 14.5)),
            const SizedBox(height: 2),
            p.failed
                ? InkWell(
                    onTap: () => _deliver(p),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.error_outline, size: 14, color: C.errInk),
                      const SizedBox(width: 4),
                      Text('Not sent · tap to retry', style: T.cap.copyWith(color: C.errInk, fontSize: 12)),
                    ]),
                  )
                : Text('Sending…', style: T.cap.copyWith(fontSize: 12)),
          ]),
        ),
      );

  /// "Today", "Yesterday", "Monday", or the date, between days.
  Widget _dayChip(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final label = diff == 0
        ? 'Today'
        : diff == 1
            ? 'Yesterday'
            : diff < 7
                ? weekdays[day.weekday - 1]
                : '${day.day} ${months[day.month - 1]}${day.year == now.year ? '' : ' ${day.year}'}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: _theme.dark ? Colors.black.withValues(alpha: 0.35) : _theme.scene != null || C.dark ? C.surface.withValues(alpha: 0.8) : _theme.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(label,
              style: T.cap.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _theme.dark ? Colors.white.withValues(alpha: 0.9) : C.dark ? _theme.ink : Color.lerp(_theme.accent, Colors.black, 0.35))),
        ),
      ),
    );
  }

  Widget _message(Map<String, dynamic> m) {
    final kind = m['kind'];
    if (kind == 'SYSTEM') {
      // Events ("You created Trip", calls) as soft pills in the middle, like WhatsApp.
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 28),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: C.surface.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(12), boxShadow: S.card),
            child: Text(m['body'] ?? '', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 12.5, color: C.text3)),
          ),
        ),
      );
    }
    if (m['effect'] is String && m['deleted'] != true) {
      final e = m['effect'] as String;
      final who = m['mine'] == true ? 'You' : firstName(m['sender']);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
        child: Center(
          child: Material(
            color: const Color(0xFF1B1F3A),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _stage.currentState?.play(e),
              onLongPress: () => _actions(m),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(Extras.effectEmoji[e] ?? '✨', style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('$who ${(m['body'] as String? ?? '').replaceFirst(RegExp(r'^\S+\s'), '')}',
                        style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.replay_rounded, size: 15, color: Extras.gold),
                ]),
              ),
            ),
          ),
        ),
      );
    }
    if (m['nudge'] is String && m['deleted'] != true) {
      final mine = m['mine'] == true;
      return _cardWrap(
        m,
        Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 290),
            padding: const EdgeInsets.fromLTRB(14, 12, 16, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1B1F3A), Color(0xFF3A2147)]),
              boxShadow: [BoxShadow(color: const Color(0xFF3A2147).withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('👋', style: TextStyle(fontSize: 16)),
                const SizedBox(width: 6),
                Text(mine ? 'YOU SENT A NUDGE' : '${firstName(m['sender']).toUpperCase()} NUDGED YOU',
                    style: T.lab.copyWith(color: Extras.gold, fontSize: 10.5, letterSpacing: 1.1)),
              ]),
              const SizedBox(height: 8),
              Text((m['body'] as String? ?? '').replaceFirst('👋 ', ''), style: T.t2.copyWith(color: Colors.white, fontSize: 18, height: 1.25)),
            ]),
          ),
        ),
      );
    }
    if (m['deleted'] == true) {
      return _bubbleFrame(m, Text(kind == 'TEXT' || kind == 'IMAGE' ? 'Message deleted' : 'Card removed from chat', style: T.cap.copyWith(fontStyle: FontStyle.italic)));
    }
    if (m['blockedSender'] == true) {
      return _bubbleFrame(m, Text('Message from someone you blocked', style: T.cap.copyWith(fontStyle: FontStyle.italic)));
    }
    if (m['poll'] != null) {
      return _cardWrap(
          m,
          Align(
              alignment: m['mine'] == true ? Alignment.centerRight : Alignment.centerLeft,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: ChatPollCard(key: ValueKey('poll-${m['poll']['id']}'), poll: m['poll'], canManage: _iManage, onChanged: _load, accent: _theme.ink))));
    }
    if (m['game'] != null) return _cardWrap(m, Align(alignment: m['mine'] == true ? Alignment.centerRight : Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340), child: ChatGameCard(game: m['game'], onChanged: _load))));
    if (kind == 'PLAN' && m['plan'] != null) return _cardWrap(m, ChatPlanCard(plan: m['plan'], onChanged: _load));
    if (kind == 'EXPENSE' && m['expense'] != null) return _cardWrap(m, ChatExpenseCard(expense: m['expense']));
    if (kind == 'EXPENSE' || kind == 'PLAN') return const SizedBox.shrink();
    final bubble = _bubbleFrame(m, null);
    if (widget.readOnly || m['id'] == null) return bubble;
    return SwipeToReply(
      onReply: () {
        setState(() => replyTo = m);
        focus.requestFocus();
      },
      child: bubble,
    );
  }

  Widget _cardWrap(Map<String, dynamic> m, Widget card) => Semantics(
        customSemanticsActions: {CustomSemanticsAction(label: 'More actions'): () => _actions(m)},
        child: GestureDetector(
          onLongPress: () => _actions(m),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: card),
        ),
      );

  Widget _bubbleFrame(Map<String, dynamic> m, Widget? override) {
    final mine = m['mine'] == true;
    final reactions = (m['reactions'] as List?) ?? [];
    final sticker = override == null ? NepaliSticker.byKey(m['sticker']) : null;
    // Stickers and emoji-only messages stand on their own, without a bubble, like WhatsApp.
    final gif = override == null && m['gif'] is String ? m['gif'] as String : null;
    final bare = sticker != null || (gif != null && m['replyTo'] == null) || (override == null && m['kind'] == 'TEXT' && m['replyTo'] == null && m['story'] == null && isJumboEmoji(m['body']));
    final atMe = m['mentionsMe'] == true && !mine;
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
      padding: bare ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2) : const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: bare
          ? null
          : BoxDecoration(
        color: mine ? _theme.bubble : atMe ? C.tint(_theme.accent, 0.1) : C.raised,
        border: atMe ? Border.all(color: _theme.ink.withValues(alpha: 0.45), width: 1.2) : null,
        // A small "tail" corner on the sender's side.
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(mine ? 18 : 5),
          bottomRight: Radius.circular(mine ? 5 : 18),
        ),
        boxShadow: mine ? null : S.card,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        // Names only in groups: in a one-to-one chat it's obvious who wrote it (like WhatsApp).
        if (!mine && m['sender'] != null && !widget.direct)
          Row(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: m['sender']?['id'] == null ? null : () => context.push('/people/${m['sender']['id']}'),
              child: Text(firstName(m['sender']), style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.person(m['sender']?['name']?.toString()))),
            ),
            if (m['sender']?['official'] == true || m['sender']?['verified'] == true)
              const Padding(padding: EdgeInsets.only(left: 3), child: VerifiedTick(size: 14)),
            if (_newFrom != null && (m['id'] as num) >= _newFrom!) ...[
              const SizedBox(width: 6),
              Container(width: 7, height: 7, decoration: const BoxDecoration(color: C.accent, shape: BoxShape.circle)),
            ],
          ]),
        if (m['replyTo'] != null)
          Container(
            margin: const EdgeInsets.only(top: 2, bottom: 4),
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: C.person(m['replyTo']['sender']?.toString()), width: 3))),
            child: Text('${m['replyTo']['sender']}: ${m['replyTo']['snippet']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap),
          ),
        if (m['story'] != null) _StoryRef(story: m['story'], mine: mine, reaction: isJumboEmoji(m['body'])),
        if (override != null)
          override
        else if (sticker != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: StickerArt(sticker))
        else if (gif != null)
          Padding(padding: const EdgeInsets.only(top: 2), child: GifView(gif))
        else if (m['kind'] == 'VIDEO' && m['imageFileId'] != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(width: 240, child: PostVideo(api: api, videoFileId: m['imageFileId'], maxHeight: 320)),
            ),
          ),
          if (m['body'] != null && m['body'] != '🎥 Video') Padding(padding: const EdgeInsets.only(top: 4), child: _richBody(m)),
        ]
        else if (m['kind'] == 'VOICE' && m['imageFileId'] != null)
          VoiceBubble(
            url: api.fileUrl(m['imageFileId']),
            headers: api.authHeaders,
            seconds: (m['mediaSeconds'] as num?)?.toInt(),
            accent: _theme.ink,
            avatar: mine ? null : m['sender'],
          )
        else if (m['kind'] == 'IMAGE' && m['imageFileId'] != null)
          Semantics(
            button: true,
            label: 'Photo. Tap to view full screen',
            child: GestureDetector(
              onTap: () => openPhoto(context, api.fileUrl(m['imageFileId']),
                  headers: api.authHeaders,
                  title: mine ? 'You' : '${m['sender']?['name'] ?? ''}',
                  subtitle: fmtAgo(m['createdAt'])),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                // The photo's own shape (up to a tall portrait), not a fixed crop.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320, minHeight: 80),
                  child: Image.network(api.fileUrl(m['imageFileId']), headers: api.authHeaders, width: 240, fit: BoxFit.cover,
                      errorBuilder: (c, e, s) => Text('Photo unavailable', style: T.cap)),
                ),
              ),
            ),
          )
        else ...[
          _richBody(m, jumbo: bare),
          if (m['kind'] == 'TEXT' && firstLinkIn(m['body']) != null) LinkPreviewCard(url: firstLinkIn(m['body'])!, accent: _theme.ink),
        ],
        const SizedBox(height: 2),
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (m['pinned'] == true) Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.push_pin, size: 12, color: C.text2)),
          Text('${fmtClock(m['createdAt'])}${m['edited'] == true ? ' · edited' : ''}', style: T.cap.copyWith(fontSize: 11.5)),
          if (mine) _ticks(m),
        ]),
      ]),
    );
    return Semantics(
      customSemanticsActions: {CustomSemanticsAction(label: 'Reply, react or more'): () => _actions(m)},
      child: GestureDetector(
        onLongPress: m['deleted'] == true ? null : () => _actions(m),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
            // In groups, each person's picture sits beside their message, so faces are easy to follow.
            if (!mine && !widget.direct && m['sender'] != null)
              Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                GestureDetector(
                  onTap: m['sender']?['id'] == null ? null : () => context.push('/people/${m['sender']['id']}'),
                  child: Avatar.of(m['sender'], size: 30),
                ),
                const SizedBox(width: 6),
                Flexible(child: bubble),
              ])
            else
              bubble,
            if (reactions.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: 2, left: !mine && !widget.direct && m['sender'] != null ? 36 : 0),
                child: Wrap(spacing: 4, children: [
                  for (final r in reactions)
                    InkWell(
                      onTap: () => showWhoReacted(context, reactions: reactions, initial: null, onRemove: (e) async {
                        await api.post('/api/messages/${m['id']}/reactions', {'emoji': e});
                        _load();
                      }),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: r['mine'] == true ? C.accentSoft : C.raised,
                          border: Border.all(color: C.border),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('${r['emoji']} ${r['count']}', style: T.cap.copyWith(fontSize: 12)),
                      ),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Who reacted to a message, per emoji (like other chat apps). Your own reaction can be removed from here.
Future<void> showWhoReacted(BuildContext context, {required List reactions, String? initial, required Future<void> Function(String emoji) onRemove}) {
  final all = <(String, Map)>[
    for (final r in reactions)
      for (final p in ((r['by'] as List?) ?? const [])) ('${r['emoji']}', Map.from(p as Map)),
  ];
  final total = reactions.fold<int>(0, (n, r) => n + ((r['count'] as num?)?.toInt() ?? 0));
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    backgroundColor: C.surface,
    builder: (c) {
      var tab = initial;
      return StatefulBuilder(builder: (c, set) {
        final shown = tab == null ? all : all.where((e) => e.$1 == tab).toList();
        Widget chip(String? emoji, String label) {
          final on = tab == emoji;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(label),
              selected: on,
              showCheckmark: false,
              onSelected: (_) => set(() => tab = emoji),
            ),
          );
        }

        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Reactions', style: T.t2),
            ),
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
                chip(null, 'All $total'),
                for (final r in reactions) chip('${r['emoji']}', '${r['emoji']} ${r['count']}'),
              ]),
            ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text('Update the app to see who reacted.', style: T.cap),
              ),
            Flexible(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 4, 8, 12), children: [
                for (final (emoji, p) in shown)
                  ListTile(
                    leading: p['user'] != null ? Avatar.of(p['user'], size: 40) : const CircleAvatar(child: Icon(Icons.person)),
                    title: Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w600)),
                    subtitle: p['name'] == 'You' ? Text('Tap to remove', style: T.cap) : null,
                    trailing: Text(emoji, style: const TextStyle(fontSize: 24)),
                    onTap: p['name'] == 'You'
                        ? () async {
                            Navigator.pop(c);
                            await onRemove(emoji);
                          }
                        : null,
                  ),
              ]),
            ),
          ]),
        );
      });
    },
  );
}

/// Nepali stickers and emoji, shown where the keyboard was. Stickers send straight away; emoji go into the text.
class _EmojiPanel extends StatefulWidget {
  const _EmojiPanel({required this.onSticker, required this.onGif, required this.onEmoji, required this.accent});
  final ValueChanged<NepaliSticker> onSticker;
  final ValueChanged<String> onGif;
  final ValueChanged<String> onEmoji;
  final Color accent;

  @override
  State<_EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<_EmojiPanel> {
  int tab = 0; // 0 = stickers, 1 = GIFs, then each emoji group

  @override
  Widget build(BuildContext context) {
    final tabs = [('🎁', 'Stickers'), ('🎞️', 'GIF'), for (final (icon, label, _) in nepaliEmoji) (icon, label)];
    return Container(
      height: tab == 1 ? 340 : 290,
      decoration: BoxDecoration(border: Border(top: BorderSide(color: C.border))),
      child: Column(children: [
        SizedBox(
          height: 46,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), children: [
            for (var i = 0; i < tabs.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  avatar: Text(tabs[i].$1, style: const TextStyle(fontSize: 16)),
                  label: Text(tabs[i].$2),
                  labelStyle: T.cap.copyWith(fontWeight: FontWeight.w700, color: tab == i ? Colors.white : C.text3),
                  selectedColor: widget.accent,
                  selected: tab == i,
                  onSelected: (_) => setState(() => tab = i),
                ),
              ),
          ]),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: tab == 0
                ? GridView.count(
                    key: const ValueKey('stickers'),
                    crossAxisCount: 3,
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.05,
                    children: [
                      // Your own Buddy's moods first (or a way to pick one)
                      if (Buddies.pick.value case final bp?)
                        for (final (mood, _, _) in Buddies.moods)
                          Pressable(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => widget.onSticker(NepaliSticker.buddy(bp.char, mood)),
                              child: Center(child: BuddyImage(bp.char, mood, size: 96)),
                            ),
                          )
                      else
                        Pressable(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () async {
                              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BuddyStudioScreen(stickersOnly: true)));
                              if (mounted) setState(() {});
                            },
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              BuddyImage('momo', 'wink', size: 64),
                              Text('Your Buddy', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.accent)),
                            ]),
                          ),
                        ),
                      for (final st in NepaliSticker.all)
                        Pressable(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => widget.onSticker(st),
                            child: Center(child: StickerArt(st, size: 100)),
                          ),
                        ),
                    ],
                  )
                : tab == 1
                ? GifPanel(key: const ValueKey('gifs'), onGif: widget.onGif, accent: widget.accent)
                : GridView.count(
                    key: ValueKey('emoji$tab'),
                    crossAxisCount: 8,
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                    children: [
                      for (final e in nepaliEmoji[tab - 2].$3)
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => widget.onEmoji(e),
                          child: Center(child: Text(e, style: const TextStyle(fontSize: 27))),
                        ),
                    ],
                  ),
          ),
        ),
      ]),
    );
  }
}

/// Plan card in chat: what, when, where, who, and RSVP right there.
class ChatPlanCard extends StatefulWidget {
  const ChatPlanCard({super.key, required this.plan, this.onChanged});
  final Map plan;
  final VoidCallback? onChanged;

  @override
  State<ChatPlanCard> createState() => _ChatPlanCardState();
}

class _ChatPlanCardState extends State<ChatPlanCard> {
  String? rsvp;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final status = p['status'];
    final open = status == 'PLANNED' || status == 'ACTIVE';
    final my = rsvp ?? p['myRsvp'];
    return AppCard(accent: C.plans, onTap: () => context.push('/outings/${p['id']}'), semanticLabel: 'Plan ${p['title']}', children: [
      Row(children: [
        const IconBadge(Icons.celebration_rounded, color: C.plans, size: 30),
        const SizedBox(width: 8),
        Expanded(child: Text('Plan · by ${firstName(p['organiser'])}', style: T.cap.copyWith(color: C.plans, fontWeight: FontWeight.w800))),
        if (status == 'CANCELLED') const Tag('Cancelled', tone: Tone.err) else Tag('${p['goingCount']} going', color: C.groups, icon: Icons.people_alt_rounded),
      ]),
      Text(p['title'], style: T.t2),
      Text('${fmtRange(p['startAt'], p['endAt'])}${p['location'] != null ? ' · ${p['location']}' : ''}', style: T.cap),
      if (open)
        Seg<String>(
          options: const [('GOING', 'Going'), ('MAYBE', 'Maybe'), ('NOT_GOING', 'Not going')],
          value: my == 'INVITED' ? null : my,
          color: my == 'NOT_GOING' ? const Color(0xFF667085) : my == 'MAYBE' ? C.wait : C.owed,
          onChanged: busy
              ? null
              : (v) async {
                  setState(() {
                    busy = true;
                    rsvp = v;
                  });
                  try {
                    await apiOf(context).post('/api/outings/${p['id']}/rsvp', {'response': v});
                    widget.onChanged?.call();
                  } catch (e) {
                    if (mounted) {
                      setState(() => rsvp = null);
                      showErr(context, e);
                    }
                  } finally {
                    if (mounted) setState(() => busy = false);
                  }
                },
        ),
    ]);
  }
}

/// Bill card in chat: title, payer, total, my share, status and the one action that fits me.
class ChatExpenseCard extends StatelessWidget {
  const ChatExpenseCard({super.key, required this.expense});
  final Map expense;

  @override
  Widget build(BuildContext context) {
    final e = expense;
    final role = e['myRole'];
    final me = e['me'] as Map?;
    final ps = e['payerSummary'] as Map?;
    String label;
    Widget? tag;
    String cta;
    if (e['status'] == 'VOIDED') {
      label = 'Removed';
      tag = const Tag('Removed');
      cta = 'View';
    } else if (e['status'] == 'AWAITING_PAYER_APPROVAL') {
      label = 'Awaiting payer approval';
      tag = const Tag('Awaiting payer approval', tone: Tone.wait);
      cta = role == 'PAYER' ? 'Review and accept' : 'View';
    } else if (role == 'PAYER' && ps != null) {
      label = 'Bill · paid by you';
      tag = ps['outstanding'] == 0 ? const Tag('All paid', tone: Tone.ok) : Tag('${npr(ps['outstanding'])} not paid', tone: Tone.wait);
      cta = 'See who paid';
    } else if (me != null) {
      label = 'Bill · paid by ${firstName(e['payer'])}';
      final available = me['available'] as num;
      final pending = me['pending'] as num;
      if (me['state'] == 'SETTLED') {
        tag = const Tag('Paid', tone: Tone.ok);
        cta = 'See payment';
      } else if (available > 0) {
        tag = Tag('Your share ${npr(me['share'])}');
        cta = (me['confirmed'] as num) == 0 && pending == 0 ? 'Review share' : 'Pay ${npr(available)}';
      } else {
        tag = const Tag('Waiting to be confirmed', tone: Tone.wait);
        cta = 'View pending payment';
      }
    } else {
      label = 'Bill · paid by ${firstName(e['payer'])}';
      cta = 'View';
    }
    return AppCard(accent: C.owe, semanticLabel: 'Bill ${e['title']}', children: [
      Row(children: [
        const IconBadge(Icons.receipt_long_rounded, color: C.owe, size: 30),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: T.cap.copyWith(color: C.oweInk, fontWeight: FontWeight.w800))),
        if (tag != null) Flexible(child: tag),
      ]),
      Row(children: [
        Expanded(child: Text(e['title'], style: T.t2)),
        Text(npr(e['total']), style: T.amt.copyWith(fontSize: 16)),
      ]),
      if (e['reviewFlag'] == 'NEEDS_REVIEW') const Tag('Needs review', tone: Tone.wait, icon: Icons.help_outline),
      SizedBox(height: 48, child: Btn(cta, kind: BtnKind.secondary, onPressed: () => context.push('/expenses/${e['id']}'))),
    ]);
  }
}

/// "Milan is typing…" with three bouncing dots, at the bottom of the chat.
class _TypingBubble extends StatefulWidget {
  const _TypingBubble({required this.names, required this.group});
  final List<String> names;
  final bool group;

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final who = widget.names.length == 1 ? widget.names.first : widget.names.length == 2 ? widget.names.join(' and ') : '${widget.names.length} people';
    return Semantics(
      liveRegion: true,
      label: '$who ${widget.names.length == 1 ? 'is' : 'are'} typing',
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(top: 4, bottom: 6),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomRight: Radius.circular(18), bottomLeft: Radius.circular(5)),
            boxShadow: S.card,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.group) ...[
              Text(who, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.person(who))),
              const SizedBox(width: 8),
            ],
            AnimatedBuilder(
              animation: c,
              builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 3; i++)
                  Transform.translate(
                    offset: Offset(0, -4 * _bounce((c.value - i * 0.18) % 1)),
                    child: Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(color: C.text2.withValues(alpha: 0.4 + 0.6 * _bounce((c.value - i * 0.18) % 1)), shape: BoxShape.circle),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  static double _bounce(double t) => t < 0.3 ? (t / 0.3) : t < 0.6 ? 1 - (t - 0.3) / 0.3 : 0;
}



/// A message sent from a story: a small preview of that story, or a note once it has expired.
class _StoryRef extends StatelessWidget {
  const _StoryRef({required this.story, required this.mine, required this.reaction});
  final Map story;
  final bool mine;
  final bool reaction;

  @override
  Widget build(BuildContext context) {
    final api = apiOf(context);
    final available = story['available'] == true;
    final label = reaction
        ? (mine ? 'You reacted to their story' : 'Reacted to your story')
        : (mine ? 'You replied to their story' : 'Replied to your story');
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 6),
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Container(
          width: 3,
          height: available ? 84 : 20,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(color: C.community, borderRadius: BorderRadius.circular(2)),
        ),
        if (available)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 48,
              height: 84,
              child: story['mediaType'] == 'VIDEO'
                  ? Stack(fit: StackFit.expand, children: [
                      const ColoredBox(color: Colors.black87),
                      if (story['overlayFileId'] != null) Image.network(api.fileUrl(story['overlayFileId']), headers: api.authHeaders, fit: BoxFit.cover, errorBuilder: (c, e, s) => const SizedBox()),
                      const Center(child: Icon(Icons.play_arrow_rounded, color: Colors.white)),
                    ])
                  : Image.network(api.fileUrl(story['fileId']), headers: api.authHeaders, fit: BoxFit.cover, cacheWidth: 120,
                      errorBuilder: (c, e, s) => ColoredBox(color: C.neutralBg)),
            ),
          ),
        if (available) const SizedBox(width: 8),
        Flexible(
          child: Text(available ? label : '$label · no longer available',
              style: T.cap.copyWith(fontSize: 12, fontStyle: FontStyle.italic, color: C.text2)),
        ),
      ]),
    );
  }
}


/// Drag a message to the right to reply, like WhatsApp: a reply arrow fades in, the phone ticks once at the
/// point where letting go will reply, and the bubble springs back.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.child, required this.onReply});
  final Widget child;
  final VoidCallback onReply;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> with SingleTickerProviderStateMixin {
  static const _trigger = 64.0;
  static const _max = 90.0;
  late final AnimationController back = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  double dx = 0;
  bool armed = false;

  @override
  void initState() {
    super.initState();
    back.addListener(() => setState(() => dx = dx * (1 - back.value)));
  }

  @override
  void dispose() {
    back.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    back.stop();
    // Rightwards only, with more resistance the further it goes.
    final next = (dx + d.delta.dx * (1 - dx / (_max * 1.4))).clamp(0.0, _max);
    final nowArmed = next >= _trigger;
    if (nowArmed && !armed) HapticFeedback.selectionClick();
    setState(() {
      dx = next;
      armed = nowArmed;
    });
  }

  void _end([DragEndDetails? _]) {
    if (armed) widget.onReply();
    armed = false;
    back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = (dx / _trigger).clamp(0.0, 1.0);
    return Semantics(
      customSemanticsActions: {CustomSemanticsAction(label: 'Reply'): widget.onReply},
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: _end,
        onHorizontalDragCancel: _end,
        child: Stack(alignment: Alignment.centerLeft, children: [
          Positioned(
            left: 10,
            child: Opacity(
              opacity: t,
              child: Transform.scale(
                scale: 0.6 + 0.4 * t,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.95), shape: BoxShape.circle, boxShadow: S.card),
                  child: Icon(Icons.reply_rounded, size: 19, color: C.text2),
                ),
              ),
            ),
          ),
          // Full width, so my messages stay on the right (the Stack would otherwise hug the left edge).
          Transform.translate(offset: Offset(dx, 0), child: SizedBox(width: double.infinity, child: widget.child)),
        ]),
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/review_prompt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/ads.dart';

/// Games: shared pieces. A [GameHost] holds one game's state, on this phone only (against the computer) or shared
/// with friends through the server (each move is a new state with a version, so two phones never overwrite each other).

const botNames = {'easy': 'Kanchha', 'medium': 'Saathi', 'hard': 'Guru'};
const tableBots = ['Tenzing', 'Maya', 'Hari'];
const levelLabel = {'easy': 'Easy', 'medium': 'Medium', 'hard': 'Hard'};
const levelColor = {'easy': Color(0xFF12B76A), 'medium': Color(0xFF2F6BFF), 'hard': Color(0xFFE5484D)};
final rng = math.Random();

class Seat {
  Seat(this.i, Map s)
      : userId = (s['userId'] as num?)?.toInt(),
        user = s['user'] as Map?,
        bot = s['bot'] as String?,
        open = s['open'] == true,
        pending = s['pending'] == true,
        localName = s['name'] as String?;
  final int i;
  final int? userId;
  final Map? user;
  final String? bot;
  final bool open;
  final bool pending;
  final String? localName;

  bool get isBot => bot != null;
  bool get isHuman => userId != null || localName != null;

  String get name {
    if (localName != null) return localName!;
    if (user != null) return (user!['name'] as String? ?? 'Friend').split(' ').first;
    if (bot != null) return tableBots[i % 3];
    return 'Open seat';
  }
}

class GameHost extends ChangeNotifier {
  /// A game on this phone: seat 0 is you, the rest are the computer.
  GameHost.local({required this.kind, required List<Map> seats, required Map<String, dynamic> state, this.config = const {}, this.mySeat = 0})
      : online = false,
        api = null,
        status = 'ACTIVE',
        seats = [for (var i = 0; i < seats.length; i++) Seat(i, seats[i])],
        state = state;

  GameHost.online(Api this.api, Map view)
      : online = true,
        kind = view['kind'],
        config = Map<String, dynamic>.from(view['config'] ?? {}),
        seats = const [],
        state = const {},
        mySeat = -1,
        status = 'OPEN' {
    apply(view);
    _listen();
  }

  final Api? api;
  final bool online;
  final String kind;
  Map<String, dynamic> config;
  List<Seat> seats;
  Map<String, dynamic> state;
  int mySeat;
  String status;
  List<int> winners = const [];
  int version = 0;
  /// Chat and reactions during the game (the last few lines; kept by the server for the moment only).
  List<Map> talk = const [];
  /// A quick match with a stranger: only preset phrases and reactions.
  bool publicMatch = false;
  int? gameId;
  int? groupId;
  int? createdBy;
  int serverOffset = 0;
  bool _alive = true;
  Timer? _botTimer;
  String? error;

  int get now => DateTime.now().millisecondsSinceEpoch + serverOffset;
  bool get over => status == 'DONE' || status == 'CANCELLED';
  bool get active => status == 'ACTIVE';

  /// The lowest seated person runs the computer's turns, so only one phone does; others step in if it goes quiet.
  bool get iRunBots {
    if (!online) return true;
    final first = seats.indexWhere((s) => s.userId != null && !s.pending);
    return first == mySeat;
  }

  void apply(Map view) {
    gameId = (view['id'] as num).toInt();
    groupId = (view['groupId'] as num?)?.toInt();
    createdBy = (view['createdBy'] as num?)?.toInt();
    status = view['status'] as String;
    seats = [for (final s in (view['seats'] as List)) Seat((s['seat'] as num).toInt(), s as Map)];
    mySeat = (view['mySeat'] as num?)?.toInt() ?? -1;
    winners = [for (final w in (view['winners'] as List? ?? [])) (w as num).toInt()];
    version = (view['version'] as num?)?.toInt() ?? version;
    config = Map<String, dynamic>.from(view['config'] ?? config);
    if (view['state'] is Map) state = Map<String, dynamic>.from(view['state']);
    if (view['talk'] is List) talk = [for (final t in view['talk'] as List) t as Map];
    publicMatch = view['publicMatch'] == true;
    if (view['serverNow'] != null) serverOffset = (view['serverNow'] as num).toInt() - DateTime.now().millisecondsSinceEpoch;
    if (_alive) notifyListeners();
  }

  Future<void> _listen() async {
    while (_alive) {
      try {
        final r = await api!.longGet('/api/games/$gameId/wait', {'since': version});
        if (!_alive) return;
        if (r is Map && r['unchanged'] != true) {
          error = null;
          apply(r);
        }
        if (over) {
          // Keep the last state on screen; nothing more will change.
          return;
        }
      } catch (_) {
        if (!_alive) return;
        error = 'Reconnecting…';
        notifyListeners();
        await Future.delayed(const Duration(seconds: 3));
      }
    }
  }

  Future<void> reload() async {
    if (!online) return;
    apply(await api!.get('/api/games/$gameId'));
  }

  /// Saves the next state. Online, it shows straight away and is sent; if someone moved first, the game reloads.
  Future<bool> commit(Map<String, dynamic> next, {bool done = false, List<int> winners = const [], int? notifyUserId, String? notifyText}) async {
    state = next;
    if (done) {
      status = 'DONE';
      this.winners = winners;
    }
    notifyListeners();
    if (!online) return true;
    try {
      final r = await api!.post('/api/games/$gameId/move', {
        'version': version,
        'state': next,
        if (done) 'done': true,
        if (done) 'winners': winners,
        if (notifyUserId != null) 'notifyUserId': notifyUserId,
        if (notifyText != null) 'notifyText': notifyText,
      });
      apply(r);
      return true;
    } catch (e) {
      try {
        await reload();
      } catch (_) {}
      return false;
    }
  }

  /// Says something at the table: a reaction emoji and/or a line (strangers: one of the phrases).
  Future<void> say({String? text, String? emoji}) async {
    if (!online) return _sayLocal(text: text, emoji: emoji);
    if (gameId == null) return;
    final r = await api!.post('/api/games/$gameId/say', {'text': ?text, 'emoji': ?emoji});
    if (r is Map && r['talk'] is List) {
      talk = [for (final t in r['talk'] as List) t as Map];
      if (_alive) notifyListeners();
    }
  }

  int _talkId = 0;
  final _rng = math.Random();

  /// Against the computer: what you say shows at the table, and a computer player answers like a friendly opponent.
  void _sayLocal({String? text, String? emoji}) {
    talk = [...talk, {'id': ++_talkId, 'seat': mySeat, 'text': ?text, 'emoji': ?emoji}];
    if (talk.length > 30) talk = talk.sublist(talk.length - 30);
    if (_alive) notifyListeners();
    final bots = [for (var i = 0; i < seats.length; i++) if (i != mySeat) i];
    if (bots.isEmpty) return;
    final seat = bots[_rng.nextInt(bots.length)];
    final (rText, rEmoji) = _botReply(text, emoji);
    Future.delayed(Duration(milliseconds: 900 + _rng.nextInt(1300)), () {
      if (!_alive) return;
      talk = [...talk, {'id': ++_talkId, 'seat': seat, 'text': ?rText, 'emoji': ?rEmoji}];
      notifyListeners();
    });
  }

  (String?, String?) _botReply(String? text, String? emoji) {
    String pick(List<String> l) => l[_rng.nextInt(l.length)];
    final t = (text ?? '').toLowerCase();
    if (t.contains('hi') || t.contains('namaste') || t.contains('hello')) return (pick(['Namaste 🙏', 'Hi 👋', 'Hello! Ready?']), null);
    if (t.contains('luck')) return (pick(['You too! 🤝', 'Thanks, you\'ll need it 😎']), null);
    if (t.contains('nice') || t.contains('well played') || t.contains('gg')) return (pick(['Thanks! 😊', 'GG 🤝', 'You too 👏']), null);
    if (t.contains('hurry') || t.contains('your turn')) return (pick(['Okay okay 😅', 'Thinking… 🤔', 'Patience! 😄']), null);
    if (t.contains('oops') || t.contains('close')) return (null, pick(['😂', '😅', '😎']));
    if (t.contains('rematch')) return ('Any time! 🔥', null);
    if (t.contains('bye')) return ('Bye 👋 come back soon', null);
    switch (emoji) {
      case '😂' || '😅': return (null, pick(['😂', '😎', '😜']));
      case '😡': return (pick(['Easy, it\'s just a game 😄', 'Hehe 😇']), null);
      case '😢': return (pick(['Don\'t give up! 💪', 'You can still win']), null);
      case '🔥' || '👏' || '🎉': return (null, pick(['😎', '🙏', '🔥']));
      case '❤️' || '🤝' || '🙏': return (null, pick(['❤️', '🤝', '🙏']));
      case '😎': return (null, pick(['😏', '😂', '😤']));
    }
    if (emoji != null) return (null, pick(['😄', '😮', '😎']));
    return (pick(['Haha 😄', 'Hmm 🤔', 'Let\'s see 😎', 'Okay!']), null);
  }

  /// Runs the computer's turn after [delay] (longer if another phone should be doing it).
  void scheduleBot(Duration delay, void Function() run) {
    _botTimer?.cancel();
    final wait = iRunBots ? delay : delay + const Duration(seconds: 7);
    final at = version;
    _botTimer = Timer(wait, () {
      if (!_alive || over) return;
      if (online && version != at) return;
      run();
    });
  }

  void cancelBot() => _botTimer?.cancel();

  String seatName(int i) {
    if (i == mySeat) return 'You';
    // In chess the computer goes by its level's name (Kanchha, Saathi, Guru).
    if (kind == 'CHESS' && seats[i].isBot) return botNames[seats[i].bot] ?? 'Computer';
    return seats[i].name;
  }

  @override
  void dispose() {
    _alive = false;
    _botTimer?.cancel();
    super.dispose();
  }
}

/// The computer's face: a clean badge, never a made-up person.
/// A computer player: a quiet slate monogram with a thin ring in its level's colour.
class BotAvatar extends StatelessWidget {
  const BotAvatar({super.key, required this.level, this.size = 36, this.name});
  final String level;
  final double size;
  final String? name;

  @override
  Widget build(BuildContext context) {
    final c = levelColor[level] ?? C.groups;
    final letter = (name == null || name!.isEmpty) ? 'C' : name![0].toUpperCase();
    // Each computer player gets its own muted colour (by name), so the table doesn't look like three clones.
    const faces = [
      [Color(0xFFB0644A), Color(0xFF7A3E2C)], // terracotta
      [Color(0xFF3F8A82), Color(0xFF235650)], // teal
      [Color(0xFF7D5A94), Color(0xFF4E3561)], // plum
      [Color(0xFF8A8A4A), Color(0xFF55552B)], // olive
      [Color(0xFF4E6E9E), Color(0xFF2F4567)], // slate blue
    ];
    final face = faces[(name ?? 'C').codeUnits.fold<int>(0, (a, b) => a + b) % faces.length];
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.035),
      decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.55)),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: face, begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        alignment: Alignment.center,
        child: Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42, height: 1)),
      ),
    );
  }
}

class SeatAvatar extends StatelessWidget {
  const SeatAvatar(this.seat, {super.key, this.size = 36, this.me});
  final Seat seat;
  final double size;
  final Map? me;

  @override
  Widget build(BuildContext context) {
    if (seat.user != null) return Avatar.of(seat.user, size: size);
    if (seat.localName != null && me != null) return Avatar.of(me, size: size);
    if (seat.bot != null) return BotAvatar(level: seat.bot!, size: size, name: seat.name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.inputBorder, width: 1.5), color: C.surface),
      child: Icon(Icons.person_add_alt_1_rounded, size: size * 0.48, color: C.text2),
    );
  }
}

/// Your profile in the shape seats expect (so your own avatar frame shows in games against the computer).
Map meAsUser(BuildContext context) {
  final m = sessionOf(context).me ?? {};
  return {'name': m['displayName'] ?? 'You', 'initials': m['initials'] ?? '?', 'avatarFileId': m['avatarFileId'], 'frame': m['frame'], 'nameStyle': m['nameStyle']};
}

/// Points and quests, cached for the session.
class Points {
  static Map<String, dynamic>? me;
  static final changes = ValueNotifier(0);

  static Future<Map<String, dynamic>> load(Api api) async {
    me = Map<String, dynamic>.from(await api.get('/api/games/me'));
    changes.value++;
    return me!;
  }

  static void set(Map r) {
    me = Map<String, dynamic>.from(r);
    changes.value++;
  }

  static int get balance => (me?['balance'] as num?)?.toInt() ?? 0;

  /// A win against the computer: points for the level (a few times a day).
  static Future<int> aiWin(BuildContext context, String game, String level) async {
    final api = apiOf(context);
    final before = balance;
    try {
      set(await api.post('/api/games/me/ai-win', {'game': game, 'level': level}));
      ReviewPrompt.happyMoment();
      return balance - before;
    } catch (_) {
      return 0;
    }
  }
}

String fmtPts(num n) {
  final s = n.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return (n < 0 ? '-' : '') + b.toString();
}

/// A small gold points chip.
class PointsChip extends StatelessWidget {
  const PointsChip({super.key, this.dark = false, this.onTap});
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Points.changes,
        builder: (_, __, ___) => GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFFFF4D6), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.stars_rounded, size: 17, color: Color(0xFFF5A300)),
              const SizedBox(width: 4),
              Text(fmtPts(Points.balance), style: T.base.copyWith(fontWeight: FontWeight.w800, fontSize: 13.5, color: dark ? Colors.white : const Color(0xFF7A4B00))),
            ]),
          ),
        ),
      );
}

/// The end-of-game card: result, points, and what to do next.
Future<void> showResult(BuildContext context,
    {required bool won, required String title, String? subtitle, int points = 0, String? again, VoidCallback? onAgain}) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: won ? const [Color(0xFFFFD66B), Color(0xFFF5A300)] : const [Color(0xFFE6E9F2), Color(0xFFCDD3E0)]),
            ),
            child: Icon(won ? Icons.emoji_events_rounded : Icons.sports_esports_rounded, size: 38, color: won ? Colors.white : C.text2),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: T.t1.copyWith(fontSize: 23)),
          if (subtitle != null) ...[const SizedBox(height: 6), Text(subtitle, textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 14))],
          if (points > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: C.lt(0xFFFFF4D6), borderRadius: BorderRadius.circular(20)),
              child: Text('+${fmtPts(points)} points', style: T.base.copyWith(fontWeight: FontWeight.w800, color: C.dark ? const Color(0xFFFFD27A) : const Color(0xFF7A4B00))),
            ),
          ],
          const SizedBox(height: 18),
          if (onAgain != null)
            SizedBox(width: double.infinity, child: Btn(again ?? 'Play again', onPressed: () {
              Navigator.pop(c);
              onAgain();
            })),
          SizedBox(
            width: double.infinity,
            child: Btn('Done', kind: BtnKind.text, onPressed: () {
              Navigator.pop(c);
              Navigator.maybePop(context);
            }),
          ),
          // A small sponsored card, kept well below the buttons so it is never tapped by accident.
          const NativeAdCard(place: 'gameover', small: true, margin: EdgeInsets.only(top: 20)),
        ]),
      ),
    ),
  );
}

/// A player strip: avatar, name, a detail line, and an optional clock/score on the right.
class PlayerBar extends StatelessWidget {
  const PlayerBar({super.key, required this.seat, required this.label, this.detail, this.trailing, this.active = false, this.me});
  final Seat seat;
  final String label;
  final Widget? detail;
  final Widget? trailing;
  final bool active;
  final Map? me;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: active ? const [Color(0xFF3A3630), Color(0xFF2A2723)] : const [Color(0xFF2A2825), Color(0xFF23211F)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? const Color(0xFFE7C27D) : Colors.white10, width: active ? 2 : 1),
          boxShadow: active ? [BoxShadow(color: const Color(0xFFE7C27D).withValues(alpha: 0.25), blurRadius: 14)] : null,
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: active ? const Color(0xFFE7C27D) : Colors.white24, width: 2)),
            child: SeatAvatar(seat, size: 38, me: me),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w800, color: Colors.white))),
                if (seat.isBot) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(6)),
                    child: Text('COMPUTER · ${levelLabel[seat.bot]?.toUpperCase() ?? ''}', style: T.lab.copyWith(fontSize: 9.5, letterSpacing: 0.4, color: Colors.white70)),
                  ),
                ],
              ]),
              if (detail != null) detail!,
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

String fmtClock(int ms) {
  if (ms <= 0) return '0:00';
  final s = (ms / 1000).ceil();
  if (s >= 86400) return '${(s / 86400).floor()}d ${((s % 86400) / 3600).floor()}h';
  if (s >= 3600) return '${(s / 3600).floor()}h ${((s % 3600) / 60).floor()}m';
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Labelled option group for setup screens.
class OptionGroup<V> extends StatelessWidget {
  const OptionGroup({super.key, required this.label, required this.options, required this.value, required this.onChanged, this.hint});
  final String label;
  final String? hint;
  final List<(V, String)> options;
  final V value;
  final ValueChanged<V> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: T.lab),
          if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint!, style: T.cap)),
          const SizedBox(height: 8),
          Seg<V>(options: options, value: value, onChanged: onChanged),
        ]),
      );
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
        subtitle: subtitle == null ? null : Text(subtitle!, style: T.cap),
        value: value,
        onChanged: onChanged,
      );
}

/// Game screens: the board as wide as the phone allows, everything centred in the height that's left.
Widget centredScroll({required EdgeInsets padding, required List<Widget> children}) => LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - padding.vertical)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      ),
    );


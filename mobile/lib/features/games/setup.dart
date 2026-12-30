import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'callbreak.dart';
import 'marriage.dart';
import 'chess.dart';
import 'common.dart';
import 'talk.dart';
import 'ludo.dart';
import 'online.dart';
import 'skins.dart';

/// Before a game: who plays and the house rules. Against the computer it starts on this phone; with friends it
/// posts a game card in the chat that the others join.

const gameTitle = {'CHESS': 'Chess', 'LUDO': 'Ludo', 'CALLBREAK': 'Callbreak', 'MARRIAGE': 'Marriage'};
const gameIcon = {'CHESS': Icons.castle_rounded, 'LUDO': Icons.casino_rounded, 'CALLBREAK': Icons.style_rounded, 'MARRIAGE': Icons.favorite_rounded};
const gameColor = {'CHESS': Color(0xFF5B3FD6), 'LUDO': Color(0xFFE5484D), 'CALLBREAK': Color(0xFF0A8F78), 'MARRIAGE': Color(0xFFB0306A)};

Future<void> openGameSetup(BuildContext context, String kind, {int? groupId, List? members}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameSetupScreen(kind: kind, groupId: groupId, members: members)));

/// Starts a game against the computer on this phone.
void startLocalGame(BuildContext context, String kind, Map<String, dynamic> cfg, {bool replace = false}) {
  final level = cfg['level'] as String? ?? 'medium';
  final you = {'name': 'You'};
  late GameHost host;
  switch (kind) {
    case 'CHESS':
      final side = cfg['side'] == 'random' ? (rng.nextBool() ? 'w' : 'b') : cfg['side'] ?? 'w';
      final me = you;
      final bot = {'bot': level};
      host = GameHost.local(kind: kind, seats: side == 'w' ? [me, bot] : [bot, me], state: chessInitial(cfg), config: cfg, mySeat: side == 'w' ? 0 : 1);
    case 'LUDO':
      final n = int.parse('${cfg['n'] ?? 4}');
      host = GameHost.local(kind: kind, seats: [you, for (var i = 1; i < n; i++) {'bot': level}], state: ludoInitial(n), config: cfg);
    case 'MARRIAGE':
      final n = int.parse('${cfg['n'] ?? 4}');
      host = GameHost.local(kind: kind, seats: [you, for (var i = 1; i < n; i++) {'bot': level}],
          state: marriageRound(null, n, int.parse('${cfg['rounds'] ?? 3}')), config: cfg);
    default:
      host = GameHost.local(kind: kind, seats: [you, for (var i = 1; i < 4; i++) {'bot': level}],
          state: callbreakRound(null, int.parse('${cfg['rounds'] ?? 5}')), config: cfg);
  }
  final route = MaterialPageRoute(builder: (_) => HostedGame(host: host));
  replace ? Navigator.of(context).pushReplacement(route) : Navigator.of(context).push(route);
}

/// Shows the right screen for a game and disposes its host after.
class HostedGame extends StatefulWidget {
  const HostedGame({super.key, required this.host});
  final GameHost host;

  @override
  State<HostedGame> createState() => _HostedGameState();
}

class _HostedGameState extends State<HostedGame> {
  @override
  void dispose() {
    widget.host.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => gameScreenFor(widget.host);
}

Widget gameScreenFor(GameHost host) {
  final screen = switch (host.kind) {
    'CHESS' => ChessScreen(host: host),
    'LUDO' => LudoScreen(host: host),
    'MARRIAGE' => MarriageScreen(host: host),
    _ => CallbreakScreen(host: host),
  };
  // Chat and reactions on top: with real people online, and with the computer (it answers) on this phone.
  return Stack(children: [screen, Positioned.fill(child: Material(type: MaterialType.transparency, child: GameTalkLayer(host: host)))]);
}

class GameSetupScreen extends StatefulWidget {
  const GameSetupScreen({super.key, required this.kind, this.groupId, this.members});
  final String kind;
  final int? groupId;
  final List? members;

  @override
  State<GameSetupScreen> createState() => _GameSetupScreenState();
}

class _GameSetupScreenState extends State<GameSetupScreen> {
  late String who = widget.groupId == null ? 'computer' : 'friends';
  String level = 'medium';
  // Chess
  String mode = 'live', time = '10', side = 'w';
  int? opponent;
  bool hints = true, takeback = true;
  // Ludo
  int players = 4;
  String ludoMode = 'classic';
  bool six = true, cap = false, three = true, safe = true;
  String timer = '0';
  // Callbreak
  String rounds = '5';
  // Marriage
  String mRounds = '3';
  bool over = true, eight = false, botsFill = true;
  bool busy = false;
  List members = [];

  @override
  void initState() {
    super.initState();
    members = (widget.members ?? []).where((m) => m['isMe'] != true).toList();
    if (widget.kind == 'CHESS' && widget.groupId == null) time = 'none';
    if (widget.kind == 'CALLBREAK') timer = '30';
    if (widget.groupId != null && members.isEmpty) _loadMembers();
    if (members.length == 1) opponent = (members.first['user']['id'] as num).toInt();
    Skins.load().then((_) => mounted ? setState(() {}) : null);
  }

  Future<void> _loadMembers() async {
    try {
      final g = await apiOf(context).get('/api/groups/${widget.groupId}') as Map;
      if (!mounted) return;
      setState(() {
        members = (g['members'] as List? ?? []).where((m) => m['isMe'] != true && (m['status'] ?? 'ACTIVE') == 'ACTIVE').toList();
        if (members.length == 1) opponent = (members.first['user']['id'] as num).toInt();
      });
    } catch (_) {}
  }

  bool get vsComputer => who == 'computer';

  Map<String, dynamic> get config => switch (widget.kind) {
        'CHESS' => {
            'level': level,
            'side': side,
            'time': vsComputer ? time : (mode == 'daily' && !time.endsWith('d') ? '1d' : mode == 'live' && time.endsWith('d') ? '10' : time),
            'hints': hints,
            'takeback': takeback,
          },
        'LUDO' => {'level': level, 'n': players, 'mode': ludoMode, 'six': six, 'cap': cap, 'three': three, 'safe': safe, 'timer': timer},
        'MARRIAGE' => {'level': level, 'n': players, 'rounds': mRounds, 'bots': botsFill},
        _ => {'level': level, 'rounds': rounds, 'over': over, 'eight': eight, 'timer': timer, 'bots': botsFill},
      };

  Future<void> _start() async {
    final cfg = config;
    if (vsComputer) {
      startLocalGame(context, widget.kind, cfg, replace: true);
      return;
    }
    final me = (sessionOf(context).me?['id'] as num).toInt();
    List<Map> seats;
    Map<String, dynamic> state;
    switch (widget.kind) {
      case 'CHESS':
        if (opponent == null) {
          toast(context, 'Pick who to play.');
          return;
        }
        final s = side == 'random' ? (rng.nextBool() ? 'w' : 'b') : side;
        seats = s == 'w' ? [{'userId': me}, {'userId': opponent}] : [{'userId': opponent}, {'userId': me}];
        state = chessInitial(cfg);
      case 'LUDO':
        seats = [{'userId': me}, for (var i = 1; i < players; i++) {'open': true}];
        state = ludoInitial(players);
      case 'MARRIAGE':
        seats = [{'userId': me}, for (var i = 1; i < players; i++) {'open': true}];
        state = marriageRound(null, players, int.parse(mRounds));
      default:
        seats = [{'userId': me}, for (var i = 1; i < 4; i++) {'open': true}];
        state = callbreakRound(null, int.parse(rounds));
    }
    setState(() => busy = true);
    try {
      final view = await apiOf(context).post('/api/groups/${widget.groupId}/games', {'kind': widget.kind, 'config': cfg, 'seats': seats, 'state': state});
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => OnlineGameScreen(gameId: (view['id'] as num).toInt(), initial: view)));
    } catch (e) {
      if (mounted) toast(context, e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = gameColor[widget.kind]!;
    return Scaffold(
      appBar: AppBar(title: Text('${gameTitle[widget.kind]} setup', style: T.t2)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        Row(children: [
          IconBadge(gameIcon[widget.kind]!, color: color, size: 52, filled: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(gameTitle[widget.kind]!, style: T.t1.copyWith(fontSize: 22)),
              Text(vsComputer ? 'Against the computer, on this phone' : 'With friends in this chat', style: T.cap),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        if (widget.groupId != null)
          OptionGroup<String>(label: 'Play with', options: const [('friends', 'Friends'), ('computer', 'Computer')], value: who, onChanged: (v) => setState(() => who = v)),
        if (vsComputer || (widget.kind != 'CHESS' && botsFill))
          OptionGroup<String>(
            label: vsComputer ? 'Computer level' : 'Computer level (empty seats)',
            hint: '${botNames[level]}: ${{'easy': 'learning the game', 'medium': 'a good club player', 'hard': 'plays to win'}[level]}',
            options: const [('easy', 'Easy'), ('medium', 'Medium'), ('hard', 'Hard')],
            value: level,
            onChanged: (v) => setState(() => level = v),
          ),
        ...switch (widget.kind) { 'CHESS' => _chess(), 'LUDO' => _ludo(), 'MARRIAGE' => _marriage(), _ => _callbreak() },
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!vsComputer)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('A game card goes into the chat. Friends tap Join to play.', style: T.cap, textAlign: TextAlign.center),
              ),
            SizedBox(
              width: double.infinity,
              child: Btn(vsComputer ? 'Start game' : 'Send to chat', color: color, busy: busy, icon: Icons.play_arrow_rounded, onPressed: _start),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _chess() => [
        if (!vsComputer) ...[
          Text('OPPONENT', style: T.lab),
          const SizedBox(height: 8),
          if (members.isEmpty) Text('Loading people…', style: T.cap),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in members)
              ChoiceChip(
                avatar: Avatar.of(m['user'], size: 24),
                label: Text((m['user']['name'] as String).split(' ').first),
                selected: opponent == (m['user']['id'] as num).toInt(),
                onSelected: (_) => setState(() => opponent = (m['user']['id'] as num).toInt()),
              ),
          ]),
          const SizedBox(height: 16),
          OptionGroup<String>(
            label: 'Mode',
            hint: mode == 'live' ? 'Play now, both online, with clocks.' : 'One move a day: we\'ll tell them when it\'s their turn.',
            options: const [('live', 'Live'), ('daily', 'Daily')],
            value: mode,
            onChanged: (v) => setState(() {
              mode = v;
              time = v == 'daily' ? '1d' : '10';
            }),
          ),
        ],
        OptionGroup<String>(
          label: 'Time',
          options: !vsComputer && mode == 'daily'
              ? const [('1d', '1 day'), ('3d', '3 days'), ('7d', '7 days')]
              : [if (vsComputer) ('none', 'No clock'), ('3', '3 + 2'), ('10', '10 min'), ('30', '30 min')],
          value: time,
          onChanged: (v) => setState(() => time = v),
        ),
        OptionGroup<String>(label: 'You play', options: const [('w', 'White'), ('b', 'Black'), ('random', 'Random')], value: side, onChanged: (v) => setState(() => side = v)),
        _boardPicker(),
        SwitchRow(title: 'Show possible moves', subtitle: 'Dots on the squares a piece can reach', value: hints, onChanged: (v) => setState(() => hints = v)),
        if (vsComputer) SwitchRow(title: 'Allow take-backs', value: takeback, onChanged: (v) => setState(() => takeback = v)),
      ];

  Widget _boardPicker() {
    final owned = _owned('BOARD');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('BOARD', style: T.lab),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final e in boardColors.entries)
            if (owned.contains(e.key))
              GestureDetector(
                onTap: () => setState(() => Skins.setBoard(e.key)),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: Skins.board == e.key ? C.accent : Colors.transparent, width: 2.5)),
                    child: BoardPreview(id: e.key, size: 50),
                  ),
                  const SizedBox(height: 4),
                  Text(e.value.$3, style: T.cap.copyWith(fontSize: 11.5)),
                ]),
              ),
        ]),
      ]),
    );
  }

  Set<String> _owned(String kind) {
    final items = (Points.me?['items'] as List?) ?? [];
    final s = {for (final i in items) if (i['kind'] == kind && i['owned'] == true) i['id'] as String};
    if (kind == 'BOARD') s.addAll(['board-jhamgat', 'board-classic']);
    if (kind == 'CARDS') s.addAll(['cards-teal', 'cards-navy']);
    return s;
  }

  List<Widget> _ludo() => [
        OptionGroup<int>(label: 'Players', options: const [(2, '2'), (3, '3'), (4, '4')], value: players, onChanged: (v) => setState(() => players = v)),
        OptionGroup<String>(
          label: 'Game',
          hint: ludoMode == 'classic' ? 'All four tokens home to win.' : 'First to get two tokens home wins (about 10 minutes).',
          options: const [('classic', 'Classic'), ('quick', 'Quick')],
          value: ludoMode,
          onChanged: (v) => setState(() => ludoMode = v),
        ),
        OptionGroup<String>(label: 'Turn timer', options: const [('0', 'Off'), ('15', '15 s'), ('30', '30 s')], value: timer, onChanged: (v) => setState(() => timer = v)),
        Text('HOUSE RULES', style: T.lab),
        SwitchRow(title: 'Roll a 6 to start', value: six, onChanged: (v) => setState(() => six = v)),
        SwitchRow(title: 'Capture to enter home', subtitle: 'A token can only go home after you\'ve captured one', value: cap, onChanged: (v) => setState(() => cap = v)),
        SwitchRow(title: 'Three 6s lose the turn', value: three, onChanged: (v) => setState(() => three = v)),
        SwitchRow(title: 'Safe stars', subtitle: 'Tokens on a star can\'t be captured', value: safe, onChanged: (v) => setState(() => safe = v)),
        if (!vsComputer)
          SwitchRow(title: 'Computer fills empty seats', subtitle: 'You can start without waiting for everyone', value: botsFill, onChanged: (v) => setState(() => botsFill = v)),
      ];

  List<Widget> _marriage() => [
        OptionGroup<int>(label: 'Players', options: const [(2, '2'), (3, '3'), (4, '4'), (5, '5')], value: players, onChanged: (v) => setState(() => players = v)),
        OptionGroup<String>(label: 'Rounds', options: const [('1', '1'), ('3', '3'), ('5', '5')], value: mRounds, onChanged: (v) => setState(() => mRounds = v)),
        const Note(icon: Icons.info_outline_rounded, text: 'Three decks, 21 cards each. Show 3 pure sets to see the Maal, then finish with seven sets. Points only, never money.'),
        if (!vsComputer)
          SwitchRow(title: 'Computer fills empty seats', subtitle: 'Start without waiting for everyone', value: botsFill, onChanged: (v) => setState(() => botsFill = v)),
      ];

  List<Widget> _callbreak() => [
        OptionGroup<String>(label: 'Rounds', options: const [('1', '1'), ('3', '3'), ('5', '5'), ('10', '10')], value: rounds, onChanged: (v) => setState(() => rounds = v)),
        OptionGroup<String>(label: 'Turn timer', options: const [('0', 'Off'), ('15', '15 s'), ('30', '30 s')], value: timer, onChanged: (v) => setState(() => timer = v)),
        Text('HOUSE RULES', style: T.lab),
        SwitchRow(title: 'Must overtake', subtitle: 'Play a higher card (or trump) when you can', value: over, onChanged: (v) => setState(() => over = v)),
        SwitchRow(title: 'Bid 8 wins the game', subtitle: 'Bid 8 or more and make it to win outright', value: eight, onChanged: (v) => setState(() => eight = v)),
        if (!vsComputer)
          SwitchRow(title: 'Computer fills empty seats', subtitle: 'Start with fewer than four people', value: botsFill, onChanged: (v) => setState(() => botsFill = v)),
        const SizedBox(height: 8),
        Text('CARD BACK', style: T.lab),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final e in cardBacks.entries)
            if (_owned('CARDS').contains(e.key))
              GestureDetector(
                onTap: () => setState(() => Skins.setCards(e.key)),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: Skins.cards == e.key ? C.accent : Colors.transparent, width: 2.5)),
                  child: CardBack(id: e.key, width: 40, height: 56),
                ),
              ),
        ]),
      ];
}

/// Play with friends from anywhere: pick the game, then the chat (a person or a group) it goes into.
Future<void> playWithFriends(BuildContext context, {String? kind}) async {
  final k = kind ??
      await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Play with friends', style: T.t2),
              const SizedBox(height: 4),
              Text('Pick a game, then who to play with.', style: T.cap),
              const SizedBox(height: 8),
              for (final g in ['CHESS', 'LUDO', 'CALLBREAK', 'MARRIAGE'])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: IconBadge(gameIcon[g]!, color: gameColor[g]!, filled: true),
                  title: Text(gameTitle[g]!, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                  subtitle: Text(switch (g) { 'CHESS' => 'One friend', 'LUDO' => '1 to 3 friends', 'MARRIAGE' => '1 to 4 friends', _ => 'Up to 3 friends, computer fills the rest' }),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(c, g),
                ),
            ]),
          ),
        ),
      );
  if (k == null || !context.mounted) return;
  final chat = await Navigator.of(context).push<Map>(MaterialPageRoute(builder: (_) => _ChatPicker(kind: k)));
  if (chat == null || !context.mounted) return;
  await openGameSetup(context, k, groupId: (chat['id'] as num).toInt());
}

class _ChatPicker extends StatefulWidget {
  const _ChatPicker({required this.kind});
  final String kind;
  @override
  State<_ChatPicker> createState() => _ChatPickerState();
}

class _ChatPickerState extends State<_ChatPicker> {
  List? chats;
  Object? error;
  String q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await apiOf(context).get('/api/groups');
      final list = (r as List)
          .where((g) => g['archived'] != true && g['restricted'] != true && g['kind'] != 'OUTING')
          .where((g) => widget.kind != 'CHESS' || g['kind'] == 'DIRECT' || ((g['memberCount'] as num?) ?? 2) >= 2)
          .toList();
      if (mounted) setState(() => chats = list);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = (chats ?? []).where((g) => q.isEmpty || '${g['name']}'.toLowerCase().contains(q.toLowerCase())).toList();
    final people = list.where((g) => g['kind'] == 'DIRECT').toList();
    final groups = list.where((g) => g['kind'] != 'DIRECT').toList();
    Widget tile(Map g) {
      final direct = g['kind'] == 'DIRECT' && g['peer'] is Map;
      return ListTile(
        leading: direct ? Avatar.of(g['peer'], size: 44) : Avatar('${g['name']}'.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isEmpty ? '' : w[0].toUpperCase()).join(), size: 44),
        title: Text('${g['name']}', style: T.body.copyWith(fontWeight: FontWeight.w800)),
        subtitle: Text(direct ? 'Just the two of you' : '${g['memberCount'] ?? ''} members · anyone here can join', style: T.cap),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.pop(context, g),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text('${gameTitle[widget.kind]} with…')),
      body: chats == null
          ? (error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()))
          : ListView(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search people and groups'),
                  onChanged: (v) => setState(() => q = v),
                ),
              ),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('No chats yet. Start a chat with a friend first, then come back to play.', style: T.cap, textAlign: TextAlign.center),
                ),
              if (people.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 0), child: SectionLabel('People')),
              for (final g in people) tile(g),
              if (groups.isNotEmpty) const Padding(padding: EdgeInsets.fromLTRB(16, 12, 16, 0), child: SectionLabel('Groups')),
              for (final g in groups) tile(g),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                child: Text('The game goes into that chat as a card. Your friend opens it and taps Join.', style: T.cap, textAlign: TextAlign.center),
              ),
            ]),
    );
  }
}

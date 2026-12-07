import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'setup.dart';

/// A game with friends: the lobby while people join, then the game itself.
class OnlineGameScreen extends StatefulWidget {
  const OnlineGameScreen({super.key, required this.gameId, this.initial});
  final int gameId;
  final Map? initial;

  @override
  State<OnlineGameScreen> createState() => _OnlineGameScreenState();
}

class _OnlineGameScreenState extends State<OnlineGameScreen> {
  GameHost? host;
  Object? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final api = apiOf(context);
      final view = widget.initial ?? await api.get('/api/games/${widget.gameId}');
      if (!mounted) return;
      setState(() => host = GameHost.online(api, view as Map));
      if (Points.me == null) Points.load(api).ignore();
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  void dispose() {
    host?.dispose();
    super.dispose();
  }

  Future<void> _act(String path) async {
    setState(() => busy = true);
    try {
      host!.apply(await apiOf(context).post('/api/games/${widget.gameId}/$path'));
    } catch (e) {
      if (mounted) toast(context, e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return Scaffold(appBar: AppBar(), body: ErrorPanel(error: error!, onRetry: _open));
    final h = host;
    if (h == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    return ListenableBuilder(
      listenable: h,
      builder: (context, _) {
        if (h.status == 'ACTIVE' || h.status == 'DONE') return gameScreenFor(h);
        return _lobby(h);
      },
    );
  }

  Widget _lobby(GameHost h) {
    final me = (sessionOf(context).me?['id'] as num?)?.toInt();
    final seated = h.mySeat >= 0;
    final invited = h.seats.any((s) => s.userId == me && s.pending);
    final canJoin = !seated && (invited || h.seats.any((s) => s.open));
    final host = h.createdBy == me;
    final cancelled = h.status == 'CANCELLED';
    final kind = h.kind;
    return Scaffold(
      appBar: AppBar(title: Text(gameTitle[kind] ?? 'Game', style: T.t2)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: IconBadge(gameIcon[kind]!, color: gameColor[kind]!, size: 72, filled: true)),
        const SizedBox(height: 12),
        Center(child: Text(cancelled ? 'Game cancelled' : 'Waiting for players', style: T.t1.copyWith(fontSize: 22))),
        const SizedBox(height: 4),
        Center(child: Text(cancelled ? 'Start a new one from the chat.' : 'Everyone in the chat can see this game and join.', style: T.cap)),
        const SizedBox(height: 20),
        AppCard(children: [
          for (final s in h.seats)
            Row(children: [
              SeatAvatar(s, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(s.userId == me ? 'You' : s.open ? 'Open seat' : s.name, style: T.body.copyWith(fontWeight: FontWeight.w700))),
              Text(
                s.isBot ? 'Computer · ${levelLabel[s.bot]}' : s.open ? 'Anyone can join' : s.pending ? 'Invited' : 'Ready',
                style: T.cap.copyWith(color: s.pending || s.open ? C.waitInk : C.owedInk, fontWeight: FontWeight.w700),
              ),
            ]),
        ]),
        const SizedBox(height: 20),
        if (!cancelled && canJoin) Btn(invited ? 'Accept and play' : 'Join game', busy: busy, color: gameColor[kind], onPressed: () => _act('join')),
        if (!cancelled && host && kind != 'CHESS' && h.config['bots'] != false) ...[
          const SizedBox(height: 8),
          Btn('Start now with the computer in empty seats', kind: BtnKind.secondary, busy: busy, onPressed: () => _act('start')),
        ],
        if (!cancelled && (host || seated)) ...[
          const SizedBox(height: 8),
          Btn('Cancel game', kind: BtnKind.text, onPressed: busy ? null : () => _act('cancel')),
        ],
      ]),
    );
  }
}

/// The card a game shows in the chat.
class ChatGameCard extends StatelessWidget {
  const ChatGameCard({super.key, required this.game, this.onChanged});
  final Map game;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final kind = game['kind'] as String;
    final status = game['status'] as String;
    final seats = [for (final s in game['seats'] as List) Seat((s['seat'] as num).toInt(), s as Map)];
    final winners = [for (final w in (game['winners'] as List? ?? [])) (w as num).toInt()];
    final mySeat = (game['mySeat'] as num?)?.toInt() ?? -1;
    final me = (sessionOf(context).me?['id'] as num?)?.toInt();
    final invited = seats.any((s) => s.userId == me && s.pending);
    final open = seats.any((s) => s.open);
    final color = gameColor[kind]!;
    final cfg = (game['config'] as Map?) ?? {};
    final detail = switch (kind) {
      'CHESS' => switch ('${cfg['time']}') { '3' => 'Blitz 3 + 2', '10' => 'Rapid 10 min', '30' => 'Classic 30 min', '1d' => 'Daily · 1 day a move', '3d' => 'Daily · 3 days a move', '7d' => 'Daily · 7 days a move', _ => 'No clock' },
      'LUDO' => '${seats.length} players · ${cfg['mode'] == 'quick' ? 'Quick' : 'Classic'}',
      _ => '${cfg['rounds'] ?? 5} rounds',
    };
    String name(Seat s) => s.userId == me ? 'You' : s.name;
    final statusText = switch (status) {
      'OPEN' => invited ? 'You\'re invited' : open ? 'Open seats: tap to join' : 'Waiting for players',
      'ACTIVE' => 'Playing now',
      'DONE' => winners.isEmpty ? 'Draw' : '${winners.map((w) => name(seats[w])).join(' & ')} won 🏆',
      _ => 'Cancelled',
    };
    final action = switch (status) {
      'OPEN' => invited ? 'Accept' : (open && mySeat < 0) ? 'Join' : 'Open',
      'ACTIVE' => mySeat >= 0 ? 'Play' : 'Watch',
      'DONE' => 'See board',
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: S.card),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconBadge(gameIcon[kind]!, color: color, size: 40, filled: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(gameTitle[kind]!, style: T.body.copyWith(fontWeight: FontWeight.w800)),
              Text(detail, style: T.cap.copyWith(fontSize: 12)),
            ]),
          ),
          Tag(statusText, color: status == 'DONE' ? const Color(0xFFB54708) : status == 'ACTIVE' ? C.owed : status == 'OPEN' ? color : C.text2),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 8, children: [
          for (final s in seats)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Opacity(opacity: s.pending ? 0.5 : 1, child: SeatAvatar(s, size: 26)),
              const SizedBox(width: 5),
              Text(s.open ? 'Open' : name(s), style: T.cap.copyWith(fontWeight: FontWeight.w700, color: winners.contains(s.i) ? const Color(0xFFB54708) : C.text)),
            ]),
        ]),
        if (action != null) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Btn(action, color: color, kind: status == 'DONE' ? BtnKind.secondary : BtnKind.primary, onPressed: () async {
              final id = (game['id'] as num).toInt();
              if (action == 'Join' || action == 'Accept') {
                try {
                  await apiOf(context).post('/api/games/$id/join');
                } catch (e) {
                  if (context.mounted) toast(context, e.toString());
                  return;
                }
              }
              if (!context.mounted) return;
              await Navigator.of(context).push(MaterialPageRoute(builder: (_) => OnlineGameScreen(gameId: id)));
              onChanged?.call();
            }),
          ),
        ],
      ]),
    );
  }
}

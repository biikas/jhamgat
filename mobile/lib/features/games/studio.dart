import 'package:flutter/material.dart';

import '../../core/frames.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'common.dart';
import 'skins.dart';

/// Avatar studio: spend points on frames and name styles (seen everywhere), boards and card backs (seen in games).
/// Try anything on first. Some can't be bought: they come from the trek or from topping a group for a week.
class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  String tab = 'FRAME';
  String? trying;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Skins.load().then((_) => mounted ? setState(() {}) : null);
    if (Points.me == null) Points.load(apiOf(context)).then((_) => mounted ? setState(() {}) : null);
  }

  List get items => ((Points.me?['items'] as List?) ?? []).where((i) => i['kind'] == tab).toList();

  bool _inUse(Map i) => switch (tab) {
        'BOARD' => Skins.board == i['id'],
        'CARDS' => Skins.cards == i['id'],
        _ => i['equipped'] == true,
      };

  Map? get current {
    final list = items;
    if (list.isEmpty) return null;
    return list.firstWhere((i) => i['id'] == trying, orElse: () => list.firstWhere((x) => _inUse(x as Map), orElse: () => list.first));
  }

  Future<void> _post(String path, String id) async {
    setState(() => busy = true);
    try {
      final r = await apiOf(context).post('/api/games/me/$path', {'id': id});
      Points.set(r);
      if (mounted) await sessionOf(context).refreshMe();
    } catch (e) {
      if (mounted) toast(context, e.toString());
      rethrow;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _use(Map i) async {
    if (tab == 'BOARD') {
      await Skins.setBoard(i['id']);
    } else if (tab == 'CARDS') {
      await Skins.setCards(i['id']);
    } else {
      await _post('equip', i['id']);
    }
    setState(() {});
  }

  Future<void> _unlock(Map i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Unlock ${i['name']}?'),
        content: Text('This uses ${fmtPts(i['price'] as num)} of your ${fmtPts(Points.balance)} points. Your leaderboard rank stays the same.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Unlock')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _post('unlock', i['id']);
    } catch (_) {
      return;
    }
    if (tab == 'BOARD' || tab == 'CARDS') await _use(i);
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        icon: Padding(padding: const EdgeInsets.only(top: 8), child: _big(i, 110)),
        title: Text('${i['name']} unlocked'),
        content: Text(tab == 'FRAME' || tab == 'NAME' ? 'Everyone sees it in chats, games and on the leaderboard.' : 'It\'s now on in your games.', textAlign: TextAlign.center),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Nice'))],
      ),
    );
  }

  Widget _big(Map i, double size) {
    final me = meAsUser(context);
    return switch (tab) {
      'FRAME' => Avatar.of({...me, 'frame': i['id'] == 'frame-none' ? null : i['id']}, size: size),
      'NAME' => styledName(i['id'], Text(me['name'], style: T.t1.copyWith(fontSize: size * 0.26, color: tab == 'NAME' && size < 100 ? C.text : C.text))),
      'BOARD' => BoardPreview(id: i['id'], size: size * 0.9),
      _ => CardBack(id: i['id'], width: size * 0.62, height: size * 0.86),
    };
  }

  @override
  Widget build(BuildContext context) {
    final cur = current;
    final me = meAsUser(context);
    return Scaffold(
      body: ValueListenableBuilder(
        valueListenable: Points.changes,
        builder: (context, _, __) => Column(children: [
          Container(
            decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF151A2E), Color(0xFF2B2565)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 16, 18),
                child: Column(children: [
                  Row(children: [
                    const BackButton(color: Colors.white),
                    Expanded(child: Text('Avatar studio', style: T.t2.copyWith(color: Colors.white, fontSize: 19))),
                    const PointsChip(dark: true),
                  ]),
                  const SizedBox(height: 8),
                  if (cur != null) ...[
                    SizedBox(
                      height: 120,
                      child: Center(
                        child: tab == 'NAME'
                            ? Column(mainAxisSize: MainAxisSize.min, children: [
                                Avatar.of({...me, 'frame': Points.me?['frame']}, size: 64),
                                const SizedBox(height: 8),
                                styledName(cur['id'], Text(me['name'], style: T.t1.copyWith(color: Colors.white, fontSize: 24))),
                              ])
                            : _big(cur, 104),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(cur['name'], style: T.t2.copyWith(color: Colors.white)),
                    Text(cur['rarity'] ?? 'Free', style: T.cap.copyWith(color: Colors.white60)),
                    const SizedBox(height: 12),
                    _action(cur),
                  ],
                ]),
              ),
            ),
          ),
          SizedBox(
            height: 56,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), children: [
              for (final (k, l) in [('FRAME', 'Avatar frames'), ('NAME', 'Name styles'), ('BOARD', 'Chess boards'), ('CARDS', 'Card backs')])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(l),
                    selected: tab == k,
                    onSelected: (_) => setState(() {
                      tab = k;
                      trying = null;
                    }),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: Points.me == null
                ? const Center(child: CircularProgressIndicator())
                : GridView.count(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.78,
                    children: [for (final i in items) _tile(i, cur)],
                  ),
          ),
        ]),
      ),
    );
  }

  Widget _action(Map i) {
    final owned = i['owned'] == true;
    final price = (i['price'] as num).toInt();
    Widget pill(String text, VoidCallback? on, {bool light = true}) => SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: light ? Colors.white : Colors.white.withValues(alpha: 0.14),
              foregroundColor: light ? C.text : Colors.white,
              disabledBackgroundColor: Colors.white.withValues(alpha: 0.14),
              disabledForegroundColor: Colors.white70,
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            onPressed: busy ? null : on,
            child: Text(text, style: T.body.copyWith(fontWeight: FontWeight.w800, color: on == null ? Colors.white70 : C.text)),
          ),
        );
    if (owned && _inUse(i)) return pill('In use', null, light: false);
    if (owned) return pill('Use it', () => _use(i));
    if (i['lock'] != null) return pill('🔒 ${i['lock']}', null, light: false);
    if (Points.balance >= price) return pill('Unlock for ${fmtPts(price)} points', () => _unlock(i));
    return pill('${fmtPts(price - Points.balance)} more points needed', null, light: false);
  }

  Widget _tile(Map i, Map? cur) {
    final owned = i['owned'] == true;
    final sel = cur?['id'] == i['id'];
    final me = meAsUser(context);
    final preview = switch (tab) {
      'FRAME' => Avatar.of({...me, 'frame': i['id'] == 'frame-none' ? null : i['id']}, size: 58),
      'NAME' => styledName(i['id'], Text((me['name'] as String).split(' ').first, style: T.t2.copyWith(fontSize: 18))),
      'BOARD' => BoardPreview(id: i['id'], size: 52),
      _ => CardBack(id: i['id'], width: 40, height: 56),
    };
    final rarity = i['rarity'] as String?;
    final rc = switch (rarity) { 'Legendary' => const Color(0xFFB54708), 'Epic' => C.plans, 'Rare' => C.groups, 'Trek' => C.accent, _ => C.text2 };
    return GestureDetector(
      onTap: () => setState(() => trying = i['id']),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: S.card,
          border: Border.all(color: sel ? C.plans : Colors.transparent, width: 2),
        ),
        child: Column(children: [
          Align(
            alignment: Alignment.topLeft,
            child: rarity == null
                ? const SizedBox(height: 14)
                : Text(rarity.toUpperCase(), style: T.lab.copyWith(fontSize: 9, color: rc, letterSpacing: 0.6)),
          ),
          Expanded(child: Center(child: preview)),
          Text(i['name'], maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text, fontSize: 12.5)),
          const SizedBox(height: 2),
          Text(
            owned ? (_inUse(i) ? 'In use' : 'Owned') : i['lock'] != null ? 'Locked' : '${fmtPts(i['price'] as num)} pts',
            style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w800, color: owned ? C.owedInk : i['lock'] != null ? C.text2 : const Color(0xFFB54708)),
          ),
        ]),
      ),
    );
  }
}

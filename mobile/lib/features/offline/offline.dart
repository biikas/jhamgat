import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/money_vault.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../games/setup.dart' show startLocalGame;

/// What still works without internet: games against the computer (they run on the phone), the last known My Money
/// balance, and a private money notebook whose notes become My Money entries once the phone is back online.
class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});

  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  List<Map<String, dynamic>> notes = [];
  (Map<String, dynamic>, DateTime)? overview;
  int? me;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    me = (sessionOf(context).me?['id'] as num?)?.toInt();
    if (me == null) return;
    final n = await MoneyVault.offlineNotes(me!);
    final o = await MoneyVault.cachedOverview(me!);
    if (mounted) {
      setState(() {
        notes = n;
        overview = o;
      });
    }
  }

  Future<void> _save() async {
    if (me != null) await MoneyVault.saveOfflineNotes(me!, notes);
  }

  Future<void> _addNote() async {
    final amount = TextEditingController();
    final what = TextEditingController();
    var kind = 'EXPENSE';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Note money', style: T.t2),
            const Gap(4),
            Text('Saved privately on this phone. Add it to My Money when you\'re back online.', style: T.cap),
            const Gap(14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'EXPENSE', label: Text('Spent'), icon: Icon(Icons.north_east_rounded)),
                ButtonSegment(value: 'INCOME', label: Text('Received'), icon: Icon(Icons.south_west_rounded)),
              ],
              selected: {kind},
              onSelectionChanged: (v) => set(() => kind = v.first),
            ),
            const Gap(12),
            TextField(
              controller: amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Amount', prefixText: 'NPR '),
            ),
            const Gap(10),
            TextField(controller: what, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'What for? (optional)')),
            const Gap(16),
            Btn('Save note', onPressed: () {
              final v = double.tryParse(amount.text.trim());
              if (v == null || v <= 0) return;
              Navigator.pop(c, true);
            }),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    setState(() => notes.insert(0, {
          'amount': amount.text.trim(),
          'kind': kind,
          'what': what.text.trim(),
          'at': DateTime.now().toIso8601String(),
        }));
    await _save();
  }

  /// Back online: open "Add money" with this note filled in (the form restores it as its unfinished entry).
  Future<void> _toMyMoney(int i) async {
    final n = notes[i];
    if (me == null) return;
    await MoneyVault.saveDraft(me!, {
      'kind': n['kind'],
      'amount': n['amount'],
      'note': n['what'] ?? '',
      'when': n['at'],
    });
    setState(() => notes.removeAt(i));
    await _save();
    if (mounted) context.push('/money/add');
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Api.online,
        builder: (context, online, _) => Scaffold(
          backgroundColor: C.bg,
          appBar: AppBar(title: const Text('Offline mode')),
          body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
            _status(online),
            const Gap(22),
            const SectionLabel('Play against the computer'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.55,
              children: [
                _game('Chess', 'You vs computer', Icons.castle_rounded, const [Color(0xFF344054), Color(0xFF667085)], 'CHESS', {'level': 'medium', 'side': 'w'}),
                _game('Ludo', '4 players', Icons.casino_rounded, const [Color(0xFFF04438), Color(0xFFF79009)], 'LUDO', {'level': 'medium', 'n': 4}),
                _game('Callbreak', '5 rounds', Icons.style_rounded, const [Color(0xFF079455), Color(0xFF14C79A)], 'CALLBREAK', {'level': 'medium', 'rounds': 5}),
                _game('Marriage', '4 players', Icons.favorite_rounded, const [Color(0xFF7A5AF8), Color(0xFFC11574)], 'MARRIAGE', {'level': 'medium', 'n': 4, 'rounds': 3}),
              ],
            ),
            const Gap(6),
            Text('Wins offline are for fun: points are only given online.', style: T.cap.copyWith(fontSize: 12)),
            const Gap(22),
            const SectionLabel('Money notebook'),
            _balance(),
            const Gap(10),
            AppCard(gap: 0, children: [
              if (notes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text('Spent or received something? Note it now and add it to My Money later.', style: T.cap),
                ),
              for (var i = 0; i < notes.length; i++) _note(i, online),
              const Gap(6),
              Btn('Note money', kind: BtnKind.secondary, icon: Icons.add_rounded, onPressed: _addNote),
            ]),
          ]),
        ),
      );

  Widget _status(bool online) => AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: online ? C.okBg : const Color(0xFF1D2939),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: online ? C.owed : Colors.white.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(online ? Icons.wifi_rounded : Icons.cloud_off_rounded, color: Colors.white, size: 23),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(online ? 'You\'re back online' : 'You\'re offline',
                  style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 17, color: online ? C.okInk : Colors.white)),
              const SizedBox(height: 2),
              Text(online ? 'Everything works again.' : 'Jhamgat reconnects by itself. Meanwhile, these still work.',
                  style: T.cap.copyWith(color: online ? C.okInk : Colors.white70)),
            ]),
          ),
          if (online) TextButton(onPressed: () => context.pop(), child: const Text('Continue')),
        ]),
      );

  Widget _game(String name, String sub, IconData icon, List<Color> colors, String kind, Map<String, dynamic> cfg) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => startLocalGame(context, kind, cfg),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: LinearGradient(colors: colors)),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                Text(sub, style: T.cap.copyWith(fontSize: 12)),
              ]),
            ]),
          ),
        ),
      );

  Widget _balance() {
    final o = overview;
    final funds = o?.$1['funds'] as Map?;
    if (funds == null || funds['hasAccounts'] != true) {
      return AppCard(children: [
        Row(children: [
          const Icon(Icons.account_balance_wallet_outlined, color: C.text2),
          const SizedBox(width: 10),
          Expanded(child: Text('Open My Money once while online to see your balance here offline.', style: T.cap)),
        ]),
      ]);
    }
    final accounts = ((funds['accounts'] as List?) ?? const []).cast<Map>().where((a) => a['archived'] != true).toList();
    return AppCard(children: [
      Row(children: [
        Text('My money', style: T.cap.copyWith(fontWeight: FontWeight.w700)),
        const Spacer(),
        Text('as of ${_ago(o!.$2)}', style: T.cap.copyWith(fontSize: 12)),
      ]),
      Text(npr(funds['total'] as num?), style: T.amt.copyWith(fontSize: 26)),
      for (final a in accounts.take(4))
        Row(children: [
          Expanded(child: Text('${a['name']}', style: T.body)),
          Text(npr(a['balance'] as num?), style: T.body.copyWith(fontWeight: FontWeight.w700)),
        ]),
    ]);
  }

  Widget _note(int i, bool online) {
    final n = notes[i];
    final spent = n['kind'] != 'INCOME';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: spent ? C.oweSoft : C.owedSoft, borderRadius: BorderRadius.circular(11)),
          child: Icon(spent ? Icons.north_east_rounded : Icons.south_west_rounded, color: spent ? C.oweInk : C.owedInk, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${spent ? '−' : '+'} NPR ${n['amount']}', style: T.body.copyWith(fontWeight: FontWeight.w800)),
            Text([if ((n['what'] ?? '').toString().isNotEmpty) n['what'], _ago(DateTime.parse(n['at']))].join(' · '), style: T.cap.copyWith(fontSize: 12)),
          ]),
        ),
        if (online)
          TextButton(onPressed: () => _toMyMoney(i), child: const Text('Add to My Money'))
        else
          IconButton(
            tooltip: 'Delete note',
            icon: const Icon(Icons.close_rounded, size: 20, color: C.text2),
            onPressed: () async {
              setState(() => notes.removeAt(i));
              await _save();
            },
          ),
      ]),
    );
  }

  static String _ago(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'just now';
    if (m < 60) return '$m min ago';
    if (m < 60 * 24) return '${m ~/ 60} h ago';
    return '${m ~/ (60 * 24)} days ago';
  }
}

/// The slim bar above the tabs while the phone is offline: says so, and opens the Offline screen.
class OfflineBar extends StatelessWidget {
  const OfflineBar({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: Api.online,
        builder: (context, online, _) => AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: online
              ? const SizedBox(width: double.infinity)
              : Material(
                  color: const Color(0xFF1D2939),
                  child: InkWell(
                    onTap: () => context.push('/offline'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(children: [
                        const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text('You\'re offline. Games and your money notebook still work.',
                              style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                        ),
                        Text('Open', style: T.cap.copyWith(color: const Color(0xFF8BEAC4), fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ),
        ),
      );
}

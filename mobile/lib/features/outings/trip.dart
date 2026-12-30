import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// The trip part of a plan whose type is Trip: what's been spent so far against the budget, a day-by-day schedule
/// and a shared packing list. Anyone in the group can add, tick and remove; ticks show who did them.
class TripPanel extends StatefulWidget {
  const TripPanel({super.key, required this.outing});
  final Map outing;

  @override
  State<TripPanel> createState() => _TripPanelState();
}

/// Starter packing lists. People edit them after adding; nothing here is required.
const packTemplates = <String, List<String>>{
  'Trek': [
    'Down jacket', 'Rain jacket', 'Warm hat and gloves', 'Trekking shoes', 'Warm socks', 'Headlamp', 'Water bottle',
    'Water purification tablets', 'Sunscreen and sunglasses', 'First-aid kit', 'Power bank', 'Cash in small notes',
    'Permit copies and ID', 'Snacks for the trail',
  ],
  'Jungle': [
    'Mosquito repellent', 'Light long-sleeved shirt', 'Hat', 'Sunscreen', 'Binoculars', 'Camera', 'Water bottle', 'ID',
    'Cash', 'Power bank',
  ],
  'City break': [
    'Phone charger', 'Power bank', 'ID', 'Cash and card', 'Comfortable shoes', 'Dust mask', 'Water bottle', 'Medicines',
  ],
};

class _TripPanelState extends State<TripPanel> {
  List<Map>? items;
  bool packing = false;
  Object? error;

  int get outingId => (widget.outing['id'] as num).toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await apiOf(context).get('/api/outings/$outingId/items') as List;
      if (mounted) setState(() => items = r.cast<Map>());
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  DateTime get _start => DateTime.parse(widget.outing['startAt']).toLocal();
  int get _days {
    final end = widget.outing['endAt'] == null ? null : DateTime.parse(widget.outing['endAt']).toLocal();
    if (end == null) return 1;
    return (DateUtils.dateOnly(end).difference(DateUtils.dateOnly(_start)).inDays + 1).clamp(1, 30);
  }

  List get _people => [for (final p in widget.outing['people'] as List) if (p['response'] == 'GOING' || p['response'] == 'MAYBE') p['user']];

  Future<void> _add(List<Map<String, Object?>> list) async {
    try {
      final r = await apiOf(context).post('/api/outings/$outingId/items', {'items': list}) as List;
      if (mounted) setState(() => items = [...?items, ...r.cast<Map>()]);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _change(Map item, Map<String, Object?> change) async {
    final i = items!.indexOf(item);
    // Show it at once; the server's answer replaces it.
    setState(() => items![i] = {...item, ...change});
    try {
      final r = await apiOf(context).patch('/api/trip-items/${item['id']}', change) as Map;
      if (mounted) setState(() => items![i] = r);
    } catch (e) {
      if (mounted) {
        setState(() => items![i] = item);
        showErr(context, e);
      }
    }
  }

  Future<void> _remove(Map item) async {
    setState(() => items!.remove(item));
    try {
      await apiOf(context).delete('/api/trip-items/${item['id']}');
    } catch (e) {
      if (mounted) {
        setState(() => items!.add(item));
        showErr(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _money(),
      const Gap(12),
      AppCard(gap: 10, children: [
        Seg<bool>(
          options: const [(false, 'Day by day'), (true, 'Packing')],
          value: packing,
          color: C.plans,
          onChanged: (v) => setState(() => packing = v),
        ),
        if (error != null)
          Text('Couldn\'t load the trip lists. Pull down to try again.', style: T.cap)
        else if (items == null)
          const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
        else if (packing)
          ..._packing()
        else
          ..._schedule(),
      ]),
    ]);
  }

  /// Spent so far and per person, against the budget when one was set.
  Widget _money() {
    final o = widget.outing;
    final total = (o['expenseTotal'] as num?)?.toInt() ?? 0;
    final going = ((o['goingCount'] as num?)?.toInt() ?? 0).clamp(1, 999);
    final each = total ~/ going;
    final budget = (o['budgetPerPerson'] as num?)?.toInt();
    final share = budget == null || budget == 0 ? null : (each / budget).clamp(0.0, 1.0);
    final over = budget != null && each > budget;
    return AppCard(gap: 8, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TRIP SPENDING', style: T.lab),
            const SizedBox(height: 4),
            Text(npr(total), style: T.t1.copyWith(fontSize: 24)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${npr(each)} each', style: T.body.copyWith(fontWeight: FontWeight.w800)),
          Text('split by $going going', style: T.cap),
        ]),
      ]),
      if (share != null) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: share, minHeight: 7, backgroundColor: C.neutralBg, color: over ? C.owe : C.owed),
        ),
        Text(over ? '${npr(each - budget)} each over the ${npr(budget)} budget' : '${npr(budget! - each)} each left of the ${npr(budget)} budget',
            style: T.cap.copyWith(color: over ? C.errInk : C.text2)),
      ] else
        Text('Add each bill to this plan and the total keeps itself.', style: T.cap),
    ]);
  }

  // ---- Day by day ----

  List<Widget> _schedule() {
    final plan = items!.where((i) => i['kind'] == 'PLAN').toList();
    final days = [
      _days,
      ...plan.map((i) => (i['dayNo'] as num?)?.toInt() ?? 1),
    ].reduce((a, b) => a > b ? a : b);
    return [
      for (var d = 1; d <= days; d++) ...[
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: C.plans.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Text('Day $d', style: T.cap.copyWith(color: C.plans, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            Text(DateFormat('EEE d MMM').format(_start.add(Duration(days: d - 1))), style: T.cap),
            const Spacer(),
            IconButton(
              tooltip: 'Add to day $d',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add_rounded, color: C.plans),
              onPressed: () => _addStop(d),
            ),
          ]),
        ),
        ..._stops(plan, d),
      ],
      TextButton.icon(
        onPressed: () => _addStop(days + 1),
        icon: const Icon(Icons.add_rounded, size: 18),
        label: Text('Add day ${days + 1}'),
      ),
    ];
  }

  List<Widget> _stops(List<Map> plan, int day) {
    final list = plan.where((i) => ((i['dayNo'] as num?)?.toInt() ?? 1) == day).toList()
      ..sort((a, b) => _timeKey(a['timeText']).compareTo(_timeKey(b['timeText'])));
    if (list.isEmpty) {
      return [
        InkWell(
          onTap: () => _addStop(day),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: Text(day == 1 ? 'Nothing planned yet. Add where you\'re going and when.' : 'Free day so far.', style: T.cap.copyWith(color: C.text3)),
          ),
        ),
      ];
    }
    return [
      for (final i in list)
        Dismissible(
          key: ValueKey('stop-${i['id']}'),
          direction: DismissDirection.endToStart,
          background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), color: C.errBg, child: Icon(Icons.delete_outline, color: C.errInk)),
          onDismissed: (_) => _remove(i),
          child: InkWell(
            onTap: () => _change(i, {'done': i['done'] != true}),
            onLongPress: () => _addStop(day, editing: i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 56,
                  child: Text(i['timeText'] ?? '', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text2)),
                ),
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 4, right: 10),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i['done'] == true ? C.owed : C.surface,
                    border: Border.all(color: i['done'] == true ? C.owed : C.plans, width: 2),
                  ),
                ),
                Expanded(
                  child: Text(
                    i['title'],
                    style: T.body.copyWith(
                      decoration: i['done'] == true ? TextDecoration.lineThrough : null,
                      color: i['done'] == true ? C.text3 : C.text,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
    ];
  }

  /// "7:00" before "13:30"; words ("Morning") keep their place after times.
  static String _timeKey(dynamic t) {
    final m = RegExp(r'^(\d{1,2})[:.](\d{2})').firstMatch('${t ?? ''}');
    if (m == null) return t == null ? '99' : '50$t';
    return '${m[1]!.padLeft(2, '0')}${m[2]}';
  }

  Future<void> _addStop(int day, {Map? editing}) async {
    final time = TextEditingController(text: editing?['timeText'] ?? '');
    final title = TextEditingController(text: editing?['title'] ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(editing == null ? 'Add to day $day' : 'Change this stop', style: T.t2),
          const Gap(12),
          Row(children: [
            SizedBox(
              width: 96,
              child: TextField(controller: time, decoration: const InputDecoration(labelText: 'When', hintText: '7:00')),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: title,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'What', hintText: 'Bus from Kalanki'),
                onSubmitted: (_) => Navigator.pop(c, true),
              ),
            ),
          ]),
          const Gap(14),
          Btn(editing == null ? 'Add' : 'Save', onPressed: () => Navigator.pop(c, true)),
          if (editing != null)
            Btn('Remove', kind: BtnKind.text, onPressed: () {
              Navigator.pop(c, false);
              _remove(editing);
            }),
        ]),
      ),
    );
    if (ok != true || title.text.trim().isEmpty) return;
    if (editing == null) {
      await _add([
        {'kind': 'PLAN', 'dayNo': day, 'timeText': time.text.trim(), 'title': title.text.trim()},
      ]);
    } else {
      await _change(editing, {'title': title.text.trim(), 'timeText': time.text.trim()});
    }
  }

  // ---- Packing ----

  List<Widget> _packing() {
    final pack = items!.where((i) => i['kind'] == 'PACK').toList();
    final done = pack.where((i) => i['done'] == true).length;
    final myId = sessionOf(context).myId;
    String? nameOf(dynamic id) {
      for (final u in _people) {
        if (u['id'] == id) return u['id'] == myId ? 'You' : firstName(u);
      }
      return null;
    }

    if (pack.isEmpty) {
      return [
        Text('Make one list everyone can see: who\'s bringing what, and what\'s packed.', style: T.cap),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in packTemplates.keys)
            ActionChip(
              avatar: Icon(t == 'Trek' ? Icons.terrain_rounded : t == 'Jungle' ? Icons.forest_rounded : Icons.location_city_rounded, size: 18),
              label: Text('Start a $t list'),
              onPressed: () => _add([for (final s in packTemplates[t]!) {'kind': 'PACK', 'title': s}]),
            ),
        ]),
        TextButton.icon(onPressed: _addPack, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add an item')),
      ];
    }
    return [
      Row(children: [
        Text('$done of ${pack.length} packed', style: T.body.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: done / pack.length, minHeight: 6, backgroundColor: C.neutralBg, color: C.owed),
          ),
        ),
      ]),
      for (final i in pack)
        Dismissible(
          key: ValueKey('pack-${i['id']}'),
          direction: DismissDirection.endToStart,
          background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), color: C.errBg, child: Icon(Icons.delete_outline, color: C.errInk)),
          onDismissed: (_) => _remove(i),
          child: Row(children: [
            Checkbox(value: i['done'] == true, activeColor: C.owed, onChanged: (v) => _change(i, {'done': v == true})),
            Expanded(
              child: Text(i['title'],
                  style: T.body.copyWith(decoration: i['done'] == true ? TextDecoration.lineThrough : null, color: i['done'] == true ? C.text3 : C.text)),
            ),
            // Who's bringing it: tap to take it yourself, tap again to let it go.
            if (i['assigneeId'] == null)
              IconButton(
                tooltip: 'I\'ll bring it',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.person_add_alt_1_outlined, size: 20, color: C.text3),
                onPressed: () => _change(i, {'assigneeId': myId}),
              )
            else
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: i['assigneeId'] == myId ? () => _change(i, {'unassign': true, 'assigneeId': null}) : null,
                child: Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: i['assigneeId'] == myId ? C.plans.withValues(alpha: 0.12) : C.neutralBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(nameOf(i['assigneeId']) ?? 'Someone',
                      style: T.cap.copyWith(fontWeight: FontWeight.w800, color: i['assigneeId'] == myId ? C.plans : C.text2)),
                ),
              ),
          ]),
        ),
      TextButton.icon(onPressed: _addPack, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add an item')),
      Text('Tap 👤 to bring something yourself. Swipe left to remove.', style: T.cap.copyWith(fontSize: 11.5, color: C.text3)),
    ];
  }

  Future<void> _addPack() async {
    final title = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(c).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Add to the packing list', style: T.t2),
          const Gap(12),
          TextField(
            controller: title,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Item', hintText: 'Speaker'),
            onSubmitted: (_) => Navigator.pop(c, true),
          ),
          const Gap(14),
          Btn('Add', onPressed: () => Navigator.pop(c, true)),
        ]),
      ),
    );
    if (ok == true && title.text.trim().isNotEmpty) await _add([{'kind': 'PACK', 'title': title.text.trim()}]);
  }
}

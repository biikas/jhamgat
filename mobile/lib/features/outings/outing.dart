import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'trip.dart';

Tag outingStatusTag(String? s) => switch (s) {
      'PLANNED' => const Tag('Planned', color: C.plans, icon: Icons.event_rounded),
      'ACTIVE' => const Tag('Happening', tone: Tone.ok, icon: Icons.bolt_rounded),
      'SETTLING' => const Tag('Paying up', tone: Tone.wait, icon: Icons.payments_rounded),
      'ARCHIVED' => const Tag('Archived'),
      'CANCELLED' => const Tag('Cancelled', tone: Tone.err),
      _ => Tag(s ?? ''),
    };

Color outingColor(String? s) => switch (s) {
      'ACTIVE' => C.owed,
      'SETTLING' => C.wait,
      'ARCHIVED' => const Color(0xFF98A2B3),
      'CANCELLED' => C.err,
      _ => C.plans,
    };

/// Compact plan row used on Home, the Outings tab and search.
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.plan, this.onTap});
  final Map plan;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final my = p['myRsvp'];
    final who = my == 'GOING' ? 'You\'re going' : my == 'MAYBE' ? 'You might go' : my == 'NOT_GOING' ? 'You\'re not going' : my == 'INVITED' ? 'Not answered yet' : null;
    final outstanding = (p['outstanding'] as num?) ?? 0;
    final color = outingColor(p['status']);
    final start = parseTime(p['startAt']);
    final meta = [p['groupName'], fmtRange(p['startAt'], p['endAt']), if (p['location'] != null) p['location']]
        .where((x) => x != null && x.toString().isNotEmpty)
        .join(' · ');
    return AppCard(onTap: onTap, gap: 10, semanticLabel: 'Outing ${p['title']}', children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Calendar tile in the outing's status colour.
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(color, Colors.white, 0.2)!, color]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(children: [
            Text(start == null ? '—' : DateFormat('MMM').format(start).toUpperCase(),
                style: T.base.copyWith(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white.withValues(alpha: 0.9), letterSpacing: 0.8)),
            Text(start == null ? '?' : '${start.day}', style: T.base.copyWith(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white, height: 1.1)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p['title'], style: T.t2),
            const SizedBox(height: 2),
            Text(meta, style: T.cap, maxLines: 2, overflow: TextOverflow.ellipsis),
          ]),
        ),
      ]),
      Wrap(spacing: 6, runSpacing: 6, children: [
        outingStatusTag(p['status']),
        Tag('${p['goingCount']} going', color: C.groups, icon: Icons.people_alt_rounded),
        if (who != null) Tag(who, color: my == 'GOING' ? C.owed : my == 'NOT_GOING' ? const Color(0xFF667085) : C.activity),
        if ((p['expenseCount'] as num? ?? 0) > 0)
          Tag('${p['expenseCount']} bill${p['expenseCount'] == 1 ? '' : 's'} · ${npr(p['expenseTotal'])}', icon: Icons.receipt_long_rounded),
        if (outstanding > 0) Tag('${npr(outstanding)} unpaid', color: C.owe),
      ]),
    ]);
  }
}

/// O02 · Outing overview: what, when, where, who, latest update, and what I need to do.
/// Discussion, expenses, people and summary are rows, not a second tab bar.
class OutingScreen extends StatefulWidget {
  const OutingScreen({super.key, required this.outingId});
  final int outingId;

  @override
  State<OutingScreen> createState() => _OutingScreenState();
}

class _OutingScreenState extends State<OutingScreen> {
  final key = GlobalKey<LoaderState<Map>>();
  bool rsvpBusy = false;

  Api get api => apiOf(context);
  void _reload() => key.currentState?.reload(silent: true);

  Future<void> _rsvp(String v) async {
    setState(() => rsvpBusy = true);
    try {
      await api.post('/api/outings/${widget.outingId}/rsvp', {'response': v});
      _reload();
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => rsvpBusy = false);
    }
  }

  Future<void> _archive(Map o) async {
    try {
      await api.post('/api/outings/${widget.outingId}/archive', {'acknowledgeOutstanding': false});
      _reload();
      if (mounted) toast(context, 'Archived. Bills and history stay available.');
    } on ApiError catch (e) {
      if (e.code != 'OUTSTANDING_EXISTS' || !mounted) {
        if (mounted) showErr(context, e);
        return;
      }
      final ok = await confirmDialog(context, title: 'Archive with bills not paid?', body: e.message, confirm: 'Archive anyway', cancel: 'Not now');
      if (!ok) return;
      try {
        await api.post('/api/outings/${widget.outingId}/archive', {'acknowledgeOutstanding': true});
        _reload();
      } catch (e2) {
        if (mounted) showErr(context, e2);
      }
    }
  }

  void _menu(Map o) {
    final status = o['status'];
    final open = status == 'PLANNED' || status == 'ACTIVE' || status == 'SETTLING';
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (open)
            ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Edit plan'), subtitle: const Text('People going are notified of changes'), onTap: () {
              Navigator.pop(c);
              context.push('/outings/${widget.outingId}/edit').then((_) => _reload());
            }),
          if (open)
            ListTile(leading: const Icon(Icons.push_pin_outlined), title: const Text('Pin an update'), onTap: () async {
              Navigator.pop(c);
              final note = await askText(context, title: 'Pinned update', hint: 'Meet at the ticket counter by 6:15', action: 'Pin', initial: o['pinnedNote'], required: false);
              if (note == null) return;
              try {
                await api.post('/api/outings/${widget.outingId}/pin', {'note': note});
                _reload();
              } catch (e) {
                if (mounted) showErr(context, e);
              }
            }),
          ListTile(leading: const Icon(Icons.replay), title: const Text('Plan again'), subtitle: const Text('New plan, no bills or payments copied'), onTap: () {
            Navigator.pop(c);
            context.push('/outings/${widget.outingId}/repeat');
          }),
          if (status != 'ARCHIVED' && status != 'CANCELLED')
            ListTile(leading: const Icon(Icons.inventory_2_outlined), title: const Text('Archive outing'), onTap: () {
              Navigator.pop(c);
              _archive(o);
            }),
          if (status == 'ARCHIVED' || status == 'CANCELLED')
            ListTile(leading: const Icon(Icons.unarchive_outlined), title: const Text('Reopen outing'), onTap: () async {
              Navigator.pop(c);
              await api.post('/api/outings/${widget.outingId}/reopen');
              _reload();
            }),
          if (status == 'PLANNED' || status == 'ACTIVE')
            ListTile(
              leading: Icon(Icons.event_busy, color: C.errInk),
              title: Text('Cancel plan', style: TextStyle(color: C.errInk)),
              subtitle: const Text('Stops reminders. Bills already added stay open.'),
              onTap: () async {
                Navigator.pop(c);
                final reason = await askText(context, title: 'Cancel ${o['title']}?', body: 'Everyone invited is told. Any bills already added (like non-refundable tickets) can still be paid.', hint: 'Reason (optional)', action: 'Cancel plan', required: false);
                if (reason == null) return;
                try {
                  await api.post('/api/outings/${widget.outingId}/cancel', {'reason': reason});
                  _reload();
                } catch (e) {
                  if (mounted) showErr(context, e);
                }
              },
            ),
        ]),
      ),
    );
  }

  /// Overlapping faces for one answer, "+n" past [max], or a dash when nobody picked it.
  Widget _faces(List people, int max) {
    if (people.isEmpty) return Text('–', style: T.cap.copyWith(color: C.text3));
    final shown = people.take(max).toList();
    const size = 30.0;
    return SizedBox(
      height: size,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: size + (shown.length - 1) * (size * 0.62),
          child: Stack(children: [
            for (var i = 0; i < shown.length; i++)
              Positioned(
                left: i * size * 0.62,
                child: Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: Avatar.of(shown[i]['user'], size: size - 4),
                ),
              ),
          ]),
        ),
        if (people.length > max) Padding(padding: const EdgeInsets.only(left: 4), child: Text('+${people.length - max}', style: T.cap.copyWith(fontWeight: FontWeight.w800))),
      ]),
    );
  }

  void _attendance(Map o) {
    final people = (o['people'] as List);
    final groups = {'GOING': 'Going', 'MAYBE': 'Maybe', 'INVITED': 'Not answered', 'NOT_GOING': 'Not going'};
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Text('Who\'s coming', style: T.t2),
          for (final entry in groups.entries) ...[
            if (people.any((p) => p['response'] == entry.key)) ...[
              const Gap(12),
              SectionLabel('${entry.value} · ${people.where((p) => p['response'] == entry.key).length}'),
              for (final p in people.where((p) => p['response'] == entry.key))
                RowTile(leading: Avatar.of(p['user']), title: p['user']['name'], subtitle: p['isOrganiser'] == true ? 'Organiser' : null, chevron: false),
            ],
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Loader<Map>(
      key: key,
      load: () async => await api.get('/api/outings/${widget.outingId}') as Map,
      builder: (context, o, reload) {
        final status = o['status'];
        final open = status == 'PLANNED' || status == 'ACTIVE';
        final canAddBill = status != 'ARCHIVED';
        final expenses = (o['expenses'] as List);
        final summary = o['summary'] as Map;
        return Scaffold(
          appBar: AppBar(
            title: Text(o['activityType'] == 'TRIP' ? 'Trip' : 'Outing'),
            leading: context.canPop() ? null : IconButton(tooltip: 'Chats', icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/groups')),
            actions: [if (o['canManage'] == true) IconButton(tooltip: 'Outing options', icon: const Icon(Icons.more_vert), onPressed: () => _menu(o))],
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              _hero(o, status),
              const Gap(14),
              if (status == 'CANCELLED')
                Note(
                  tone: Tone.err,
                  icon: Icons.event_busy,
                  title: 'Cancelled.',
                  text: '${o['statusReason'] ?? ''} ${expenses.isNotEmpty ? 'Bills already added stay open and can still be paid and confirmed.' : 'No reminders will be sent.'}',
                ),
              if (status == 'ARCHIVED')
                Note(
                  icon: Icons.inventory_2_outlined,
                  title: 'Archived.',
                  text: (o['outstanding'] as num) > 0
                      ? '${npr(o['outstanding'])} is still outstanding. Those bills stay open on Home until settled.'
                      : 'Everything is paid. Bills and their history stay here.',
                  tone: (o['outstanding'] as num) > 0 ? Tone.wait : Tone.neutral,
                ),
              if (status == 'CANCELLED' || status == 'ARCHIVED') const Gap(12),
              AppCard(children: [
                Row(children: [
                  Expanded(child: Text(open ? 'ARE YOU GOING?' : 'WHO WENT', style: T.lab)),
                  Text('${o['goingCount']} going${(o['maybeCount'] as num) > 0 ? ' · ${o['maybeCount']} maybe' : ''}', style: T.cap),
                ]),
                if (open)
                  Seg<String>(
                    options: const [('GOING', 'Going'), ('MAYBE', 'Maybe'), ('NOT_GOING', 'Not going')],
                    value: o['myRsvp'] == 'INVITED' ? null : o['myRsvp'],
                    color: o['myRsvp'] == 'NOT_GOING' ? const Color(0xFF667085) : o['myRsvp'] == 'MAYBE' ? C.wait : C.owed,
                    onChanged: rsvpBusy ? null : _rsvp,
                  ),
                // Who answered what: faces sit under the answer they picked, so each option shows its own people.
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _attendance(o),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(children: [
                      Row(children: [
                        for (final r in open ? const ['GOING', 'MAYBE', 'NOT_GOING'] : const ['GOING'])
                          Expanded(child: Center(child: _faces([for (final p in o['people'] as List) if (p['response'] == r) p], open ? 3 : 8))),
                      ]),
                      const Gap(6),
                      Row(children: [
                        if ((o['people'] as List).any((p) => p['response'] == 'INVITED'))
                          Text('${(o['people'] as List).where((p) => p['response'] == 'INVITED').length} not answered yet', style: T.cap),
                        const Spacer(),
                        Text('See everyone', style: T.cap.copyWith(color: C.plans, fontWeight: FontWeight.w800)),
                      ]),
                    ]),
                  ),
                ),
              ]),
              if (o['pinnedNote'] != null) ...[
                const Gap(12),
                Note(title: 'Pinned by ${firstName(o['pinnedBy'])}:', text: o['pinnedNote'], icon: Icons.push_pin_outlined),
              ],
              if (o['activityType'] == 'TRIP') ...[
                const Gap(12),
                TripPanel(key: ValueKey('trip-${o['expenseTotal']}-${o['goingCount']}'), outing: o),
              ],
              if (o['budgetPerPerson'] != null && o['activityType'] != 'TRIP') ...[
                const Gap(12),
                Note(text: 'Estimated budget ${npr(o['budgetPerPerson'])} per person. This is just a plan: nobody pays anything until a bill is added.', icon: Icons.savings_outlined),
              ],
              if (o['notes'] != null) ...[const Gap(12), Text(o['notes'], style: T.body)],
              if (o['latestUpdate'] != null) ...[
                const Gap(12),
                Text('LATEST · ${fmtAgo(o['latestUpdate']['at']).toUpperCase()}', style: T.lab),
                Text(o['latestUpdate']['text'], style: T.body, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
              const Gap(14),
              AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                RowTile(leading: const IconBadge(Icons.chat_bubble_rounded, color: C.chat, size: 36), title: 'Discussion', trailing: Text('${o['discussionCount']} message${o['discussionCount'] == 1 ? '' : 's'}', style: T.cap), onTap: () => context.push('/outings/${widget.outingId}/discussion')),
                const Hr(),
                RowTile(
                  leading: const IconBadge(Icons.payments_rounded, color: C.owed, size: 36),
                  title: 'Who has paid',
                  trailing: summary['allSettled'] == true ? const Tag('All paid', tone: Tone.ok) : null,
                  onTap: () => context.push('/outings/${widget.outingId}/summary'),
                ),
              ]),
              const Gap(16),
              SectionLabel('${expenses.length} bill${expenses.length == 1 ? '' : 's'} · ${npr(o['expenseTotal'])}', color: C.owe),
              const Gap(6),
              if (expenses.isEmpty)
                EmptyState(
                  icon: Icons.receipt_long_rounded,
                  color: C.owe,
                  title: 'No bills yet',
                  body: 'When someone pays, add the bill here. For a trip, add each day\'s bills to this one outing.',
                  actionLabel: canAddBill ? 'Add a bill' : null,
                  onAction: () => context.push('/expenses/new?groupId=${o['groupId']}&outingId=${widget.outingId}').then((_) => reload()),
                ),
              for (final e in expenses) Padding(padding: const EdgeInsets.only(bottom: 8), child: _expenseRow(e, reload)),
            ]),
          ),
          bottomNavigationBar: canAddBill && expenses.isNotEmpty
              ? Footer(children: [
                  Btn('Add a bill', icon: Icons.add, onPressed: () => context.push('/expenses/new?groupId=${o['groupId']}&outingId=${widget.outingId}').then((_) => reload())),
                ])
              : null,
        );
      },
    );
  }

  /// Gradient header in the outing's status colour: group, status, title, when, where, organiser.
  Widget _hero(Map o, String? status) {
    final color = outingColor(status);
    final white = T.body.copyWith(color: Colors.white.withValues(alpha: 0.9));
    Widget chip(String text, IconData icon, {VoidCallback? onTap}) => GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 5),
              Text(text, style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
            ]),
          ),
        );
    return Container(
      margin: const EdgeInsets.only(top: 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.black, 0.12)!, color, Color.lerp(color, Colors.white, 0.25)!],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: S.glow(color),
      ),
      child: Stack(children: [
        Positioned(right: -30, top: -40, child: Container(width: 140, height: 140, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.1)))),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 6, children: [
              chip(o['groupName'] ?? 'Group', Icons.group_rounded, onTap: () => context.push('/groups/${o['groupId']}')),
              chip(outingStatusTag(status).text, Icons.event_rounded),
            ]),
            const SizedBox(height: 12),
            Text(o['title'], style: T.t1.copyWith(color: Colors.white)),
            const SizedBox(height: 10),
            Row(children: [
              const Icon(Icons.schedule_rounded, size: 17, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text(fmtRange(o['startAt'], o['endAt']), style: white)),
            ]),
            if (o['location'] != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.place_rounded, size: 17, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(child: Text(o['location'], style: white)),
                if (o['mapLink'] != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white, minimumSize: const Size(0, 36)),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: o['mapLink']));
                      toast(context, 'Map link copied');
                    },
                    child: const Text('Copy map link'),
                  ),
              ]),
            ],
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.person_rounded, size: 17, color: Colors.white),
              const SizedBox(width: 8),
              Text('Organised by ${firstName(o['organiser'])}', style: white),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _expenseRow(Map e, Future<void> Function() reload) {
    final me = e['me'] as Map?;
    final ps = e['payerSummary'] as Map?;
    String line;
    Widget tag;
    if (e['status'] == 'VOIDED') {
      line = 'Removed';
      tag = const Tag('Removed');
    } else if (e['status'] == 'AWAITING_PAYER_APPROVAL') {
      line = 'Paid by ${firstName(e['payer'])} · awaiting their approval';
      tag = const Tag('Awaiting payer', tone: Tone.wait);
    } else if (ps != null) {
      line = 'Paid by you · ${npr(ps['confirmed'])} of ${npr(ps['recoverable'])} repaid';
      tag = ps['outstanding'] == 0 ? const Tag('All paid', tone: Tone.ok) : Tag('${npr(ps['outstanding'])} not paid', tone: Tone.wait);
    } else if (me != null) {
      line = 'Paid by ${firstName(e['payer'])} · your share ${npr(me['share'])}';
      tag = shareTag(me['state']);
    } else {
      line = 'Paid by ${firstName(e['payer'])} · you weren\'t included';
      tag = const Tag('Not included');
    }
    return AppCard(onTap: () => context.push('/expenses/${e['id']}').then((_) => reload()), gap: 6, children: [
      Row(children: [Expanded(child: Text(e['title'], style: T.t2)), Text(npr(e['total']), style: T.amt)]),
      Row(children: [Expanded(child: Text('${fmtDate(e['expenseDate'])} · $line', style: T.cap)), const SizedBox(width: 6), tag]),
    ]);
  }
}

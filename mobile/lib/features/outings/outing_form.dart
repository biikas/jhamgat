import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// O01 · Create or edit a plan. F01 · Plan again: a review screen for a new plan based on an old one;
/// nothing financial is copied.
class OutingFormScreen extends StatefulWidget {
  const OutingFormScreen({super.key, this.groupId, this.outingId, this.repeatFromId, this.prefillTitle, this.prefillLocation, this.prefillNotes, this.prefillType, this.prefillMapLink});
  final int? groupId;
  final int? outingId;
  final int? repeatFromId;

  /// "Plan this" from a community post.
  final String? prefillTitle;
  final String? prefillLocation;
  final String? prefillNotes;
  final String? prefillMapLink;
  final String? prefillType;

  @override
  State<OutingFormScreen> createState() => _OutingFormScreenState();
}

class _OutingFormScreenState extends State<OutingFormScreen> {
  final title = TextEditingController();
  final location = TextEditingController();
  final mapLink = TextEditingController();
  final budget = TextEditingController();
  final notes = TextEditingController();
  final changeNote = TextEditingController();
  String type = 'DINNER';
  DateTime start = DateTime.now().add(const Duration(days: 7)).copyWith(hour: 18, minute: 0, second: 0, millisecond: 0, microsecond: 0);
  DateTime? end;
  bool multiDay = false;
  List members = [];
  Set<int> invited = {};
  bool sameParticipants = true;
  Map? source;
  bool loading = true;
  bool busy = false;
  String? error;
  int? groupId;

  bool get editing => widget.outingId != null;
  bool get repeating => widget.repeatFromId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = apiOf(context);
    try {
      if (editing || repeating) {
        final o = await api.get('/api/outings/${widget.outingId ?? widget.repeatFromId}');
        groupId = o['groupId'];
        source = o;
        title.text = repeating ? o['title'] : o['title'];
        location.text = o['location'] ?? '';
        mapLink.text = o['mapLink'] ?? '';
        type = o['activityType'] ?? 'OTHER';
        if (o['budgetPerPerson'] != null) budget.text = rupeesInput((o['budgetPerPerson'] as num).toInt());
        if (editing) {
          notes.text = o['notes'] ?? '';
          start = parseTime(o['startAt'])!;
          end = parseTime(o['endAt']);
          multiDay = end != null && (end!.day != start.day || end!.month != start.month);
        } else {
          final old = parseTime(o['startAt'])!;
          start = DateTime.now().add(const Duration(days: 7)).copyWith(hour: old.hour, minute: old.minute, second: 0, millisecond: 0, microsecond: 0);
        }
      } else {
        groupId = widget.groupId;
        title.text = widget.prefillTitle ?? '';
        location.text = widget.prefillLocation ?? '';
        notes.text = widget.prefillNotes ?? '';
        mapLink.text = widget.prefillMapLink ?? '';
        if (widget.prefillType != null) type = widget.prefillType!;
      }
      final g = await api.get('/api/groups/$groupId');
      members = g['members'];
      invited = {for (final m in members) m['user']['id'] as int};
    } catch (e) {
      error = e.toString();
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _pickDate(bool isEnd) async {
    final base = isEnd ? (end ?? start) : start;
    final d = await showDatePicker(context: context, initialDate: base, firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now().add(const Duration(days: 730)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (t == null) return;
    final v = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    setState(() {
      if (isEnd) {
        end = v;
      } else {
        start = v;
        if (end != null && end!.isBefore(start)) end = null;
      }
    });
  }

  Future<void> save() async {
    final b = budget.text.trim().isEmpty ? null : parsePaisa(budget.text);
    if (budget.text.trim().isNotEmpty && b == null) {
      setState(() => error = 'Enter the budget as a number, like 1000.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final api = apiOf(context);
    try {
      Map r;
      if (repeating) {
        r = await api.post('/api/outings/${widget.repeatFromId}/repeat', {
          'title': title.text,
          'startAt': start.toUtc().toIso8601String(),
          'endAt': multiDay ? end?.toUtc().toIso8601String() : null,
          'location': location.text,
          'sameParticipants': sameParticipants,
        });
      } else {
        final body = {
          'title': title.text,
          'activityType': type,
          'startAt': start.toUtc().toIso8601String(),
          'endAt': multiDay ? end?.toUtc().toIso8601String() : null,
          'location': location.text,
          'mapLink': mapLink.text,
          'budgetPerPersonMinor': b,
          'notes': notes.text,
          'inviteeIds': invited.toList(),
          'changeNote': changeNote.text,
        };
        r = editing ? await api.put('/api/outings/${widget.outingId}', body) : await api.post('/api/groups/$groupId/outings', body);
      }
      if (!mounted) return;
      if (editing) {
        context.pop(true);
      } else {
        context.pushReplacement('/outings/${r['id']}');
        toast(context, repeating ? 'New plan created. The original outing is unchanged.' : 'Plan posted to the group chat.');
      }
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = repeating ? 'Plan again' : editing ? 'Edit plan' : 'Plan an outing';
    if (loading) return Scaffold(appBar: AppBar(title: Text(label)), body: const Center(child: CircularProgressIndicator()));
    return PopScope(
      canPop: title.text.isEmpty || editing,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmDialog(context, title: 'Discard this plan?', body: "It hasn't been posted.", confirm: 'Discard', destructive: true, cancel: 'Keep editing') && context.mounted) {
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(label)),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (repeating) ...[
            Note(
              icon: Icons.replay,
              tone: Tone.ok,
              text: 'Based on "${source?['title']}". Only the name, place and people are suggested. No bills, payments or receipts are copied, and the original outing stays as it is.',
            ),
            const Gap(16),
          ],
          TextField(controller: title, maxLength: 80, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'What\'s the plan?', hintText: 'Saturday Movie & Dinner'), onChanged: (_) => setState(() {})),
          if (!repeating) ...[
            Text('TYPE', style: T.lab),
            const Gap(8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (v, l) in const [('DINNER', 'Dinner'), ('MOVIE', 'Movie'), ('TRIP', 'Trip'), ('SPORTS', 'Sports'), ('PARTY', 'Party'), ('OTHER', 'Other')])
                ChoiceChip(label: Text(l), selected: type == v, onSelected: (_) => setState(() => type = v)),
            ]),
            const Gap(16),
          ],
          AppCard(gap: 4, children: [
            RowTile(title: multiDay ? 'Starts' : 'When', subtitle: DateFormat('EEE d MMM yyyy, h:mm a').format(start), trailing: const Icon(Icons.event, color: C.accent), chevron: false, onTap: () => _pickDate(false)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Several days', style: T.body),
              value: multiDay,
              onChanged: (v) => setState(() {
                multiDay = v;
                end = v ? (end ?? start.add(const Duration(days: 2))) : null;
              }),
            ),
            if (multiDay)
              RowTile(title: 'Ends', subtitle: end == null ? 'Choose' : DateFormat('EEE d MMM yyyy, h:mm a').format(end!), trailing: const Icon(Icons.event, color: C.accent), chevron: false, onTap: () => _pickDate(true)),
          ]),
          const Gap(16),
          TextField(controller: location, decoration: const InputDecoration(labelText: 'Where', hintText: 'QFX Labim Mall, Lalitpur')),
          if (!repeating) ...[
            const Gap(12),
            TextField(controller: mapLink, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Map link (optional)')),
            const Gap(12),
            TextField(
              controller: budget,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Estimated budget per person (optional)', prefixText: 'NPR ', helperText: 'Just a plan. Nobody pays anything until a real bill is added.', helperMaxLines: 2),
            ),
            const Gap(12),
            TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Notes (optional)', hintText: 'Tickets, meeting point, what to bring')),
          ],
          if (editing) ...[
            const Gap(12),
            TextField(controller: changeNote, decoration: const InputDecoration(labelText: 'What changed? (sent to people going)', hintText: 'Moved to 7 PM, traffic')),
          ],
          const Gap(16),
          if (repeating)
            AppCard(children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Invite the same people', style: T.body),
                subtitle: Text('Everyone who went last time. Others can still RSVP.', style: T.cap),
                value: sameParticipants,
                onChanged: (v) => setState(() => sameParticipants = v),
              ),
            ])
          else if (!editing) ...[
            SectionLabel('Invite · ${invited.length} of ${members.length}'),
            AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), children: [
              for (final m in members)
                CheckboxListTile(
                  value: invited.contains(m['user']['id']),
                  onChanged: m['isMe'] == true ? null : (v) => setState(() => v == true ? invited.add(m['user']['id']) : invited.remove(m['user']['id'])),
                  secondary: Avatar.of(m['user']),
                  title: Text('${m['user']['name']}${m['isMe'] == true ? ' (you, organiser)' : ''}'),
                ),
            ]),
          ],
          if (error != null) ...[const Gap(12), Note(tone: Tone.err, text: error)],
          if (repeating) ...[
            const Gap(16),
            const SectionLabel('Money on the new plan'),
            AppCard(children: [
              AmountRow('Bills', 0, trailingText: 'None yet'),
              AmountRow('Payments', 0, trailingText: 'None yet'),
            ]),
          ],
        ]),
        bottomNavigationBar: Footer(children: [
          Btn(repeating ? 'Create new plan' : editing ? 'Save and notify' : 'Post plan to chat',
              busy: busy, onPressed: title.text.trim().isEmpty || (multiDay && end == null) ? null : save),
        ]),
      ),
    );
  }
}

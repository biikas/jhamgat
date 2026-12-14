import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/device.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

const _violet = Color(0xFF7A5AF8);
const _blue = Color(0xFF2F6BFF);
const _pink = Color(0xFFE6399B);
const _glass = Colors.white;
const _glassBorder = Color(0xFFE6E2F8);
const _paper = Color(0xFFF7F6FD);

/// The Jhamgat assistant: talk to it (by voice or typing) to set reminders, which arrive in your Jhamgat chat with a
/// notification, and to have it remember things for you. Free, with a daily message allowance set on the server.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> with TickerProviderStateMixin {
  final input = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();
  Map<String, dynamic>? state;
  Object? error;
  bool sending = false;
  String? pendingText;

  /// What the agent actually did for each reply (worked out from the reminders and notes before and after), shown
  /// under that reply as receipts: "Reminder scheduled · Call mum · Tomorrow, 9:00 AM".
  final receipts = <String, List<(IconData, Color, String, String)>>{};

  /// The working trace while a request runs: read → check → act.
  int step = 0;
  Timer? stepper;

  /// Drives the aurora, the orb and the mic glow.
  late final AnimationController pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();

  static const _ideas = [
    (Icons.alarm_rounded, 'Remind me to call mum tomorrow at 9 am'),
    (Icons.home_rounded, 'Remind me to pay rent on the 1st at 10 am'),
    (Icons.two_wheeler_rounded, 'Remember my bike number is Ba 12 Pa 3456'),
    (Icons.event_note_rounded, 'What reminders do I have?'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
    input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    pulse.dispose();
    stepper?.cancel();
    input.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await apiOf(context).get('/api/assistant'));
      if (!mounted) return;
      setState(() {
        state = r;
        error = null;
      });
      _down();
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        // The welcome page starts at the top; only a conversation follows its newest message.
        final empty = ((state?['messages'] as List?) ?? const []).isEmpty && pendingText == null;
        if (scroll.hasClients && !empty) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
      });

  Future<void> _send([String? text]) async {
    final t = (text ?? input.text).trim();
    if (t.isEmpty || sending) return;
    final api = apiOf(context);
    HapticFeedback.lightImpact();
    input.clear();
    final before = state;
    setState(() {
      sending = true;
      pendingText = t;
      step = 0;
    });
    stepper?.cancel();
    stepper = Timer.periodic(const Duration(milliseconds: 1100), (_) {
      if (mounted && step < 2) setState(() => step++);
    });
    _down();
    try {
      final r = Map<String, dynamic>.from(await api.longPost('/api/assistant/ask', {'text': t}, timeout: const Duration(seconds: 60)));
      if (!mounted) return;
      final done = _diff(before, r);
      final last = ((r['messages'] as List?) ?? const []).lastWhere((m) => m['role'] != 'user', orElse: () => null);
      setState(() {
        state = r;
        if (last != null && done.isNotEmpty) receipts['${last['id']}'] = done;
      });
    } catch (e) {
      if (!mounted) return;
      input.text = t;
      showErr(context, e);
    } finally {
      if (mounted) {
        stepper?.cancel();
        setState(() {
          sending = false;
          pendingText = null;
        });
        _down();
      }
    }
  }

  static const _green = Color(0xFF12B76A);

  List<(IconData, Color, String, String)> _diff(Map<String, dynamic>? a, Map<String, dynamic> b) {
    List ls(Map? m, String k) => (m?[k] as List?) ?? const [];
    final out = <(IconData, Color, String, String)>[];
    final oldR = {for (final r in ls(a, 'reminders')) r['id']: r};
    final newR = {for (final r in ls(b, 'reminders')) r['id']: r};
    for (final r in newR.values) {
      if (!oldR.containsKey(r['id'])) out.add((Icons.alarm_on_rounded, _green, 'Reminder scheduled', '${r['text']} · ${_when(r['dueAt'])}'));
    }
    for (final r in oldR.values) {
      if (!newR.containsKey(r['id'])) out.add((Icons.alarm_off_rounded, C.oweInk, 'Reminder cancelled', '${r['text']}'));
    }
    final oldM = {for (final m in ls(a, 'memories')) m['id']: m};
    final newM = {for (final m in ls(b, 'memories')) m['id']: m};
    for (final m in newM.values) {
      if (!oldM.containsKey(m['id'])) out.add((Icons.bookmark_added_rounded, _violet, 'Saved to memory', '${m['fact']}'));
    }
    for (final m in oldM.values) {
      if (!newM.containsKey(m['id'])) out.add((Icons.bookmark_remove_rounded, C.text2, 'Forgotten', '${m['fact']}'));
    }
    return out;
  }

  /// Starts a request in the box for the person to finish ("Remind me to …").
  void _prefill(String text) {
    HapticFeedback.selectionClick();
    input.text = text;
    input.selection = TextSelection.collapsed(offset: text.length);
    focus.requestFocus();
  }

  static String _until(dynamic at) {
    final d = DateTime.tryParse('$at')?.toLocal();
    if (d == null) return '';
    final m = d.difference(DateTime.now()).inMinutes;
    if (m < 1) return 'now';
    if (m < 60) return 'in $m min';
    if (m < 60 * 24) return 'in ${(m / 60).round()} h';
    return 'in ${(m / 1440).round()} d';
  }

  Future<void> _voice() async {
    if (sending) return;
    HapticFeedback.mediumImpact();
    final t = await Device.listen(prompt: 'Talk to Jhamgat');
    if (t != null && mounted) _send(t);
  }

  Future<void> _delete(String path) async {
    try {
      final r = Map<String, dynamic>.from(await apiOf(context).delete(path));
      if (mounted) setState(() => state = r);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  static String _when(dynamic at) {
    final d = DateTime.tryParse('$at')?.toLocal();
    if (d == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(d.year, d.month, d.day).difference(today).inDays;
    final time = DateFormat('h:mm a').format(d);
    if (days == 0) return 'Today, $time';
    if (days == 1) return 'Tomorrow, $time';
    if (days < 7) return '${DateFormat('EEEE').format(d)}, $time';
    return '${DateFormat('d MMM${d.year == now.year ? '' : ' yyyy'}').format(d)}, $time';
  }

  String get _firstName {
    final n = (sessionOf(context).me?['displayName'] ?? '').toString().trim();
    return n.isEmpty ? '' : n.split(' ').first;
  }

  // ---------------------------------------------------------------- saved reminders and facts

  void _openSaved() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final rs = (state?['reminders'] as List?) ?? const [];
        final ms = (state?['memories'] as List?) ?? const [];
        final white = T.body.copyWith(color: C.text);
        final dim = T.cap.copyWith(color: C.text2);
        Widget head(IconData i, String t, int n) => Row(children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), gradient: const LinearGradient(colors: [_violet, _blue])),
                child: Icon(i, color: Colors.white, size: 17),
              ),
              const SizedBox(width: 10),
              Text(t, style: T.body.copyWith(color: C.text, fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(width: 8),
              if (n > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(10)),
                  child: Text('$n', style: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w700)),
                ),
            ]);
        Widget row({required IconData icon, required String title, String? sub, required VoidCallback onDelete, required String tip}) => Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
              decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(16), border: Border.all(color: _glassBorder)),
              child: Row(children: [
                Icon(icon, color: _violet, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: white),
                    if (sub != null) Text(sub, style: dim),
                  ]),
                ),
                IconButton(tooltip: tip, onPressed: onDelete, icon: const Icon(Icons.close_rounded, color: Color(0xFF9AA3B5))),
              ]),
            );
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          maxChildSize: 0.92,
          builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 12, 20, 28), children: [
            Center(child: Container(width: 38, height: 4, decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(2)))),
            const Gap(18),
            head(Icons.alarm_rounded, 'Upcoming reminders', rs.length),
            if (rs.isEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('None yet. Try: "Remind me to call mum tomorrow at 9".', style: dim)),
            for (final r in rs)
              row(
                icon: Icons.notifications_active_rounded,
                title: '${r['text']}',
                sub: _when(r['dueAt']),
                tip: 'Cancel reminder',
                onDelete: () async {
                  await _delete('/api/assistant/reminders/${r['id']}');
                  set(() {});
                },
              ),
            const Gap(26),
            head(Icons.psychology_rounded, 'Things I remember', ms.length),
            if (ms.isEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Nothing yet. Say "Remember that…" and it stays here.', style: dim)),
            for (final m in ms)
              row(
                icon: Icons.bookmark_rounded,
                title: '${m['fact']}',
                tip: 'Forget',
                onDelete: () async {
                  await _delete('/api/assistant/memories/${m['id']}');
                  set(() {});
                },
              ),
            const Gap(18),
            Row(children: [
              const Icon(Icons.lock_rounded, size: 15, color: Color(0xFF9AA3B5)),
              const SizedBox(width: 8),
              Expanded(child: Text('Only you can see these. Reminders arrive as a notification and a message in your Jhamgat chat.', style: dim.copyWith(fontSize: 12.5))),
            ]),
          ]),
        );
      }),
    );
  }

  // ---------------------------------------------------------------- the screen

  @override
  Widget build(BuildContext context) {
    final s = state;
    final msgs = (s?['messages'] as List?) ?? const [];
    final reminders = (s?['reminders'] as List?) ?? const [];
    final memories = (s?['memories'] as List?) ?? const [];
    final left = ((s?['limits'] as Map?)?['messagesLeft'] as num?)?.toInt();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _paper,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: const Border(bottom: BorderSide(color: _glassBorder)),
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          foregroundColor: C.text,
          titleSpacing: 0,
          title: Row(children: [
            _Orb(pulse: pulse, size: 34, rings: false),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('Jhamgat AI', style: T.t2.copyWith(color: C.text)),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(color: const Color(0xFFF1EDFF), borderRadius: BorderRadius.circular(6)),
                  child: Text('AGENT', style: T.lab.copyWith(color: _violet, fontSize: 9.5, letterSpacing: 0.8, fontWeight: FontWeight.w800)),
                ),
              ]),
              Row(children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: sending ? const Color(0xFFF79009) : _green, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Text(sending ? 'Working on it…' : 'Ready', style: T.cap.copyWith(color: C.text2, fontSize: 12)),
              ]),
            ]),
          ]),
          actions: [
            IconButton(
              tooltip: 'Reminders and saved things',
              onPressed: s == null ? null : _openSaved,
              icon: Badge(
                isLabelVisible: reminders.isNotEmpty,
                backgroundColor: _pink,
                label: Text('${reminders.length}'),
                child: const Icon(Icons.alarm_rounded),
              ),
            ),
            PopupMenuButton<String>(
              iconColor: C.text,
              onSelected: (v) {
                if (v == 'clear') _delete('/api/assistant/history');
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Clear conversation'))],
            ),
          ],
        ),
        body: Stack(children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.zero,
              child: s == null
                ? Center(
                    child: error != null
                        ? Padding(
                            padding: const EdgeInsets.all(20),
                            child: Material(borderRadius: BorderRadius.circular(18), child: ErrorPanel(error: error!, onRetry: _load)),
                          )
                        : _Orb(pulse: pulse, size: 90),
                  )
                : s['enabled'] != true
                    ? Center(child: Text('The assistant isn\'t switched on yet.', style: T.body.copyWith(color: C.text2)))
                    : Column(children: [
                        if (msgs.isNotEmpty && (reminders.isNotEmpty || memories.isNotEmpty)) _savedStrip(reminders, memories),
                        Expanded(
                          child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 12, 16, 16), children: [
                            if (msgs.isEmpty && pendingText == null) ..._intro(),
                            for (final m in msgs)
                              _Appear(key: ValueKey('m${m['id']}'), child: _bubble('${m['text']}', mine: m['role'] == 'user', done: receipts['${m['id']}'])),
                            if (pendingText != null) ...[
                              _Appear(key: const ValueKey('pending'), child: _bubble(pendingText!, mine: true)),
                              _Appear(key: const ValueKey('thinking'), child: _thinking()),
                            ],
                          ]),
                        ),
                        _composer(left),
                      ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _savedStrip(List reminders, List memories) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _openSaved,
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(16), border: Border.all(color: _glassBorder)),
              child: Row(children: [
                const Icon(Icons.notifications_active_rounded, size: 18, color: Color(0xFFFFC94D)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    reminders.isNotEmpty
                        ? 'Next: ${reminders.first['text']} · ${_when(reminders.first['dueAt'])}'
                        : '${memories.length} saved ${memories.length == 1 ? 'thing' : 'things'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: C.text2),
              ]),
            ),
          ),
        ),
      );

  List<Widget> _intro() {
    final rs = (state?['reminders'] as List?) ?? const [];
    final ms = (state?['memories'] as List?) ?? const [];
    Widget panel({required Widget child}) => Container(
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _glassBorder)),
          child: child,
        );
    Widget action(IconData icon, String title, String sub, VoidCallback onTap) => Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Ink(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: _glassBorder)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: const Color(0xFFF1EDFF), borderRadius: BorderRadius.circular(10)),
                  child: Icon(icon, color: _violet, size: 19),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12)),
                ]),
              ]),
            ),
          ),
        );
    return [
      const Gap(4),
      Row(children: [
        _Orb(pulse: pulse, size: 44, rings: false),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_firstName.isEmpty ? 'Hello' : 'Hello, $_firstName', style: T.cap.copyWith(color: C.text2, fontSize: 13.5)),
            Text('What should I take care of?', style: T.t1.copyWith(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
          ]),
        ),
      ]),
      const Gap(18),
      // The agent's live state: what it is watching for you right now.
      panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 4),
            child: Row(children: [
              Text('ACTIVE TASKS', style: T.lab.copyWith(color: C.text2, letterSpacing: 1.1)),
              const SizedBox(width: 8),
              if (rs.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xFFF1EDFF), borderRadius: BorderRadius.circular(8)),
                  child: Text('${rs.length}', style: T.cap.copyWith(color: _violet, fontWeight: FontWeight.w800, fontSize: 11.5)),
                ),
              const Spacer(),
              TextButton(onPressed: _openSaved, child: const Text('View all')),
            ]),
          ),
          if (rs.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Text('Nothing scheduled. Ask me to remind you about anything, at any time.', style: T.cap),
            ),
          for (final r in rs.take(3))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              child: Row(children: [
                const Icon(Icons.schedule_rounded, size: 18, color: _violet),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['text']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w600, fontSize: 14)),
                    Text(_when(r['dueAt']), style: T.cap.copyWith(fontSize: 12)),
                  ]),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: C.bg, borderRadius: BorderRadius.circular(8)),
                  child: Text(_until(r['dueAt']), style: T.cap.copyWith(fontWeight: FontWeight.w700, fontSize: 11.5, color: C.text)),
                ),
              ]),
            ),
          const Divider(height: 1, color: _glassBorder),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(children: [
              const Icon(Icons.memory_rounded, size: 17, color: C.text2),
              const SizedBox(width: 8),
              Expanded(
                child: Text(ms.isEmpty ? 'Nothing in memory yet' : '${ms.length} ${ms.length == 1 ? 'thing' : 'things'} in memory, private to you',
                    style: T.cap.copyWith(fontSize: 12.5)),
              ),
            ]),
          ),
        ]),
      ),
      const Gap(20),
      Text('QUICK ACTIONS', style: T.lab.copyWith(color: C.text2, letterSpacing: 1.1)),
      const Gap(10),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.75,
        children: [
          action(Icons.add_alarm_rounded, 'Schedule a reminder', 'Any time, any day', () => _prefill('Remind me to ')),
          action(Icons.bookmark_add_rounded, 'Save to memory', 'Numbers, dates, details', () => _prefill('Remember that ')),
          action(Icons.checklist_rounded, 'Review reminders', 'What\'s coming up', () => _send('What reminders do I have?')),
          action(Icons.bookmark_remove_rounded, 'Forget something', 'Remove a saved detail', () => _prefill('Forget ')),
        ],
      ),
      const Gap(20),
      Text('TRY ASKING', style: T.lab.copyWith(color: C.text2, letterSpacing: 1.1)),
      const Gap(10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (_, idea) in _ideas)
          ActionChip(
            label: Text(idea, style: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w600)),
            backgroundColor: Colors.white,
            side: const BorderSide(color: _glassBorder),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onPressed: () => _send(idea),
          ),
      ]),
    ];
  }

  Widget _bubble(String text, {required bool mine, List<(IconData, Color, String, String)>? done}) {
    final w = MediaQuery.sizeOf(context).width;
    final body = Container(
      constraints: BoxConstraints(maxWidth: w * (mine ? 0.78 : 0.72)),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
      decoration: BoxDecoration(
        gradient: mine ? const LinearGradient(colors: [_violet, _blue], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
        color: mine ? null : _glass,
        border: mine ? null : Border.all(color: _glassBorder),
        boxShadow: mine ? [BoxShadow(color: _violet.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))] : null,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(20),
          topRight: const Radius.circular(20),
          bottomLeft: Radius.circular(mine ? 20 : 6),
          bottomRight: Radius.circular(mine ? 6 : 20),
        ),
      ),
      child: SelectableText(text, style: T.body.copyWith(color: mine ? Colors.white : C.text, height: 1.42)),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start, crossAxisAlignment: CrossAxisAlignment.end, children: [
        if (!mine) ...[_Orb(pulse: pulse, size: 26, rings: false), const SizedBox(width: 8)],
        Flexible(
          child: done == null || done.isEmpty
              ? body
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  body,
                  for (final (icon, color, title, detail) in done)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      constraints: BoxConstraints(maxWidth: w * 0.72),
                      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _glassBorder)),
                      child: Row(children: [
                        Icon(icon, size: 18, color: color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title, style: T.cap.copyWith(fontWeight: FontWeight.w800, color: C.text, fontSize: 12.5)),
                            Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12)),
                          ]),
                        ),
                        const Icon(Icons.check_circle_rounded, size: 16, color: _green),
                      ]),
                    ),
                ]),
        ),
      ]),
    );
  }

  Widget _thinking() {
    const steps = ['Reading your request', 'Checking your reminders and memory', 'Taking action'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Orb(pulse: pulse, size: 26, rings: false),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _glassBorder), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox.square(
                    dimension: 16,
                    child: i < step
                        ? const Icon(Icons.check_circle_rounded, size: 16, color: _green)
                        : i == step
                            ? const Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2, color: _violet))
                            : const Icon(Icons.radio_button_unchecked_rounded, size: 16, color: Color(0xFFD0D5DD)),
                  ),
                  const SizedBox(width: 8),
                  Text(steps[i],
                      style: T.cap.copyWith(
                          fontSize: 12.5, color: i <= step ? C.text : const Color(0xFF98A2B3), fontWeight: i == step ? FontWeight.w700 : FontWeight.w500)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _composer(int? left) {
    final typed = input.text.trim().isNotEmpty;
    return Container(
      padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: _paper,
        border: const Border(top: BorderSide(color: _glassBorder)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (left != null && left <= 5)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(left == 0 ? 'No free messages left today. Your reminders still work.' : '$left free messages left today',
                style: T.cap.copyWith(color: C.text2, fontSize: 12)),
          ),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: _glass, borderRadius: BorderRadius.circular(26), border: Border.all(color: _glassBorder)),
              child: TextField(
                controller: input,
                focusNode: focus,
                enabled: !sending,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                cursorColor: _violet,
                style: T.body.copyWith(color: C.text),
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Ask or tell me anything…',
                  hintStyle: T.body.copyWith(color: Color(0xFF9AA3B5)),
                  counterText: '',
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Mic when empty (with a soft pulse, so voice is obvious); send when there's text.
          GestureDetector(
            onTap: sending ? null : (typed || !Device.supported ? () => _send() : _voice),
            child: AnimatedBuilder(
              animation: pulse,
              builder: (_, child) {
                final glow = typed || sending ? 0.0 : math.sin(pulse.value * math.pi);
                return Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(colors: [_violet, _blue], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    boxShadow: [BoxShadow(color: _violet.withValues(alpha: 0.35 + 0.35 * glow), blurRadius: 14 + 16 * glow, spreadRadius: 2 * glow)],
                  ),
                  child: child,
                );
              },
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: sending
                    ? const Padding(key: ValueKey('s'), padding: EdgeInsets.all(15), child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Icon(typed || !Device.supported ? Icons.arrow_upward_rounded : Icons.mic_rounded,
                        key: ValueKey(typed), color: Colors.white, size: 26),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- pieces

/// The assistant's face: a glowing gradient orb that breathes, with ripples spreading from it.
class _Orb extends StatelessWidget {
  const _Orb({required this.pulse, required this.size, this.rings = true});
  final Animation<double> pulse;
  final double size;
  final bool rings;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, _) {
        final t = pulse.value;
        const breathe = 1.0;
        final box = rings ? size * 1.9 : size;
        return SizedBox.square(
          dimension: box,
          child: Stack(alignment: Alignment.center, children: [
            if (rings)
              for (var i = 0; i < 3; i++)
                Builder(builder: (_) {
                  final p = (t + i / 3) % 1.0;
                  return Opacity(
                    opacity: (1 - p) * 0.22,
                    child: Container(
                      width: size * (1 + 0.9 * p),
                      height: size * (1 + 0.9 * p),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFFB9A8FF), width: 1.6)),
                    ),
                  );
                }),
            Transform.scale(
              scale: breathe,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [_violet, _blue], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  boxShadow: [BoxShadow(color: _violet.withValues(alpha: 0.25), blurRadius: size * 0.3, offset: Offset(0, size * 0.06))],
                ),
                child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: size * 0.46),
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// Fades and slides a child in once, when it first appears.
class _Appear extends StatelessWidget {
  const _Appear({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 420) + delay,
        curve: Interval(delay.inMilliseconds / (420 + delay.inMilliseconds), 1, curve: Curves.easeOutCubic),
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)),
        child: child,
      );
}

/// The button above "New chat" that opens the assistant: a small living orb, so it's noticed.
class AssistantButton extends StatefulWidget {
  const AssistantButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  State<AssistantButton> createState() => _AssistantButtonState();
}

class _AssistantButtonState extends State<AssistantButton> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Jhamgat AI assistant',
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: Padding(padding: const EdgeInsets.only(bottom: 12, right: 2), child: _Orb(pulse: c, size: 50, rings: false)),
        ),
      );
}

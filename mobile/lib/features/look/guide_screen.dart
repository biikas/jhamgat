import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/patro_notification.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../profile/buddy_studio.dart';

/// "What can Jhamgat do?": a friendly guide (Claude on the server) that explains the app's features and opens the right
/// screen. Everything it talks about is free.
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

/// Where the guide's buttons go: label, icon, and what tapping does.
typedef _Go = (String, IconData, void Function(BuildContext));

final Map<String, _Go> _go = {
  'avatar': ('Pick an animated avatar', Icons.local_fire_department_rounded, (c) => c.push('/look')),
  'theme': ('Light or dark mode', Icons.dark_mode_rounded, (c) => c.push('/look')),
  'effects': ('Open my chats', Icons.bolt_rounded, (c) => c.go('/groups')),
  'nudge': ('Open my chats', Icons.waving_hand_rounded, (c) => c.go('/groups')),
  'archive': ('Open my chats', Icons.archive_outlined, (c) => c.go('/groups')),
  'newchat': ('Start a chat', Icons.chat_bubble_outline_rounded, (c) => c.push('/chats/new')),
  'newgroup': ('Make a group', Icons.group_add_rounded, (c) => c.push('/chats/new-group')),
  'split': ('Split a bill', Icons.receipt_long_rounded, (c) => c.go('/groups')),
  'buddy': ('Make my Buddy', Icons.emoji_emotions_rounded, (c) => showBuddyMoodSheet(c)),
  'games': ('Play a game', Icons.sports_esports_rounded, (c) => c.push('/games')),
  'explore': ('Open Explore', Icons.travel_explore_rounded, (c) => c.go('/explore')),
  'assistant': ('Open the assistant', Icons.assistant_rounded, (c) => c.push('/assistant')),
  'money': ('Open My Money', Icons.account_balance_wallet_rounded, (c) => c.go('/money?view=personal')),
  'patro': ('Date in notification bar', Icons.calendar_today_rounded, (c) async {
    final ok = await PatroNotification.set(true);
    if (c.mounted) toast(c, ok ? 'Today\'s date is now in your notification bar.' : 'Allow notifications for Jhamgat first.');
  }),
};

class _GuideScreenState extends State<GuideScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final turns = <Map<String, dynamic>>[];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final name = (context.read<Session>().me?['displayName'] ?? '').toString().split(' ').first;
    turns.add({
      'role': 'assistant',
      'text': 'Namaste${name.isEmpty ? '' : ' $name'}! 👋 I know my way round Jhamgat. Ask me how to do anything: '
          'chat effects, animated avatars, splitting a bill, games, finding a place to go. Everything here is free.',
    });
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      });

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || busy) return;
    input.clear();
    setState(() {
      turns.add({'role': 'user', 'text': q});
      busy = true;
    });
    _down();
    try {
      final r = await context.read<Session>().api.post('/api/premium/guide', {
        'messages': [for (final t in turns) {'role': t['role'], 'text': t['text']}],
      }) as Map;
      if (!mounted) return;
      setState(() => turns.add({
            'role': 'assistant',
            'text': '${r['reply']}',
            'go': [for (final g in (r['go'] as List? ?? const [])) if (_go.containsKey('$g')) '$g'],
          }));
    } catch (e) {
      if (!mounted) return;
      setState(() => turns.add({'role': 'assistant', 'text': e is ApiError ? e.message : 'I couldn\'t answer just now, sorry. Try again in a moment.'}));
    } finally {
      if (mounted) setState(() => busy = false);
      _down();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('What can Jhamgat do?')),
      body: Column(children: [
        Expanded(
          child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
            for (final t in turns) ...[
              _Bubble(text: '${t['text']}', mine: t['role'] == 'user'),
              for (final g in (t['go'] as List? ?? const []))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: C.accentInk,
                        side: BorderSide(color: C.accent.withValues(alpha: 0.5)),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => _go[g]!.$3(context),
                      icon: Icon(_go[g]!.$2, size: 18),
                      label: Text(_go[g]!.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
            ],
            if (busy) const _Bubble(text: '…', mine: false),
          ]),
        ),
        if (!busy && turns.length < 3)
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (final q in const ['What\'s new?', 'How do chat effects work?', 'Animated avatar kasari rakhne?', 'How do I split a bill?'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ActionChip(
                    backgroundColor: C.raised,
                    side: BorderSide(color: C.border),
                    shape: const StadiumBorder(),
                    label: Text(q, style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
                    onPressed: () => _send(q),
                  ),
                ),
            ]),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  style: TextStyle(color: C.text),
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: 'Ask how to do something…',
                    filled: true,
                    fillColor: C.raised,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: C.border)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: C.border)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: C.accent)),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: C.accent, foregroundColor: Colors.white),
                onPressed: busy ? null : () => _send(input.text),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.mine});
  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: mine ? C.accent : C.raised,
            border: mine ? null : Border.all(color: C.border),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(mine ? 18 : 4),
              bottomRight: Radius.circular(mine ? 4 : 18),
            ),
          ),
          child: Text(text, style: T.body.copyWith(color: mine ? Colors.white : C.text, height: 1.45)),
        ),
      );
}

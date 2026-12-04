import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// G04 · Join by short code or pasted invite link.
class JoinCodeScreen extends StatefulWidget {
  const JoinCodeScreen({super.key});

  @override
  State<JoinCodeScreen> createState() => _JoinCodeScreenState();
}

class _JoinCodeScreenState extends State<JoinCodeScreen> {
  final ctrl = TextEditingController();

  String get code {
    var s = ctrl.text.trim();
    final i = s.lastIndexOf('/');
    if (i >= 0) s = s.substring(i + 1);
    return s.toUpperCase();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Join a group')),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Enter the invite code or paste the link a friend sent you.', style: T.body),
          const Gap(20),
          TextField(
            controller: ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Code or link',
              hintText: 'FRI-4829',
              suffixIcon: IconButton(
                tooltip: 'Paste invite link',
                icon: const Icon(Icons.content_paste),
                onPressed: () async {
                  final d = await Clipboard.getData('text/plain');
                  if (d?.text != null) setState(() => ctrl.text = d!.text!);
                },
              ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => code.length >= 4 ? context.push('/join/$code') : null,
          ),
          const Gap(16),
          Btn('Continue', onPressed: code.length >= 4 ? () => context.push('/join/$code') : null),
          const Gap(16),
          Text("Joining a group never shows its chat, bills or payment details until you're a member.", style: T.cap),
        ]),
      );
}

/// A06 · Invite preview and A07 · join result. Shows only non-sensitive context before joining.
class InvitePreviewScreen extends StatefulWidget {
  const InvitePreviewScreen({super.key, required this.code});
  final String code;

  @override
  State<InvitePreviewScreen> createState() => _InvitePreviewScreenState();
}

class _InvitePreviewScreenState extends State<InvitePreviewScreen> {
  Map<String, dynamic>? result;
  String? acceptError;
  bool busy = false;
  bool freshRequested = false;

  Future<void> accept(Map preview) async {
    setState(() {
      busy = true;
      acceptError = null;
    });
    try {
      final r = Map<String, dynamic>.from(await apiOf(context).post('/api/invites/accept', {'code': widget.code}));
      if (!mounted) return;
      if (r['result'] == 'JOINED' || r['result'] == 'ALREADY_MEMBER') {
        sessionOf(context).refreshBadges();
        if (r['result'] == 'ALREADY_MEMBER') toast(context, "You're already in ${r['groupName']}.");
        context.go(r['outingId'] != null ? '/outings/${r['outingId']}' : '/groups/${r['groupId']}');
        return;
      }
      setState(() => result = r);
    } on ApiError catch (e) {
      setState(() => acceptError = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Invitation'),
        leading: context.canPop() ? null : IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => context.go('/explore')),
      ),
      body: Loader<Map<String, dynamic>>(
        load: () async => Map<String, dynamic>.from(await session.api.get('/api/invites/preview', {'code': widget.code})),
        builder: (context, p, reload) {
          if (result?['result'] == 'PENDING') return _pending(p);
          final status = p['status'];
          if (status != 'VALID') return _unavailable(p, session);
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.all(20), children: [
                AppCard(children: [
                  Center(child: Avatar(_initials(p['groupName']), size: 64)),
                  Center(child: Text(p['groupName'], style: T.t1, textAlign: TextAlign.center)),
                  Center(child: Text('${p['inviterFirstName']} invited you · ${p['memberCount']} members', style: T.cap)),
                  if (p['outingTitle'] != null) Center(child: Tag('Plan: ${p['outingTitle']}')),
                ]),
                const Gap(16),
                if (p['requiresApproval'] == true)
                  const Note(icon: Icons.how_to_reg_outlined, text: "An admin approves new members. You'll be told when you're in."),
                const Gap(8),
                Text("You'll see the chat, plans and bills after you join. You won't pay for bills from before you joined.", style: T.cap),
                if (acceptError != null) ...[const Gap(12), Note(tone: Tone.err, text: acceptError)],
              ]),
            ),
            Footer(children: [
              if (!session.signedIn)
                Btn('Sign in to join', onPressed: () {
                  session.pendingDestination = '/join/${widget.code}';
                  context.push('/login/phone');
                })
              else
                Btn(p['requiresApproval'] == true ? 'Request to join' : 'Join ${p['groupName']}', busy: busy, onPressed: () => accept(p)),
            ]),
          ]);
        },
      ),
    );
  }

  Widget _pending(Map p) => ListView(padding: const EdgeInsets.all(20), children: [
        const Icon(Icons.hourglass_top, size: 40, color: C.waitInk),
        const Gap(12),
        Text('Request sent', style: T.t1),
        const Gap(8),
        Text('An admin of ${p['groupName']} needs to approve you. We\'ll let you know in Activity.', style: T.body),
        const Gap(20),
        Btn('Go to Jhamgat', kind: BtnKind.secondary, onPressed: () => context.go('/explore')),
      ]);

  Widget _unavailable(Map p, Session session) {
    final (title, body) = switch (p['status']) {
      'EXPIRED' => ('This invite has expired', 'Invites last 7 days. Ask ${p['inviterFirstName'] ?? 'your friend'} for a fresh link.'),
      'REVOKED' => ('This invite was turned off', 'The group changed its invite link. Ask a member for the new one.'),
      'GROUP_UNAVAILABLE' => ('This group is no longer active', '${p['groupName']} was archived by its owner.'),
      _ => ('We couldn\'t find that invite', 'Check the code, or ask your friend to share the link again.'),
    };
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Icon(Icons.link_off, size: 40, color: C.text2),
      const Gap(12),
      Text(title, style: T.t1),
      const Gap(8),
      Text(body, style: T.body),
      const Gap(20),
      if ((p['status'] == 'EXPIRED' || p['status'] == 'REVOKED') && session.signedIn)
        freshRequested
            ? const Note(tone: Tone.ok, icon: Icons.check, text: 'Request sent. You\'ll be able to join once they share a new link.')
            : Btn('Ask for a new link', onPressed: () async {
                try {
                  await session.api.post('/api/invites/request-fresh', {'code': widget.code});
                  setState(() => freshRequested = true);
                } catch (e) {
                  if (mounted) showErr(context, e);
                }
              }),
      if ((p['status'] == 'EXPIRED' || p['status'] == 'REVOKED') && !session.signedIn)
        Btn('Sign in to ask for a new link', onPressed: () {
          session.pendingDestination = '/join/${widget.code}';
          context.push('/login/phone');
        }),
      const Gap(8),
      Btn('Enter a different code', kind: BtnKind.text, onPressed: () => context.go('/join')),
    ]);
  }

  String _initials(String? n) {
    final p = (n ?? '?').split(' ').where((x) => x.isNotEmpty).toList();
    return p.length > 1 ? (p[0][0] + p[1][0]).toUpperCase() : (p.isEmpty ? '?' : p[0][0].toUpperCase());
  }
}

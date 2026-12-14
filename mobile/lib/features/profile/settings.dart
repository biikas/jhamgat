import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/push.dart';
import '../../core/theme.dart';
import '../../core/tones.dart';
import '../../core/widgets.dart';
import 'receiving.dart';

/// N02 · Notification categories, lock-screen masking. N03 · Quiet hours and reminder rules.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  PermissionStatus? push;

  @override
  void initState() {
    super.initState();
    Permission.notification.status.then((s) => setState(() => push = s));
  }

  Future<void> _set(String key, Object value) async {
    final s = sessionOf(context);
    try {
      s.setMe(Map<String, dynamic>.from(await s.api.put('/api/me/notifications', {key: value})));
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = Map<String, dynamic>.from(sessionOf(context).me?['notifications'] ?? {});
    Widget sw(String key, String title, String sub) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: T.body),
          subtitle: Text(sub, style: T.cap),
          value: n[key] == true,
          onChanged: (v) {
            setState(() => n[key] = v);
            _set(key, v);
          },
        );
    final start = (n['quietStartHour'] as num?)?.toInt() ?? 21;
    final end = (n['quietEndHour'] as num?)?.toInt() ?? 8;
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (push != null && !push!.isGranted)
          Note(
            tone: Tone.wait,
            icon: Icons.notifications_off_outlined,
            title: 'Phone notifications are off.',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Phone notifications are off. Everything still appears in Activity.', style: T.cap.copyWith(color: C.waitNote)),
              TextButton(
                onPressed: () async {
                  final s = await Permission.notification.request();
                  if (!s.isGranted) await openAppSettings();
                  final now = await Permission.notification.status;
                  setState(() => push = now);
                },
                child: const Text('Turn on'),
              ),
            ]),
          ),
        const Gap(8),
        const SectionLabel('Sound'),
        AppCard(gap: 0, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(Tones.tone.icon, color: C.accentInk, size: 21),
            ),
            title: Text('Notification sound', style: T.body),
            subtitle: Text(Tones.tone.name, style: T.cap),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickSound,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.send_rounded, color: C.neutralInk, size: 19),
            ),
            title: Text('Send a test notification', style: T.body),
            subtitle: Text('Hear it the way it will arrive', style: T.cap),
            onTap: _test,
          ),
        ]),
        const Gap(16),
        const SectionLabel('What to notify'),
        AppCard(gap: 0, children: [
          sw('payments', 'Payments', 'Someone reports paying you; your payment is confirmed or questioned'),
          sw('expenses', 'Bills', 'A bill you\'re on is added or changed'),
          sw('plans', 'Plans', 'Invitations, changes and cancellations'),
          sw('messages', 'Messages', 'New chat messages (mute single groups in group settings)'),
          sw('reminders', 'Friendly reminders', 'When someone you need to pay sends a nudge'),
        ]),
        const Gap(16),
        const SectionLabel('Privacy'),
        AppCard(gap: 0, children: [
          sw('maskLockScreen', 'Hide amounts on lock screen', 'On a locked phone, notifications show "Contents hidden" instead of names and amounts'),
        ]),
        const Gap(16),
        const SectionLabel('Quiet hours'),
        AppCard(children: [
          Row(children: [
            Expanded(child: Text('From', style: T.body)),
            DropdownButton<int>(value: start, items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(_h(h)))], onChanged: (v) {
              setState(() => n['quietStartHour'] = v);
              _set('quietStartHour', v!);
            }),
          ]),
          Row(children: [
            Expanded(child: Text('Until', style: T.body)),
            DropdownButton<int>(value: end, items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text(_h(h)))], onChanged: (v) {
              setState(() => n['quietEndHour'] = v);
              _set('quietEndHour', v!);
            }),
          ]),
          Text("Friends' reminders arrive silently during quiet hours. Messages, bills and payments still notify you; use your phone's Do Not Disturb for full silence.", style: T.cap),
        ]),
        const Gap(16),
        const Note(
          icon: Icons.rule,
          title: 'Reminder rules (product defaults):',
          text: 'At most one reminder per person per outing in 24 hours. None during the recipient\'s quiet hours. '
              'No reminders for amounts already paid (waiting to be confirmed) or being asked about. Reminders are private, never shown to the group.',
        ),
      ]),
    );
  }

  Future<void> _pickSound() async {
    await Tones.load();
    if (!mounted) return;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (_) => const _SoundPicker(),
    );
    if (chosen == null || chosen == Tones.current || !mounted) return;
    try {
      await context.read<Push>().setTone(chosen);
    } catch (_) {
      await Tones.save(chosen);
    }
    if (!mounted) return;
    setState(() {});
    toast(context, 'Notifications will now use ${Tones.tone.name}.');
  }

  Future<void> _test() async {
    final s = sessionOf(context);
    if (push != null && !push!.isGranted) {
      final now = await Permission.notification.request();
      if (mounted) setState(() => push = now);
      if (!now.isGranted) return;
    }
    try {
      final r = await s.api.post('/api/me/push-tokens/test');
      if (!mounted) return;
      if (r['pushEnabled'] != true) {
        toast(context, 'Phone notifications aren\'t switched on for Jhamgat yet. Everything still appears in Activity.');
      } else if ((r['devices'] as num? ?? 0) == 0) {
        toast(context, 'This phone isn\'t registered yet. Close and reopen the app, then try again.');
      } else {
        toast(context, 'Sent! It should arrive in a few seconds.');
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  String _h(int h) => h == 0 ? '12 AM' : h < 12 ? '$h AM' : h == 12 ? '12 PM' : '${h - 12} PM';
}

/// U02 · Privacy: what others see, blocked people, report. Blocking hides messages, never bills.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  final key = GlobalKey<LoaderState<List>>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: Loader<List>(
        key: key,
        load: () async => await apiOf(context).get('/api/blocks') as List,
        builder: (context, blocks, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          const SectionLabel('Who sees what'),
          AppCard(children: [
            for (final (t, s) in const [
              ('Group members', 'Your name, the bills you share, your payment details if you add them'),
              ('Only you and the other person', 'Payment reports, proofs and confirmations'),
              ('Nobody else', 'Your phone number is used to sign in and isn\'t shown in chats'),
            ])
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: T.body.copyWith(fontWeight: FontWeight.w600)), Text(s, style: T.cap)]),
          ]),
          const Gap(16),
          SectionLabel('Blocked people · ${blocks.length}'),
          if (blocks.isEmpty)
            Text('You haven\'t blocked anyone. Block someone from a group\'s member list.', style: T.cap)
          else
            AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
              for (final b in blocks)
                RowTile(
                  leading: Avatar.of(b['user']),
                  title: b['user']['name'],
                  chevron: false,
                  trailing: TextButton(
                    onPressed: () async {
                      await apiOf(context).delete('/api/blocks/${b['user']['id']}');
                      reload();
                    },
                    child: const Text('Unblock'),
                  ),
                ),
            ]),
          const Gap(8),
          const Note(text: 'Blocking hides someone\'s messages from you. Bills and payments you share with them stay visible, so money can still be paid back.'),
          const Gap(16),
          const SectionLabel('Ad personalisation'),
          Text('Jhamgat has no ads at launch. If ads are added later, your chats and money records will never be used to target them.', style: T.cap),
        ]),
      ),
    );
  }
}

/// U03 · Devices, sign out others, phone number change.
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  final key = GlobalKey<LoaderState<List>>();

  Future<void> _changePhone() async {
    final api = apiOf(context);
    final phone = await askText(context, title: 'New phone number', body: 'We\'ll send a code to the new number. Your groups and history move with you.', hint: '98XXXXXXXX', action: 'Send code', maxLines: 1);
    if (phone == null || !mounted) return;
    try {
      final r = await withReauth(context, () => api.post('/api/me/phone/request', {'newPhone': phone}));
      if (r == null || !mounted) return;
      final code = await askText(context, title: 'Enter the code', body: 'Sent to $phone.${r['devCode'] != null ? ' Dev code: ${r['devCode']}' : ''}', hint: '6-digit code', action: 'Verify', maxLines: 1);
      if (code == null || !mounted) return;
      final me = await api.post('/api/me/phone/verify', {'newPhone': phone, 'code': code});
      if (!mounted) return;
      sessionOf(context).setMe(Map<String, dynamic>.from(me));
      toast(context, 'Phone number changed.');
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = apiOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Devices and phone number')),
      body: Loader<List>(
        key: key,
        load: () async => await api.get('/api/auth/sessions') as List,
        builder: (context, list, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          const SectionLabel('Signed in on'),
          AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) const Hr(),
              RowTile(
                leading: const Icon(Icons.phone_android, color: C.text2),
                title: '${list[i]['deviceName']}${list[i]['current'] == true ? ' (this phone)' : ''}',
                subtitle: 'Active ${fmtAgo(list[i]['lastSeenAt'])}',
                chevron: false,
                trailing: list[i]['current'] == true
                    ? null
                    : TextButton(
                        onPressed: () async {
                          await api.delete('/api/auth/sessions/${list[i]['id']}');
                          reload();
                        },
                        child: const Text('Sign out'),
                      ),
              ),
            ],
          ]),
          const Gap(8),
          if (list.length > 1)
            Btn('Sign out all other devices', kind: BtnKind.secondary, onPressed: () async {
              final r = await api.post('/api/auth/sessions/revoke-others');
              reload();
              if (context.mounted) toast(context, 'Signed out ${r['signedOut']} other device(s).');
            }),
          const Gap(20),
          const SectionLabel('Phone number'),
          AppCard(children: [
            AmountRow('Current', 0, trailingText: sessionOf(context).me?['phone'] ?? ''),
            Btn('Change phone number', kind: BtnKind.secondary, onPressed: _changePhone),
          ]),
          const Gap(12),
          const Note(
            text: 'Lost your old number? Recovery goes through our support team, because having a phone number alone doesn\'t prove an older account is yours.',
          ),
          TextButton(onPressed: () => context.push('/recovery'), child: const Text('Start account recovery')),
        ]),
      ),
    );
  }
}

/// U05 · Support with bill context and consent. U04 reporting lives on members, messages and QRs.
String _ticketStatus(String? s) => switch (s) {
      'RECEIVED' => 'Received',
      'IN_PROGRESS' => 'In progress',
      'WAITING_ON_USER' => 'Needs your reply',
      'RESOLVED' => 'Resolved',
      'CLOSED' => 'Closed',
      _ => s ?? '',
    };

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, this.expenseId, this.claimId});
  final int? expenseId;
  final int? claimId;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final key = GlobalKey<LoaderState<List>>();
  String category = 'OTHER';
  final body = TextEditingController();
  bool consent = false;
  bool busy = false;
  String? result;

  @override
  void initState() {
    super.initState();
    if (widget.claimId != null || widget.expenseId != null) category = 'PAYMENT';
  }

  Future<void> submit() async {
    setState(() => busy = true);
    try {
      final r = await apiOf(context).post('/api/support/tickets', {
        'category': category,
        'body': body.text,
        'expenseId': widget.expenseId,
        'claimId': widget.claimId,
        'consentToViewRecords': consent,
      });
      setState(() {
        result = r['message'];
        body.clear();
      });
      key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasContext = widget.expenseId != null || widget.claimId != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Help and support')),
      body: Loader<List>(
        key: key,
        load: () async => await apiOf(context).get('/api/support/tickets') as List,
        builder: (context, tickets, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          const Note(
            icon: Icons.account_balance_outlined,
            title: 'About payments:',
            text: 'We can\'t see, confirm or reverse bank transfers. If a transfer failed or went to the wrong person, contact your bank or wallet provider first.',
          ),
          const Gap(16),
          if (result != null) ...[Note(tone: Tone.ok, icon: Icons.check, text: result), const Gap(12)],
          Text('CONTACT US', style: T.lab),
          const Gap(8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (v, l) in const [('PAYMENT', 'A payment or bill'), ('QR', 'Payment details / QR'), ('UPLOAD', 'Uploads'), ('OTHER', 'Something else')])
              ChoiceChip(label: Text(l), selected: category == v, onSelected: (_) => setState(() => category = v)),
          ]),
          const Gap(12),
          if (hasContext) Tag(widget.claimId != null ? 'About payment #${widget.claimId}' : 'About bill #${widget.expenseId}', icon: Icons.link),
          const Gap(8),
          TextField(controller: body, maxLines: 5, maxLength: 2000, decoration: const InputDecoration(labelText: 'What happened?'), onChanged: (_) => setState(() {})),
          if (hasContext)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: consent,
              onChanged: (v) => setState(() => consent = v ?? false),
              title: Text('Let support view this bill\'s records', style: T.body),
              subtitle: Text('Including private payment proofs. Every view is logged.', style: T.cap),
            ),
          Btn('Send', busy: busy, onPressed: body.text.trim().isEmpty ? null : submit),
          const Gap(20),
          if (tickets.isNotEmpty) ...[
            const SectionLabel('Your requests'),
            AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
              for (final t in tickets)
                RowTile(
                  title: '${t['reference']} · ${t['subject']}',
                  subtitle: t['adminReply'] != null ? 'Jhamgat support: ${t['adminReply']}' : fmtAgo(t['createdAt']),
                  trailing: Tag(_ticketStatus(t['status'])),
                  chevron: false,
                ),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// U06 · Export your data.
class ExportScreen extends StatelessWidget {
  const ExportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Export your data')),
      body: Loader<Map>(
        load: () async => await apiOf(context).get('/api/me/export') as Map,
        builder: (context, data, _) {
          final text = const JsonEncoder.withIndent('  ').convert(data);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('A copy of your account data. To share an outing\'s bills, use Export on its summary instead.', style: T.body),
            const Gap(12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
              child: Text(text, style: T.cap.copyWith(fontFamily: 'monospace', color: C.text)),
            ),
            const Gap(12),
            Btn('Share…', icon: Icons.ios_share, onPressed: () => SharePlus.instance.share(ShareParams(text: text, subject: 'My Jhamgat data'))),
            Btn('Copy', kind: BtnKind.text, onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              toast(context, 'Copied');
            }),
          ]);
        },
      ),
    );
  }
}

/// U07 · Delete account: exactly what changes and what's kept. Debts don't block deletion.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final confirm = TextEditingController();
  bool busy = false;

  Future<void> _delete() async {
    setState(() => busy = true);
    final s = sessionOf(context);
    try {
      await withReauth(context, () => s.api.delete('/api/me', {'confirm': 'DELETE'}));
      await s.signOut(callServer: false);
    } on ApiError catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delete account')),
      body: Loader<Map>(
        load: () async => await apiOf(context).get('/api/me/deletion-impact') as Map,
        builder: (context, d, _) => ListView(padding: const EdgeInsets.all(16), children: [
          if ((d['owe'] as num) > 0 || (d['owed'] as num) > 0)
            Note(
              tone: Tone.wait,
              icon: Icons.account_balance_wallet_outlined,
              text: 'You need to pay ${npr(d['owe'])} and will get back ${npr(d['owed'])}. ${d['note']}',
            ),
          if ((d['groupsOwnedWithOthers'] as num) > 0) ...[
            const Gap(8),
            Note(text: 'You own ${d['groupsOwnedWithOthers']} group(s). Ownership passes to the longest-standing admin or member.'),
          ],
          const Gap(16),
          const SectionLabel('Removed'),
          for (final r in d['removed']) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.close, size: 18, color: C.errInk), const SizedBox(width: 8), Expanded(child: Text(r, style: T.body))])),
          const Gap(12),
          const SectionLabel('Kept for your friends'),
          for (final r in d['retained']) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.inventory_2_outlined, size: 18, color: C.text2), const SizedBox(width: 8), Expanded(child: Text(r, style: T.body))])),
          const Gap(16),
          TextField(controller: confirm, decoration: const InputDecoration(labelText: 'Type DELETE to confirm'), onChanged: (_) => setState(() {})),
          const Gap(16),
          Btn('Delete my account', kind: BtnKind.danger, busy: busy, onPressed: confirm.text == 'DELETE' ? _delete : null),
        ]),
      ),
    );
  }
}

/// Later features (F02–F07) and the Premium concept. Clearly not available at launch.
class LaterFeaturesScreen extends StatelessWidget {
  const LaterFeaturesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const items = [
      ('Date and place polls', 'Vote on when and where before a plan is fixed.'),
      ('Payment promises', 'Say when you\'ll pay, privately.'),
      ('Item-by-item splits with receipt scanning', 'Scan a receipt, review every line, assign items.'),
      ('Several payers on one bill', 'When two people split the payment at the counter.'),
      ('Recurring bills', 'Rent, subscriptions and monthly futsal.'),
      ('Simpler paying back', 'Fewer transfers across many bills, only with everyone\'s consent and the original bills one tap away.'),
      ('Provider-verified payments', 'Depends on wallet and bank integrations that don\'t exist yet.'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Coming later')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Note(icon: Icons.info_outline, text: 'None of these are available yet. Plan again (repeat an outing) is already in the app.'),
        const Gap(12),
        AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
          for (final (t, s) in items) RowTile(title: t, subtitle: s, trailing: const Tag('Later'), chevron: false),
        ]),
        const Gap(16),
        const SectionLabel('Premium (concept)'),
        AppCard(children: [
          Text('Ad-free and extra conveniences like advanced exports, recurring templates and more receipt scans. Pricing: to be decided.', style: T.body),
          Text('Joining groups, seeing bills, payment details, reporting and confirming payments will always be free.', style: T.cap),
        ]),
      ]),
    );
  }
}

/// Pick a notification sound: tap one to hear it, then "Use this sound".
class _SoundPicker extends StatefulWidget {
  const _SoundPicker();

  @override
  State<_SoundPicker> createState() => _SoundPickerState();
}

class _SoundPickerState extends State<_SoundPicker> {
  final player = AudioPlayer();
  late String picked = Tones.current;

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  Future<void> _play(NotifSound t) async {
    setState(() => picked = t.id);
    HapticFeedback.selectionClick();
    await player.stop();
    final f = t.file;
    if (f != null) await player.play(AssetSource('sounds/$f.wav'));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Notification sound', style: T.t2),
            const Gap(4),
            Text('Tap a sound to hear it. Calls keep their own ringtone.', style: T.cap),
            const Gap(10),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final t in Tones.all)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: picked == t.id ? C.accentSoft : C.bg,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _play(t),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: picked == t.id ? C.accent : C.surface, borderRadius: BorderRadius.circular(12)),
                              child: Icon(t.icon, color: picked == t.id ? Colors.white : C.text2, size: 21),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(t.name, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                                Text(t.about, style: T.cap),
                              ]),
                            ),
                            Icon(
                              picked == t.id ? Icons.check_circle_rounded : (t.file == null ? Icons.smartphone_rounded : Icons.play_circle_outline_rounded),
                              color: picked == t.id ? C.accent : C.text2,
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
            const Gap(8),
            Btn('Use this sound', onPressed: () => Navigator.pop(context, picked)),
          ]),
        ),
      );
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/review_prompt.dart';
import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/photo_viewer.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../money/money_common.dart';

/// One payment record, private to sender and recipient.
/// Sender: P06 awaiting · P09 review a discrepancy · P10 confirmed.
/// Recipient: P08 claim detail with Confirm / Not received / Amount differs · P10 confirmed.
class ClaimScreen extends StatefulWidget {
  const ClaimScreen({super.key, required this.claimId, this.justReported = false});
  final int claimId;
  final bool justReported;

  @override
  State<ClaimScreen> createState() => _ClaimScreenState();
}

class _ClaimScreenState extends State<ClaimScreen> {
  final key = GlobalKey<LoaderState<Map>>();
  bool busy = false;

  Api get api => apiOf(context);

  Future<void> _act(String path, [Map? body, String? done]) async {
    setState(() => busy = true);
    try {
      final r = await api.post('/api/claims/${widget.claimId}/$path', body ?? {});
      if (path == 'confirm') ReviewPrompt.happyMoment();
      if (!mounted) return;
      sessionOf(context).refreshBadges();
      if (r is Map && r['id'] != widget.claimId) {
        context.pushReplacement('/claims/${r['id']}');
      } else {
        await key.currentState?.reload(silent: true);
      }
      if (!mounted) return;
      if (r is Map && r['alreadyConfirmed'] == true) {
        toast(context, 'Already confirmed earlier. Nothing changed.');
      } else {
        showMoneyResult(context, r, fallback: done);
      }
    } on ApiError catch (e) {
      if (!mounted) return;
      showErr(context, e);
      if (e.code == 'STALE' || e.code == 'STATE') key.currentState?.reload(silent: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Loader<Map>(
      key: key,
      load: () async => await api.get('/api/claims/${widget.claimId}') as Map,
      builder: (context, c, reload) {
        final sender = c['myRole'] == 'SENDER';
        final other = sender ? c['recipient'] : c['sender'];
        return Scaffold(
          appBar: AppBar(
            leading: widget.justReported ? CloseButton(onPressed: () => context.pop()) : null,
            title: Text(c['kind'] == 'REFUND' ? 'Refund' : (sender ? 'Your payment' : 'Payment to check')),
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              Align(alignment: Alignment.centerLeft, child: Tag('Private to you and ${firstName(other)}', icon: Icons.lock_outline)),
              const Gap(10),
              ...(sender ? _senderView(c) : _recipientView(c)),
            ]),
          ),
          bottomNavigationBar: sender ? _senderFooter(c) : _recipientFooter(c),
        );
      },
    );
  }

  // ------------------------------------------------------------ shared pieces

  Widget _details(Map c) => AppCard(gap: 2, children: [
        AmountRow('Added', 0, trailingText: fmtWhen(c['createdAt']), minHeight: 38),
        // When no time was given it's the same as "Added", so only show a different, user-given time.
        if (c['sentAt'] != null && fmtWhen(c['sentAt']) != fmtWhen(c['createdAt'])) AmountRow('Paid at', 0, trailingText: fmtWhen(c['sentAt']), minHeight: 38),
        AmountRow('Method', 0, trailingText: methodLabel(c['method']), minHeight: 38),
        AmountRow('Sent to', 0, trailingText: c['destinationSnapshot'] ?? '—', minHeight: 38),
        AmountRow('Reference', 0, trailingText: c['reference'] ?? 'None given', minHeight: 38),
        if (c['proofFileId'] != null)
          InkWell(
            onTap: () => openPhoto(context, api.fileUrl(c['proofFileId']), headers: api.authHeaders, title: 'Proof · private'),
            child: const AmountRow('Proof', 0, trailingText: 'View screenshot', minHeight: 38),
          )
        else
          const AmountRow('Proof', 0, trailingText: 'None attached', minHeight: 38),
      ]);

  List<Widget> _timeline(Map c) => [
        const Gap(16),
        const SectionLabel('History'),
        AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), children: [
          for (final ev in c['events'])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.circle, size: 8, color: C.text2),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_eventText(c, ev), style: T.body.copyWith(fontSize: 14)),
                    if (ev['note'] != null) Text('"${ev['note']}"', style: T.cap),
                    Text(fmtWhen(ev['at']), style: T.cap.copyWith(fontSize: 12)),
                  ]),
                ),
              ]),
            ),
        ]),
        const Gap(10),
        Text('Wrong recipient or a stuck transfer? Contact your bank or wallet provider. Jhamgat can\'t see or reverse bank transfers.', style: T.cap),
        TextButton(onPressed: () => context.push('/profile/support?claim=${widget.claimId}'), child: const Text('Get help with this payment')),
      ];

  String _eventText(Map c, Map ev) {
    final who = firstName(ev['actor']);
    final amt = npr(ev['amount'] ?? c['amount']);
    return switch (ev['type']) {
      'REPORTED' => '$who said they paid $amt',
      'RECORDED' => '$who marked $amt as received',
      'CONFIRMED' => '$who confirmed getting $amt',
      'NOT_RECEIVED' => '$who marked it not received',
      'AMOUNT_DIFFERS' => '$who says $amt arrived',
      'RECHECK_REQUESTED' => '$who asked for it to be checked again',
      'CORRECTION_ACCEPTED' => '$who accepted $amt as the amount received',
      'WITHDRAWN' => '$who cancelled this payment',
      'REVERSED' => '$who reversed the confirmation',
      'FLAGGED' => '$who flagged a possible error',
      'FLAG_ANSWERED' => '$who replied to the flag',
      _ => ev['type'],
    };
  }

  Widget _position(Map c, String recipient) {
    final p = c['position'] as Map;
    return AppCard(gap: 2, children: [
      AmountRow('Your share of ${c['expense']['title']}', p['share']),
      const Hr(vertical: 4),
      if ((p['confirmed'] as num) > 0) AmountRow('Paid', p['confirmed']),
      if ((p['pending'] as num) > 0) AmountRow('Waiting for $recipient to confirm', p['pending']),
      AmountRow('Left to pay', p['available'], strong: true),
    ]);
  }

  // ------------------------------------------------------------ sender

  List<Widget> _senderView(Map c) {
    final r = firstName(c['recipient']);
    final status = c['status'];
    final amount = npr(c['amount']);
    final out = <Widget>[];
    switch (status) {
      case 'AWAITING_CONFIRMATION':
        out.addAll([
          if (widget.justReported) ...[
            const Gap(8),
            const Center(child: _SuccessCheck()),
            const Gap(8),
          ],
          Align(alignment: Alignment.centerLeft, child: Tag('Waiting for $r to confirm', tone: Tone.wait, icon: Icons.schedule)),
          const Gap(10),
          Text(widget.justReported ? 'Done! We told $r you paid $amount.' : 'You paid $amount. Waiting for $r to confirm.', style: T.t1),
          const Gap(14),
          if (c['kind'] == 'PAYMENT') _position(c, r),
          const Gap(12),
          Note(text: 'It counts as paid once $r confirms the money arrived. You won\'t get reminders for it meanwhile, and there\'s nothing more to do.'),
          const Gap(8),
          Text('${fmtAgo(c['createdAt'])} · ${methodLabel(c['method'])} · $r has been told.', style: T.cap),
        ]);
      case 'NOT_RECEIVED':
        out.addAll([
          const Align(alignment: Alignment.centerLeft, child: Tag('Not received', tone: Tone.err, icon: Icons.report_outlined)),
          const Gap(10),
          Text('$r hasn\'t received your $amount', style: T.t1),
          const Gap(10),
          if (c['responseNote'] != null) Note(title: '$r:', text: '"${c['responseNote']}"'),
          const Gap(10),
          const Note(
            tone: Tone.wait,
            icon: Icons.account_balance_outlined,
            title: 'Don\'t send it again yet.',
            text: 'Check the transfer in your banking app. If the money left your account, ask for it to be checked again. If it failed or is stuck, contact your bank or wallet provider.',
          ),
        ]);
      case 'AMOUNT_DIFFERS':
        out.addAll([
          const Align(alignment: Alignment.centerLeft, child: Tag('Amount differs', tone: Tone.err)),
          const Gap(10),
          Text('$r says ${npr(c['proposedAmount'])} arrived, not $amount', style: T.t1),
          const Gap(10),
          if (c['responseNote'] != null) Note(title: '$r:', text: '"${c['responseNote']}"'),
          const Gap(10),
          Note(
            text: 'Your report stays exactly as you submitted it. If ${npr(c['proposedAmount'])} is right, accept it and that amount is recorded as received. '
                'Otherwise check your banking app and ask $r to look again.',
          ),
        ]);
      case 'CONFIRMED':
        out.addAll([
          Align(
              alignment: Alignment.centerLeft,
              child: Tag(c['origin'] == 'RECIPIENT_RECORDED' ? 'Marked by $r' : 'Confirmed', tone: Tone.ok, icon: Icons.check_circle_outline)),
          const Gap(10),
          Text('$r got your $amount', style: T.t1),
          Text(fmtWhen(c['confirmedAt']), style: T.cap),
          const Gap(14),
          if (c['kind'] == 'PAYMENT') _position(c, r),
          if (c['origin'] == 'RECIPIENT_RECORDED') ...[
            const Gap(10),
            Note(text: '$r marked this as received. If it isn\'t right, tap "Something\'s wrong" and they\'ll be asked to check.'),
          ],
          if (c['origin'] == 'RECIPIENT_CORRECTED') ...[const Gap(10), const Note(text: 'Saved at the corrected amount you accepted. What you first entered is kept in the history.')],
          if (c['flagged'] == true) ...[const Gap(10), Note(tone: Tone.wait, title: 'You flagged this:', text: '"${c['flagNote']}"')],
        ]);
      case 'WITHDRAWN':
        out.addAll([const Align(alignment: Alignment.centerLeft, child: Tag('Cancelled')), const Gap(10), Text('You cancelled this payment', style: T.t1), Text('It no longer counts toward your share.', style: T.cap)]);
      case 'REVERSED':
        out.addAll([
          const Align(alignment: Alignment.centerLeft, child: Tag('Reversed', tone: Tone.err)),
          const Gap(10),
          Text('$r reversed this confirmation', style: T.t1),
          if (c['responseNote'] != null) Note(title: 'Reason:', text: c['responseNote']),
          const Gap(8),
          Note(tone: Tone.wait, text: 'It shows as not paid again. Talk to $r and check your bank app before paying again.'),
        ]);
      case 'CORRECTED':
        out.addAll([const Align(alignment: Alignment.centerLeft, child: Tag('Replaced by corrected amount')), const Gap(10), Text('You accepted ${npr(c['proposedAmount'])} as received', style: T.t1)]);
    }
    out.add(const Gap(16));
    out.add(_details(c));
    out.addAll(_timeline(c));
    return out;
  }

  Widget? _senderFooter(Map c) {
    final a = (c['actions'] as List).cast<String>();
    final r = firstName(c['recipient']);
    final buttons = <Widget>[];
    if (a.contains('ACCEPT_CORRECTION')) {
      buttons.add(Btn('Accept ${npr(c['proposedAmount'])} as received', busy: busy, onPressed: () => _act('accept-correction', null, 'Recorded ${npr(c['proposedAmount'])} as received')));
    }
    if (a.contains('RECHECK')) {
      buttons.add(Btn('Money left my account. Ask $r to check again', kind: a.contains('ACCEPT_CORRECTION') ? BtnKind.secondary : BtnKind.primary, onPressed: () async {
        final note = await askText(context, title: 'Ask $r to check again', hint: 'Sent from my NIC Asia app at 9:10 PM, ID 4821', action: 'Send', required: false);
        if (note != null) _act('recheck', {'note': note}, '$r has been asked to check again');
      }));
    }
    if (a.contains('FLAG')) {
      buttons.add(Btn('Something\'s wrong', kind: BtnKind.secondary, onPressed: () async {
        final note = await askText(context, title: 'What looks wrong?', hint: 'I paid NPR 300, not NPR 500', action: 'Flag');
        if (note != null) _act('flag', {'note': note}, '$r has been asked to check');
      }));
    }
    if (c['status'] == 'AWAITING_CONFIRMATION') {
      // Just reported: go back to where they started (the bill, a chat, Money). Opened later from a
      // notification or list: open the bill in place of this screen.
      buttons.add(widget.justReported && context.canPop()
          ? Btn('Done', onPressed: () => context.pop())
          : Btn('Back to ${c['expense']['title']}', onPressed: () => context.pushReplacement('/expenses/${c['expense']['id']}')));
    }
    if (a.contains('WITHDRAW')) {
      buttons.add(Btn('I didn\'t send this: cancel it', kind: BtnKind.text, onPressed: () async {
        final ok = await confirmDialog(context,
            title: 'Cancel this payment?',
            body: 'Only do this if the money was never sent. Cancelling here doesn\'t undo a real bank transfer.',
            confirm: 'Cancel payment',
            destructive: true);
        if (ok) _act('withdraw', {}, 'Payment cancelled');
      }));
    }
    return buttons.isEmpty ? null : Footer(children: buttons);
  }

  // ------------------------------------------------------------ recipient

  List<Widget> _recipientView(Map c) {
    final s = firstName(c['sender']);
    final status = c['status'];
    final out = <Widget>[];
    if (status == 'CONFIRMED') {
      out.addAll([
        Align(alignment: Alignment.centerLeft, child: Tag(c['origin'] == 'RECIPIENT_RECORDED' ? 'Marked by you' : 'Confirmed by you', tone: Tone.ok, icon: Icons.check_circle_outline)),
        const Gap(10),
        Text('You got ${npr(c['amount'])} from $s', style: T.t1),
        Text(fmtWhen(c['confirmedAt']), style: T.cap),
        const Gap(10),
        AppCard(gap: 2, children: [
          AmountRow('$s\'s share', c['position']['share']),
          AmountRow('Paid so far', c['position']['confirmed']),
          AmountRow('Still to pay', c['position']['outstanding'], strong: true),
        ]),
        if (c['flagged'] == true) ...[
          const Gap(10),
          Note(tone: Tone.wait, icon: Icons.flag_outlined, title: '$s flagged this:', text: '"${c['flagNote']}". Check your records. Undo your confirmation if it\'s wrong, or reply to keep it.'),
        ],
      ]);
    } else {
      out.addAll([
        AmountHero(
          label: c['kind'] == 'REFUND' ? '$s says they sent you back' : '$s says they paid you',
          paisa: c['amount'],
          sub: 'for ${c['expense']['title']} · ${c['expense']['outingTitle']}',
          color: status == 'NOT_RECEIVED' || status == 'REVERSED' ? C.err : status == 'WITHDRAWN' ? const Color(0xFF98A2B3) : C.owed,
          icon: Icons.south_west_rounded,
        ),
        const Gap(10),
        if (status == 'NOT_RECEIVED') Note(tone: Tone.err, title: 'You marked this not received.', text: 'If it has arrived since, you can still confirm it.'),
        if (status == 'AMOUNT_DIFFERS') Note(tone: Tone.wait, title: 'You said ${npr(c['proposedAmount'])} arrived.', text: 'Waiting for $s to review.'),
        if (status == 'WITHDRAWN') const Note(text: 'They cancelled this payment. Nothing to confirm.'),
        if (status == 'REVERSED') Note(tone: Tone.err, text: 'You undid this confirmation. Reason: ${c['responseNote'] ?? ''}'),
        if (c['usedPreviousDestination'] == true)
          Note(tone: Tone.wait, icon: Icons.swap_horiz, text: '$s used your previous payment details. Check that account too.'),
        if (c['excessAcknowledged'] == true)
          Note(tone: Tone.wait, text: 'This is more than $s had left to pay. If you confirm it, you\'ll need to send back the difference.'),
      ]);
    }
    out.add(const Gap(12));
    out.add(_details(c));
    if (status == 'AWAITING_CONFIRMATION' || status == 'NOT_RECEIVED') {
      out.addAll([
        const Gap(12),
        Note(
          tone: Tone.wait,
          icon: Icons.account_balance_wallet_outlined,
          title: 'Check your bank or wallet first.',
          text: 'Look for ${npr(c['amount'])} from $s. Confirm only if you can see it.',
        ),
      ]);
    }
    out.addAll(_timeline(c));
    return out;
  }

  Widget? _recipientFooter(Map c) {
    final a = (c['actions'] as List).cast<String>();
    final s = firstName(c['sender']);
    final buttons = <Widget>[];
    if (a.contains('CONFIRM')) {
      buttons.add(Btn('Yes, I got it', busy: busy, onPressed: () async {
        // With My Money on, the same step can record which of your accounts it reached (optional).
        final (ok, account) = await askMoneyAccount(context,
            title: 'Did ${npr(c['amount'])} arrive?',
            body: 'Confirm only if you can see it in your own account. This marks it as received for $s.',
            action: 'Yes, it arrived',
            direction: 'IN');
        if (ok) _act('confirm', {'lockVersion': c['lockVersion'], 'moneyAccountId': ?account}, 'Confirmed. ${npr(c['amount'])} received.');
      }));
    }
    if (a.contains('NOT_RECEIVED') || a.contains('AMOUNT_DIFFERS')) {
      buttons.add(Row(children: [
        if (a.contains('NOT_RECEIVED'))
          Expanded(
            child: Btn('I didn\'t get it', kind: BtnKind.secondary, onPressed: () async {
              final note = await askText(context, title: 'Not received', body: '$s will be asked to check their transfer, not to pay again.', hint: 'Nothing in my eSewa yet', action: 'Send');
              if (note != null) _act('not-received', {'note': note, 'lockVersion': c['lockVersion']}, '$s has been told');
            }),
          ),
        const SizedBox(width: 8),
        if (a.contains('AMOUNT_DIFFERS')) Expanded(child: Btn('Different amount', kind: BtnKind.secondary, onPressed: () => _amountDiffers(c))),
      ]));
    }
    if (a.contains('RESOLVE_FLAG')) {
      buttons.add(Btn('Keep the record and reply', kind: BtnKind.secondary, onPressed: () async {
        final note = await askText(context, title: 'Reply to $s', hint: 'I checked: NPR 500 arrived on 11 Oct', action: 'Reply');
        if (note != null) _act('resolve-flag', {'note': note}, 'Reply sent');
      }));
    }
    if (a.contains('REVERSE')) {
      buttons.add(Btn('Undo my confirmation', kind: BtnKind.text, onPressed: () async {
        final reason = await askText(context, title: 'Undo confirmation?', body: 'Use this if you confirmed by mistake. It shows as not paid again and $s is told. History is kept.', hint: 'Reason', action: 'Reverse');
        if (reason != null) _act('reverse', {'note': reason}, 'Confirmation undone');
      }));
    }
    return buttons.isEmpty ? null : Footer(children: buttons);
  }

  Future<void> _amountDiffers(Map c) async {
    final amt = TextEditingController();
    final note = TextEditingController();
    final r = await showModalBottomSheet<(int, String)>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: StatefulBuilder(builder: (ctx, setS) {
          final v = parsePaisa(amt.text);
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('How much arrived?', style: T.t2),
            const Gap(6),
            Text('${firstName(c['sender'])} said ${npr(c['amount'])}. They\'ll be asked to check your amount.', style: T.cap),
            const Gap(12),
            TextField(controller: amt, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Amount that arrived', prefixText: 'NPR '), onChanged: (_) => setS(() {})),
            const Gap(10),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)')),
            const Gap(12),
            Btn('Send to ${firstName(c['sender'])}', onPressed: v == null || v <= 0 ? null : () => Navigator.pop(ctx, (v, note.text))),
          ]);
        }),
      ),
    );
    if (r != null) _act('amount-differs', {'actualAmountMinor': r.$1, 'note': r.$2, 'lockVersion': c['lockVersion']}, '${firstName(c['sender'])} will review the difference');
  }
}


/// Pops in a green tick after a payment is sent for confirmation.
/// Springy green check with rings bursting out and little dots of colour around it.
class _SuccessCheck extends StatelessWidget {
  const _SuccessCheck();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1100),
        builder: (context, v, _) {
          final pop = Curves.elasticOut.transform((v / 0.6).clamp(0.0, 1.0));
          final ring = Curves.easeOutCubic.transform(v);
          return SizedBox(
            width: 150,
            height: 120,
            child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
              Container(
                width: 76 + 60 * ring,
                height: 76 + 60 * ring,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.owed.withValues(alpha: 0.5 * (1 - ring)), width: 3)),
              ),
              for (final (dx, dy, c, r) in const [
                (-62.0, -30.0, C.owe, 7.0),
                (60.0, -36.0, C.groups, 6.0),
                (-54.0, 34.0, C.community, 5.0),
                (64.0, 30.0, C.wait, 7.0),
                (0.0, -56.0, C.profile, 5.0),
              ])
                Transform.translate(
                  offset: Offset(dx * ring, dy * ring),
                  child: Opacity(
                    opacity: (1 - (v - 0.7).clamp(0.0, 0.3) / 0.3) * ring,
                    child: Container(width: r * 2, height: r * 2, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                  ),
                ),
              Transform.scale(
                scale: pop,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF4ADE80), C.owed]),
                    boxShadow: S.glow(C.owed),
                  ),
                  child: const Icon(Icons.check_rounded, size: 48, color: Colors.white),
                ),
              ),
            ]),
          );
        },
      );
}

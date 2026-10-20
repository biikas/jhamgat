import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../money/money_common.dart';

/// Recipient records money they received that wasn't reported (cash, an unreported transfer),
/// labelled "Recorded by you". Or the bill payer records a refund of an overpayment.
class RecordPaymentScreen extends StatefulWidget {
  const RecordPaymentScreen({super.key, required this.expenseId, required this.refund, this.userId});
  final int expenseId;
  final bool refund;
  final int? userId;

  @override
  State<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends State<RecordPaymentScreen> {
  final requestId = const Uuid().v4();
  final amount = TextEditingController();
  final note = TextEditingController();
  String method = 'CASH';
  int? person;
  bool busy = false;
  String? error;
  bool ackPending = false;
  int? moneyAccount; // My Money (optional, private)

  @override
  void initState() {
    super.initState();
    person = widget.userId;
  }

  Future<void> submit(Map e) async {
    setState(() {
      busy = true;
      error = null;
    });
    final api = apiOf(context);
    try {
      final r = widget.refund
          ? await api.post('/api/expenses/${widget.expenseId}/refunds',
              {'clientRequestId': requestId, 'toUserId': person, 'amountMinor': parsePaisa(amount.text), 'method': method, 'reference': note.text,
                'moneyAccountId': moneyAccount})
          : await api.post('/api/expenses/${widget.expenseId}/recorded-payments', {
              'clientRequestId': requestId,
              'senderId': person,
              'amountMinor': parsePaisa(amount.text),
              'method': method,
              'note': note.text,
              'acknowledgePending': ackPending,
              'moneyAccountId': moneyAccount,
            });
      if (!mounted) return;
      showMoneyResult(context, r,
          fallback: widget.refund ? 'Saved. They\'ll confirm when it arrives.' : 'Saved. They\'ve been told and can say if it\'s wrong.');
      context.pushReplacement('/claims/${r['id']}');
    } on ApiError catch (err) {
      if (err.code == 'PENDING_EXISTS' && mounted) {
        final separate = await confirmDialog(context, title: 'They already said they paid', body: err.message, confirm: 'This is separate money', cancel: 'Go confirm their payment');
        if (separate) {
          ackPending = true;
          await submit(e);
          return;
        }
        if (mounted) context.pop();
        return;
      }
      setState(() => error = err.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.refund ? 'Record a refund' : 'Record a payment you received')),
      body: Loader<Map>(
        load: () async => await apiOf(context).get('/api/expenses/${widget.expenseId}') as Map,
        builder: (context, e, _) {
          final rows = (e['shares'] as List).where((s) => s['isPayer'] != true && s['position'] != null).toList();
          final selected = rows.firstWhere((s) => s['user']['id'] == person, orElse: () => null);
          final pos = selected?['position'] as Map?;
          final max = pos == null ? 0 : widget.refund ? (pos['overpaid'] as num) - (pos['refundPending'] as num) : pos['outstanding'] as num;
          if (amount.text.isEmpty && max > 0) amount.text = rupeesInput(max.toInt());
          return ListView(padding: const EdgeInsets.all(16), children: [
            Note(
              icon: Icons.info_outline,
              text: widget.refund
                  ? 'Send the refund in your banking app first, then record it here. They confirm when it arrives.'
                  : 'Use this for cash or a transfer they didn\'t report. It\'s marked "Recorded by you", not as their report or a bank check.',
            ),
            const Gap(16),
            DropdownButtonFormField<int>(
              initialValue: person,
              decoration: InputDecoration(labelText: widget.refund ? 'Refund to' : 'Received from'),
              items: [for (final r in rows) DropdownMenuItem(value: r['user']['id'] as int, child: Text(r['user']['name']))],
              onChanged: (v) => setState(() {
                person = v;
                amount.clear();
              }),
            ),
            if (pos != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.refund ? '${npr(max)} to refund' : '${npr(pos['outstanding'])} not paid yet', style: T.cap)),
            const Gap(14),
            TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: T.amt.copyWith(fontSize: 20), decoration: const InputDecoration(labelText: 'Amount', prefixText: 'NPR '), onChanged: (_) => setState(() {})),
            const Gap(14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (v, l) in const [('CASH', 'Cash'), ('WALLET', 'Wallet'), ('BANK_TRANSFER', 'Bank transfer'), ('OTHER', 'Other')])
                ChoiceChip(label: Text(l), selected: method == v, onSelected: (_) => setState(() => method = v)),
            ]),
            const Gap(14),
            TextField(controller: note, decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'Paid in cash at Thamel')),
            const Gap(14),
            MoneyAccountField(direction: widget.refund ? 'OUT' : 'IN', onChanged: (v) => moneyAccount = v),
            if (error != null) ...[const Gap(12), Note(tone: Tone.err, text: error)],
            const Gap(16),
            Btn(widget.refund ? 'Report refund sent' : 'Record payment', busy: busy, onPressed: person != null && (parsePaisa(amount.text) ?? 0) > 0 ? () => submit(e) : null),
          ]);
        },
      ),
    );
  }
}

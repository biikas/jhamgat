import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// E08 · Question this split. Linked to the exact bill version; never flips anything to paid/unpaid.
class QuestionScreen extends StatefulWidget {
  const QuestionScreen({super.key, required this.expenseId});
  final int expenseId;

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> {
  final amount = TextEditingController();
  final reason = TextEditingController();
  bool busy = false;
  String? error;

  Future<void> submit() async {
    final suggested = amount.text.trim().isEmpty ? null : parsePaisa(amount.text);
    if (amount.text.trim().isNotEmpty && suggested == null) {
      setState(() => error = 'Enter the amount as a number.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await apiOf(context).post('/api/expenses/${widget.expenseId}/questions', {'suggestedAmountMinor': suggested, 'reason': reason.text});
      if (!mounted) return;
      toast(context, 'Question sent. You\'ll see the reply on the bill.');
      context.pop(true);
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Question this split')),
      body: Loader<Map>(
        load: () async => await apiOf(context).get('/api/expenses/${widget.expenseId}') as Map,
        builder: (context, e, _) {
          final me = e['me'] as Map?;
          return ListView(padding: const EdgeInsets.all(16), children: [
            AppCard(gap: 2, children: [
              Text('${e['title']} · version ${e['versionNo']}', style: T.t2),
              AmountRow('Bill total', e['total']),
              if (me != null) AmountRow('Your share now', me['share'], strong: true),
              Text('Paid by ${e['payer']['name']}', style: T.cap),
            ]),
            const Gap(16),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'What do you think your share should be? (optional)', prefixText: 'NPR '),
            ),
            const Gap(12),
            TextField(
              controller: reason,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'What looks wrong?', hintText: 'I left before dessert and drinks'),
              onChanged: (_) => setState(() {}),
            ),
            if (error != null) Note(tone: Tone.err, text: error),
            const Gap(8),
            Note(
              text: '${firstName(e['payer'])} is notified privately. Nothing changes until they reply or propose an adjustment. '
                  'You can still pay the part you agree with in the meantime.',
            ),
          ]);
        },
      ),
      bottomNavigationBar: Footer(children: [Btn('Send question', busy: busy, onPressed: reason.text.trim().isEmpty ? null : submit)]),
    );
  }
}

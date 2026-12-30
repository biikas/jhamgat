
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../expenses/receipt.dart';
import '../money/money_common.dart';

/// "I've paid": one screen telling the person who was paid to check their account. Only the amount is
/// required; how and when are optional. It never counts as paid until the recipient confirms.
class ReportPaymentScreen extends StatefulWidget {
  const ReportPaymentScreen({super.key, required this.expenseId, this.amount, this.shownDestination, this.method});
  final int expenseId;
  final int? amount;
  final Map? shownDestination;
  final String? method;

  @override
  State<ReportPaymentScreen> createState() => _ReportPaymentScreenState();
}

class _ReportPaymentScreenState extends State<ReportPaymentScreen> {
  final requestId = const Uuid().v4(); // one id per report, so repeated taps can't create two claims
  Map? ctx;
  Object? loadError;
  final amount = TextEditingController();
  final reference = TextEditingController();
  String? method;
  /// Optional. Empty means "not given"; the server then uses the time of this report.
  DateTime? sentAt;
  String? proofPath;
  int? proofFileId;
  double? uploadProgress;
  String? uploadError;
  bool busy = false;
  String? error;
  Map? destination;
  bool usedPrevious = false;
  bool ackExcess = false;
  int? moneyAccount; // My Money (optional, private): which of your accounts it left

  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    if (widget.amount != null) amount.text = rupeesInput(widget.amount!);
    method = widget.method;
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await api.get('/api/expenses/${widget.expenseId}/pay-context') as Map;
      setState(() {
        ctx = c;
        destination = widget.shownDestination ?? c['destination'];

        if (amount.text.isEmpty) amount.text = rupeesInput((c['position']['available'] as num).toInt());
      });
    } catch (e) {
      setState(() => loadError = e);
    }
  }

  String get recipient => ctx!['recipientFirstName'];
  int? get paisa => parsePaisa(amount.text);
  bool get usesDestination => method == 'QR' || method == 'BANK_TRANSFER' || method == 'WALLET';

  Future<void> _addProof() async {
    final p = await pickAndCropImage(context, camera: false, title: 'Crop payment proof');
    if (p == null || !mounted) return;
    final r = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => RedactScreen(path: p)));
    if (r == null) return;
    setState(() {
      proofPath = r;
      proofFileId = null;
      uploadError = null;
      uploadProgress = 0;
    });
    try {
      final res = await api.upload('/api/files', r, {'purpose': 'PROOF'}, contentType: r.endsWith('.png') ? 'image/png' : 'image/jpeg', onProgress: (v) => setState(() => uploadProgress = v));
      setState(() => proofFileId = res['id']);
    } on ApiError catch (e) {
      setState(() => uploadError = '${e.message} Your report details are kept; you can also report without proof.');
    } finally {
      if (mounted) setState(() => uploadProgress = null);
    }
  }

  Future<void> _submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await api.post('/api/expenses/${widget.expenseId}/claims', {
        'clientRequestId': requestId,
        'amountMinor': paisa,
        'method': method,
        'reference': reference.text,
        'sentAt': sentAt?.toUtc().toIso8601String(),
        'proofFileId': proofFileId,
        // The details they were shown are kept with the payment, unless they say it was cash.
        'destinationProfileId': method != 'CASH' && destination != null ? destination!['id'] : null,
        'usedPreviousDestination': usedPrevious,
        'acknowledgeExcess': ackExcess,
        'moneyAccountId': moneyAccount,
      });
      if (!mounted) return;
      showMoneyResult(context, r);
      // Hand the claim id back to the pay screen, which swaps itself for the claim: nothing to pay is
      // left behind in the back stack (that is what used to send people round in a loop).
      context.pop((r['id'] as num).toInt());
    } on ApiError catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'DESTINATION_CHANGED':
          await _destinationChanged(e);
        case 'EXCEEDS_AVAILABLE':
          final ok = await confirmDialog(context, title: 'More than your share', body: e.message, confirm: 'I already sent it, save anyway', cancel: 'Change amount');
          if (ok) {
            ackExcess = true;
            await _submit();
            return;
          }
        case 'ALREADY_REPORTED':
          await confirmDialog(context, title: 'Already sent', body: e.message, confirm: 'OK', cancel: 'Close');
          if (mounted) context.pop();
        default:
          setState(() => error = e.uncertain
              ? "We couldn't confirm it went through. Tap the button again; it won't be saved twice."
              : '${e.message} Your details are kept.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _destinationChanged(ApiError e) async {
    final current = e.details['current'] as Map?;
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$recipient\'s payment details changed'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e.message),
          const Gap(12),
          Text('You saw: ${destination?['providerLabel']} · ${destination?['recipientName']}', style: T.cap),
          if (current != null) Text('Now: ${current['providerLabel']} · ${current['recipientName']}', style: T.cap.copyWith(fontWeight: FontWeight.w600)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, 'old'), child: const Text('I already sent to the old details')),
          TextButton(onPressed: () => Navigator.pop(c, 'review'), child: const Text('I haven\'t sent yet')),
        ],
      ),
    );
    if (choice == 'old') {
      usedPrevious = true;
      await _submit();
    } else if (choice == 'review' && mounted) {
      context.pop(); // back to the pay screen, which reloads the new details
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ctx;
    if (c == null) {
      return Scaffold(appBar: AppBar(), body: loadError != null ? ErrorPanel(error: loadError!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    }
    final valid = (paisa ?? 0) > 0 && uploadProgress == null;
    return Scaffold(
      appBar: AppBar(title: Text('I\'ve paid $recipient')),
      body: _form(c),
      bottomNavigationBar: Footer(children: [
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Note(tone: Tone.err, text: error)),
        Btn('Tell $recipient to confirm', busy: busy, onPressed: valid ? _submit : null),
      ]),
    );
  }

  Widget _form(Map c) => ListView(padding: const EdgeInsets.all(16), children: [
        Text('$recipient will check their bank or wallet and confirm they got it. Only the amount is needed.', style: T.body),
        const Gap(16),
        TextField(
          controller: amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: T.amt.copyWith(fontSize: 20),
          decoration: InputDecoration(labelText: 'How much did you pay?', prefixText: 'NPR ', helperText: 'You had ${npr(c['position']['available'])} left to pay'),
          onChanged: (_) => setState(() {}),
        ),
        const Gap(12),
        MoneyAccountField(direction: 'OUT', amount: paisa, method: method, onChanged: (v) => moneyAccount = v),
        const Gap(16),
        Text('HOW DID YOU PAY? (OPTIONAL)', style: T.lab),
        const Gap(8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, l) in const [('QR', 'Scanned QR'), ('WALLET', 'Wallet transfer'), ('BANK_TRANSFER', 'Bank transfer'), ('CASH', 'Cash'), ('OTHER', 'Other')])
            ChoiceChip(label: Text(l), selected: method == v, onSelected: (on) => setState(() => method = on ? v : null)),
        ]),
        const Gap(16),
        if (method != 'CASH' && destination != null)
          Text('To ${destination!['providerLabel']} · ${destination!['recipientName']}', style: T.cap),
        const Gap(16),
        TextField(controller: reference, decoration: const InputDecoration(labelText: 'Transaction ID or note (optional)', hintText: 'From your banking app')),
        const Gap(12),
        RowTile(
          title: 'When did you pay? (optional)',
          subtitle: sentAt == null ? 'Not set' : DateFormat('EEE d MMM, h:mm a').format(sentAt!),
          trailing: sentAt == null
              ? const Icon(Icons.schedule, color: C.accent)
              : IconButton(tooltip: 'Clear time', icon: const Icon(Icons.close), onPressed: () => setState(() => sentAt = null)),
          chevron: false,
          onTap: () async {
            final now = DateTime.now();
            final d = await showDatePicker(context: context, initialDate: sentAt ?? now, firstDate: now.subtract(const Duration(days: 365)), lastDate: now);
            if (d == null || !mounted) return;
            final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(sentAt ?? now));
            // Date only is fine too: keep the day, use the current time of day.
            final v = DateTime(d.year, d.month, d.day, t?.hour ?? now.hour, t?.minute ?? now.minute);
            setState(() => sentAt = v.isAfter(DateTime.now()) ? DateTime.now() : v);
          },
        ),
        const Gap(12),
        AppCard(children: [
          Row(children: [
            Icon(Icons.lock_outline, size: 18, color: C.text2),
            const SizedBox(width: 8),
            Expanded(child: Text('Proof (optional)', style: T.body.copyWith(fontWeight: FontWeight.w600))),
          ]),
          Text('A screenshot helps $recipient find it. Only you two can see it.', style: T.cap),
          if (proofPath != null) ClipRRect(borderRadius: BorderRadius.circular(8), child: platform.localImage(proofPath!, height: 160, fit: BoxFit.contain)),
          if (uploadProgress != null) LinearProgressIndicator(value: uploadProgress),
          if (uploadError != null) Note(tone: Tone.err, text: uploadError),
          if (proofFileId != null) const Tag('Uploaded', tone: Tone.ok, icon: Icons.check),
          Btn(proofPath == null ? 'Add screenshot' : 'Replace', kind: BtnKind.secondary, onPressed: uploadProgress != null ? null : _addProof),
          if (proofPath != null)
            Btn('Remove', kind: BtnKind.text, onPressed: () => setState(() {
                  proofPath = null;
                  proofFileId = null;
                  uploadError = null;
                })),
        ]),
      ]);
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// A08 · Support-assisted recovery. Having a phone number doesn't prove you own an older account
/// on it (numbers get recycled), so recovery goes through our team. Verification method: TBD.
class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final oldPhone = TextEditingController();
  final contact = TextEditingController();
  final name = TextEditingController();
  final details = TextEditingController();
  bool busy = false;
  String? error;
  String? reference;

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await apiOf(context).post('/api/support/recovery',
          {'oldPhone': oldPhone.text, 'contactPhone': contact.text, 'name': name.text, 'details': details.text});
      setState(() => reference = r['reference']);
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (reference != null) {
      return Scaffold(
        appBar: AppBar(),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Icon(Icons.support_agent, size: 40, color: C.accent),
          const Gap(12),
          Text('Request received', style: T.t1),
          const Gap(8),
          Text('Reference $reference. Our team will contact you on +977 ${contact.text}. Keep this reference.', style: T.body),
          const Gap(16),
          const Note(text: 'Your friends\' records stay as they are while we check. Nobody can mark payments received on your behalf.'),
        ]),
      );
    }
    final ok = contact.text.length == 10 && name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Recover your account')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Note(
          icon: Icons.info_outline,
          text: "If you've lost access to the number you signed up with, our team helps you recover your account. "
              "Owning a phone number isn't enough on its own, because numbers can be reassigned.",
        ),
        const Gap(16),
        TextField(controller: oldPhone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Old number (if you know it)', prefixText: '+977  ')),
        const Gap(12),
        TextField(
          controller: contact,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
          decoration: const InputDecoration(labelText: 'Number we can reach you on', prefixText: '+977  '),
          onChanged: (_) => setState(() {}),
        ),
        const Gap(12),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Your name in the app'), onChanged: (_) => setState(() {})),
        const Gap(12),
        TextField(
          controller: details,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Anything that helps', hintText: 'Group names, friends in your groups, a recent bill'),
        ),
        if (error != null) ...[const Gap(12), Note(tone: Tone.err, text: error)],
      ]),
      bottomNavigationBar: Footer(children: [Btn('Send request', busy: busy, onPressed: ok ? submit : null)]),
    );
  }
}

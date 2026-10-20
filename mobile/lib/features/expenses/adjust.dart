import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Edit before any payment (direct, with a reason) or propose an adjustment after payments exist
/// (old vs new per person; everyone affected must accept; repayments are preserved).
class AdjustScreen extends StatefulWidget {
  const AdjustScreen({super.key, required this.expenseId, required this.adjust, this.questionId});
  final int expenseId;
  final bool adjust;
  final int? questionId;

  @override
  State<AdjustScreen> createState() => _AdjustScreenState();
}

class _AdjustScreenState extends State<AdjustScreen> {
  Map? e;
  List members = [];
  final title = TextEditingController();
  final total = TextEditingController();
  final reason = TextEditingController();
  String mode = 'EQUAL';
  List<int> participants = [];
  final exact = <int, TextEditingController>{};
  Map<int, int> oldShares = {};
  bool busy = false;
  String? error;
  Object? loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = apiOf(context);
      final x = await api.get('/api/expenses/${widget.expenseId}');
      final g = await api.get('/api/groups/${x['groupId']}');
      setState(() {
        e = x;
        members = g['members'];
        title.text = x['title'];
        total.text = rupeesInput((x['total'] as num).toInt());
        mode = x['splitMode'];
        for (final s in (x['shares'] as List).where((s) => s['removedFromSplit'] != true)) {
          final id = s['user']['id'] as int;
          participants.add(id);
          oldShares[id] = (s['amount'] as num).toInt();
          exact[id] = TextEditingController(text: rupeesInput(oldShares[id]!));
        }
      });
    } catch (err) {
      setState(() => loadError = err);
    }
  }

  int? get totalPaisa => parsePaisa(total.text);

  List<int> get ordered {
    final order = members.map<int>((m) => m['user']['id'] as int).toList();
    return [...participants]..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  }

  Map<int, int> get shares {
    final t = totalPaisa ?? 0;
    if (mode == 'EQUAL') {
      final parts = equalSplit(t, ordered.length);
      return {for (var i = 0; i < ordered.length; i++) ordered[i]: parts[i]};
    }
    return {for (final p in ordered) p: parsePaisa(exact[p]?.text ?? '') ?? 0};
  }

  String nameOf(int id) {
    final m = members.firstWhere((m) => m['user']['id'] == id, orElse: () => null);
    return m == null ? 'Former member' : firstName(m['user']);
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    final s = shares;
    final body = {
      'totalMinor': totalPaisa,
      'splitMode': mode,
      'shares': [for (final p in ordered) {'userId': p, 'amountMinor': s[p]}],
      'reason': reason.text,
      'questionId': widget.questionId,
    };
    try {
      final api = apiOf(context);
      if (widget.adjust) {
        final r = await api.post('/api/expenses/${widget.expenseId}/adjustments', body);
        if (!mounted) return;
        toast(context, r['status'] == 'APPLIED' ? 'Bill adjusted.' : 'Proposal sent. It applies once everyone affected accepts.');
      } else {
        await api.put('/api/expenses/${widget.expenseId}', {
          ...body,
          'title': title.text,
          'groupId': e!['groupId'],
          'category': e!['category'],
          'merchant': e!['merchant'],
          'note': e!['note'],
          'expenseDate': e!['expenseDate'],
        });
        if (!mounted) return;
        toast(context, 'Bill updated. People whose share changed were told why.');
      }
      context.pop(true);
    } on ApiError catch (err) {
      setState(() => error = err.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = e;
    if (x == null) {
      return Scaffold(appBar: AppBar(), body: loadError != null ? ErrorPanel(error: loadError!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    }
    final t = totalPaisa ?? 0;
    final s = shares;
    final allocated = s.values.fold(0, (a, b) => a + b);
    final everyone = {...oldShares.keys, ...participants};
    final ok = allocated == t && t > 0 && participants.isNotEmpty && reason.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(widget.adjust ? 'Propose an adjustment' : 'Edit bill')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Note(
          icon: widget.adjust ? Icons.verified_user_outlined : Icons.edit_outlined,
          text: widget.adjust
              ? 'Payments already exist on this bill. Payments made are kept; anyone whose share changes (and the payer) must accept before it applies.'
              : 'No payments yet, so this edits the bill directly. Everyone affected sees what changed and why.',
        ),
        const Gap(16),
        if (!widget.adjust) ...[TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')), const Gap(12)],
        TextField(
          controller: total,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: T.amt.copyWith(fontSize: 20),
          decoration: InputDecoration(labelText: 'Total', prefixText: 'NPR ', helperText: 'Was ${npr(x['total'])}'),
          onChanged: (_) => setState(() {}),
        ),
        const Gap(12),
        Seg<String>(
          options: const [('EQUAL', 'Equal'), ('EXACT', 'Exact amounts')],
          value: mode,
          onChanged: (v) => setState(() {
            if (v == 'EXACT') {
              final cur = shares;
              for (final p in ordered) {
                exact.putIfAbsent(p, () => TextEditingController()).text = rupeesInput(cur[p] ?? 0);
              }
            }
            mode = v;
          }),
        ),
        const Gap(12),
        AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), children: [
          for (final id in members.map<int>((m) => m['user']['id'] as int).where((i) => everyone.contains(i) || true))
            CheckboxListTile(
              value: participants.contains(id),
              onChanged: (v) => setState(() {
                v == true ? participants.add(id) : participants.remove(id);
                exact.putIfAbsent(id, () => TextEditingController(text: '0'));
              }),
              title: Text(nameOf(id)),
              subtitle: Text('Was ${npr(oldShares[id] ?? 0)} → now ${npr(s[id] ?? 0)}',
                  style: T.cap.copyWith(color: (oldShares[id] ?? 0) != (s[id] ?? 0) ? C.waitInk : C.text2, fontWeight: (oldShares[id] ?? 0) != (s[id] ?? 0) ? FontWeight.w600 : null)),
              secondary: mode == 'EXACT' && participants.contains(id)
                  ? SizedBox(
                      width: 110,
                      child: TextField(
                        controller: exact[id],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.right,
                        decoration: const InputDecoration(isDense: true, prefixText: 'NPR '),
                        onChanged: (_) => setState(() {}),
                      ),
                    )
                  : null,
            ),
        ]),
        const Gap(8),
        Row(children: [
          Expanded(child: Text('Allocated', style: T.body)),
          allocated == t ? Tag('${npr(allocated)} · matches', tone: Tone.ok) : Tag('${npr(allocated)} of ${npr(t)}', tone: Tone.err),
        ]),
        const Gap(16),
        TextField(
          controller: reason,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'Why is it changing?', hintText: 'Milan left before dinner'),
          onChanged: (_) => setState(() {}),
        ),
        if (error != null) Note(tone: Tone.err, text: error),
      ]),
      bottomNavigationBar: Footer(children: [Btn(widget.adjust ? 'Send proposal' : 'Save changes', busy: busy, onPressed: ok ? submit : null)]),
    );
  }
}

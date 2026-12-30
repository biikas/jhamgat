import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/drafts.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../money/money_common.dart';
import 'bill_scan.dart';
import 'receipt.dart';

const categories = [('FOOD', 'Food & drink'), ('TICKETS', 'Tickets'), ('TRANSPORT', 'Transport'), ('STAY', 'Stay'), ('SHOPPING', 'Shopping'), ('OTHER', 'Other')];

/// Add a bill in two screens: 1) what, how much, who paid (+ optional receipt), 2) who's in and how much each pays.
/// The draft is saved on every step, so leaving, going offline or a failed upload never loses work.
class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({super.key, this.groupId, this.outingId, this.draftId});
  final int? groupId;
  final int? outingId;
  final String? draftId;

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  int? moneyAccount; // My Money: which of the payer's own accounts paid (optional)
  ExpenseDraft? d;
  int step = 0;
  List members = [];
  List outings = [];
  Map<int, List<int>> goingByOuting = {};
  Map? limits;
  Object? loadError;

  final title = TextEditingController();
  final total = TextEditingController();
  final merchant = TextEditingController();
  final note = TextEditingController();
  final exactCtrls = <int, TextEditingController>{};

  double? uploadProgress;
  String? uploadError;
  bool publishing = false;
  String? publishError;

  Api get api => apiOf(context);
  int get me => sessionOf(context).myId;


  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      ExpenseDraft draft;
      if (widget.draftId != null) {
        draft = (await DraftStore.byId(widget.draftId!)) ?? ExpenseDraft.fresh(widget.groupId ?? 0);
      } else {
        // Opened without a group (e.g. Money → Add a bill): ask which group or chat the bill belongs to.
        final groupId = widget.groupId ?? await _pickGroup();
        if (groupId == null) return;
        draft = ExpenseDraft.fresh(groupId);
        draft.outingId = widget.outingId;
        draft.payerId = me;
      }
      final g = await api.get('/api/groups/${draft.groupId}');
      final outs = (await api.get('/api/groups/${draft.groupId}/outings') as List).where((o) => o['status'] != 'ARCHIVED').toList();
      limits = await api.get('/api/files/limits');
      members = g['members'];
      outings = outs;
      draft.groupName = g['name'];
      draft.payerId ??= me;
      if (draft.outingId != null) {
        final o = outs.firstWhere((x) => x['id'] == draft.outingId, orElse: () => null);
        draft.outingTitle = o?['title'] ?? 'General expenses';
        if (o == null) draft.outingId = null;
      }
      title.text = draft.title;
      total.text = draft.totalText;
      merchant.text = draft.merchant;
      note.text = draft.note;
      if (draft.participants.isEmpty) await _suggestParticipants(draft);
      if (draft.sync == 'SENDING') draft.sync = 'UNCERTAIN'; // app closed mid-publish: check, don't assume
      setState(() => d = draft);
    } catch (e) {
      setState(() => loadError = e);
    }
  }

  /// Which group or chat is this bill for? One choice is taken without asking; none closes the screen with a hint.
  Future<int?> _pickGroup() async {
    final groups = (await api.get('/api/groups') as List).where((g) => g['archived'] != true).toList();
    if (!mounted) return null;
    String name(g) => g['kind'] == 'DIRECT' ? '${g['peer']?['name'] ?? g['name'] ?? 'Chat'}' : '${g['name'] ?? 'Group'}';
    if (groups.isEmpty) {
      toast(context, 'Start a chat or make a group first, then add the bill there.');
      Navigator.of(context).maybePop();
      return null;
    }
    if (groups.length == 1) return (groups.first['id'] as num).toInt();
    final picked = await showModalBottomSheet<Map>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: ListView(shrinkWrap: true, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Add the bill to which group or chat?', style: T.t2)),
            for (final g in groups)
              ListTile(
                leading: g['kind'] == 'DIRECT' ? Avatar.of(g['peer'], size: 40) : Avatar(name(g).substring(0, 1).toUpperCase(), size: 40, label: name(g)),
                title: Text(name(g)),
                subtitle: g['kind'] == 'DIRECT' ? const Text('Chat') : null,
                onTap: () => Navigator.pop(c, g as Map),
              ),
          ]),
        ),
      ),
    );
    if (picked == null) {
      if (mounted) Navigator.of(context).maybePop();
      return null;
    }
    return (picked['id'] as num).toInt();
  }

  /// Suggest participants from who was Going; the author still reviews the list explicitly.
  Future<void> _suggestParticipants(ExpenseDraft draft) async {
    List<int> ids = members.map<int>((m) => m['user']['id'] as int).toList();
    if (draft.outingId != null) {
      final cached = goingByOuting[draft.outingId!];
      if (cached != null) {
        ids = cached;
      } else {
        try {
          final o = await api.get('/api/outings/${draft.outingId}');
          final going = (o['people'] as List).where((p) => p['response'] == 'GOING').map<int>((p) => p['user']['id'] as int).toList();
          final active = ids.toSet();
          final g = going.where(active.contains).toList();
          if (g.isNotEmpty) ids = g;
          goingByOuting[draft.outingId!] = ids;
        } catch (_) {}
      }
    }
    // Keep member order so equal-split rounding matches what the server computes.
    final order = members.map<int>((m) => m['user']['id'] as int).toList();
    ids.sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    draft.participants = ids;
    draft.participantsReviewed = false;
  }

  Future<void> _persist() async {
    final draft = d!;
    draft.title = title.text.trim();
    draft.totalText = total.text.trim();
    draft.merchant = merchant.text.trim();
    draft.note = note.text.trim();
    draft.exact = {for (final e in exactCtrls.entries) e.key: e.value.text};
    if (draft.hasContent) await DraftStore.save(draft);
  }

  int? get totalPaisa => parsePaisa(total.text);

  List<int> get orderedParticipants {
    final order = members.map<int>((m) => m['user']['id'] as int).toList();
    return [...d!.participants]..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  }

  Map<int, int> get shares {
    final t = totalPaisa ?? 0;
    final ps = orderedParticipants;
    if (d!.splitMode == 'EQUAL') {
      final parts = equalSplit(t, ps.length);
      return {for (var i = 0; i < ps.length; i++) ps[i]: parts[i]};
    }
    return {for (final p in ps) p: parsePaisa(exactCtrls[p]?.text ?? '') ?? 0};
  }

  int get allocated => shares.values.fold(0, (a, b) => a + b);

  Map memberById(int id) => members.firstWhere((m) => m['user']['id'] == id, orElse: () => {'user': {'id': id, 'name': 'Member', 'initials': '?'}})['user'];

  bool get canNext => title.text.trim().isNotEmpty && (totalPaisa ?? 0) > 0 && d!.payerId != null && uploadProgress == null;

  bool get canPublish => d!.participants.isNotEmpty && allocated == (totalPaisa ?? -1);

  Future<void> _next() async {
    await _persist();
    setState(() => step = 1);
  }

  void _back() {
    if (step > 0) {
      _persist();
      setState(() => step--);
    } else {
      _close();
    }
  }

  Future<void> _close() async {
    await _persist();
    if (!mounted) return;
    if (!d!.hasContent) {
      context.pop();
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.save_outlined), title: const Text('Keep as draft'), subtitle: const Text('Saved on this phone only. Not published.'), onTap: () => Navigator.pop(c, 'keep')),
          ListTile(leading: Icon(Icons.delete_outline, color: C.errInk), title: Text('Discard draft', style: TextStyle(color: C.errInk)), onTap: () => Navigator.pop(c, 'discard')),
          ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Keep editing'), onTap: () => Navigator.pop(c)),
        ]),
      ),
    );
    if (choice == 'discard') await DraftStore.remove(d!.id);
    if ((choice == 'keep' || choice == 'discard') && mounted) context.pop();
  }

  // ---------------------------------------------------------------- receipt

  Future<void> _addReceipt(bool camera) async {
    final picked = await pickAndCropImage(context, camera: camera);
    if (picked == null || !mounted) return;
    final redacted = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => RedactScreen(path: picked)));
    if (redacted == null) return;
    d!.receiptLocalPath = redacted;
    d!.receiptFileId = null;
    await _upload();
  }

  Future<void> _upload() async {
    final path = d!.receiptLocalPath;
    if (path == null) return;
    setState(() {
      uploadProgress = 0;
      uploadError = null;
    });
    try {
      final r = await api.upload('/api/files', path, {'purpose': 'RECEIPT'},
          contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg', onProgress: (p) => setState(() => uploadProgress = p));
      d!.receiptFileId = r['id'];
      await _persist();
    } on ApiError catch (e) {
      setState(() => uploadError = '${e.message} Your bill details and split are kept.');
    } finally {
      if (mounted) setState(() => uploadProgress = null);
    }
  }

  /// Scan the bill: items are read on the phone and split by who had what; the photo becomes the receipt.
  Future<void> _scan(bool camera) async {
    final r = await Navigator.push<ScanResult>(context, MaterialPageRoute(builder: (_) => BillScanScreen(members: members, camera: camera)));
    if (r == null || !mounted) return;
    setState(() {
      total.text = rupeesInput(r.total);
      if (title.text.trim().isEmpty) title.text = r.merchant ?? 'Restaurant bill';
      if (merchant.text.trim().isEmpty && r.merchant != null) merchant.text = r.merchant!;
      d!.splitMode = 'EXACT';
      d!.participants = orderedIds(r.shares.keys);
      d!.participantsReviewed = true;
      for (final c in exactCtrls.values) {
        c.text = '';
      }
      for (final e in r.shares.entries) {
        exactCtrls.putIfAbsent(e.key, () => TextEditingController()).text = rupeesInput(e.value);
      }
      d!.receiptLocalPath = r.photoPath;
      d!.receiptFileId = null;
    });
    await _persist();
    await _upload();
    if (mounted) toast(context, 'Split filled in from the bill. Check it, then tap Next.');
  }

  List<int> orderedIds(Iterable<int> ids) {
    final order = members.map<int>((m) => m['user']['id'] as int).toList();
    return [...ids]..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  }

  // ---------------------------------------------------------------- publish

  Future<void> _publish() async {
    final draft = d!;
    await _persist();
    setState(() {
      publishing = true;
      publishError = null;
    });
    draft.sync = 'SENDING';
    await DraftStore.save(draft);
    final s = shares;
    final body = {
      'clientRequestId': draft.id,
      'groupId': draft.groupId,
      'outingId': draft.outingId,
      'title': draft.title,
      'category': draft.category,
      'merchant': draft.merchant,
      'note': draft.note,
      'expenseDate': DateFormat('yyyy-MM-dd').format(draft.date),
      'totalMinor': totalPaisa,
      'payerId': draft.payerId,
      'splitMode': draft.splitMode,
      'shares': [for (final p in orderedParticipants) {'userId': p, 'amountMinor': s[p]}],
      'receiptFileId': draft.receiptFileId,
      'confirmDuplicate': draft.confirmDuplicate,
      // My Money (optional, private): the payer's own account that paid the whole bill.
      if (draft.payerId == me) 'moneyAccountId': moneyAccount,
    };
    try {
      final r = await api.post('/api/expenses', body);
      await DraftStore.remove(draft.id);
      if (!mounted) return;
      final others = orderedParticipants.where((p) => p != draft.payerId).map((p) => firstName(memberById(p))).toList();
      showMoneyResult(context, r,
          fallback: r['status'] == 'AWAITING_PAYER_APPROVAL'
              ? 'Sent to ${firstName(memberById(draft.payerId!))} to approve. Nobody needs to pay until they accept.'
              : 'Bill added.${others.isEmpty ? '' : ' ${joinNames(others)} ${others.length == 1 ? 'was' : 'were'} notified.'}');
      context.pushReplacement('/expenses/${r['expenseId']}');
    } on ApiError catch (e) {
      if (e.code == 'POSSIBLE_DUPLICATE') {
        draft.sync = 'LOCAL_DRAFT';
        await DraftStore.save(draft);
        if (!mounted) return;
        setState(() => publishing = false);
        final choice = await showDialog<String>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Possible duplicate'),
            content: Text(e.message),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, 'review'), child: const Text('Review existing')),
              TextButton(onPressed: () => Navigator.pop(c, 'continue'), child: const Text('It\'s separate, continue')),
            ],
          ),
        );
        if (choice == 'review' && mounted) context.push('/expenses/${e.details['existingExpenseId']}');
        if (choice == 'continue') {
          draft.confirmDuplicate = true;
          await _publish();
        }
        return;
      }
      draft.sync = e.uncertain ? 'UNCERTAIN' : e.isNetwork ? 'LOCAL_DRAFT' : 'FAILED';
      draft.lastError = e.message;
      await DraftStore.save(draft);
      setState(() {
        publishError = e.isNetwork && !e.uncertain
            ? "You're offline. Saved as a draft on this phone. It is not published and nobody has been notified."
            : e.uncertain
                ? "We couldn't confirm whether this was published. Tap Check status. Checking never creates a second bill."
                : '${e.message} Everything you entered is kept.';
        if (e.code == 'PARTICIPANT_INVALID' || e.code == 'NO_PARTICIPANTS' || e.code == 'SPLIT_MISMATCH') step = 1;
        if (e.code == 'TITLE_REQUIRED' || e.code == 'TOTAL_REQUIRED' || e.code == 'OUTING_ARCHIVED') step = 0;
      });
      if (e.code == 'PARTICIPANT_INVALID') _refreshMembers();
    } finally {
      if (mounted) setState(() => publishing = false);
    }
  }

  /// After reconnecting, membership may have changed: refresh and drop people who left.
  Future<void> _refreshMembers() async {
    try {
      final g = await api.get('/api/groups/${d!.groupId}');
      final ids = (g['members'] as List).map((m) => m['user']['id']).toSet();
      setState(() {
        members = g['members'];
        d!.participants.removeWhere((p) => !ids.contains(p));
        if (!ids.contains(d!.payerId)) d!.payerId = me;
      });
    } catch (_) {}
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    if (d == null) {
      return Scaffold(appBar: AppBar(), body: loadError != null ? ErrorPanel(error: loadError!, onRetry: _init) : const Center(child: CircularProgressIndicator()));
    }
    final payerIsMe = d!.payerId == me;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: step == 0 ? 'Close, draft is kept' : 'Back', icon: Icon(step == 0 ? Icons.close : Icons.arrow_back), onPressed: _back),
          title: Text(step == 0 ? 'Add a bill' : 'Who\'s in?'),
          actions: [Center(child: Padding(padding: const EdgeInsets.only(right: 16), child: Text('${step + 1} of 2', style: T.cap)))],
        ),
        body: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: (step + 1) / 2),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            builder: (context, v, _) => LinearProgressIndicator(value: v, minHeight: 3, color: C.accent, backgroundColor: C.neutralBg),
          ),
          if (d!.sync != 'LOCAL_DRAFT' || publishError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Note(
                tone: d!.sync == 'FAILED' ? Tone.err : Tone.wait,
                icon: d!.sync == 'UNCERTAIN' ? Icons.help_outline : Icons.cloud_off,
                title: 'Draft · not added yet.',
                text: publishError ?? d!.lastError ?? (d!.sync == 'UNCERTAIN' ? 'We couldn\'t confirm the last attempt. Tap Check status before doing anything else.' : null),
              ),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a), child: child),
              ),
              child: KeyedSubtree(key: ValueKey(step), child: step == 0 ? _bill() : _whoIsIn()),
            ),
          ),
        ]),
        bottomNavigationBar: Footer(children: [
          if (step == 0)
            Btn('Next: who\'s in?', onPressed: canNext ? _next : null)
          else
            Btn(d!.sync == 'UNCERTAIN' ? 'Check status' : payerIsMe ? 'Add bill' : 'Send to ${firstName(memberById(d!.payerId!))} to approve',
                busy: publishing, onPressed: canPublish || d!.sync == 'UNCERTAIN' ? _publish : null),
        ]),
      ),
    );
  }

  // Screen 1: what, how much, who paid, receipt. Everything else is under "More details".
  Widget _bill() {
    final payer = d!.payerId!;
    return ListView(padding: const EdgeInsets.all(16), children: [
      // The amount first, big, like a receipt: it's what people know when they open this.
      Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('How much in total?', style: T.cap.copyWith(fontWeight: FontWeight.w600)),
          TextField(
            controller: total,
            autofocus: title.text.isEmpty && total.text.isEmpty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: T.amt.copyWith(fontSize: 34, letterSpacing: -0.5),
            decoration: InputDecoration(
              prefixText: 'NPR  ',
              prefixStyle: T.amt.copyWith(fontSize: 20, color: C.text3, fontWeight: FontWeight.w600),
              hintText: '0',
              hintStyle: T.amt.copyWith(fontSize: 34, color: C.border),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              errorText: total.text.isNotEmpty && totalPaisa == null ? 'Numbers only, up to 2 decimals' : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
          Divider(height: 1, color: C.border),
          TextField(
            controller: title,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            style: T.body.copyWith(fontWeight: FontWeight.w600),
            decoration: const InputDecoration(
              hintText: 'What was it for? Dinner, taxi, tickets…',
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              counterText: '',
              contentPadding: EdgeInsets.symmetric(vertical: 12),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ]),
      ),
      const Gap(10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (v, l) in categories)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(l),
                selected: d!.category == v,
                showCheckmark: false,
                selectedColor: C.text,
                labelStyle: T.cap.copyWith(fontWeight: FontWeight.w700, color: d!.category == v ? Colors.white : C.text2),
                backgroundColor: C.surface,
                side: BorderSide(color: d!.category == v ? C.text : C.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                onSelected: (_) => setState(() => d!.category = v),
              ),
            ),
        ]),
      ),
      // Reading bills uses the phone's on-device text recognition; Jhamgat Web enters bills by hand.
      if (!platform.isWeb) ...[
        const Gap(10),
        Material(
          color: C.accentSoft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _scan(true),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              child: Row(children: [
                Icon(Icons.document_scanner_outlined, color: C.accentInk, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Scan a restaurant bill', style: T.body.copyWith(fontWeight: FontWeight.w700, color: C.accentInk)),
                    Text('Tap who had what. VAT and service are shared fairly.', style: T.cap.copyWith(fontSize: 12, color: C.accentInk)),
                  ]),
                ),
                IconButton(tooltip: 'From gallery', onPressed: () => _scan(false), icon: Icon(Icons.photo_library_outlined, color: C.accentInk, size: 20)),
              ]),
            ),
          ),
        ),
      ],
      const Gap(14),
      AppCard(gap: 4, children: [
        RowTile(
          leading: Avatar.of(memberById(payer)),
          title: payer == me ? 'You paid' : '${memberById(payer)['name']} paid',
          subtitle: 'Who paid the shop or restaurant',
          trailing: const Text('Change'),
          chevron: false,
          onTap: () => showModalBottomSheet(
            context: context,
            builder: (c) => SafeArea(
              child: ListView(shrinkWrap: true, children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text('Who paid?', style: T.t2)),
                for (final m in members)
                  ListTile(
                    leading: Avatar.of(m['user']),
                    title: Text(m['user']['id'] == me ? 'Me' : m['user']['name']),
                    trailing: m['user']['id'] == payer ? const Icon(Icons.check, color: C.accent) : null,
                    onTap: () {
                      setState(() => d!.payerId = m['user']['id']);
                      Navigator.pop(c);
                    },
                  ),
              ]),
            ),
          ),
        ),
        if (payer != me)
          Text('${firstName(memberById(payer))} will be asked to OK this bill first.', style: T.cap),
      ]),
      const Gap(12),
      _receiptCard(),
      const Gap(4),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Text('More details', style: T.body.copyWith(fontWeight: FontWeight.w600)),
          subtitle: Text('${DateFormat('d MMM').format(d!.date)}${d!.outingId != null ? ' · ${d!.outingTitle}' : ''} · place, note', style: T.cap),
          children: [
            DropdownButtonFormField<int?>(
              initialValue: d!.outingId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Part of a plan?'),
              items: [
                const DropdownMenuItem(value: null, child: Text('No, just a group bill')),
                for (final o in outings) DropdownMenuItem(value: o['id'] as int, child: Text(o['title'], overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) async {
                d!.outingId = v;
                d!.outingTitle = v == null ? 'General expenses' : outings.firstWhere((o) => o['id'] == v)['title'];
                if (!d!.participantsReviewed) await _suggestParticipants(d!);
                setState(() {});
              },
            ),
            const Gap(8),
            RowTile(
              title: 'Date',
              subtitle: DateFormat('EEE d MMM yyyy').format(d!.date),
              trailing: const Icon(Icons.event, color: C.accent),
              chevron: false,
              onTap: () async {
                final v = await showDatePicker(context: context, initialDate: d!.date, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
                if (v != null) setState(() => d!.date = v);
              },
            ),

            const Gap(12),
            TextField(controller: merchant, decoration: const InputDecoration(labelText: 'Place (optional)', hintText: 'Restaurant or shop')),
            const Gap(12),
            TextField(controller: note, maxLines: 2, decoration: const InputDecoration(labelText: 'Note (optional)')),
            const Gap(8),
          ],
        ),
      ),
    ]);
  }

  Widget _receiptCard() {
    final local = d!.receiptLocalPath;
    final hasLocal = local != null && (platform.isWeb || File(local).existsSync());
    if (!hasLocal && d!.receiptFileId == null) {
      return Row(children: [
        Expanded(
          child: Text('Receipt photo · optional', style: T.cap.copyWith(fontWeight: FontWeight.w600)),
        ),
        TextButton.icon(onPressed: () => _addReceipt(true), icon: const Icon(Icons.photo_camera_outlined, size: 18), label: const Text('Camera')),
        TextButton.icon(onPressed: () => _addReceipt(false), icon: const Icon(Icons.photo_library_outlined, size: 18), label: const Text('Gallery')),
      ]);
    }
    return AppCard(gap: 6, children: [
      Row(children: [
        if (hasLocal) ClipRRect(borderRadius: BorderRadius.circular(8), child: platform.localImage(local, width: 64, height: 64, fit: BoxFit.cover)),
        if (hasLocal) const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Receipt', style: T.body.copyWith(fontWeight: FontWeight.w600)),
            if (uploadProgress != null)
              Text('Uploading ${(uploadProgress! * 100).round()}%', style: T.cap)
            else if (uploadError != null)
              Text('Upload failed', style: T.cap.copyWith(color: C.errInk))
            else if (d!.receiptFileId != null)
              const Tag('Added', tone: Tone.ok, icon: Icons.check),
          ]),
        ),
        if (uploadError != null) TextButton(onPressed: _upload, child: const Text('Retry')),
        IconButton(
          tooltip: 'Remove receipt',
          icon: const Icon(Icons.close),
          onPressed: () async {
            setState(() {
              d!.receiptLocalPath = null;
              d!.receiptFileId = null;
              uploadError = null;
            });
            await _persist();
          },
        ),
      ]),
      if (uploadProgress != null) LinearProgressIndicator(value: uploadProgress),
    ]);
  }

  // Screen 2: who's in, and what each person pays. This is also the final check before adding.
  Widget _whoIsIn() {
    final t = totalPaisa ?? 0;
    final payer = d!.payerId!;
    final payerIsMe = payer == me;
    final ps = orderedParticipants;
    for (final p in ps) {
      exactCtrls.putIfAbsent(p, () => TextEditingController(text: d!.exact[p] ?? ''));
    }
    final s = shares;
    final remaining = t - allocated;
    final equal = d!.splitMode == 'EQUAL';
    final others = ps.where((p) => p != payer).toList();
    return ListView(padding: const EdgeInsets.all(16), children: [
      AmountHero(
        label: '${d!.title} · paid by ${payerIsMe ? 'you' : firstName(memberById(payer))}',
        paisa: t,
        color: C.owe,
        icon: Icons.receipt_long_rounded,
      ),
      const Gap(12),
      Seg<String>(
        options: const [('EQUAL', 'Split equally'), ('EXACT', 'Different amounts')],
        value: d!.splitMode,
        onChanged: (v) => setState(() {
          if (v == 'EXACT' && equal) {
            final eq = shares;
            for (final p in ps) {
              exactCtrls[p]!.text = rupeesInput(eq[p] ?? 0);
            }
          }
          d!.splitMode = v;
        }),
      ),
      const Gap(12),
      Text('Tick everyone who shared it${d!.outingId != null ? ' (we ticked who was going)' : ''}.', style: T.cap),
      const Gap(8),
      AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), children: [
        for (final m in members)
          Builder(builder: (context) {
            final id = m['user']['id'] as int;
            final inBill = d!.participants.contains(id);
            exactCtrls.putIfAbsent(id, () => TextEditingController(text: d!.exact[id] ?? ''));
            return InkWell(
              onTap: () => setState(() {
                d!.participantsReviewed = true;
                inBill ? d!.participants.remove(id) : d!.participants.add(id);
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(children: [
                  Checkbox(
                    value: inBill,
                    onChanged: (v) => setState(() {
                      d!.participantsReviewed = true;
                      v == true ? d!.participants.add(id) : d!.participants.remove(id);
                    }),
                  ),
                  Avatar.of(m['user'], size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${id == me ? 'You' : m['user']['name']}${id == payer ? ' (paid)' : ''}',
                        style: T.body.copyWith(color: inBill ? C.text : C.text2)),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: !inBill
                        ? Text('Not in', key: const ValueKey('out'), style: T.cap)
                        : equal
                            ? Text(npr(s[id]), key: ValueKey('eq${s[id]}'), style: T.amt)
                            : SizedBox(
                                key: const ValueKey('exact'),
                                width: 120,
                                child: TextField(
                                  controller: exactCtrls[id],
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.right,
                                  style: T.amt,
                                  decoration: const InputDecoration(prefixText: 'NPR ', isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                  ),
                ]),
              ),
            );
          }),
      ]),
      const Gap(12),
      if (ps.isEmpty)
        const Note(tone: Tone.wait, text: 'Tick at least one person.')
      else if (!equal && remaining != 0)
        Note(tone: Tone.err, text: remaining > 0 ? 'Add ${npr(remaining)} more so it matches the total.' : 'That\'s ${npr(-remaining)} more than the total.')
      else if (others.isEmpty)
        const Note(text: 'Only the payer is ticked, so nobody needs to pay anyone.')
      else
        Note(
          tone: Tone.ok,
          icon: Icons.check_circle_outline,
          text: payerIsMe
              ? '${joinNames(others.map((p) => p == me ? 'you' : firstName(memberById(p))).toList())} will be told how much to pay you.'
              : '${firstName(memberById(payer))} OKs the bill first. Then everyone sees what to pay.',
        ),
      if (equal && ps.isNotEmpty && t % ps.length != 0)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('It doesn\'t divide exactly, so a few people pay 1 paisa more.', style: T.cap)),
      if (payerIsMe) ...[
        const Gap(14),
        MoneyAccountField(direction: 'OUT', amount: t, ownShare: s[me], onChanged: (v) => moneyAccount = v),
      ],
    ]);
  }
}

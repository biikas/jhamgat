import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/api.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../expenses/receipt.dart';

/// Runs [action]; if the server asks for recent sign-in, verifies a code sent to the person's own
/// phone and retries once. (R04: changing receiving details needs recent authentication.)
Future<R?> withReauth<R>(BuildContext context, Future<R> Function() action) async {
  try {
    return await action();
  } on ApiError catch (e) {
    if (e.code != 'REAUTH_REQUIRED' || !context.mounted) rethrow;
    final api = apiOf(context);
    final sent = await api.post('/api/auth/reauth/request');
    if (!context.mounted) return null;
    final ctrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
        child: StatefulBuilder(builder: (c, setS) {
          String? err;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Confirm it\'s you', style: T.t2),
            const Gap(6),
            Text('${e.message} We sent a code to your number.', style: T.cap),
            if (sent['devCode'] != null) Text('Dev code: ${sent['devCode']}', style: T.cap.copyWith(color: C.waitInk)),
            const Gap(12),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              decoration: InputDecoration(labelText: '6-digit code', errorText: err),
            ),
            const Gap(12),
            Btn('Confirm', onPressed: () async {
              try {
                await api.post('/api/auth/reauth/verify', {'code': ctrl.text});
                if (c.mounted) Navigator.pop(c, true);
              } on ApiError catch (x) {
                if (c.mounted) toast(c, x.message);
              }
            }),
            const Gap(6),
            Text('We never ask for your bank password, PIN or banking OTP.', style: T.cap, textAlign: TextAlign.center),
          ]);
        }),
      ),
    );
    if (ok != true) return null;
    return action();
  }
}

/// R01 · How friends pay you. The default comes first, as friends see it; tap any other way to
/// open its QR, star it to make it the default.
class ReceivingListScreen extends StatefulWidget {
  const ReceivingListScreen({super.key});

  @override
  State<ReceivingListScreen> createState() => _ReceivingListScreenState();
}

class _ReceivingListScreenState extends State<ReceivingListScreen> {
  final key = GlobalKey<LoaderState<List>>();
  int? open;

  Future<void> _remove(Map p) async {
    final api = apiOf(context);
    final usage = await api.get('/api/me/receiving-profiles/${p['id']}/usage');
    if (!mounted) return;
    final ok = await confirmDialog(context,
        title: 'Remove ${p['providerLabel']}?',
        body: '${usage['message']} Friends who haven\'t paid yet will see your other details, or none.',
        confirm: 'Remove',
        destructive: true);
    if (!ok || !mounted) return;
    try {
      await withReauth(context, () => api.delete('/api/me/receiving-profiles/${p['id']}'));
      key.currentState?.reload(silent: true);
      if (mounted) sessionOf(context).refreshMe();
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _makeDefault(Map p) async {
    HapticFeedback.selectionClick();
    try {
      await withReauth(context, () => apiOf(context).post('/api/me/receiving-profiles/${p['id']}/default'));
      if (!mounted) return;
      toast(context, '${p['providerLabel']} is now shown first');
      key.currentState?.reload(silent: true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _add() async {
    await context.push('/profile/receiving/new');
    key.currentState?.reload(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('How friends pay you')),
      body: Loader<List>(
        key: key,
        load: () async => await apiOf(context).get('/api/me/receiving-profiles') as List,
        builder: (context, list, reload) {
          final def = list.cast<Map>().where((p) => p['isDefault'] == true).firstOrNull ?? (list.isEmpty ? null : list.first as Map);
          final rest = list.cast<Map>().where((p) => !identical(p, def)).toList();
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: staggered([
              if (def == null) _empty() else ...[
                Text('Friends who owe you see this first and pay in their own bank app.', style: T.cap),
                const Gap(10),
                _DefaultCard(p: def, onEdit: () => context.push('/profile/receiving/${def['id']}/edit').then((_) => reload()), onRemove: () => _remove(def)),
                const Gap(20),
                SectionLabel('Other ways to pay you', color: C.profile, trailing: rest.isEmpty ? null : Text('${rest.length}', style: T.cap.copyWith(fontWeight: FontWeight.w800))),
                const Gap(6),
                if (rest.isEmpty)
                  Text('Add another wallet or bank so friends can choose what suits them.', style: T.cap)
                else
                  for (final p in rest)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _OtherTile(
                        p: p,
                        open: open == p['id'],
                        onTap: () => setState(() => open = open == p['id'] ? null : p['id'] as int),
                        onDefault: () => _makeDefault(p),
                        onEdit: () => context.push('/profile/receiving/${p['id']}/edit').then((_) => reload()),
                        onRemove: () => _remove(p),
                      ),
                    ),
              ],
              const Gap(12),
              const Note(text: 'We never ask for your bank password, PIN or banking OTP. Changes ask for a code, and payments already reported keep the old details.'),
            ]),
          ));
        },
      ),
      bottomNavigationBar: Footer(children: [Btn('Add a way to get paid', icon: Icons.add_rounded, onPressed: _add)]),
    );
  }

  Widget _empty() => AppCard(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final p in PayProvider.choices)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ProviderLogo(p.label, size: 44)),
        ]),
        Text('No payment details yet', style: T.t2, textAlign: TextAlign.center),
        Text('Add your eSewa, Khalti, IME Pay, Fonepay or bank QR so friends know where to send money. Without it, they can still pay you in cash.',
            style: T.cap, textAlign: TextAlign.center),
      ]);
}

/// The default destination, drawn the way a friend sees it on the pay screen.
class _DefaultCard extends StatelessWidget {
  const _DefaultCard({required this.p, required this.onEdit, required this.onRemove});
  final Map p;
  final VoidCallback onEdit, onRemove;

  @override
  Widget build(BuildContext context) {
    final brand = PayProvider.of(p['providerLabel']).color;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [brand, Color.lerp(brand, Colors.black, 0.25)!]),
        borderRadius: BorderRadius.circular(26),
        boxShadow: S.glow(brand),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        Row(children: [
          ProviderLogo(p['providerLabel'], size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p['providerLabel'], style: T.t2.copyWith(color: Colors.white)),
              Text(p['recipientName'], style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.85))),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.star_rounded, size: 14, color: brand),
              const SizedBox(width: 3),
              Text('Default', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: brand, fontSize: 12)),
            ]),
          ),
        ]),
        const Gap(14),
        _ProfileQr(p: p, size: 190),
        if (p['accountIdentifier'] != null) ...[
          const Gap(10),
          _CopyChip(text: p['accountIdentifier'], onDark: true),
        ],
        const Gap(12),
        Row(children: [
          Expanded(child: _ghost(Icons.edit_rounded, 'Edit', onEdit)),
          const SizedBox(width: 8),
          Expanded(child: _ghost(Icons.delete_outline_rounded, 'Remove', onRemove)),
        ]),
      ]),
    );
  }

  Widget _ghost(IconData icon, String label, VoidCallback onTap) => Pressable(
        child: Material(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 6),
                Text(label, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      );
}

class _OtherTile extends StatelessWidget {
  const _OtherTile({required this.p, required this.open, required this.onTap, required this.onDefault, required this.onEdit, required this.onRemove});
  final Map p;
  final bool open;
  final VoidCallback onTap, onDefault, onEdit, onRemove;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        gap: 0,
        accent: PayProvider.of(p['providerLabel']).color,
        onTap: onTap,
        children: [
          Row(children: [
            ProviderLogo(p['providerLabel'], size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p['providerLabel'], style: T.body.copyWith(fontWeight: FontWeight.w700)),
                Text(p['accountIdentifier'] ?? p['recipientName'], style: T.cap, overflow: TextOverflow.ellipsis),
              ]),
            ),
            IconButton(tooltip: 'Make default', icon: const Icon(Icons.star_outline_rounded, color: C.wait), onPressed: onDefault),
            AnimatedRotation(turns: open ? 0.5 : 0, duration: const Duration(milliseconds: 250), child: const Icon(Icons.expand_more_rounded, color: C.text2)),
            const SizedBox(width: 6),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(right: 8, top: 4),
                    child: Column(children: [
                      _ProfileQr(p: p, size: 160),
                      const Gap(8),
                      AmountRow('Account holder', 0, trailingText: p['recipientName']),
                      Row(children: [Expanded(child: Text('Source', style: T.cap)), Tag(p['sourceLabel'])]),
                      const Gap(8),
                      Row(children: [
                        Expanded(child: Btn('Make default', kind: BtnKind.secondary, icon: Icons.star_rounded, onPressed: onDefault)),
                        IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: onEdit),
                        IconButton(tooltip: 'Remove', icon: const Icon(Icons.delete_outline, color: C.errInk), onPressed: onRemove),
                      ]),
                    ]),
                  ),
          ),
        ],
      );
}

/// A destination's QR on a white quiet zone, or a hint when there's only an account number.
class _ProfileQr extends StatelessWidget {
  const _ProfileQr({required this.p, required this.size});
  final Map p;
  final double size;

  @override
  Widget build(BuildContext context) {
    final payload = p['qrPayload'] as String?;
    final Widget? qr = payload != null && p['decodeStatus'] == 'DECODED'
        ? QrImageView(data: payload, size: size, padding: EdgeInsets.zero)
        : p['qrFileId'] != null
            ? Image.network(apiOf(context).fileUrl(p['qrFileId']), headers: apiOf(context).authHeaders, width: size, height: size, fit: BoxFit.contain)
            : null;
    if (qr == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          const Icon(Icons.qr_code_2_rounded, color: C.text2),
          const SizedBox(width: 10),
          Expanded(child: Text('No QR. Friends copy your account or wallet ID instead.', style: T.cap)),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        qr,
        if ((payload ?? '').startsWith('SAMPLE')) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Sample QR · not payable', style: T.cap)),
      ]),
    );
  }
}

class _CopyChip extends StatelessWidget {
  const _CopyChip({required this.text, this.onDark = false});
  final String text;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Material(
        color: onDark ? Colors.white.withValues(alpha: 0.16) : C.neutralBg,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Clipboard.setData(ClipboardData(text: text));
            HapticFeedback.lightImpact();
            toast(context, 'Account ID copied');
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(text, style: T.amt.copyWith(color: onDark ? Colors.white : C.text)),
              const SizedBox(width: 8),
              Icon(Icons.copy_rounded, size: 16, color: onDark ? Colors.white : C.text2),
            ]),
          ),
        ),
      );
}

/// R02 add/crop QR · R03 review decoded details · R05 change warning.
class ReceivingFormScreen extends StatefulWidget {
  const ReceivingFormScreen({super.key, this.replaceId});
  final int? replaceId;

  @override
  State<ReceivingFormScreen> createState() => _ReceivingFormScreenState();
}

class _ReceivingFormScreenState extends State<ReceivingFormScreen> {
  final provider = TextEditingController();
  final name = TextEditingController();
  final account = TextEditingController();
  Map? decoded;
  bool decoding = false;
  bool makeDefault = true;
  bool verified = false;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    name.text = sessionOf(context).me?['displayName'] ?? '';
    if (widget.replaceId != null) _loadExisting();
  }

  Future<void> _loadExisting() async {
    final list = await apiOf(context).get('/api/me/receiving-profiles') as List;
    final p = list.firstWhere((x) => x['id'] == widget.replaceId, orElse: () => null);
    if (p == null) return;
    setState(() {
      provider.text = p['providerLabel'];
      name.text = p['recipientName'];
      account.text = p['accountIdentifier'] ?? '';
      makeDefault = p['isDefault'] == true;
      if (p['qrFileId'] != null) decoded = {'fileId': p['qrFileId'], 'status': p['decodeStatus'], 'payload': p['qrPayload'], 'decodedName': p['decodedName'], 'message': 'Current QR'};
    });
  }

  Future<void> _pickQr() async {
    final path = await pickAndCropImage(context, camera: false, title: 'Crop to the QR');
    if (path == null) return;
    setState(() {
      decoding = true;
      error = null;
      verified = false;
    });
    try {
      final r = await apiOf(context).upload('/api/me/receiving-profiles/decode', path, {}, contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg');
      setState(() => decoded = r);
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => decoding = false);
    }
  }

  Future<void> _save({bool confirmMismatch = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    final api = apiOf(context);
    final body = {
      'providerLabel': provider.text,
      'recipientName': name.text,
      'accountIdentifier': account.text,
      'qrFileId': decoded?['fileId'],
      'makeDefault': makeDefault,
      'confirmNameMismatch': confirmMismatch,
    };
    try {
      await withReauth(context, () => widget.replaceId == null ? api.post('/api/me/receiving-profiles', body) : api.put('/api/me/receiving-profiles/${widget.replaceId}', body));
      if (!mounted) return;
      sessionOf(context).refreshMe();
      toast(context, widget.replaceId == null ? 'Payment details saved.' : 'Payment details changed. Payments already reported keep the old details.');
      context.pop(true);
    } on ApiError catch (e) {
      if (e.code == 'NAME_MISMATCH' && mounted) {
        final ok = await confirmDialog(context, title: 'Name doesn\'t match', body: e.message, confirm: 'It\'s my account, continue', cancel: 'Fix it');
        if (ok) {
          await _save(confirmMismatch: true);
          return;
        }
      }
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = decoded;
    final needsVerify = d != null && d['status'] == 'DECODED' && d['message'] != 'Current QR';
    final ok = provider.text.trim().isNotEmpty && name.text.trim().isNotEmpty && (d != null || account.text.trim().isNotEmpty) && (!needsVerify || verified) && !decoding;
    return Scaffold(
      appBar: AppBar(title: Text(widget.replaceId == null ? 'Add payment details' : 'Edit payment details')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.replaceId != null)
          const Note(
            tone: Tone.wait,
            icon: Icons.swap_horiz,
            text: 'Payments already reported keep the details the sender saw. Friends who pay from now on see the new ones, and you\'ll get an alert about the change.',
          ),
        const Gap(12),
        Text('WALLET OR BANK', style: T.lab),
        const Gap(8),
        Row(children: [
          for (final p in PayProvider.choices)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: _ProviderChoice(p: p, selected: provider.text == p.label, onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => provider.text = p.label);
                }),
              ),
            ),
        ]),
        const Gap(10),
        TextField(controller: provider, decoration: const InputDecoration(labelText: 'Name of wallet or bank'), onChanged: (_) => setState(() {})),
        const Gap(12),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Account holder name', helperText: 'As your bank or wallet shows it'), onChanged: (_) => setState(() {})),
        const Gap(12),
        TextField(controller: account, decoration: const InputDecoration(labelText: 'Wallet ID or account number (optional)', helperText: 'Only share what you\'re happy for group members to see'), onChanged: (_) => setState(() {})),
        const Gap(16),
        AppCard(children: [
          Text('Payment QR (optional)', style: T.t2),
          Text('Take a screenshot of the "receive money" QR in your banking app, then upload it here. It\'s different from a group invite QR.', style: T.cap),
          if (decoding) const LinearProgressIndicator(),
          if (d != null) ...[
            if (d['status'] == 'DECODED' && d['payload'] != null)
              Center(child: Container(color: Colors.white, padding: const EdgeInsets.all(12), child: QrImageView(data: d['payload'], size: 160)))
            else if (d['fileId'] != null)
              Center(child: Image.network(apiOf(context).fileUrl(d['fileId']), headers: apiOf(context).authHeaders, height: 160)),
            Note(
              tone: d['status'] == 'DECODED' ? Tone.neutral : Tone.wait,
              text: d['message'],
            ),
            if (d['decodedName'] != null) AmountRow('Name in the QR', 0, trailingText: d['decodedName']),
            if (needsVerify)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: verified,
                onChanged: (v) => setState(() => verified = v ?? false),
                title: Text('These details are mine and correct', style: T.body),
                subtitle: Text('We can read the QR but can\'t verify the account. Friends see it labelled "not verified".', style: T.cap),
              ),
          ],
          Btn(d == null ? 'Upload QR screenshot' : 'Replace QR', kind: BtnKind.secondary, icon: Icons.upload, onPressed: decoding ? null : _pickQr),
          if (d != null) Btn('Remove QR', kind: BtnKind.text, onPressed: () => setState(() => decoded = null)),
        ]),
        const Gap(8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Use as default', style: T.body),
          subtitle: Text('Friends see this first', style: T.cap),
          value: makeDefault,
          onChanged: (v) => setState(() => makeDefault = v),
        ),
        if (error != null) Note(tone: Tone.err, text: error),
        const Gap(8),
        const Note(text: 'We never ask for your bank password, PIN or banking OTP.'),
      ]),
      bottomNavigationBar: Footer(children: [Btn('Save', busy: busy, onPressed: ok ? _save : null)]),
    );
  }
}

/// One wallet or bank to pick, with its logo; the chosen one lifts and gets a brand-coloured ring.
class _ProviderChoice extends StatelessWidget {
  const _ProviderChoice({required this.p, required this.selected, required this.onTap});
  final PayProvider p;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        label: p.label,
        excludeSemantics: true,
        child: Pressable(
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: selected ? C.tint(p.color, 0.12) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: selected ? p.color : C.border, width: selected ? 2 : 1.5),
                boxShadow: selected ? S.glow(p.color) : null,
              ),
              child: Column(children: [
                AnimatedScale(scale: selected ? 1.08 : 1, duration: const Duration(milliseconds: 220), child: ProviderLogo(p.label, size: 36)),
                const SizedBox(height: 6),
                Text(p.label.replaceAll(' (bank)', '').replaceAll(' account', ''), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: T.cap.copyWith(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? C.text : C.text2)),
              ]),
            ),
          ),
        ),
      );
}

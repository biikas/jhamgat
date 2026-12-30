import 'dart:ui' as ui;

import 'package:dio/dio.dart' show Options, ResponseType;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/money.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// P01 · Pay your share using your own banking app. This app never moves money.
/// P02 · How to pay on this phone (sheet). P03 · Neutral "did you send it?" on return.
class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.expenseId});
  final int expenseId;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> with WidgetsBindingObserver {
  Map? ctx;
  Object? error;
  final amount = TextEditingController();
  Map? destination;
  bool leftApp = false;
  bool returnShown = false;
  bool requested = false;

  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  DateTime? _awaySince;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _awaySince ??= DateTime.now();
      return;
    }
    final away = _awaySince == null ? Duration.zero : DateTime.now().difference(_awaySince!);
    _awaySince = null;
    // Only when this screen is the one on top. The "I've paid" screen above it opens the gallery and the
    // cropper for proof; asking again from underneath it stacked a new "I've paid" screen each time (the loop).
    final onTop = mounted && (ModalRoute.of(context)?.isCurrent ?? false);
    if (!onTop) {
      leftApp = false;
      return;
    }
    // Back from (probably) the banking app: ask neutrally. Opening another app is never proof of payment.
    // A short blip (notification shade, permission dialog) doesn't count.
    if ((leftApp || away > const Duration(seconds: 3)) && !returnShown && ctx != null && available > 0) {
      leftApp = false;
      _returnSheet();
    }
  }

  Future<void> _load() async {
    try {
      final c = await api.get('/api/expenses/${widget.expenseId}/pay-context') as Map;
      setState(() {
        ctx = c;
        destination = c['destination'];
        error = null;
        final available = (c['position']['available'] as num).toInt();
        if (amount.text.isEmpty || (parsePaisa(amount.text) ?? 0) > available) amount.text = rupeesInput(available);
      });
    } catch (e) {
      setState(() => error = e);
    }
  }

  int get available => (ctx!['position']['available'] as num).toInt();
  int? get amountPaisa => parsePaisa(amount.text);
  String get recipient => ctx!['recipientFirstName'];

  String? get amountError {
    final a = amountPaisa;
    if (amount.text.isEmpty) return null;
    if (a == null || a <= 0) return 'Enter an amount';
    if (a > available) return 'You only have ${npr(available)} left to pay';
    return null;
  }

  /// The payee's QR as an image file: a fresh, crisp render when we could read it, else their uploaded picture.
  Future<(Uint8List, String)> _qrImage() async {
    final d = destination!;
    final payload = d['qrPayload'] as String?;
    final safe = recipient.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    if (payload != null && d['decodeStatus'] == 'DECODED') {
      final painter = QrPainter(data: payload, version: QrVersions.auto, gapless: true, eyeStyle: const QrEyeStyle(color: Colors.black), dataModuleStyle: const QrDataModuleStyle(color: Colors.black));
      final img = await painter.toImage(900);
      // Add a white quiet zone so banking apps can scan it from the gallery.
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.drawRect(const Rect.fromLTWH(0, 0, 1100, 1100), Paint()..color = Colors.white);
      canvas.drawImage(img, const Offset(100, 100), Paint());
      final out = await rec.endRecording().toImage(1100, 1100);
      final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
      return (bytes!.buffer.asUint8List(), 'Jhamgat_pay_${safe}_${d['providerLabel']}.png'.replaceAll(' ', '_'));
    }
    final r = await api.dio.get<List<int>>('/api/files/${d['qrFileId']}', options: Options(responseType: ResponseType.bytes));
    return (Uint8List.fromList(r.data!), 'Jhamgat_pay_${safe}_${d['providerLabel']}.jpg'.replaceAll(' ', '_'));
  }

  bool savingQr = false;

  /// QR images already saved from this screen, so a second tap doesn't fill the gallery with copies.
  final _savedQrs = <String>{};

  Future<void> _saveQr() async {
    if (savingQr) return;
    setState(() => savingQr = true);
    try {
      final (data, name) = await _qrImage();
      if (_savedQrs.contains(name)) {
        if (mounted) toast(context, 'Already in your gallery · open your bank app and scan it from photos');
        return;
      }
      final ok = await platform.saveImageToGallery(data, name);
      if (ok) _savedQrs.add(name);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      toast(context, ok ? (platform.isWeb ? 'QR downloaded' : 'Saved to your gallery · open your bank app and scan it from photos') : 'Allow access to Photos to save the QR');
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => savingQr = false);
    }
  }

  Future<void> _shareQr() async {
    try {
      final (data, name) = await _qrImage();
      final d = destination!;
      leftApp = true;
      await platform.shareBytes(data, name, mime: name.endsWith('.png') ? 'image/png' : 'image/jpeg', text: '${d['providerLabel']} · ${d['recipientName']}');
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    toast(context, '$what copied');
  }

  void _howTo() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (c) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            Text('How to pay on this phone', style: T.t2),
            const Gap(12),
            _how('1', 'Save or share the QR', 'Tap "Save to gallery". Many banking and wallet apps can scan a QR from your gallery: look for a gallery or image icon on their scan screen.'),
            _how('2', 'Or copy the account details', 'If ${ctx!['recipientFirstName']} added an account or wallet ID, copy it and paste it into a transfer in your banking app.'),
            _how('3', 'Or use another screen', 'Open this page on a friend\'s phone or a computer and scan it with your phone.'),
            _how('4', 'Come back and tap "I\'ve paid"', '${ctx!['recipientFirstName']} checks and confirms once the money arrives.'),
            const Gap(8),
            const Note(
              text: 'Opening a specific banking app directly depends on each provider and isn\'t available yet. We never ask for your bank password, PIN or banking OTP.',
            ),
          ]),
        ),
      );

  Widget _how(String n, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 13, backgroundColor: C.accentSoft, child: Text(n, style: T.cap.copyWith(color: C.accentInk, fontWeight: FontWeight.w700))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: T.body.copyWith(fontWeight: FontWeight.w600)), Text(body, style: T.cap)])),
        ]),
      );

  Future<void> _returnSheet() async {
    returnShown = true;
    final choice = await showModalBottomSheet<String>(
      context: context,
      isDismissible: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Did you pay $recipient?', style: T.t1.copyWith(fontSize: 22)),
            const Gap(6),
            Text('We can\'t see your bank app, so tell us.', style: T.cap),
            const Gap(16),
            Btn('Yes, I paid', onPressed: () => Navigator.pop(c, 'sent')),
            const Gap(8),
            Btn('Not yet', kind: BtnKind.secondary, onPressed: () => Navigator.pop(c, 'notyet')),
            const Gap(8),
            Btn('Not sure', kind: BtnKind.text, onPressed: () => Navigator.pop(c, 'unsure')),
          ]),
        ),
      ),
    );
    returnShown = false;
    if (!mounted) return;
    if (choice == 'sent') {
      // They left with the QR on screen (shared it or opened their bank app), so they most likely scanned it.
      _paid(method: destination?['qrFileId'] != null ? 'QR' : null);
    } else if (choice == 'unsure') {
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Check before paying again'),
          content: const Text(
              'Look at the recent transactions in your bank or wallet app. If the money left your account, come back and tap "I\'ve paid". '
              'Don\'t send it twice. If a transfer is stuck or went to the wrong person, contact your bank or wallet.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
    }
  }

  Future<void> _paid({String? method}) async {
    final claimId = await context.push<int>(
        '/expenses/${widget.expenseId}/report?amount=${amountPaisa ?? available}${method != null ? '&method=$method' : ''}',
        extra: destination);
    if (!mounted) return;
    if (claimId != null) {
      context.pushReplacement('/claims/$claimId?reported=1');
    } else {
      _load();
    }
  }

  Future<void> _requestDetails() async {
    try {
      await api.post('/api/expenses/${widget.expenseId}/request-payment-details');
      setState(() => requested = true);
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ctx;
    if (c == null) {
      return Scaffold(appBar: AppBar(), body: error != null ? ErrorPanel(error: error!, onRetry: _load) : const Center(child: CircularProgressIndicator()));
    }
    final pos = c['position'] as Map;
    final pendingClaims = c['pendingClaims'] as List;
    if (available == 0) {
      return Scaffold(
        appBar: AppBar(leading: const CloseButton(), title: Text('Pay $recipient')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if ((pos['pending'] as num) > 0)
            Note(
              tone: Tone.wait,
              icon: Icons.schedule,
              title: 'Nothing more to pay right now.',
              text: 'You told $recipient you paid ${npr(pos['pending'])}. It\'s waiting for them to confirm. Don\'t send it again.',
            )
          else
            const Note(tone: Tone.ok, icon: Icons.check_circle_outline, text: 'You\'ve paid your share.'),
          const Gap(12),
          for (final p in pendingClaims) Btn('See your payment', kind: BtnKind.secondary, onPressed: () => context.push('/claims/${p['id']}')),
        ]),
      );
    }
    final d = destination;
    final others = (c['otherDestinations'] as List);
    return Scaffold(
      appBar: AppBar(leading: const CloseButton(), title: Text('Pay $recipient')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          Row(children: [
            Avatar.of(c['recipient']),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c['recipient']['name'], style: T.body.copyWith(fontWeight: FontWeight.w600)),
                Text(d == null ? 'No payment details yet' : others.isEmpty ? d['providerLabel'] : '${others.length + 1} ways to pay', style: T.cap),
              ]),
            ),
            if (d != null) ProviderLogo(d['providerLabel'], size: 36),
          ]),
          const Gap(12),
          if (d == null) ..._noDestination(c) else ..._destination(d, others),
          const Gap(16),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: T.amt.copyWith(fontSize: 20),
            decoration: InputDecoration(labelText: 'Amount to pay', prefixText: 'NPR ', errorText: amountError),
            onChanged: (_) => setState(() {}),
          ),
          const Gap(6),
          Text(
            (pos['pending'] as num) > 0
                ? '${npr(pos['pending'])} is waiting for $recipient to confirm. ${npr(available)} left to pay.'
                : 'For ${c['title']}. You can pay part now and the rest later.',
            style: T.cap,
          ),
          const Gap(12),
          AppCard(gap: 4, children: [
            Text('REMARKS FOR YOUR BANK APP (OPTIONAL)', style: T.lab),
            Row(children: [
              Expanded(child: Text(c['reference'], style: T.amt)),
              TextButton(onPressed: () => _copy(c['reference'], 'Reference'), child: const Text('Copy')),
            ]),
            Text('Helps $recipient spot your payment.', style: T.cap),
          ]),
          const Gap(12),
          Note(
            child: Text.rich(TextSpan(style: T.base.copyWith(fontSize: 13.5, color: C.text3, height: 1.4), children: [
              const TextSpan(text: 'Pay in your bank or wallet app, then come back and tap "I\'ve paid". '),
              WidgetSpan(child: GestureDetector(onTap: _howTo, child: Text('How?', style: T.cap.copyWith(color: C.accent, fontWeight: FontWeight.w700, decoration: TextDecoration.underline)))),
            ])),
          ),
        ]),
      ),
      bottomNavigationBar: Footer(children: [
        Btn("I've paid", onPressed: amountError == null && (amountPaisa ?? 0) > 0 ? () => _paid() : null),
        Btn('Paid in cash', kind: BtnKind.text, onPressed: amountError == null && (amountPaisa ?? 0) > 0 ? () => _paid(method: 'CASH') : null),
      ]),
    );
  }

  List<Widget> _destination(Map d, List others) {
    final payload = d['qrPayload'] as String?;
    final decoded = payload != null && d['decodeStatus'] == 'DECODED';
    final sample = payload?.startsWith('SAMPLE-NOT-PAYABLE') == true;
    final all = [ctx!['destination'] as Map, ...others.cast<Map>()];
    final brand = PayProvider.of(d['providerLabel']).color;
    return [
      if (others.isNotEmpty) ...[_picker(all), const Gap(12)],
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: child),
        ),
        child: Column(key: ValueKey(d['id']), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (decoded || d['qrFileId'] != null)
            Center(
              child: Semantics(
                label: 'Payment QR for ${d['recipientName']}, ${d['providerLabel']}, provided by them',
                // Colourful frame around a plain white quiet zone, so scanners still read it.
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [brand, Color.lerp(brand, C.profile, 0.5)!]),
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: S.glow(brand),
                  ),
                  child: Container(
                  padding: const EdgeInsets.all(16), // quiet zone
                  decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(20)),
                  child: decoded
                      ? QrImageView(data: payload, size: 210, backgroundColor: Colors.white, padding: EdgeInsets.zero)
                      : Image.network(api.fileUrl(d['qrFileId']), headers: api.authHeaders, width: 210, height: 210, fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          const Gap(6),
          Center(
            child: Text(sample ? 'Sample QR for this demo · not payable' : '${d['sourceLabel']}. Check the name in your banking app before sending.',
                style: T.cap, textAlign: TextAlign.center),
          ),
          const Gap(8),
          AppCard(gap: 2, children: [
            AmountRow('Account holder', 0, trailingText: d['recipientName']),
            if (d['accountIdentifier'] != null)
              Row(children: [
                Expanded(child: Text('Account / wallet ID', style: T.body)),
                Text(d['accountIdentifier'], style: T.amt),
                IconButton(tooltip: 'Copy account ID', icon: const Icon(Icons.copy, size: 18), onPressed: () => _copy(d['accountIdentifier'], 'Account ID')),
              ]),
            if (d['decodedName'] != null && d['decodedName'] != d['recipientName'])
              Note(tone: Tone.wait, text: 'The QR shows the name "${d['decodedName']}".'),
          ]),
          const Gap(8),
          if (decoded || d['qrFileId'] != null)
            Row(children: [
              Expanded(child: Btn(savingQr ? 'Saving…' : 'Save to gallery', kind: BtnKind.secondary, icon: Icons.download_rounded, onPressed: savingQr ? null : _saveQr)),
              const SizedBox(width: 8),
              Expanded(child: Btn('Share', kind: BtnKind.secondary, icon: Icons.ios_share_rounded, onPressed: _shareQr)),
            ]),
        ]),
      ),
    ];
  }

  /// The payee's ways to be paid, default first. Picking one swaps the QR and details above.
  Widget _picker(List<Map> all) => SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: all.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final o = all[i];
            final on = o['id'] == destination?['id'];
            final brand = PayProvider.of(o['providerLabel']).color;
            return Pressable(
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => destination = o);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
                  decoration: BoxDecoration(
                    color: on ? C.tint(brand, 0.12) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: on ? brand : C.border, width: on ? 2 : 1.5),
                  ),
                  child: Row(children: [
                    ProviderLogo(o['providerLabel'], size: 40),
                    const SizedBox(width: 10),
                    Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o['providerLabel'], style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 14)),
                      Text(i == 0 ? 'Default' : o['qrFileId'] != null || o['qrPayload'] != null ? 'QR' : 'Account', style: T.cap.copyWith(fontSize: 12, color: i == 0 ? brand : C.text2, fontWeight: i == 0 ? FontWeight.w800 : null)),
                    ]),
                  ]),
                ),
              ),
            );
          },
        ),
      );

  List<Widget> _noDestination(Map c) => [
        Note(
          tone: Tone.wait,
          icon: Icons.qr_code_2,
          title: '$recipient hasn\'t added payment details yet.',
          text: 'Ask them for their QR or account, or pay in cash, then tap "I\'ve paid".',
        ),
        const Gap(8),
        requested
            ? const Note(tone: Tone.ok, icon: Icons.check, text: 'Request sent. You\'ll see their details here once they add them.')
            : Btn('Request payment details', kind: BtnKind.secondary, onPressed: _requestDetails),
      ];
}

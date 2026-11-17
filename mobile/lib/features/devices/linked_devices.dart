import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

const webAddress = 'web.jhamgat.com';

/// Linked devices, like WhatsApp: browsers signed in to Jhamgat Web by scanning a QR code with this phone.
/// Each one logs out by itself 7 days after linking, or earlier from here or from the browser.
class LinkedDevicesScreen extends StatefulWidget {
  const LinkedDevicesScreen({super.key});

  @override
  State<LinkedDevicesScreen> createState() => _LinkedDevicesScreenState();
}

class _LinkedDevicesScreenState extends State<LinkedDevicesScreen> {
  final key = GlobalKey<LoaderState<List>>();

  Future<void> _link() async {
    final linked = await context.push<bool>('/linked-devices/scan');
    if (linked == true) key.currentState?.reload();
  }

  Future<void> _logOut(Map d, VoidCallback reload) async {
    final ok = await confirmDialog(context,
        title: 'Log out ${d['deviceName']}?', body: 'Jhamgat Web on that browser signs out straight away.', confirm: 'Log out', destructive: true);
    if (!ok || !mounted) return;
    try {
      await apiOf(context).delete('/api/auth/sessions/${d['id']}');
      reload();
      if (mounted) toast(context, 'Logged out.');
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  Future<void> _logOutAll(VoidCallback reload) async {
    final ok = await confirmDialog(context,
        title: 'Log out from all devices?', body: 'Every browser using Jhamgat Web signs out. This phone stays signed in.', confirm: 'Log out all', destructive: true);
    if (!ok || !mounted) return;
    try {
      final r = await apiOf(context).post('/api/auth/sessions/revoke-web');
      reload();
      if (mounted) toast(context, 'Logged out ${r['signedOut']} device(s).');
    } catch (e) {
      if (mounted) showErr(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = apiOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Linked devices')),
      body: Loader<List>(
        key: key,
        load: () async => ((await api.get('/api/auth/sessions')) as List).where((s) => s['kind'] == 'WEB').toList(),
        builder: (context, list, reload) => ListView(padding: const EdgeInsets.all(16), children: [
          AppCard(children: [
            Center(child: const IconBadge(Icons.laptop_chromebook_rounded, color: C.chat, filled: true, size: 64)),
            Text('Use Jhamgat on your computer', textAlign: TextAlign.center, style: T.t2),
            Text('Open $webAddress in a browser, then scan the QR code with this phone. Your chats stay in sync.',
                textAlign: TextAlign.center, style: T.cap),
            Btn('Link a device', icon: Icons.qr_code_scanner_rounded, color: C.chat, onPressed: _link),
          ]),
          const Gap(20),
          SectionLabel(list.isEmpty ? 'No linked devices' : 'Device status'),
          if (list.isEmpty)
            Text('Browsers you link show up here. Tap one to log it out.', style: T.cap)
          else
            AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
              for (var i = 0; i < list.length; i++) ...[
                if (i > 0) const Hr(),
                RowTile(
                  leading: const IconBadge(Icons.computer_rounded, color: C.chat, size: 40),
                  title: '${list[i]['deviceName']}',
                  subtitle: [
                    'Active ${fmtAgo(list[i]['lastSeenAt'])}',
                    if (list[i]['expiresAt'] != null) 'logs out ${_day(list[i]['expiresAt'])}',
                    if ((list[i]['ip'] ?? '').toString().isNotEmpty) 'IP ${list[i]['ip']}',
                  ].join(' · '),
                  onTap: () => _logOut(list[i] as Map, reload),
                  trailing: const Icon(Icons.logout_rounded, color: C.errInk, size: 20),
                  chevron: false,
                ),
              ],
            ]),
          if (list.isNotEmpty) ...[
            const Gap(10),
            Btn('Log out from all devices', kind: BtnKind.danger, onPressed: () => _logOutAll(reload)),
          ],
          const Gap(20),
          const Note(
            text: 'For your safety: linked browsers log out automatically after 7 days. They can\'t link other devices, '
                'change your phone number, delete your account or open My Money. Only scan codes you opened yourself on $webAddress. '
                'Jhamgat will never ask you to scan a code for anyone else.',
          ),
        ]),
      ),
    );
  }

  static String _day(dynamic iso) {
    final t = DateTime.tryParse('$iso')?.toLocal();
    return t == null ? '' : 'on ${DateFormat('d MMM, h:mm a').format(t)}';
  }
}

/// Camera view that reads the Jhamgat Web QR code, shows which browser is asking, and links it only after the
/// person confirms. Anything that isn't a Jhamgat Web code is ignored.
class LinkScanScreen extends StatefulWidget {
  const LinkScanScreen({super.key});

  @override
  State<LinkScanScreen> createState() => _LinkScanScreenState();
}

class _LinkScanScreenState extends State<LinkScanScreen> {
  final scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool busy = false;
  String? lastBad;

  @override
  void dispose() {
    scanner.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (busy) return;
    final raw = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstWhere((v) => v.isNotEmpty, orElse: () => '');
    if (raw.isEmpty) return;
    if (!raw.startsWith('jhamgat-link:')) {
      if (raw != lastBad) {
        lastBad = raw;
        toast(context, 'That isn\'t a Jhamgat Web code. Open $webAddress on your computer.');
      }
      return;
    }
    final api = apiOf(context);
    setState(() => busy = true);
    await scanner.stop();
    HapticFeedback.mediumImpact();
    try {
      final info = await api.post('/api/link/inspect', {'qr': raw});
      if (!mounted) return;
      final ok = await confirmDialog(context,
          title: 'Link ${info['browser']}?',
          body: 'This browser will see your chats and groups for up to 7 days.'
              '${(info['ip'] ?? '').toString().isNotEmpty ? '\n\nIP address: ${info['ip']}' : ''}'
              '\n\nOnly continue if you opened $webAddress yourself, on a computer you trust.',
          confirm: 'Link device');
      if (!mounted) return;
      if (!ok) {
        context.pop(false);
        return;
      }
      await api.post('/api/link/approve', {'qr': raw});
      if (!mounted) return;
      toast(context, 'Linked. Jhamgat is opening on your computer.');
      context.pop(true);
    } catch (e) {
      if (!mounted) return;
      showErr(context, e);
      setState(() => busy = false);
      lastBad = null;
      await scanner.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scan QR code'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        titleTextStyle: T.t2.copyWith(color: Colors.white, fontSize: 19),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(tooltip: 'Torch', icon: const Icon(Icons.flash_on_rounded), onPressed: () => scanner.toggleTorch()),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: scanner,
          onDetect: _onDetect,
          errorBuilder: (c, e) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                e.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Jhamgat needs the camera to scan the code. Allow camera access in Settings → Apps → Jhamgat.'
                    : 'The camera couldn\'t start. Close other camera apps and try again.',
                textAlign: TextAlign.center,
                style: T.body.copyWith(color: Colors.white),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(24)),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 48,
          child: Text(
            busy ? 'Checking…' : 'Point your phone at the QR code on $webAddress',
            textAlign: TextAlign.center,
            style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/device.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Settings → Phone permissions: what Jhamgat may use on this phone, each with one button to switch it on.
/// Turning something off is done in the phone's Settings (Android doesn't let apps revoke their own permission).
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> with WidgetsBindingObserver {
  bool? locationService;
  LocationPermission? location;
  PermissionStatus? notifications, camera, contacts, microphone;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Coming back from the phone's Settings: show the new state.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final svc = await Geolocator.isLocationServiceEnabled();
    final loc = await Geolocator.checkPermission();
    final n = await Permission.notification.status;
    final c = await Permission.camera.status;
    final k = await Permission.contacts.status;
    final m = await Permission.microphone.status;
    if (mounted) {
      setState(() {
        locationService = svc;
        location = loc;
        notifications = n;
        camera = c;
        contacts = k;
        microphone = m;
      });
    }
  }

  bool get _locationOn => locationService == true && (location == LocationPermission.always || location == LocationPermission.whileInUse);

  Future<void> _turnOnLocation() async {
    if (locationService != true) {
      final on = await Device.enableLocation();
      if (!on) {
        await Geolocator.openLocationSettings();
        return;
      }
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.deniedForever) await Geolocator.openAppSettings();
    _check();
  }

  Future<void> _ask(Permission p) async {
    final s = await p.request();
    if (s.isPermanentlyDenied || s.isRestricted) await openAppSettings();
    _check();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Phone permissions')),
      body: locationService == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              Text('Switch on what you want Jhamgat to use. Nothing is used in the background without a reason you can see.',
                  style: T.cap.copyWith(fontSize: 13.5, height: 1.4)),
              const Gap(16),
              AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4), children: [
                _row(
                  Icons.near_me_rounded,
                  'Location',
                  _locationOn
                      ? 'On · places and weather near you'
                      : locationService != true
                          ? 'Off on this phone · Explore can\'t find places near you'
                          : 'Not allowed · Explore can\'t find places near you',
                  _locationOn,
                  _turnOnLocation,
                ),
                Divider(height: 1, indent: 60, color: C.border),
                _row(Icons.notifications_rounded, 'Notifications', notifications!.isGranted ? 'On · messages, bills and payments' : 'Off · you\'ll miss messages and payments',
                    notifications!.isGranted, () => _ask(Permission.notification)),
                Divider(height: 1, indent: 60, color: C.border),
                _row(Icons.photo_camera_rounded, 'Camera', camera!.isGranted ? 'On · photos, bills and QR codes' : 'Asked when you scan or take a photo',
                    camera!.isGranted, () => _ask(Permission.camera)),
                Divider(height: 1, indent: 60, color: C.border),
                _row(Icons.mic_rounded, 'Microphone', microphone!.isGranted ? 'On · voice messages and calls' : 'Asked when you record or call',
                    microphone!.isGranted, () => _ask(Permission.microphone)),
                Divider(height: 1, indent: 60, color: C.border),
                _row(Icons.contacts_rounded, 'Contacts', contacts!.isGranted ? 'On · see which friends are on Jhamgat' : 'Off · find friends by number instead',
                    contacts!.isGranted, () => _ask(Permission.contacts)),
              ]),
              const Gap(14),
              TextButton.icon(
                onPressed: openAppSettings,
                icon: const Icon(Icons.settings_outlined, size: 18),
                label: const Text('Open the phone\'s settings for Jhamgat'),
              ),
              Text('To switch something off, use the phone\'s settings.', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 12)),
            ]),
    );
  }

  Widget _row(IconData icon, String title, String sub, bool on, VoidCallback turnOn) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: on ? C.accentSoft : C.neutralBg, borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, size: 19, color: on ? C.accentInk : C.text2),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
            Text(sub, style: T.cap.copyWith(fontSize: 12.5, color: on ? C.text2 : C.text3)),
          ]),
        ),
        const SizedBox(width: 8),
        on
            ? const Icon(Icons.check_circle_rounded, color: C.accent)
            : FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14), backgroundColor: C.accent),
                onPressed: turnOn,
                child: const Text('Turn on'),
              ),
      ]),
    );
  }
}

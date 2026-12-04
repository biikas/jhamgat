import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/calls.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Full-screen voice call: the other person, the call's state and timer, and mute / speaker / hang up.
/// For an incoming call: Answer and Decline.
/// Showing Jhamgat above the lock screen is allowed only while a call screen is open (like the phone app);
/// the rest of the app always needs the phone unlocked.
class LockScreen {
  static const _window = MethodChannel('jhamgat/window');
  static Future<void> showCall(bool on) async {
    if (kIsWeb) return;
    try {
      await _window.invokeMethod('showOverLockScreen', on);
    } catch (_) {}
  }
}

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, this.groupId, this.callId, this.peer, this.answerNow = false});

  /// Start a call in this direct chat...
  final int? groupId;

  /// ...or show this incoming one.
  final int? callId;
  final Map? peer;
  final bool answerNow;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late final CallSession call;
  Timer? tick;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    final api = apiOf(context);
    final existing = CallSession.current;
    if (widget.callId != null) {
      call = CallSession.incoming(api, widget.callId!, peer: widget.peer);
      if (widget.answerNow) call.answer();
    } else if (existing != null && existing.phase != CallPhase.ended) {
      call = existing; // back to the call in progress
    } else {
      call = CallSession.call(api, widget.groupId!, widget.peer ?? {});
    }
    call.addListener(_changed);
    CallSession.screens.value++;
    LockScreen.showCall(true);
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (call.phase == CallPhase.connected && mounted) setState(() {});
    });
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (call.phase == CallPhase.ended && !_left) {
      _left = true;
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (!mounted) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(call.peer == null ? '/groups' : '/groups');
        }
      });
    }
  }

  @override
  void dispose() {
    LockScreen.showCall(false);
    CallSession.screens.value--;
    tick?.cancel();
    call.removeListener(_changed);
    super.dispose();
  }

  String _elapsed() {
    final at = call.connectedAt;
    if (at == null) return '';
    final s = DateTime.now().difference(at).inSeconds;
    final m = s ~/ 60;
    return s >= 3600 ? '${s ~/ 3600}:${(m % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}' : '$m:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final peer = call.peer ?? {};
    final name = '${peer['name'] ?? ''}';
    final phase = call.phase;
    final live = phase != CallPhase.ended;
    return PopScope(
      // Back leaves the call running (like WhatsApp); hang up with the red button.
      canPop: true,
      child: Scaffold(
        backgroundColor: const Color(0xFF06372F),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0A8F78), Color(0xFF06372F), Color(0xFF041F1B)]),
          ),
          child: SafeArea(
            child: Column(children: [
              const SizedBox(height: 12),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.lock_rounded, size: 14, color: Colors.white70),
                const SizedBox(width: 6),
                Text('Jhamgat voice call', style: T.cap.copyWith(color: Colors.white70)),
              ]),
              const Spacer(flex: 2),
              _Pulse(active: phase == CallPhase.ringing || phase == CallPhase.incoming || phase == CallPhase.starting,
                  child: Avatar.of(peer, size: 128)),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(name, textAlign: TextAlign.center, style: T.screen.copyWith(color: Colors.white, fontSize: 28)),
              ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  phase == CallPhase.connected ? _elapsed() : call.statusText,
                  key: ValueKey('${phase.name}${call.endReason}'),
                  textAlign: TextAlign.center,
                  style: T.body.copyWith(color: Colors.white.withValues(alpha: 0.85), fontSize: 17, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              const Spacer(flex: 3),
              if (phase == CallPhase.incoming)
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _RoundButton(icon: Icons.call_end_rounded, label: 'Decline', color: C.err, onTap: call.decline),
                  _RoundButton(icon: Icons.call_rounded, label: 'Answer', color: C.owed, onTap: call.answer),
                ])
              else if (live)
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _RoundButton(
                    icon: call.speaker ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                    label: 'Speaker',
                    color: call.speaker ? Colors.white : Colors.white24,
                    iconColor: call.speaker ? const Color(0xFF06372F) : Colors.white,
                    onTap: call.toggleSpeaker,
                  ),
                  _RoundButton(icon: Icons.call_end_rounded, label: 'End', color: C.err, onTap: () => call.hangUp()),
                  _RoundButton(
                    icon: call.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    label: call.muted ? 'Unmute' : 'Mute',
                    color: call.muted ? Colors.white : Colors.white24,
                    iconColor: call.muted ? const Color(0xFF06372F) : Colors.white,
                    onTap: call.toggleMute,
                  ),
                ])
              else
                const SizedBox(height: 96),
              const SizedBox(height: 48),
            ]),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.label, required this.color, required this.onTap, this.iconColor = Colors.white});
  final IconData icon;
  final String label;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Material(
            color: color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 72, height: 72, child: Icon(icon, color: iconColor, size: 32)),
            ),
          ),
          const SizedBox(height: 8),
          Text(label, style: T.cap.copyWith(color: Colors.white)),
        ]),
      );
}

/// Soft rings around the avatar while the call is ringing.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        height: 220,
        child: Stack(alignment: Alignment.center, children: [
          if (widget.active)
            for (final delay in const [0.0, 0.5])
              AnimatedBuilder(
                animation: c,
                builder: (context, _) {
                  final t = (c.value + delay) % 1;
                  return Container(
                    width: 128 + 92 * t,
                    height: 128 + 92 * t,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.18 * (1 - t))),
                  );
                },
              ),
          widget.child,
        ]),
      );
}

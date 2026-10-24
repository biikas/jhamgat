import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';

import '../../core/calls.dart';
import '../../core/theme.dart';

/// Like WhatsApp: while a call is going on and you're looking at something else (a chat, the feed), a green bar
/// across the top says "Tap to return to call" with the timer. Hidden on the call screen itself.
class CallBar extends StatefulWidget {
  const CallBar({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  State<CallBar> createState() => _CallBarState();
}

class _CallBarState extends State<CallBar> {
  Timer? tick;
  CallSession? _watching;

  @override
  void initState() {
    super.initState();
    CallSession.live.addListener(_sessionChanged);
    CallSession.screens.addListener(_refresh);
    _sessionChanged();
  }

  @override
  void dispose() {
    CallSession.live.removeListener(_sessionChanged);
    CallSession.screens.removeListener(_refresh);
    _watching?.removeListener(_refresh);
    tick?.cancel();
    super.dispose();
  }

  void _sessionChanged() {
    _watching?.removeListener(_refresh);
    _watching = CallSession.live.value?..addListener(_refresh);
    tick?.cancel();
    if (_watching != null) tick = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
    _refresh();
  }

  /// Router and call changes can arrive in the middle of a frame: rebuild after it.
  void _refresh() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle || SchedulerBinding.instance.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      setState(() {});
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  bool get _onCallScreen => CallSession.screens.value > 0;

  String _elapsed(CallSession c) {
    final at = c.connectedAt;
    if (at == null) return '';
    final s = DateTime.now().difference(at).inSeconds;
    final m = s ~/ 60;
    return s >= 3600 ? '${s ~/ 3600}:${(m % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}' : '$m:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = CallSession.live.value;
    final show = c != null && c.phase != CallPhase.ended && c.phase != CallPhase.incoming && !_onCallScreen;
    final top = MediaQuery.paddingOf(context).top;
    // The same widget tree either way (only the bar's contents change), so the app below never gets rebuilt from scratch.
    return Column(children: [
      if (show) _bar(c, top) else const SizedBox(width: double.infinity, height: 0),
      Expanded(child: MediaQuery.removePadding(context: context, removeTop: show, child: widget.child)),
    ]);
  }

  Widget _bar(CallSession c, double top) {
    final name = '${c.peer?['name'] ?? ''}'.split(' ').first;
    final status = c.phase == CallPhase.connected ? _elapsed(c) : c.statusText;
    return Material(
      color: const Color(0xFF0A8F78),
      child: InkWell(
        onTap: () => widget.router.push('/call'),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, top + 8, 16, 10),
          child: Row(children: [
            const _Pulse(child: Icon(Icons.call_rounded, color: Colors.white, size: 18)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name.isEmpty ? 'Tap to return to call' : 'Tap to return to call · $name',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ),
            Text(status, style: T.amt.copyWith(color: Colors.white, fontSize: 14)),
            if (c.muted) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.mic_off_rounded, color: Colors.white, size: 18)),
          ]),
        ),
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});
  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: Tween(begin: 0.5, end: 1.0).animate(a), child: widget.child);
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Your photo, top-left on every main tab: opens Profile and settings (no longer a bottom tab).
class MeButton extends StatelessWidget {
  const MeButton({super.key, this.size = 34});
  final double size;

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: Semantics(
          button: true,
          label: 'Profile and settings',
          child: Pressable(
            scale: 0.9,
            child: GestureDetector(
              onTap: () => context.push('/profile'),
              child: SizedBox.square(
                dimension: size,
                child: Avatar((me['initials'] ?? '?').toString(),
                    size: size, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt(), frame: me['frame']?.toString(),
                    aura: me['aura']?.toString()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The bell, top-right on every main tab: everything waiting on you (replaces the Activity tab).
/// The badge counts only things that need you, and gives a small shake when that number goes up.
class BellButton extends StatefulWidget {
  const BellButton({super.key});

  @override
  State<BellButton> createState() => _BellButtonState();
}

class _BellButtonState extends State<BellButton> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  int _last = 0;

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = context.watch<Session>().waitingCount;
    if (n > _last && !MediaQuery.of(context).disableAnimations) _shake.forward(from: 0);
    _last = n;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: AnimatedBuilder(
        animation: _shake,
        builder: (context, child) {
          // A damped wobble around the bell's top.
          final t = _shake.value;
          final angle = 0.32 * (1 - t) * math.sin(t * 6 * math.pi);
          return Transform.rotate(angle: angle, alignment: Alignment.topCenter, child: child);
        },
        child: IconButton.filledTonal(
          tooltip: n > 0 ? 'Updates, $n need you' : 'Updates',
          style: IconButton.styleFrom(backgroundColor: C.surface),
          onPressed: () => context.push('/activity'),
          icon: Badge(
            isLabelVisible: n > 0,
            backgroundColor: C.err,
            label: Text(n > 99 ? '99+' : '$n'),
            child: Icon(n > 0 ? Icons.notifications_rounded : Icons.notifications_none_rounded, color: C.text),
          ),
        ),
      ),
    );
  }
}

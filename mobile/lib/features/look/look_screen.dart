import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/extras.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/theme_pref.dart';
import '../../core/widgets.dart';

/// Look and feel: your animated avatar (everyone sees it round your photo) and light or dark mode.
class LookScreen extends StatefulWidget {
  const LookScreen({super.key});

  @override
  State<LookScreen> createState() => _LookScreenState();
}

class _LookScreenState extends State<LookScreen> {
  String? saving;

  @override
  void initState() {
    super.initState();
    Extras.warmUp().then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _pick(String? aura) async {
    setState(() => saving = aura ?? 'none');
    try {
      final s = context.read<Session>();
      await s.api.put('/api/premium/aura', {'aura': aura});
      await s.refreshMe();
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    final current = me['aura']?.toString();
    return Scaffold(
      appBar: AppBar(title: const Text('Look and feel')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        // How friends see you, on a quiet dark stage so every effect reads well.
        Container(
          height: 190,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const RadialGradient(center: Alignment(0, -0.1), radius: 1.1, colors: [Color(0xFF23263A), Color(0xFF0E0F17)]),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Avatar.of(me, size: 88),
            const SizedBox(height: 18),
            Text(current == null ? 'Just your photo' : '${Extras.auraNames[current] ?? ''} · how friends see you',
                style: T.cap.copyWith(color: Colors.white70, fontWeight: FontWeight.w600)),
          ]),
        ),
        const SizedBox(height: 22),
        const SectionLabel('Animated avatar'),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text('Everyone sees it round your photo: in chats, groups, games and Community.', style: T.cap),
        ),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.8,
          children: [
            _Choice(me: me, aura: null, on: current == null, busy: saving == 'none', onTap: saving != null ? null : () => _pick(null)),
            for (final a in Extras.auras)
              _Choice(me: me, aura: a, on: current == a, busy: saving == a, onTap: saving != null ? null : () => _pick(a)),
          ],
        ),
        const SizedBox(height: 24),
        const SectionLabel('Theme'),
        const SizedBox(height: 4),
        const _ThemePicker(),
      ]),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.me, required this.aura, required this.on, required this.busy, required this.onTap});
  final Map me;
  final String? aura;
  final bool on, busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFF15161F),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: on ? C.accent : Colors.transparent, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const SizedBox(height: 10),
            SizedBox(
              height: 66,
              child: Center(
                child: Avatar((me['initials'] ?? '?').toString(),
                    size: 44, label: me['displayName']?.toString(), photoId: (me['avatarFileId'] as num?)?.toInt(), aura: aura),
              ),
            ),
            const SizedBox(height: 8),
            busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(aura == null ? 'None' : Extras.auraNames[aura]!,
                    style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(aura == null ? 'Just your photo' : Extras.auraBlurb[aura]!,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(color: Colors.white54, fontSize: 11)),
            ),
          ]),
        ),
      );
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: ThemePref.mode,
        builder: (context, mode, _) => Row(children: [
          for (final (m, l, i) in const [
            ('light', 'Light', Icons.light_mode_rounded),
            ('dark', 'Dark', Icons.dark_mode_rounded),
            ('system', 'Like phone', Icons.smartphone_rounded),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Material(
                  color: C.surface,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16), side: BorderSide(color: mode == m ? C.accent : C.border, width: mode == m ? 2 : 1)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => ThemePref.set(m),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Column(children: [
                        Icon(i, color: mode == m ? C.accent : C.text2),
                        const SizedBox(height: 6),
                        Text(l, style: T.cap.copyWith(color: C.text, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

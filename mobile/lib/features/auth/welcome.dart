import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../splash.dart';

/// A01 · Welcome. One decision only: "Get started" (mobile number → code, the same for new and
/// returning users). People who arrived with an invite code have a single secondary link.
/// Creating or joining a group happens after sign-in, from Home.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight - 32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (session.signedOutReason != null) ...[
                        Note(tone: Tone.wait, icon: Icons.lock_clock, text: session.signedOutReason),
                        const Gap(24),
                      ],
                      const _BrandHeader(),
                      const Gap(36),
                      const Appear(index: 1, child: _Benefit(color: C.plans, icon: Icons.celebration_rounded, title: 'Plan with friends', body: 'Dinners, movies and trips in one place.')),
                      const Appear(index: 2, child: _Benefit(color: C.owe, icon: Icons.call_split_rounded, title: 'Split bills fairly', body: 'Add the bill once. Everyone sees their share.')),
                      const Appear(index: 3, child: _Benefit(color: C.owed, icon: Icons.verified_rounded, title: 'Know who\'s paid', body: 'Pay in your banking app. Your friend confirms it.')),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Btn('Get started', onPressed: () => context.push('/login/phone')),
              const Gap(4),
              Btn('Have an invite code? Join a group', kind: BtnKind.text, onPressed: () => context.push('/join')),
              const Gap(4),
              Text('Jhamgat never moves money or asks for your bank login.', style: T.cap.copyWith(fontSize: 12), textAlign: TextAlign.center),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      label: 'Jhamgat. Split Bills and Plan.',
      excludeSemantics: true,
      child: Column(children: [
        Container(
          width: 88,
          height: 88,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: Brand.teal, borderRadius: BorderRadius.circular(20)),
          child: Image.asset('assets/brand/symbol.png', fit: BoxFit.contain),
        ),
        const Gap(18),
        const Text('Jhamgat', style: TextStyle(fontFamily: 'JhamgatWordmark', fontSize: 40, height: 1.1, color: C.text)),
        const Gap(4),
        const Text('Split Bills & Plan', style: TextStyle(fontFamily: 'JhamgatTagline', fontSize: 18, color: Color(0xFF024241))),
      ]),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.icon, required this.title, required this.body, required this.color});
  final Color color;
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: MergeSemantics(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(icon, color: color, size: 44, filled: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
              Text(body, style: T.cap.copyWith(fontSize: 14)),
            ]),
          ),
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// A01 · Welcome. One quiet page before anything is asked: the painted valley, what Jhamgat is for in a sentence,
/// three plain lines on what it does, and the way in. No tour to swipe through.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const _points = [
    (Icons.place_outlined, 'Find places and plan outings with friends'),
    (Icons.chat_bubble_outline_rounded, 'Chat, call and split the bill in one place'),
    (Icons.account_balance_wallet_outlined, 'Keep track of your own money, privately'),
  ];

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final pad = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final artHeight = (size.height * 0.4 - (size.height < 700 ? 60 : 0)).clamp(190.0, 400.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: C.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: C.surface,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  height: artHeight + pad.top,
                  child: Stack(fit: StackFit.expand, children: [
                    // The painting fades out into the white page, so there is no edge.
                    ClipRect(
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (r) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black, Colors.black, Colors.transparent],
                          stops: [0, 0.68, 0.97],
                        ).createShader(r),
                        child: ExcludeSemantics(child: Image.asset('assets/explore/valley.jpg', fit: BoxFit.cover, alignment: const Alignment(0, 0.3))),
                      ),
                    ),
                    Positioned(top: pad.top + 14, left: 22, child: const _Brand()),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (session.signedOutReason != null) ...[
                      Note(tone: Tone.wait, icon: Icons.lock_clock, text: session.signedOutReason),
                      const SizedBox(height: 16),
                    ],
                    Semantics(
                      header: true,
                      child: Text('Plans, chats and money,\nwith your people.',
                          style: T.hero.copyWith(fontSize: 28, height: 1.15, letterSpacing: -0.5, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 10),
                    Text('Made in Nepal, for going out together and keeping things fair.',
                        style: T.body.copyWith(color: C.text2, fontSize: 15, height: 1.45)),
                    const SizedBox(height: 22),
                    for (final (icon, text) in _points)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(children: [
                          Icon(icon, size: 20, color: C.accentInk),
                          const SizedBox(width: 14),
                          Expanded(child: Text(text, style: T.body.copyWith(color: C.text, fontSize: 15))),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(22, 4, 22, pad.bottom + 10),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: 54, child: Btn('Continue with phone number', onPressed: () => context.push('/login/phone'))),
              const SizedBox(height: 2),
              Btn('I have an invite link or code', kind: BtnKind.text, onPressed: () => context.push('/join')),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_outline_rounded, size: 13, color: C.text3),
                const SizedBox(width: 5),
                Flexible(
                  child: Text('Jhamgat never moves money or asks for your bank login.',
                      style: T.cap.copyWith(fontSize: 12, color: C.text3), textAlign: TextAlign.center),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Jhamgat',
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 32,
            height: 32,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: C.accent, borderRadius: BorderRadius.circular(9)),
            child: Image.asset('assets/brand/symbol.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 8),
          Text('Jhamgat', style: TextStyle(fontFamily: 'JhamgatWordmark', fontSize: 21, color: C.text)),
        ]),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../splash.dart' show Brand;

/// Sign-up steps, shown as a thin progress bar at the top: number, code, name, picture.
const authSteps = 4;

/// The top of every sign-up screen: back arrow, the Jhamgat mark and how far along you are.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.step, this.canBack = true});
  final int step;
  final bool canBack;

  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        padding: const EdgeInsets.fromLTRB(8, 4, 24, 0),
        child: Row(children: [
          if (canBack && Navigator.of(context).canPop())
            IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded, color: C.text), onPressed: () => Navigator.of(context).maybePop())
          else
            const SizedBox(width: 16),
          Container(
            width: 32,
            height: 32,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: Brand.teal, borderRadius: BorderRadius.circular(9)),
            child: Image.asset('assets/brand/symbol.png', fit: BoxFit.contain),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Semantics(
              label: 'Step $step of $authSteps',
              child: Row(children: [
                for (var i = 1; i <= authSteps; i++)
                  Expanded(
                    child: Container(
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(color: i <= step ? C.text : C.border, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
              ]),
            ),
          ),
        ]),
      );
}

/// The solid black button that moves you to the next step.
class AuthButton extends StatelessWidget {
  const AuthButton(this.label, {super.key, required this.onPressed, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: C.text,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFE4E7EC),
            disabledForegroundColor: C.text3,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          onPressed: busy ? null : onPressed,
          child: busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.text2))
              : Text(label),
        ),
      );
}

/// A quiet text link under the main button ("I can't use my old number").
class AuthLink extends StatelessWidget {
  const AuthLink(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: C.text, minimumSize: const Size.fromHeight(46)),
        child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, decoration: TextDecoration.underline)),
      );
}

/// Grey filled field with an ink outline when focused, used for the number and the name.
InputDecoration authInput({String? hint, String? error, Widget? prefix}) => InputDecoration(
      hintText: hint,
      errorText: error,
      errorMaxLines: 3,
      counterText: '',
      filled: true,
      fillColor: const Color(0xFFF4F5F7),
      prefixIcon: prefix,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFF4F5F7))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.text, width: 1.6)),
      errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.err, width: 1.4)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: C.err, width: 1.6)),
    );

/// One sign-up screen: header, big title, a line of help, the content, and the button pinned to the bottom.
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.step,
    required this.title,
    this.subtitle,
    required this.children,
    required this.button,
    this.below = const [],
    this.canBack = true,
  });
  final int step;
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final Widget button;

  /// Under the button, e.g. a text link.
  final List<Widget> below;
  final bool canBack;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SafeArea(
            child: Column(children: [
              AuthHeader(step: step, canBack: canBack),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(24, 28, 24, 16), children: [
                  Semantics(header: true, child: Text(title, style: T.hero.copyWith(fontSize: 30, height: 1.12, letterSpacing: -0.6))),
                  if (subtitle != null) ...[
                    const Gap(10),
                    Text(subtitle!, style: T.body.copyWith(color: C.text2, fontSize: 15.5, height: 1.45)),
                  ],
                  const Gap(28),
                  ...children,
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [button, ...below]),
              ),
            ]),
          ),
        ),
      );
}

/// Six boxes for the one-time code. A hidden field underneath does the typing, pasting and SMS autofill.
class OtpBoxes extends StatefulWidget {
  const OtpBoxes({super.key, required this.controller, required this.onChanged, this.error = false, this.enabled = true});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool error, enabled;

  @override
  State<OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<OtpBoxes> {
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 62,
        child: Stack(children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: widget.controller,
            builder: (_, v, _) => Row(children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) SizedBox(width: i == 3 ? 14 : 8),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4F5F7),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: widget.error
                            ? C.err
                            : focus.hasFocus && (i == v.text.length || (i == 5 && v.text.length == 6))
                                ? C.text
                                : const Color(0xFFF4F5F7),
                        width: 1.6,
                      ),
                    ),
                    child: Text(i < v.text.length ? v.text[i] : '',
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: C.text)),
                  ),
                ),
              ],
            ]),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: widget.controller,
                focusNode: focus,
                autofocus: true,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                showCursor: false,
                enableInteractiveSelection: false,
                decoration: const InputDecoration(border: InputBorder.none, counterText: ''),
                onChanged: widget.onChanged,
              ),
            ),
          ),
        ]),
      );
}

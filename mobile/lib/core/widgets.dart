import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'frames.dart';
import 'money.dart';
import 'session.dart';
import 'extras.dart';
import 'theme.dart';

Session sessionOf(BuildContext context) => context.read<Session>();
Api apiOf(BuildContext context) => context.read<Session>().api;

// ---------------------------------------------------------------- motion

/// Shrinks slightly while pressed, so taps feel physical. Doesn't handle the tap itself.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.enabled = true, this.scale = 0.97});
  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.enabled && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: Duration(milliseconds: _down ? 90 : 220),
          curve: _down ? Curves.easeOut : Curves.elasticOut,
          child: widget.child,
        ),
      );
}

/// Fades and rises into place, staggered by [index], the first time it's built.
class Appear extends StatefulWidget {
  const Appear({super.key, required this.child, this.index = 0, this.offset = 18});
  final Widget child;
  final int index;
  final double offset;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  Timer? _t;

  @override
  void initState() {
    super.initState();
    final delay = math.min(widget.index, 8) * 45;
    if (delay == 0) {
      _c.forward();
    } else {
      _t = Timer(Duration(milliseconds: delay), () => mounted ? _c.forward() : null);
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        child: widget.child,
        builder: (context, child) => Opacity(
          opacity: _a.value,
          child: Transform.translate(offset: Offset(0, (1 - _a.value) * widget.offset), child: child),
        ),
      );
}

/// Wraps each child in [Appear] with increasing delays.
List<Widget> staggered(List<Widget> children, {int start = 0}) =>
    [for (var i = 0; i < children.length; i++) Appear(index: start + i, child: children[i])];

/// An amount that counts up to its value when it first appears or changes.
class MoneyText extends StatelessWidget {
  const MoneyText(this.paisa, {super.key, required this.style, this.duration = const Duration(milliseconds: 900)});
  final num paisa;
  final TextStyle style;
  final Duration duration;

  @override
  Widget build(BuildContext context) => Semantics(
        label: npr(paisa),
        excludeSemantics: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: paisa.toDouble()),
          duration: duration,
          curve: Curves.easeOutExpo,
          builder: (context, v, _) => Text(npr(v.round()), style: style),
        ),
      );
}

// ---------------------------------------------------------------- basics

class Avatar extends StatelessWidget {
  const Avatar(this.initials, {super.key, this.size = 36, this.label, this.photoId, this.official = false, this.frame, this.aura});
  final String initials;
  final double size;
  final String? label;

  /// Profile photo file id; initials are shown while it loads, if it fails, or when there's none.
  final int? photoId;

  /// The Jhamgat team's account: the brand mark instead of initials.
  final bool official;

  /// An avatar frame earned with game points ("frame-gold"), drawn round the photo.
  final String? frame;

  /// An animated effect (fire, thunder, frost…) that everyone sees round this avatar.
  final String? aura;

  static Avatar of(dynamic user, {double size = 36}) => Avatar((user?['initials'] ?? '?').toString(),
      size: size, label: (user?['name'] ?? user?['displayName'])?.toString(), photoId: (user?['avatarFileId'] as num?)?.toInt(), official: user?['official'] == true,
      frame: user?['frame']?.toString(), aura: user?['aura']?.toString());

  @override
  Widget build(BuildContext context) {
    if (aura != null && Extras.auras.contains(aura)) {
      return AuraAvatar(
        aura: aura!,
        size: size,
        child: Avatar(initials, size: size, label: label, photoId: photoId, official: official, frame: frame),
      );
    }
    if (frame != null && frameStyles.containsKey(frame)) {
      final inner = size - 2 * (frameBand(size) + 1.2);
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: AvatarFrame(frame: frame!, size: size, child: Avatar(initials, size: inner, label: label, photoId: photoId, official: official)),
      );
    }
    if (official && photoId == null) {
      return Semantics(
        label: label,
        excludeSemantics: true,
        child: Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * 0.2),
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: C.brandGradient),
          child: Image.asset('assets/brand/symbol.png', color: Colors.white),
        ),
      );
    }
    // Every person and group gets their own colour, so faces are easy to pick out in lists and chat.
    final (a, b) = C.personPair(label ?? initials);
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [b, a]),
      ),
      child: Text(initials,
          style: T.base.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.36, letterSpacing: 0.2)),
    );
    Widget child = fallback;
    if (photoId != null) {
      final api = apiOf(context);
      child = ClipOval(
        child: Image.network(
          api.fileUrl(photoId),
          headers: api.authHeaders,
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          frameBuilder: (context, img, frame, sync) => sync || frame != null
              ? AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 200), child: img)
              : fallback,
          errorBuilder: (context, e, st) => fallback,
        ),
      );
    }
    return Semantics(label: label, excludeSemantics: true, child: SizedBox(width: size, height: size, child: child));
  }
}

/// A few members' faces overlapping in a row (like a group's avatar), with "+N" for the rest.
class FaceStack extends StatelessWidget {
  const FaceStack(this.users, {super.key, this.size = 30, this.max = 3, this.total});
  final List users;
  final double size;
  final int max;

  /// Everyone in the group, when [users] is only some of them.
  final int? total;

  @override
  Widget build(BuildContext context) {
    final shown = users.take(max).toList();
    final more = (total ?? users.length) - shown.length;
    final step = size * 0.62;
    final count = shown.length + (more > 0 ? 1 : 0);
    Widget ring(Widget w) => Container(
          padding: const EdgeInsets.all(1.5),
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: w,
        );
    return SizedBox(
      width: count == 0 ? 0 : step * (count - 1) + size + 3,
      height: size + 3,
      child: Stack(children: [
        for (var i = 0; i < shown.length; i++) Positioned(left: i * step, child: ring(Avatar.of(shown[i], size: size))),
        if (more > 0)
          Positioned(
            left: shown.length * step,
            child: ring(Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.lt(0xFFEDEFF3), shape: BoxShape.circle),
              child: Text('+$more', style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w800, color: C.text2)),
            )),
          ),
      ]),
    );
  }
}

/// A person's name with the blue verified tick when the account is verified (like the Jhamgat account).
class PersonName extends StatelessWidget {
  const PersonName(this.user, {super.key, this.style, this.suffix});
  final dynamic user;
  final TextStyle? style;

  /// e.g. " (you)".
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final st = style ?? T.body.copyWith(fontWeight: FontWeight.w800);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: styledName(user?['nameStyle']?.toString(), Text('${user?['name'] ?? ''}${suffix ?? ''}', style: st, maxLines: 1, overflow: TextOverflow.ellipsis))),
      if (user?['verified'] == true) ...[
        const SizedBox(width: 4),
        VerifiedTick(size: (st.fontSize ?? 15) + 1),
      ],
    ]);
  }
}

class VerifiedTick extends StatelessWidget {
  const VerifiedTick({super.key, this.size = 16});
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Verified',
        child: Icon(Icons.verified_rounded, size: size, color: const Color(0xFF1D9BF0)),
      );
}

/// Rounded square with a coloured icon, for list rows and section headers.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, required this.color, this.size = 38, this.filled = false});
  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: filled ? color : C.tint(color, 0.14),
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        child: Icon(icon, size: size * 0.53, color: filled ? Colors.white : color),
      );
}

enum Tone { neutral, ok, wait, err }

(Color, Color) _toneColors(Tone t) => switch (t) {
      Tone.ok => (C.okBg, C.okInk),
      Tone.wait => (C.waitBg, C.waitInk),
      Tone.err => (C.errBg, C.errInk),
      _ => (C.neutralBg, C.neutralInk),
    };

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.tone = Tone.neutral, this.icon, this.color});
  final String text;
  final Tone tone;
  final IconData? icon;

  /// Custom hue; overrides [tone].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = color != null ? (C.tint(color!, 0.15), Color.lerp(color, Colors.black, 0.28)!) : _toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
        Flexible(child: Text(text, style: T.base.copyWith(fontSize: 12, fontWeight: FontWeight.w700, color: fg), overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

class Note extends StatelessWidget {
  const Note({super.key, this.title, this.text, this.child, this.tone = Tone.neutral, this.icon});
  final String? title;
  final String? text;
  final Widget? child;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      Tone.wait => (C.waitBg, C.waitNote),
      Tone.err => (C.errBg, C.errNote),
      Tone.ok => (C.okBg, C.okInk),
      _ => (C.noteBg, C.text3),
    };
    final style = T.base.copyWith(fontSize: 13.5, color: fg, height: 1.4);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (icon != null) ...[Icon(icon, size: 19, color: fg), const SizedBox(width: 10)],
        Expanded(
          child: child ??
              Text.rich(TextSpan(style: style, children: [
                if (title != null) TextSpan(text: '$title ', style: style.copyWith(fontWeight: FontWeight.w800)),
                if (text != null) TextSpan(text: text),
              ])),
        ),
      ]),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard(
      {super.key,
      required this.children,
      this.padding = const EdgeInsets.all(16),
      this.gap = 10,
      this.onTap,
      this.semanticLabel,
      this.accent,
      this.color});
  final List<Widget> children;
  final EdgeInsets padding;
  final double gap;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// A coloured strip down the left edge, to tell kinds of cards apart at a glance.
  final Color? accent;

  /// Card fill (white by default).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    Widget content = Padding(
      padding: accent == null ? padding : padding.copyWith(left: padding.left + 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _gapped(children, gap)),
    );
    if (accent != null) {
      content = Stack(children: [
        content,
        Positioned(left: 0, top: 0, bottom: 0, child: Container(width: 5, color: accent)),
      ]);
    }
    final card = Container(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: S.card),
      child: Material(
        color: color ?? C.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, splashColor: (accent ?? C.accent).withValues(alpha: 0.08), child: content),
      ),
    );
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: onTap == null ? card : Pressable(scale: 0.98, child: card),
    );
  }
}

List<Widget> _gapped(List<Widget> items, double gap) {
  final out = <Widget>[];
  for (var i = 0; i < items.length; i++) {
    if (i > 0 && gap > 0) out.add(SizedBox(height: gap));
    out.add(items[i]);
  }
  return out;
}

class Gap extends StatelessWidget {
  const Gap(this.size, {super.key});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(height: size, width: size);
}

class Hr extends StatelessWidget {
  const Hr({super.key, this.vertical = 0});
  final double vertical;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.symmetric(vertical: vertical), child: const Divider(height: 1));
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.color});
  final String text;
  final Widget? trailing;

  /// Colour of the small marker before the label.
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Row(children: [
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(color: color ?? C.accent, borderRadius: BorderRadius.circular(3)),
            ),
            Expanded(child: Text(text, style: T.section)),
            ?trailing,
          ]),
        ),
      );
}

/// One amount line that reads as a single phrase to screen readers ("Outstanding, NPR 500").
class AmountRow extends StatelessWidget {
  const AmountRow(this.label, this.paisa, {super.key, this.strong = false, this.muted = false, this.minHeight = 34, this.trailingText, this.color});
  final String label;
  final num? paisa;
  final bool strong;
  final bool muted;
  final double minHeight;
  final String? trailingText;

  /// Colour for the amount (e.g. green for money coming back).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final value = trailingText ?? npr(paisa);
    final ls = muted ? T.cap : T.body.copyWith(fontWeight: strong ? FontWeight.w600 : FontWeight.w400);
    final vs = muted ? T.amt.copyWith(fontSize: 13, color: color ?? C.text2) : T.amt.copyWith(fontSize: strong ? 16 : 15, color: color);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          // Long free-text values (names, destinations) wrap on the right; amounts stay on one line.
          trailingText == null ? Expanded(child: Text(label, style: ls)) : Text(label, style: ls),
          const SizedBox(width: 12),
          trailingText == null ? Text(value, style: vs) : Expanded(child: Text(value, style: vs, textAlign: TextAlign.right)),
        ]),
      ),
    );
  }
}

class RowTile extends StatelessWidget {
  const RowTile({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.chevron = true});
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: T.body.copyWith(fontWeight: FontWeight.w700)),
              if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, style: T.cap),
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (onTap != null && chevron) const Icon(Icons.chevron_right_rounded, color: Color(0xFFB0B7C6)),
        ]),
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: row);
  }
}

/// Segmented control with a coloured thumb that slides between options. Each segment is a 44 dp target.
class Seg<V> extends StatelessWidget {
  const Seg({super.key, required this.options, required this.value, required this.onChanged, this.color = C.accent});
  final List<(V, String)> options;
  final V? value;
  final ValueChanged<V>? onChanged;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final index = options.indexWhere((o) => o.$1 == value);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), boxShadow: S.card),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth / options.length;
        return Stack(children: [
          if (index >= 0)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutBack,
              left: index * w,
              top: 0,
              bottom: 0,
              width: w,
              child: Container(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12), boxShadow: S.glow(color)),
              ),
            ),
          Row(children: [
            for (final (v, label) in options)
              Expanded(
                child: Semantics(
                  selected: v == value,
                  button: true,
                  label: label,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onChanged == null ? null : () => onChanged!(v),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: T.base.copyWith(fontSize: 14, fontWeight: FontWeight.w800, color: v == value ? (color.computeLuminance() > 0.5 ? const Color(0xFF111827) : Colors.white) : C.text2),
                        child: Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// Horizontally scrolling coloured filter pills.
class Pills<V> extends StatelessWidget {
  const Pills({super.key, required this.options, required this.value, required this.onChanged});

  /// (value, label, icon, colour)
  final List<(V, String, IconData, Color)> options;
  final V value;
  final ValueChanged<V> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (final (v, label, icon, color) in options)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                selected: v == value,
                button: true,
                child: Pressable(
                  child: GestureDetector(
                    onTap: () => onChanged(v),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: v == value ? color : C.surface,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: v == value ? S.glow(color) : S.card,
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icon, size: 17, color: v == value ? Colors.white : color),
                        const SizedBox(width: 6),
                        Text(label, style: T.base.copyWith(fontSize: 14, fontWeight: FontWeight.w800, color: v == value ? Colors.white : C.text3)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// Big amount on a gradient card: the one number a screen is about (what you owe, what arrived).
class AmountHero extends StatelessWidget {
  const AmountHero({super.key, required this.label, required this.paisa, this.sub, this.color = C.accent, this.icon});
  final String label;
  final num paisa;
  final String? sub;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(color, Colors.black, 0.12)!, color, Color.lerp(color, Colors.white, 0.22)!],
          ),
          borderRadius: BorderRadius.circular(26),
          boxShadow: S.glow(color),
        ),
        child: Stack(children: [
          Positioned(
            right: -36,
            top: -44,
            child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.12))),
          ),
          Positioned(
            right: 40,
            bottom: -50,
            child: Container(width: 90, height: 90, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (icon != null) ...[
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                    child: Icon(icon, size: 15, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(child: Text(label, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700))),
              ]),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: MoneyText(paisa, style: T.big.copyWith(color: Colors.white, fontSize: 36)),
              ),
              if (sub != null) ...[
                const SizedBox(height: 4),
                Text(sub!, style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.88))),
              ],
            ]),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- buttons

class Btn extends StatelessWidget {
  const Btn(this.label, {super.key, required this.onPressed, this.busy = false, this.kind = BtnKind.primary, this.icon, this.color});
  final String label;

  /// Fill colour for primary buttons (brand teal by default).
  final Color? color;
  final VoidCallback? onPressed;
  final bool busy;
  final BtnKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ]);
    final action = busy ? null : onPressed;
    final button = switch (kind) {
      BtnKind.primary => DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: action == null ? null : S.glow(color ?? C.accent)),
          child: FilledButton(onPressed: action, style: color == null ? null : FilledButton.styleFrom(backgroundColor: color), child: child),
        ),
      BtnKind.secondary => OutlinedButton(onPressed: action, child: busy ? const _Spin(C.accent) : child),
      BtnKind.danger => OutlinedButton(
          onPressed: action,
          style: OutlinedButton.styleFrom(foregroundColor: C.errInk, backgroundColor: C.errBg, side: BorderSide.none),
          child: busy ? _Spin(C.errInk) : child),
      BtnKind.text => TextButton(onPressed: action, child: busy ? const _Spin(C.accent) : child),
    };
    return Pressable(enabled: action != null, child: button);
  }
}

class _Spin extends StatelessWidget {
  const _Spin(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: color));
}

enum BtnKind { primary, secondary, danger, text }

/// Bottom action area (design: .foot) that respects the keyboard and safe area.
class Footer extends StatelessWidget {
  const Footer({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [BoxShadow(color: Color(0x14101828), blurRadius: 24, offset: Offset(0, -6))],
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: _gapped(children, 8)),
        ),
      );
}

// ---------------------------------------------------------------- states

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.title, this.body, this.actionLabel, this.onAction, this.icon, this.color = C.accent});
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        // Quiet: no card, no glow. A soft icon, a plain sentence, one clear action.
        padding: const EdgeInsets.fromLTRB(24, 36, 24, 20),
        child: Column(children: [
          if (icon != null) ...[
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: C.tint(color, 0.10), borderRadius: BorderRadius.circular(18)),
              child: Icon(icon, size: 26, color: Color.lerp(color, Colors.black, 0.15)),
            ),
            const SizedBox(height: 16),
          ],
          Text(title, textAlign: TextAlign.center, style: T.t2.copyWith(fontSize: 18)),
          if (body != null) ...[
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(body!, textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 14, height: 1.45)),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: C.text,
                foregroundColor: C.onText,
                minimumSize: const Size(180, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onAction,
              child: Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      );
}

/// Gentle floating motion for illustrations.
class _Bob extends StatefulWidget {
  const _Bob({required this.child});
  final Widget child;
  @override
  State<_Bob> createState() => _BobState();
}

class _BobState extends State<_Bob> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Transform.translate(offset: Offset(0, -4 * Curves.easeInOut.transform(_c.value)), child: child),
      );
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final offline = error is ApiError && (error as ApiError).isNetwork;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Note(
          tone: offline ? Tone.wait : Tone.err,
          icon: offline ? Icons.cloud_off : Icons.error_outline,
          title: offline ? "You're offline." : "Couldn't load this.",
          text: error.toString(),
        ),
        if (onRetry != null) ...[const Gap(12), Btn('Try again', kind: BtnKind.secondary, onPressed: onRetry)],
      ]),
    );
  }
}

/// Placeholder cards that pulse while the first load is in flight.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.count = 4});
  final int count;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _bar(double w, double h) =>
      Container(width: w, height: h, decoration: BoxDecoration(color: C.neutralBg, borderRadius: BorderRadius.circular(8)));

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: FadeTransition(
          opacity: Tween(begin: 0.45, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              for (var i = 0; i < widget.count; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: AppCard(children: [
                    Row(children: [
                      Container(width: 42, height: 42, decoration: BoxDecoration(color: C.neutralBg, shape: BoxShape.circle)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _bar(140.0 + (i % 3) * 30, 14),
                          const SizedBox(height: 8),
                          _bar(90.0 + (i % 2) * 50, 11),
                        ]),
                      ),
                    ]),
                  ]),
                ),
            ],
          ),
        ),
      );
}

/// Loads data, shows loading / error / content, supports pull-to-refresh and keeps stale data
/// visible (with a banner) when a refresh fails.
class Loader<V> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.poll});
  final Future<V> Function() load;
  final Widget Function(BuildContext context, V data, Future<void> Function() reload) builder;
  final Duration? poll;

  @override
  State<Loader<V>> createState() => LoaderState<V>();
}

class LoaderState<V> extends State<Loader<V>> {
  V? data;
  Object? error;
  bool loading = true;
  Timer? _timer;
  Session? _session;
  int _seenTick = 0;

  @override
  void initState() {
    super.initState();
    reload();
    if (widget.poll != null) {
      _timer = Timer.periodic(widget.poll!, (_) {
        if (Api.foreground) reload(silent: true);
      });
    }
    Api.resumed.addListener(_onResumed);
    // While a load has failed, keep quietly trying, so "offline" clears by itself once the network is back.
    _retry = Timer.periodic(const Duration(seconds: 6), (_) {
      if (error != null && !loading && Api.foreground) reload(silent: true);
    });
  }

  Timer? _retry;

  void _onResumed() {
    // Redraw at once (an error from while the phone slept is no longer shown), then fetch fresh data.
    if (mounted) setState(() {});
    reload(silent: true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh quietly when something new happens anywhere for this user.
    final s = context.read<Session>();
    if (!identical(s, _session)) {
      _session?.removeListener(_onSession);
      _session = s..addListener(_onSession);
      _seenTick = s.changeTick;
    }
  }

  void _onSession() {
    final t = _session!.changeTick;
    if (t != _seenTick) {
      _seenTick = t;
      if (data != null) reload(silent: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _retry?.cancel();
    Api.resumed.removeListener(_onResumed);
    _session?.removeListener(_onSession);
    super.dispose();
  }

  Future<void> reload({bool silent = false}) async {
    if (!silent && mounted) setState(() => loading = true);
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        data = d;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Just after waking, the network is still coming back and we're retrying: don't flash "offline" meanwhile.
    final waking = error is ApiError && (error as ApiError).isNetwork && Api.justWoke;
    if (data == null) {
      if (loading || waking) return const Skeleton();
      return ListView(children: [ErrorPanel(error: error ?? 'Unknown error', onRetry: reload)]);
    }
    final content = _FadeIn(child: widget.builder(context, data as V, reload));
    if (error == null || waking) return content;
    final offline = error is ApiError && (error as ApiError).isNetwork;
    return Column(children: [
      Material(
        color: C.waitBg,
        child: InkWell(
          onTap: reload,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              Icon(offline ? Icons.cloud_off : Icons.sync_problem, size: 16, color: C.waitInk),
              const SizedBox(width: 8),
              Expanded(child: Text(offline ? 'Offline · showing what you saw last. Tap to retry.' : 'Couldn\'t refresh. Tap to retry.', style: T.cap.copyWith(color: C.waitInk))),
            ]),
          ),
        ),
      ),
      Expanded(child: content),
    ]);
  }
}

// ---------------------------------------------------------------- public pages

/// Privacy policy, terms and account deletion are web pages on the same server as the API.
enum PublicPage { privacy, terms, deleteAccount }

Future<void> openPublicPage(BuildContext context, PublicPage page) async {
  final path = switch (page) { PublicPage.privacy => '/privacy', PublicPage.terms => '/terms', PublicPage.deleteAccount => '/delete-account' };
  final ok = await launchUrl(Uri.parse('$apiBase$path'), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) toast(context, 'Couldn\'t open the page. It\'s at $apiBase$path');
}

// ---------------------------------------------------------------- feedback

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

void showErr(BuildContext context, Object e) => toast(context, e is ApiError ? e.message : 'Something went wrong. Nothing was changed.');

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String body, required String confirm, bool destructive = false, String cancel = 'Cancel'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: T.t2.copyWith(fontSize: 19)),
      content: Text(body, style: T.body.copyWith(color: C.text2)),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), style: TextButton.styleFrom(foregroundColor: C.text2), child: Text(cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          style: FilledButton.styleFrom(
            backgroundColor: destructive ? C.err : C.accent,
            minimumSize: const Size(96, 46),
          ),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r == true;
}

/// Bottom sheet asking for short text (reasons, notes). Returns null if dismissed.
Future<String?> askText(BuildContext context,
    {required String title, String? body, String hint = '', String action = 'Send', bool required = true, int maxLines = 3, String? initial}) {
  final ctrl = TextEditingController(text: initial);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (c) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(c).viewInsets.bottom + 16),
      child: StatefulBuilder(builder: (c, setS) {
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: T.t2),
          if (body != null) ...[const Gap(6), Text(body, style: T.cap)],
          const Gap(12),
          TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: maxLines,
            minLines: 1,
            maxLength: 300,
            decoration: InputDecoration(hintText: hint),
            onChanged: (_) => setS(() {}),
          ),
          const Gap(8),
          Btn(action, onPressed: required && ctrl.text.trim().isEmpty ? null : () => Navigator.pop(c, ctrl.text.trim())),
        ]);
      }),
    ),
  );
}

// ---------------------------------------------------------------- money-state labels

/// Participant share state → label + tone. Labels are words, never colour alone.
Tag shareTag(String? state, {String? payerName}) => switch (state) {
      'SETTLED' => const Tag('Paid', tone: Tone.ok, icon: Icons.check_circle),
      'PARTIALLY_SETTLED' => const Tag('Part paid', tone: Tone.wait, icon: Icons.timelapse),
      'UNPAID' => const Tag('Not paid', color: C.owe, icon: Icons.radio_button_unchecked),
      'NOT_POSTED' => const Tag('Waiting for payer to OK', tone: Tone.wait, icon: Icons.schedule),
      'OWN_COST' => const Tag('Your own share', color: C.groups),
      _ => const Tag('Not included'),
    };

Tag claimTag(String? status, {String? origin, String? recipient}) => switch (status) {
      'AWAITING_CONFIRMATION' => Tag(recipient != null ? 'Waiting for $recipient' : 'Waiting to be confirmed',
          tone: Tone.wait, icon: Icons.schedule),
      'CONFIRMED' => Tag(origin == 'RECIPIENT_RECORDED' ? 'Marked as received' : 'Confirmed',
          tone: Tone.ok, icon: Icons.check_circle),
      'NOT_RECEIVED' => const Tag('Not received yet', tone: Tone.err, icon: Icons.report_outlined),
      'AMOUNT_DIFFERS' => const Tag('Different amount', tone: Tone.err, icon: Icons.report_outlined),
      'WITHDRAWN' => const Tag('Cancelled'),
      'REVERSED' => const Tag('Confirmation undone', tone: Tone.err),
      'CORRECTED' => const Tag('Corrected', color: C.groups),
      _ => Tag(status ?? ''),
    };

String methodLabel(String? m) => switch (m) {
      'QR' => 'QR payment',
      'BANK_TRANSFER' => 'Bank transfer',
      'WALLET' => 'Wallet transfer',
      'CASH' => 'Cash',
      _ => 'Other',
    };

String firstName(dynamic user) => (user?['name'] ?? '').toString().split(' ').first;

/// "Asha", "Asha and Milan", "Asha, Milan and Riya".
String joinNames(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.first;
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}


/// Fades and slides content in once, the first time it appears (data loaded, card shown).
class _FadeIn extends StatefulWidget {
  const _FadeIn({required this.child});
  final Widget child;

  @override
  State<_FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<_FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))..forward();
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _a,
        child: SlideTransition(position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(_a), child: widget.child),
      );
}

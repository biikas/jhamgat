import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

// ---------------------------------------------------------------- links

/// Links in messages: http(s)://…, www.…, and bare domains with a common ending (daraz.com.np/…, fb.me/…).
/// Emails are skipped (the character before a link can't be @ or a letter/dot).
final urlPattern = RegExp(
    r'''(?<![@\w.])((?:https?://|www\.)[^\s<>"']+[^\s<>"'.,;:!?)\]]|(?:[a-z0-9-]+\.)+(?:com|np|org|net|io|app|co|me|info|edu|gov|in|ly|gl|be|tv|dev|ai|xyz|us|uk|link|page|site|online|store|shop)(?:\.np)?(?:/[^\s<>"']*[^\s<>"'.,;:!?)\]])?(?![\w@]))''',
    caseSensitive: false);
final _url = urlPattern;

/// Opens a link someone shared in the browser (or the app that owns it, like YouTube or Maps).
Future<void> openLink(String raw) async {
  final uri = Uri.tryParse(RegExp(r'^https?://', caseSensitive: false).hasMatch(raw) ? raw : 'https://$raw');
  if (uri == null) return;
  // The app that owns the link (YouTube, Maps, Daraz…) or the browser. Some phones have no default browser set and
  // say no to that: then open it inside the app instead, so a tap never does nothing.
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok) {
    try {
      ok = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    } catch (_) {}
  }
  if (!ok) {
    try {
      await launchUrl(uri, mode: LaunchMode.platformDefault);
    } catch (_) {}
  }
}

/// Plain text with any links underlined and tappable.
List<InlineSpan> linkSpans(String text, Color color) {
  final out = <InlineSpan>[];
  var i = 0;
  for (final m in _url.allMatches(text)) {
    if (m.start > i) out.add(TextSpan(text: text.substring(i, m.start)));
    final link = m.group(0)!;
    out.add(TextSpan(
      text: link,
      style: TextStyle(color: color, decoration: TextDecoration.underline, decorationColor: color, fontWeight: FontWeight.w600),
      recognizer: TapGestureRecognizer()..onTap = () => openLink(link),
    ));
    i = m.end;
  }
  if (i < text.length) out.add(TextSpan(text: text.substring(i)));
  return out;
}

Widget linkified(String text, TextStyle style, Color color) =>
    _url.hasMatch(text) ? Text.rich(TextSpan(style: style, children: linkSpans(text, color))) : Text(text, style: style);

// ---------------------------------------------------------------- voice

String _mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Shown in place of the text box while recording: a pulsing dot, the time, a live waveform, bin and send.
class VoiceRecordingBar extends StatelessWidget {
  const VoiceRecordingBar({super.key, required this.started, required this.levels, required this.accent, required this.onCancel, required this.onSend});
  final DateTime started;
  final List<double> levels;
  final Color accent;
  final VoidCallback onCancel, onSend;

  @override
  Widget build(BuildContext context) {
    final secs = DateTime.now().difference(started).inSeconds;
    final shown = levels.length > 34 ? levels.sublist(levels.length - 34) : levels;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
      child: Row(children: [
        IconButton(tooltip: 'Delete recording', icon: Icon(Icons.delete_outline_rounded, color: C.errInk), onPressed: onCancel),
        TweenAnimationBuilder<double>(
          key: ValueKey(secs),
          tween: Tween(begin: 1, end: 0.3),
          duration: const Duration(milliseconds: 900),
          builder: (_, v, _) => Container(width: 10, height: 10, decoration: BoxDecoration(color: C.err.withValues(alpha: v), shape: BoxShape.circle)),
        ),
        const SizedBox(width: 8),
        Text(_mmss(secs), style: T.body.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 32,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              for (final l in shown)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 3,
                  height: 4 + 26 * l,
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(color: accent.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          tooltip: 'Send voice message',
          style: IconButton.styleFrom(backgroundColor: accent),
          icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
          onPressed: onSend,
        ),
      ]),
    );
  }
}

/// A voice message: play/pause, a waveform that fills as it plays, and the length. Plays through the
/// platform media player (with the sign-in header), loading only when first tapped.
class VoiceBubble extends StatefulWidget {
  const VoiceBubble({super.key, required this.url, required this.headers, this.seconds, required this.accent, this.avatar});
  final String url;
  final Map<String, String> headers;
  final int? seconds;
  final Color accent;
  final Map? avatar;

  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  VideoPlayerController? v;
  bool loading = false;
  bool failed = false;
  static _VoiceBubbleState? _playing;

  late final List<double> bars = () {
    // A stable, natural-looking waveform per message (real levels aren't stored).
    final r = math.Random(widget.url.hashCode);
    return [for (var i = 0; i < 28; i++) 0.25 + 0.75 * (0.5 + 0.5 * math.sin(i * 0.7 + r.nextDouble() * 2)) * (0.6 + 0.4 * r.nextDouble())];
  }();

  @override
  void dispose() {
    if (_playing == this) _playing = null;
    v?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (v == null) {
      setState(() => loading = true);
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url), httpHeaders: widget.headers);
      try {
        await c.initialize();
        c.addListener(() {
          if (!mounted) return;
          final val = c.value;
          if (val.isInitialized && !val.isPlaying && val.position >= val.duration && val.duration > Duration.zero) {
            c.seekTo(Duration.zero);
            c.pause();
          }
          setState(() {});
        });
        v = c;
      } catch (_) {
        c.dispose();
        if (mounted) setState(() => failed = true);
        return;
      } finally {
        if (mounted) setState(() => loading = false);
      }
    }
    final c = v!;
    if (c.value.isPlaying) {
      await c.pause();
    } else {
      // Only one voice message plays at a time.
      if (_playing != null && _playing != this) await _playing!.v?.pause();
      _playing = this;
      await c.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = v;
    final total = c != null && c.value.duration > Duration.zero ? c.value.duration.inMilliseconds : (widget.seconds ?? 0) * 1000;
    final pos = c?.value.position.inMilliseconds ?? 0;
    final k = total == 0 ? 0.0 : (pos / total).clamp(0.0, 1.0);
    final playing = c?.value.isPlaying ?? false;
    final shownSecs = playing || pos > 0 ? pos ~/ 1000 : (total ~/ 1000);
    return SizedBox(
      width: 236,
      child: Row(children: [
        if (widget.avatar != null) ...[Avatar.of(widget.avatar, size: 34), const SizedBox(width: 6)],
        SizedBox(
          width: 38,
          height: 38,
          child: loading
              ? Padding(padding: const EdgeInsets.all(9), child: CircularProgressIndicator(strokeWidth: 2.5, color: widget.accent))
              : IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: playing ? 'Pause' : 'Play voice message',
                  icon: Icon(failed ? Icons.error_outline_rounded : playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: widget.accent, size: 32),
                  onPressed: failed ? null : _toggle,
                ),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GestureDetector(
              onHorizontalDragUpdate: c == null || total == 0
                  ? null
                  : (d) {
                      final box = context.findRenderObject() as RenderBox?;
                      if (box == null) return;
                      final x = (d.localPosition.dx / (box.size.width - 80)).clamp(0.0, 1.0);
                      c.seekTo(Duration(milliseconds: (total * x).round()));
                    },
              child: SizedBox(
                height: 26,
                child: Row(children: [
                  for (var i = 0; i < bars.length; i++)
                    Expanded(
                      child: Container(
                        height: 4 + 20 * bars[i],
                        margin: const EdgeInsets.symmetric(horizontal: 0.8),
                        decoration: BoxDecoration(
                          color: i / bars.length <= k && (playing || pos > 0) ? widget.accent : widget.accent.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 2),
            Text(failed ? 'Couldn\'t play' : _mmss(shownSecs), style: T.cap.copyWith(fontSize: 11.5)),
          ]),
        ),
      ]),
    );
  }
}

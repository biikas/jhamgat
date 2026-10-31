import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A story's look: a filter plus fine adjustments, as a colour matrix. Photos have it baked in when shared;
/// videos keep it as [toJson] and the viewer applies it while playing.
class StoryLook {
  StoryLook({this.filter = 'original', this.brightness = 0, this.contrast = 0, this.saturation = 0, this.warmth = 0, this.fade = 0, this.vignette = 0, this.muted = false});

  String filter;
  double brightness; // -1..1
  double contrast; // -1..1
  double saturation; // -1..1
  double warmth; // -1..1
  double fade; // 0..1
  double vignette; // 0..1
  bool muted; // videos: play without sound

  bool get isPlain => filter == 'original' && brightness == 0 && contrast == 0 && saturation == 0 && warmth == 0 && fade == 0;

  StoryLook copy() => StoryLook(filter: filter, brightness: brightness, contrast: contrast, saturation: saturation, warmth: warmth, fade: fade, vignette: vignette, muted: muted);

  /// The filter, then the adjustments on top.
  List<double> get matrix {
    var m = StoryFilter.byKey(filter).matrix;
    if (brightness != 0) m = _mul(_brightness(brightness), m);
    if (contrast != 0) m = _mul(_contrast(contrast), m);
    if (saturation != 0) m = _mul(_saturation(saturation), m);
    if (warmth != 0) m = _mul(_warmth(warmth), m);
    if (fade != 0) m = _mul(_fade(fade), m);
    return m;
  }

  ColorFilter get colorFilter => ColorFilter.matrix(matrix);

  String toJson() => jsonEncode({
        'f': filter,
        if (brightness != 0) 'b': _r(brightness),
        if (contrast != 0) 'c': _r(contrast),
        if (saturation != 0) 's': _r(saturation),
        if (warmth != 0) 'w': _r(warmth),
        if (fade != 0) 'fd': _r(fade),
        if (vignette != 0) 'v': _r(vignette),
        if (muted) 'm': true,
      });

  static StoryLook fromJson(String? s) {
    if (s == null || s.isEmpty) return StoryLook();
    try {
      final m = jsonDecode(s) as Map;
      double d(String k) => (m[k] as num?)?.toDouble() ?? 0;
      return StoryLook(filter: (m['f'] ?? 'original').toString(), brightness: d('b'), contrast: d('c'), saturation: d('s'), warmth: d('w'), fade: d('fd'), vignette: d('v'), muted: m['m'] == true);
    } catch (_) {
      return StoryLook();
    }
  }

  static double _r(double v) => (v * 100).roundToDouble() / 100;

  /// One tap "Auto": a little more light, punch and colour, like a pro editor's auto-enhance.
  void autoEnhance() {
    brightness = 0.06;
    contrast = 0.14;
    saturation = 0.18;
    warmth = 0.05;
    vignette = math.max(vignette, 0.2);
  }
}

/// Wraps a photo or video in the look: colours plus the darkened corners (vignette).
class LookLayer extends StatelessWidget {
  const LookLayer({super.key, required this.look, required this.child});
  final StoryLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget c = look.isPlain ? child : ColorFiltered(colorFilter: look.colorFilter, child: child);
    if (look.vignette > 0) {
      c = Stack(fit: StackFit.passthrough, children: [
        c,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.95,
                  colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75 * look.vignette)],
                  stops: const [0.55, 1],
                ),
              ),
            ),
          ),
        ),
      ]);
    }
    return c;
  }
}

class StoryFilter {
  const StoryFilter(this.key, this.label, this.matrix);
  final String key;
  final String label;
  final List<double> matrix;

  static final all = <StoryFilter>[
    const StoryFilter('original', 'Original', _identity),
    StoryFilter('vivid', 'Vivid', _mul(_contrast(0.15), _saturation(0.35))),
    StoryFilter('pop', 'Pop', _mul(_contrast(0.25), _saturation(0.6))),
    StoryFilter('golden', 'Golden', _mul(_brightness(0.05), _mul(_saturation(0.2), _warmth(0.7)))),
    StoryFilter('warm', 'Warm', _mul(_saturation(0.1), _warmth(0.45))),
    StoryFilter('himalaya', 'Himalaya', _mul(_contrast(0.18), _mul(_brightness(0.06), _warmth(-0.5)))),
    StoryFilter('cool', 'Cool', _warmth(-0.5)),
    StoryFilter('dusk', 'Ktm Dusk', _mul(_tint(18, -12, 14), _mul(_warmth(0.3), _contrast(0.1)))),
    StoryFilter('dream', 'Dream', _mul(_fade(0.4), _mul(_brightness(0.1), _saturation(0.15)))),
    StoryFilter('fade', 'Fade', _mul(_fade(0.6), _saturation(-0.2))),
    StoryFilter('drama', 'Drama', _mul(_brightness(-0.05), _mul(_contrast(0.5), _saturation(-0.2)))),
    const StoryFilter('sepia', 'Sepia', _sepia),
    StoryFilter('mono', 'Mono', _mul(_contrast(0.1), _saturation(-1))),
    StoryFilter('noir', 'Noir', _mul(_brightness(-0.05), _mul(_contrast(0.45), _saturation(-1)))),
  ];

  static StoryFilter byKey(String? k) => all.firstWhere((f) => f.key == k, orElse: () => all.first);
}

const _identity = <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

const _sepia = <double>[
  0.393, 0.769, 0.189, 0, 0, //
  0.349, 0.686, 0.168, 0, 0,
  0.272, 0.534, 0.131, 0, 0,
  0, 0, 0, 1, 0,
];

List<double> _brightness(double b) => [1, 0, 0, 0, b * 80, 0, 1, 0, 0, b * 80, 0, 0, 1, 0, b * 80, 0, 0, 0, 1, 0];

List<double> _contrast(double c) {
  final f = 1 + c;
  final o = 128 * (1 - f);
  return [f, 0, 0, 0, o, 0, f, 0, 0, o, 0, 0, f, 0, o, 0, 0, 0, 1, 0];
}

List<double> _saturation(double s) {
  final x = 1 + s;
  const lr = 0.2126, lg = 0.7152, lb = 0.0722;
  final ir = (1 - x) * lr, ig = (1 - x) * lg, ib = (1 - x) * lb;
  return [ir + x, ig, ib, 0, 0, ir, ig + x, ib, 0, 0, ir, ig, ib + x, 0, 0, 0, 0, 0, 1, 0];
}

List<double> _warmth(double w) => [1, 0, 0, 0, w * 30, 0, 1, 0, 0, w * 6, 0, 0, 1, 0, -w * 30, 0, 0, 0, 1, 0];

List<double> _tint(double r, double g, double b) => [1, 0, 0, 0, r, 0, 1, 0, 0, g, 0, 0, 1, 0, b, 0, 0, 0, 1, 0];

List<double> _fade(double f) {
  final k = 1 - f * 0.25;
  return [k, 0, 0, 0, f * 40, 0, k, 0, 0, f * 40, 0, 0, k, 0, f * 40, 0, 0, 0, 1, 0];
}

/// a after b: the 4×5 colour matrices combined.
List<double> _mul(List<double> a, List<double> b) {
  final out = List<double>.filled(20, 0);
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 5; c++) {
      var v = 0.0;
      for (var k = 0; k < 4; k++) {
        v += a[r * 5 + k] * b[k * 5 + c];
      }
      if (c == 4) v += a[r * 5 + 4];
      out[r * 5 + c] = v;
    }
  }
  return out;
}

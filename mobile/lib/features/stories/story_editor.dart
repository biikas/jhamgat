import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:video_player/video_player.dart';

import '../../core/platform.dart' as platform;
import '../../core/api.dart';
import '../../core/bs.dart';
import '../../core/nepali_emoji.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'story_look.dart';
import 'story_share.dart';

const maxStoryVideoMs = 10000;
const _videoExt = ['.mp4', '.mov', '.3gp', '.webm', '.mkv', '.m4v'];
bool isVideoPath(String p) => _videoExt.any((e) => p.toLowerCase().endsWith(e));

/// Where a new story starts: gallery (several photos and videos), camera, or a text story.
Future<bool> startStory(BuildContext context) async {
  final how = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text('Add to your story', style: T.t2)),
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text('Shared for 24 hours, then it disappears.', style: T.cap)),
        _StartOption(Icons.photo_library_rounded, const Color(0xFF7A5AF8), 'Gallery', 'Up to 10 photos and videos', () => Navigator.pop(c, 'gallery')),
        _StartOption(Icons.photo_camera_rounded, C.community, 'Take a photo', 'Use the camera', () => Navigator.pop(c, 'photo')),
        _StartOption(Icons.videocam_rounded, const Color(0xFFFF6B3D), 'Record a video', 'Up to 10 seconds', () => Navigator.pop(c, 'video')),
        _StartOption(Icons.text_fields_rounded, C.accent, 'Text story', 'Words on a colourful background', () => Navigator.pop(c, 'text')),
        const Gap(12),
      ]),
    ),
  );
  if (how == null || !context.mounted) return false;
  final picker = ImagePicker();
  final drafts = <StoryDraft>[];
  try {
    switch (how) {
      case 'gallery':
        final list = await picker.pickMultipleMedia(limit: 10, maxWidth: 2400, imageQuality: 92);
        for (final x in list.take(10)) {
          drafts.add(StoryDraft(path: x.path, video: isVideoPath(x.path)));
        }
      case 'photo':
        final x = await picker.pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 92);
        if (x != null) drafts.add(StoryDraft(path: x.path));
      case 'video':
        final x = await picker.pickVideo(source: ImageSource.camera, maxDuration: const Duration(seconds: 10));
        if (x != null) drafts.add(StoryDraft(path: x.path, video: true));
      case 'text':
        drafts.add(StoryDraft.text());
    }
  } catch (e) {
    if (context.mounted) toast(context, 'Couldn\'t open that. Check that Jhamgat can use your camera and photos.');
    return false;
  }
  if (drafts.isEmpty || !context.mounted) return false;
  final ok = await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => StoryEditorScreen(drafts: drafts)));
  return ok == true;
}

class _StartOption extends StatelessWidget {
  const _StartOption(this.icon, this.color, this.title, this.subtitle, this.onTap);
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: IconBadge(icon, color: color, size: 42, filled: true),
        title: Text(title, style: T.body.copyWith(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle, style: T.cap),
        onTap: onTap,
      );
}

// ------------------------------------------------------------------ model

/// Text, emoji, stickers and the poll placed on a story. Position is a fraction of the canvas.
class StoryLayer {
  StoryLayer(this.kind, {this.text = '', this.pos = const Offset(0.5, 0.42), this.scale = 1, this.rotation = 0, this.color = Colors.white, this.font = 0, this.boxStyle = 0, this.align = TextAlign.center, this.sticker, this.options});
  final String kind; // text, emoji, sticker, chip, poll
  String text;
  Offset pos;
  double scale;
  double rotation;
  Color color;
  int font;
  int boxStyle; // text: 0 plain, 1 solid box, 2 soft box, 3 outline
  TextAlign align;
  NepaliSticker? sticker;
  List<String>? options; // poll answers
}

class _Stroke {
  _Stroke(this.color, this.width, this.brush);
  final Color color;
  final double width;
  final int brush; // 0 pen, 1 marker, 2 neon
  final points = <Offset>[]; // fractions of the canvas
}

class StoryDraft {
  StoryDraft({this.path, this.video = false}) : background = _backgrounds[0];
  StoryDraft.text()
      : path = null,
        video = false,
        background = _backgrounds[(DateTime.now().millisecond) % _backgrounds.length] {
    layers.add(StoryLayer('text', text: 'Tap to type', pos: const Offset(0.5, 0.45), scale: 1.25, font: 2));
  }

  String? path;
  final bool video;
  List<Color> background;
  final look = StoryLook();
  final layers = <StoryLayer>[];
  final _strokes = <_Stroke>[];
  // The photo's own position: pinch to zoom and move.
  double baseScale = 1;
  Offset baseOffset = Offset.zero; // fraction of the canvas
  int trimStartMs = 0;
  int videoMs = 0;
  int photoMs = 5000;

  bool get isText => path == null;
  int get playMs => video ? math.min(maxStoryVideoMs, math.max(500, videoMs - trimStartMs)) : photoMs;
  StoryLayer? get poll => layers.where((l) => l.kind == 'poll').firstOrNull;
  bool get hasOverlay => layers.any((l) => l.kind != 'poll') || _strokes.isNotEmpty;
}

const _backgrounds = <List<Color>>[
  [Color(0xFF7A5AF8), Color(0xFFE6399B)],
  [Color(0xFFFF9A3C), Color(0xFFE5174B)],
  [Color(0xFF0A8F78), Color(0xFF2F6BFF)],
  [Color(0xFF111827), Color(0xFF3A4255)],
  [Color(0xFFF5A300), Color(0xFF8E24AA)],
  [Color(0xFF14C79A), Color(0xFF8BEAC4)],
  [Color(0xFF1565C0), Color(0xFFE6F0FB)],
  [Color(0xFFC62828), Color(0xFFFAD2D7)],
  [Color(0xFF283593), Color(0xFF7A5AF8), Color(0xFFE6399B)],
  [Color(0xFFFFD54F), Color(0xFFFF6B3D)],
  [Color(0xFF000000), Color(0xFF000000)],
  [Color(0xFFFFFFFF), Color(0xFFF4F6FB)],
];

const _palette = <Color>[
  Colors.white, Colors.black, Color(0xFFE5174B), Color(0xFFFF6B3D), Color(0xFFF5A300), Color(0xFFFFEB3B),
  Color(0xFF12B76A), Color(0xFF14C79A), Color(0xFF2F6BFF), Color(0xFF7A5AF8), Color(0xFFE6399B), Color(0xFF8D6E63),
];

/// Story fonts. Mukta has Devanagari, so Nepali text looks right.
final _fonts = <(String, TextStyle Function(TextStyle))>[
  ('Classic', (s) => GoogleFonts.poppins(textStyle: s, fontWeight: FontWeight.w700)),
  ('नेपाली', (s) => GoogleFonts.mukta(textStyle: s, fontWeight: FontWeight.w800)),
  ('Strong', (s) => GoogleFonts.bebasNeue(textStyle: s, letterSpacing: 1.2)),
  ('Script', (s) => GoogleFonts.pacifico(textStyle: s)),
  ('Marker', (s) => GoogleFonts.permanentMarker(textStyle: s)),
  ('Type', (s) => GoogleFonts.courierPrime(textStyle: s, fontWeight: FontWeight.w700)),
  ('Elegant', (s) => GoogleFonts.playfairDisplay(textStyle: s, fontWeight: FontWeight.w700, fontStyle: FontStyle.italic)),
  ('Fun', (s) => GoogleFonts.lobster(textStyle: s)),
];

TextStyle storyFont(int i, TextStyle s) => _fonts[i.clamp(0, _fonts.length - 1)].$2(s);

// ------------------------------------------------------------------ editor

enum _Tool { none, draw, filters, adjust, trim, background }

class StoryEditorScreen extends StatefulWidget {
  const StoryEditorScreen({super.key, required this.drafts});
  final List<StoryDraft> drafts;

  @override
  State<StoryEditorScreen> createState() => _StoryEditorScreenState();
}

class _StoryEditorScreenState extends State<StoryEditorScreen> {
  late final drafts = [...widget.drafts];
  int index = 0;
  _Tool tool = _Tool.none;
  VideoPlayerController? video;
  final canvasKey = GlobalKey();
  final overlayKey = GlobalKey();
  final trashKey = GlobalKey();
  bool dragging = false;
  bool overTrash = false;
  bool exporting = false;
  bool posting = false;
  String postingLabel = '';
  // Drawing
  Color penColor = Colors.white;
  double penWidth = 6;
  int brush = 0;
  // Adjust
  String adjustKey = 'brightness';

  StoryDraft get d => drafts[index];

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _open();
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    video?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final old = video;
    video = null;
    await old?.dispose();
    if (!d.video) {
      if (mounted) setState(() {});
      return;
    }
    final v = platform.isWeb ? VideoPlayerController.networkUrl(Uri.parse(d.path!)) : VideoPlayerController.file(File(d.path!));
    try {
      await v.initialize();
    } catch (_) {
      v.dispose();
      if (mounted) toast(context, 'That video can\'t be played here. Try another one.');
      _remove(index);
      return;
    }
    d.videoMs = v.value.duration.inMilliseconds;
    await v.setLooping(false);
    await v.setVolume(d.look.muted ? 0 : 1);
    v.addListener(() {
      final p = v.value.position.inMilliseconds;
      if (p >= d.trimStartMs + d.playMs || (!v.value.isPlaying && v.value.isCompleted)) {
        v.seekTo(Duration(milliseconds: d.trimStartMs));
        v.play();
      }
    });
    await v.seekTo(Duration(milliseconds: d.trimStartMs));
    await v.play();
    if (!mounted) {
      v.dispose();
      return;
    }
    setState(() => video = v);
  }

  void _select(int i) {
    if (i == index) return;
    setState(() {
      index = i;
      tool = _Tool.none;
    });
    _open();
  }

  void _remove(int i) {
    if (drafts.length == 1) {
      Navigator.pop(context, false);
      return;
    }
    setState(() {
      drafts.removeAt(i);
      index = index.clamp(0, drafts.length - 1);
    });
    _open();
  }

  // ---------------------------------------------------------------- tools

  Future<void> _crop() async {
    if (d.path == null || d.video || platform.isWeb) return;
    final out = await ImageCropper().cropImage(sourcePath: d.path!, compressQuality: 95, uiSettings: [
      AndroidUiSettings(toolbarTitle: 'Crop & rotate', toolbarColor: Colors.black, toolbarWidgetColor: Colors.white, activeControlsWidgetColor: C.community, lockAspectRatio: false),
    ]);
    if (out == null || !mounted) return;
    imageCache.evict(platform.localImageProvider(d.path!));
    setState(() {
      d.path = out.path;
      d.baseScale = 1;
      d.baseOffset = Offset.zero;
    });
  }

  Future<void> _addText([StoryLayer? editing]) async {
    final r = await Navigator.of(context).push<StoryLayer?>(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black54,
      pageBuilder: (_, _, _) => _TextEditor(layer: editing),
    ));
    if (!mounted) return;
    setState(() {
      if (r == null) return;
      if (editing == null) {
        d.layers.add(r);
      } else if (r.text.trim().isEmpty) {
        d.layers.remove(editing);
      }
    });
  }

  Future<void> _addSticker() async {
    final r = await showModalBottomSheet<StoryLayer>(
      context: context,
      backgroundColor: const Color(0xFF15171C),
      isScrollControlled: true,
      builder: (c) => _StickerSheet(onPlace: () => Navigator.pop(c, StoryLayer('chip', text: '📍 '))),
    );
    if (r == null || !mounted) return;
    if (r.kind == 'chip' && r.text == '📍 ') {
      final place = await askText(context, title: 'Where are you?', hint: 'e.g. Thamel, Kathmandu', action: 'Add', maxLines: 1);
      if (place == null || place.trim().isEmpty || !mounted) return;
      r.text = '📍 ${place.trim()}';
    }
    if (r.kind == 'poll') {
      d.layers.removeWhere((l) => l.kind == 'poll');
    } else {
      r.pos = Offset(0.5, (0.3 + 0.1 * (d.layers.length % 5)).clamp(0.1, 0.8));
    }
    setState(() => d.layers.add(r));
  }

  void _undoDraw() {
    if (d._strokes.isNotEmpty) setState(() => d._strokes.removeLast());
  }

  // ---------------------------------------------------------------- share

  Future<void> _next() async {
    video?.pause();
    final choice = await showStoryShareSheet(context, count: drafts.length);
    if (choice == null || !mounted) {
      video?.play();
      return;
    }
    await _post(choice);
  }

  Future<void> _post(StoryAudienceChoice choice) async {
    final api = apiOf(context);
    setState(() {
      posting = true;
      postingLabel = 'Preparing…';
    });
    try {
      final items = <Map<String, dynamic>>[];
      for (var i = 0; i < drafts.length; i++) {
        final label = drafts.length == 1 ? '' : ' ${i + 1} of ${drafts.length}';
        if (index != i) {
          index = i;
          tool = _Tool.none;
          await _open();
        }
        setState(() {
          exporting = true;
          postingLabel = 'Preparing$label…';
        });
        final it = d;
        if (!mounted) return;
        if (it.path != null && !it.video) await precacheImage(platform.localImageProvider(it.path!), context);
        await WidgetsBinding.instance.endOfFrame;
        await Future.delayed(const Duration(milliseconds: 60));
        final stickers = it.poll == null
            ? null
            : jsonEncode([
                {'type': 'poll', 'question': it.poll!.text, 'options': it.poll!.options, 'x': _r(it.poll!.pos.dx), 'y': _r(it.poll!.pos.dy), 'scale': _r(it.poll!.scale)}
              ]);
        if (it.video) {
          int? overlayId;
          if (it.hasOverlay) {
            final png = await _capture(overlayKey, png: true);
            final f = await platform.writeTemp(png, 'story_overlay_${DateTime.now().microsecondsSinceEpoch}.png', mime: 'image/png');
            setState(() => postingLabel = 'Uploading$label…');
            overlayId = (await api.upload('/api/files', f, {'purpose': 'STORY_IMAGE'}, contentType: 'image/png'))['id'];
          }
          setState(() => exporting = false);
          final size = await platform.pathLength(it.path!);
          if (size > 50 * 1024 * 1024) throw ApiError(413, 'FILE_TOO_LARGE', 'That video is too big. Choose a shorter clip (up to 50 MB).');
          final up = await api.upload('/api/files', it.path!, {'purpose': 'STORY_VIDEO'}, contentType: _videoType(it.path!),
              onProgress: (p) => setState(() => postingLabel = 'Uploading video$label · ${(p * 100).round()}%'));
          items.add({
            'mediaType': 'VIDEO', 'fileId': up['id'], 'overlayFileId': overlayId, 'trimStartMs': it.trimStartMs, 'durationMs': it.playMs,
            'style': it.look.toJson(), 'stickers': stickers,
          });
        } else {
          final jpg = await _capture(canvasKey);
          setState(() => exporting = false);
          final f = await platform.writeTemp(jpg, 'story_${DateTime.now().microsecondsSinceEpoch}.jpg', mime: 'image/jpeg');
          final up = await api.upload('/api/files', f, {'purpose': 'STORY_IMAGE'}, contentType: 'image/jpeg',
              onProgress: (p) => setState(() => postingLabel = 'Uploading$label · ${(p * 100).round()}%'));
          items.add({'mediaType': 'PHOTO', 'fileId': up['id'], 'durationMs': it.photoMs, 'stickers': stickers});
        }
      }
      setState(() => postingLabel = 'Sharing…');
      await api.post('/api/stories', {'items': items, 'audience': choice.audience, 'audienceIds': choice.ids, 'allowReplies': choice.allowReplies});
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      toast(context, drafts.length == 1 ? 'Added to your story' : '${drafts.length} added to your story');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        posting = false;
        exporting = false;
      });
      showErr(context, e);
      video?.play();
    }
  }

  static double _r(double v) => (v * 1000).roundToDouble() / 1000;

  static String _videoType(String p) {
    final l = p.toLowerCase();
    if (l.endsWith('.mov')) return 'video/quicktime';
    if (l.endsWith('.3gp')) return 'video/3gpp';
    if (l.endsWith('.webm')) return 'video/webm';
    return 'video/mp4';
  }

  /// The canvas as a 1080 × 1920 picture: a JPEG for photos, a transparent PNG for a video's overlay.
  Future<Uint8List> _capture(GlobalKey key, {bool png = false}) async {
    final box = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final ratio = 1080 / box.size.width;
    final image = await box.toImage(pixelRatio: ratio);
    if (png) {
      final b = await image.toByteData(format: ui.ImageByteFormat.png);
      return b!.buffer.asUint8List();
    }
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return compute(_encodeJpg, (raw!.buffer.asUint8List(), image.width, image.height));
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return PopScope(
      canPop: !posting,
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          Column(children: [
            SizedBox(height: pad.top + 60),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: ClipRRect(borderRadius: BorderRadius.circular(18), child: LayoutBuilder(builder: (c, box) => _canvas(box.biggest))),
                ),
              ),
            ),
            _bottom(),
            SizedBox(height: pad.bottom + 6),
          ]),
          if (!posting) Positioned(top: pad.top + 10, left: 10, right: 10, child: _topBar()),
          if (dragging)
            Positioned(
              left: 0,
              right: 0,
              bottom: pad.bottom + 150,
              child: Center(
                child: AnimatedContainer(
                  key: trashKey,
                  duration: const Duration(milliseconds: 150),
                  width: overTrash ? 64 : 52,
                  height: overTrash ? 64 : 52,
                  decoration: BoxDecoration(color: overTrash ? C.err : Colors.black54, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: const Icon(Icons.delete_rounded, color: Colors.white),
                ),
              ),
            ),
          if (posting)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.6),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(color: Colors.white),
                    const Gap(14),
                    Text(postingLabel, style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _canvas(Size size) {
    final it = d;
    Widget base;
    if (it.isText) {
      base = DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: it.background)));
    } else if (it.video) {
      final v = video;
      base = ColoredBox(
        color: Colors.black,
        child: v == null || !v.value.isInitialized
            ? const Center(child: CircularProgressIndicator(color: Colors.white))
            : LookLayer(look: it.look, child: Center(child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))),
      );
    } else {
      final file = platform.localImageProvider(it.path!);
      base = Stack(fit: StackFit.expand, children: [
        // The photo, blurred, fills the space around it.
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.mirror),
          child: Image(image: file, fit: BoxFit.cover, color: Colors.black.withValues(alpha: 0.18), colorBlendMode: BlendMode.darken),
        ),
        GestureDetector(
          onScaleStart: tool == _Tool.draw ? null : (s) => _baseStart = (it.baseScale, it.baseOffset),
          onScaleUpdate: tool == _Tool.draw
              ? null
              : (s) => setState(() {
                    it.baseScale = (_baseStart.$1 * s.scale).clamp(0.5, 4.0);
                    it.baseOffset += Offset(s.focalPointDelta.dx / size.width, s.focalPointDelta.dy / size.height);
                  }),
          child: Transform.translate(
            offset: Offset(it.baseOffset.dx * size.width, it.baseOffset.dy * size.height),
            child: Transform.scale(scale: it.baseScale, child: LookLayer(look: it.look, child: Image(image: file, fit: BoxFit.contain, width: size.width, height: size.height))),
          ),
        ),
      ]);
    }
    final overlay = Stack(fit: StackFit.expand, children: [
      IgnorePointer(ignoring: tool != _Tool.draw, child: _DrawPad(draft: it, color: penColor, width: penWidth, brush: brush, enabled: tool == _Tool.draw, onChanged: () => setState(() {}))),
      for (final l in it.layers.where((l) => l.kind != 'poll')) _placed(l, size),
    ]);
    return Stack(fit: StackFit.expand, children: [
      // Photos: everything in one picture. Videos: the overlay is its own transparent picture.
      RepaintBoundary(
        key: canvasKey,
        child: Stack(fit: StackFit.expand, children: [
          base,
          RepaintBoundary(key: overlayKey, child: overlay),
        ]),
      ),
      // The poll stays interactive, so it's never baked into the picture.
      if (it.poll != null) _placed(it.poll!, size),
    ]);
  }

  (double, Offset) _baseStart = (1, Offset.zero);

  Widget _placed(StoryLayer l, Size size) {
    return _LayerHandle(
      key: ObjectKey(l),
      layer: l,
      canvas: size,
      enabled: tool != _Tool.draw && !posting,
      onTap: l.kind == 'text' ? () => _addText(l) : l.kind == 'chip' ? () => setState(() => _cycleChip(l)) : null,
      onDrag: (global) {
        final box = trashKey.currentContext?.findRenderObject() as RenderBox?;
        final over = box != null && (box.localToGlobal(box.size.center(Offset.zero)) - global).distance < 60;
        if (!dragging || over != overTrash) {
          setState(() {
            dragging = true;
            overTrash = over;
          });
        }
      },
      onDragEnd: () {
        setState(() {
          if (overTrash) {
            HapticFeedback.mediumImpact();
            d.layers.remove(l);
          }
          dragging = false;
          overTrash = false;
        });
      },
      onChanged: () => setState(() {}),
      child: StoryLayerView(layer: l),
    );
  }

  /// Date and time chips switch style on tap: Nepali date, English date, time.
  void _cycleChip(StoryLayer l) {
    final now = DateTime.now();
    if (l.text.startsWith('🗓')) {
      final variants = dateChipVariants(now);
      final i = variants.indexOf(l.text);
      l.text = variants[(i + 1) % variants.length];
    } else if (l.text.startsWith('📍')) {
      l.color = _palette[(_palette.indexOf(l.color) + 1) % _palette.length];
    }
  }

  Widget _topBar() {
    Widget btn(IconData icon, String tip, VoidCallback onTap, {bool on = false}) => Padding(
          padding: const EdgeInsets.only(left: 6),
          child: IconButton(
            tooltip: tip,
            onPressed: onTap,
            style: IconButton.styleFrom(backgroundColor: on ? Colors.white : Colors.black.withValues(alpha: 0.45)),
            icon: Icon(icon, color: on ? Colors.black : Colors.white, size: 22),
          ),
        );
    return Row(children: [
      IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.pop(context, false),
        style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.45)),
        icon: const Icon(Icons.close_rounded, color: Colors.white),
      ),
      const Spacer(),
      if (tool == _Tool.draw) ...[
        btn(Icons.undo_rounded, 'Undo', _undoDraw),
        btn(Icons.check_rounded, 'Done', () => setState(() => tool = _Tool.none), on: true),
      ] else ...[
        btn(Icons.text_fields_rounded, 'Text', () => _addText()),
        btn(Icons.emoji_emotions_rounded, 'Stickers', _addSticker),
        btn(Icons.brush_rounded, 'Draw', () => setState(() => tool = _Tool.draw)),
        if (!d.isText && !d.video) btn(Icons.crop_rotate_rounded, 'Crop & rotate', _crop),
        if (d.video) btn(d.look.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, d.look.muted ? 'Sound off' : 'Sound on', () {
          setState(() => d.look.muted = !d.look.muted);
          video?.setVolume(d.look.muted ? 0 : 1);
        }),
      ],
    ]);
  }

  Widget _bottom() {
    final tabs = <(_Tool, IconData, String)>[
      if (d.isText) (_Tool.background, Icons.palette_rounded, 'Colours'),
      if (!d.isText) (_Tool.filters, Icons.auto_awesome_rounded, 'Filters'),
      if (!d.isText) (_Tool.adjust, Icons.tune_rounded, 'Adjust'),
      if (d.video) (_Tool.trim, Icons.content_cut_rounded, 'Trim'),
    ];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedSize(duration: const Duration(milliseconds: 180), child: _toolPanel()),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          for (final t in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _Chip(icon: t.$2, label: t.$3, on: tool == t.$1, onTap: () => setState(() => tool = tool == t.$1 ? _Tool.none : t.$1)),
            ),
          const Spacer(),
          FilledButton.icon(
            onPressed: posting ? null : _next,
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(drafts.length == 1 ? 'Next' : 'Next · ${drafts.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
      if (drafts.length > 1)
        SizedBox(
          height: 66,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 8, 12, 0), children: [
            for (var i = 0; i < drafts.length; i++)
              GestureDetector(
                onTap: () => _select(i),
                onLongPress: () async {
                  if (await confirmDialog(context, title: 'Remove this one?', body: 'It won\'t be added to your story.', confirm: 'Remove')) _remove(i);
                },
                child: Container(
                  width: 36,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: i == index ? Colors.white : Colors.transparent, width: 2),
                    color: Colors.white12,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: drafts[i].video || drafts[i].path == null
                      ? Icon(drafts[i].video ? Icons.videocam_rounded : Icons.text_fields_rounded, color: Colors.white70, size: 18)
                      : platform.localImage(drafts[i].path!, fit: BoxFit.cover, cacheWidth: 80),
                ),
              ),
          ]),
        ),
    ]);
  }

  Widget _toolPanel() {
    switch (tool) {
      case _Tool.draw:
        return _drawPanel();
      case _Tool.filters:
        return SizedBox(
          height: 104,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), children: [
            for (final f in StoryFilter.all)
              GestureDetector(
                onTap: () => setState(() => d.look.filter = f.key),
                child: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Column(children: [
                    Container(
                      width: 58,
                      height: 66,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: d.look.filter == f.key ? Colors.white : Colors.transparent, width: 2)),
                      clipBehavior: Clip.antiAlias,
                      child: ColorFiltered(
                        colorFilter: ColorFilter.matrix(f.matrix),
                        child: d.video
                            ? DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.orange.shade300, Colors.teal.shade400, Colors.indigo.shade400])))
                            : platform.localImage(d.path!, fit: BoxFit.cover, cacheWidth: 120),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(f.label, style: T.cap.copyWith(color: d.look.filter == f.key ? Colors.white : Colors.white60, fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
          ]),
        );
      case _Tool.adjust:
        final adj = <(String, String, IconData, double, double)>[
          ('brightness', 'Light', Icons.wb_sunny_rounded, -1, 1),
          ('contrast', 'Contrast', Icons.contrast_rounded, -1, 1),
          ('saturation', 'Colour', Icons.water_drop_rounded, -1, 1),
          ('warmth', 'Warmth', Icons.thermostat_rounded, -1, 1),
          ('fade', 'Fade', Icons.blur_on_rounded, 0, 1),
          ('vignette', 'Vignette', Icons.vignette_rounded, 0, 1),
        ];
        final cur = adj.firstWhere((a) => a.$1 == adjustKey);
        double get(String k) => switch (k) {
              'brightness' => d.look.brightness,
              'contrast' => d.look.contrast,
              'saturation' => d.look.saturation,
              'warmth' => d.look.warmth,
              'fade' => d.look.fade,
              _ => d.look.vignette,
            };
        void set(String k, double v) => switch (k) {
              'brightness' => d.look.brightness = v,
              'contrast' => d.look.contrast = v,
              'saturation' => d.look.saturation = v,
              'warmth' => d.look.warmth = v,
              'fade' => d.look.fade = v,
              _ => d.look.vignette = v,
            };
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Icon(cur.$3, color: Colors.white, size: 18),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(activeTrackColor: Colors.white, inactiveTrackColor: Colors.white24, thumbColor: Colors.white, overlayShape: SliderComponentShape.noOverlay),
                  child: Slider(value: get(adjustKey), min: cur.$4, max: cur.$5, onChanged: (v) => setState(() => set(adjustKey, (v * 100).round() / 100))),
                ),
              ),
              SizedBox(width: 34, child: Text('${(get(adjustKey) * 100).round()}', textAlign: TextAlign.end, style: T.cap.copyWith(color: Colors.white))),
            ]),
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _Chip(icon: Icons.auto_fix_high_rounded, label: 'Auto', on: false, onTap: () => setState(() => d.look.autoEnhance())),
                const SizedBox(width: 6),
                for (final a in adj) ...[
                  _Chip(icon: a.$3, label: a.$2, on: adjustKey == a.$1, dot: get(a.$1) != 0, onTap: () => setState(() => adjustKey = a.$1)),
                  const SizedBox(width: 6),
                ],
                _Chip(icon: Icons.restart_alt_rounded, label: 'Reset', on: false, onTap: () => setState(() {
                  final f = d.look.filter;
                  final m = d.look.muted;
                  d.look
                    ..brightness = 0
                    ..contrast = 0
                    ..saturation = 0
                    ..warmth = 0
                    ..fade = 0
                    ..vignette = 0
                    ..filter = f
                    ..muted = m;
                })),
              ]),
            ),
          ]),
        );
      case _Tool.trim:
        final total = d.videoMs;
        final maxStart = math.max(0, total - maxStoryVideoMs);
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              total <= maxStoryVideoMs
                  ? 'The whole video plays (${(total / 1000).toStringAsFixed(1)} s).'
                  : 'Slide to choose the 10 seconds to share · from ${_sec(d.trimStartMs)} to ${_sec(d.trimStartMs + d.playMs)}',
              style: T.cap.copyWith(color: Colors.white70),
            ),
            if (maxStart > 0)
              SliderTheme(
                data: SliderTheme.of(context).copyWith(activeTrackColor: C.community, inactiveTrackColor: Colors.white24, thumbColor: Colors.white),
                child: Slider(
                  value: d.trimStartMs.toDouble().clamp(0, maxStart.toDouble()),
                  max: maxStart.toDouble(),
                  onChanged: (v) => setState(() => d.trimStartMs = v.round()),
                  onChangeEnd: (v) => video?.seekTo(Duration(milliseconds: d.trimStartMs)),
                ),
              ),
          ]),
        );
      case _Tool.background:
        return SizedBox(
          height: 56,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), children: [
            for (final g in _backgrounds)
              GestureDetector(
                onTap: () => setState(() => d.background = g),
                child: Container(
                  width: 40,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: g.length == 1 ? [g[0], g[0]] : g),
                    border: Border.all(color: identical(d.background, g) ? Colors.white : Colors.white24, width: 2.5),
                  ),
                ),
              ),
          ]),
        );
      case _Tool.none:
        return const SizedBox(width: double.infinity);
    }
  }

  static String _sec(int ms) => '${(ms / 1000).toStringAsFixed(1)} s';

  Widget _drawPanel() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            for (final b in [(0, Icons.edit_rounded, 'Pen'), (1, Icons.format_paint_rounded, 'Marker'), (2, Icons.flare_rounded, 'Neon')]) ...[
              _Chip(icon: b.$2, label: b.$3, on: brush == b.$1, onTap: () => setState(() => brush = b.$1)),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(activeTrackColor: Colors.white, inactiveTrackColor: Colors.white24, thumbColor: penColor, overlayShape: SliderComponentShape.noOverlay),
                child: Slider(value: penWidth, min: 2, max: 22, onChanged: (v) => setState(() => penWidth = v)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          _ColorRow(selected: penColor, onPick: (c) => setState(() => penColor = c)),
        ]),
      );
}

Uint8List _encodeJpg((Uint8List, int, int) a) {
  final image = img.Image.fromBytes(width: a.$2, height: a.$3, bytes: a.$1.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
  return Uint8List.fromList(img.encodeJpg(image, quality: 88));
}

/// Date chips: the Nepali date in Devanagari, the Nepali date in English letters, and the time.
List<String> dateChipVariants(DateTime now) {
  String nep;
  try {
    nep = NepaliDateFormat('d MMMM yyyy, EEE', Language.nepali).format(now.toNepaliDateTime());
  } catch (_) {
    nep = bsDate(now, withYear: true);
  }
  return ['🗓 $nep', '🗓 ${bsDate(now, withYear: true)} · ${bsWeekday(now)}', '🗓 ${DateFormat('h:mm a · d MMM').format(now)}'];
}

// ------------------------------------------------------------------ layers

/// How a layer looks, in the editor and in the viewer.
class StoryLayerView extends StatelessWidget {
  const StoryLayerView({super.key, required this.layer, this.pollChild});
  final StoryLayer layer;
  final Widget? pollChild;

  @override
  Widget build(BuildContext context) {
    final l = layer;
    switch (l.kind) {
      case 'emoji':
        return Text(l.text, style: const TextStyle(fontSize: 72));
      case 'sticker':
        return StickerArt(l.sticker!, size: 150);
      case 'chip':
        final dark = l.color.computeLuminance() > 0.6;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: l.color, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 3))]),
          child: Text(l.text, style: GoogleFonts.mukta(textStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: dark ? Colors.black : Colors.white, height: 1.1))),
        );
      case 'poll':
        return pollChild ?? PollCard(question: l.text, options: l.options ?? const []);
      default:
        final base = storyFont(l.font, TextStyle(fontSize: 30, height: 1.2, color: l.color));
        final bg = l.boxStyle == 1 ? l.color : l.boxStyle == 2 ? Colors.black.withValues(alpha: 0.42) : null;
        final fg = l.boxStyle == 1 ? (l.color.computeLuminance() > 0.6 ? Colors.black : Colors.white) : l.color;
        var style = base.copyWith(color: fg, shadows: l.boxStyle == 0 ? const [Shadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 2))] : null);
        Widget t = Text(l.text, textAlign: l.align, style: style);
        if (l.boxStyle == 3) {
          t = Stack(children: [
            Text(l.text, textAlign: l.align, style: style.copyWith(foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = l.color.computeLuminance() > 0.5 ? Colors.black : Colors.white, color: null)),
            Text(l.text, textAlign: l.align, style: style),
          ]);
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: bg == null ? t : Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)), child: t),
        );
    }
  }
}

/// A poll on a story. In the viewer it's tappable and shows the results after answering.
class PollCard extends StatelessWidget {
  const PollCard({super.key, required this.question, required this.options, this.myVote, this.counts, this.onVote});
  final String question;
  final List<String> options;
  final int? myVote;
  final List<int>? counts;
  final void Function(int)? onVote;

  @override
  Widget build(BuildContext context) {
    final total = counts?.fold<int>(0, (a, b) => a + b) ?? 0;
    final showResults = counts != null && (myVote != null || onVote == null);
    return Container(
      width: 250,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 5))]),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(question.isEmpty ? 'Ask a question' : question, textAlign: TextAlign.center, style: GoogleFonts.mukta(textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: C.text, height: 1.15))),
        const SizedBox(height: 8),
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: GestureDetector(
              onTap: onVote == null ? null : () => onVote!(i),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(children: [
                  Container(height: 40, color: C.neutralBg),
                  if (showResults)
                    FractionallySizedBox(
                      widthFactor: total == 0 ? 0 : counts![i] / total,
                      child: Container(height: 40, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF7A5AF8), Color(0xFFE6399B)]))),
                    ),
                  SizedBox(
                    height: 40,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(children: [
                        if (myVote == i) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.check_circle_rounded, size: 16, color: C.text)),
                        Expanded(child: Text(options[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.mukta(textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: C.text)))),
                        if (showResults) Text(total == 0 ? '0%' : '${(counts![i] * 100 / total).round()}%', style: const TextStyle(fontWeight: FontWeight.w800, color: C.text)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        if (showResults)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text('$total ${total == 1 ? 'vote' : 'votes'}', textAlign: TextAlign.center, style: T.cap.copyWith(fontSize: 12))),
      ]),
    );
  }
}

/// Move with one finger, pinch to resize, twist to rotate. Drag onto the bin to delete.
class _LayerHandle extends StatefulWidget {
  const _LayerHandle({super.key, required this.layer, required this.canvas, required this.child, required this.enabled, this.onTap, required this.onDrag, required this.onDragEnd, required this.onChanged});
  final StoryLayer layer;
  final Size canvas;
  final Widget child;
  final bool enabled;
  final VoidCallback? onTap;
  final void Function(Offset global) onDrag;
  final VoidCallback onDragEnd;
  final VoidCallback onChanged;

  @override
  State<_LayerHandle> createState() => _LayerHandleState();
}

class _LayerHandleState extends State<_LayerHandle> {
  double _s0 = 1, _r0 = 0;

  @override
  Widget build(BuildContext context) {
    final l = widget.layer;
    return Positioned(
      left: l.pos.dx * widget.canvas.width,
      top: l.pos.dy * widget.canvas.height,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: IgnorePointer(
          ignoring: !widget.enabled,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onTap,
            onScaleStart: (s) {
              _s0 = l.scale;
              _r0 = l.rotation;
            },
            onScaleUpdate: (s) {
              l.pos += Offset(s.focalPointDelta.dx / widget.canvas.width, s.focalPointDelta.dy / widget.canvas.height);
              l.pos = Offset(l.pos.dx.clamp(0.02, 0.98), l.pos.dy.clamp(0.02, 0.98));
              if (s.pointerCount > 1) {
                l.scale = (_s0 * s.scale).clamp(0.3, 5.0);
                l.rotation = _r0 + s.rotation;
              }
              widget.onDrag(s.focalPoint);
              widget.onChanged();
            },
            onScaleEnd: (_) => widget.onDragEnd(),
            child: Transform.rotate(angle: l.rotation, child: Transform.scale(scale: l.scale, child: widget.child)),
          ),
        ),
      ),
    );
  }
}

class _DrawPad extends StatelessWidget {
  const _DrawPad({required this.draft, required this.color, required this.width, required this.brush, required this.enabled, required this.onChanged});
  final StoryDraft draft;
  final Color color;
  final double width;
  final int brush;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (c, box) {
        Offset frac(Offset p) => Offset(p.dx / box.maxWidth, p.dy / box.maxHeight);
        return GestureDetector(
          onPanStart: enabled
              ? (e) {
                  draft._strokes.add(_Stroke(color, width, brush)..points.add(frac(e.localPosition)));
                  onChanged();
                }
              : null,
          onPanUpdate: enabled
              ? (e) {
                  draft._strokes.last.points.add(frac(e.localPosition));
                  onChanged();
                }
              : null,
          child: CustomPaint(painter: _StrokePainter(draft._strokes), size: Size.infinite),
        );
      });
}

class _StrokePainter extends CustomPainter {
  _StrokePainter(this.strokes);
  final List<_Stroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      final path = Path()..moveTo(s.points.first.dx * size.width, s.points.first.dy * size.height);
      for (final p in s.points.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      if (s.points.length == 1) path.lineTo(s.points.first.dx * size.width + 0.1, s.points.first.dy * size.height);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      switch (s.brush) {
        case 1:
          canvas.drawPath(path, paint..color = s.color.withValues(alpha: 0.55)..strokeWidth = s.width * 2.4..strokeCap = StrokeCap.square);
        case 2:
          canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = s.color..strokeWidth = s.width * 2..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
          canvas.drawPath(path, paint..color = Colors.white..strokeWidth = s.width * 0.6);
        default:
          canvas.drawPath(path, paint..color = s.color..strokeWidth = s.width);
      }
    }
  }

  @override
  bool shouldRepaint(_StrokePainter old) => true;
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.on, required this.onTap, this.dot = false});
  final IconData icon;
  final String label;
  final bool on;
  final bool dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(color: on ? Colors.white : Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: on ? Colors.black : Colors.white),
            const SizedBox(width: 5),
            Text(label, style: T.cap.copyWith(color: on ? Colors.black : Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
            if (dot) ...[const SizedBox(width: 4), Container(width: 5, height: 5, decoration: BoxDecoration(color: on ? Colors.black : C.mint, shape: BoxShape.circle))],
          ]),
        ),
      );
}

class _ColorRow extends StatelessWidget {
  const _ColorRow({required this.selected, required this.onPick});
  final Color selected;
  final void Function(Color) onPick;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 30,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final c in _palette)
            GestureDetector(
              onTap: () => onPick(c),
              child: Container(
                width: 28,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: c == selected ? Colors.white : Colors.white38, width: c == selected ? 3 : 1.5)),
              ),
            ),
        ]),
      );
}

// ------------------------------------------------------------------ text editor

class _TextEditor extends StatefulWidget {
  const _TextEditor({this.layer});
  final StoryLayer? layer;

  @override
  State<_TextEditor> createState() => _TextEditorState();
}

class _TextEditorState extends State<_TextEditor> {
  late final StoryLayer l = widget.layer ?? StoryLayer('text');
  late final ctl = TextEditingController(text: widget.layer?.text == 'Tap to type' ? '' : widget.layer?.text ?? '');

  void _done() {
    l.text = ctl.text.trim();
    Navigator.pop(context, l.text.isEmpty && widget.layer == null ? null : l);
  }

  @override
  Widget build(BuildContext context) {
    final preview = StoryLayer('text', text: ctl.text, color: l.color, font: l.font, boxStyle: l.boxStyle, align: l.align);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _done();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(
                tooltip: 'Alignment',
                onPressed: () => setState(() => l.align = l.align == TextAlign.center ? TextAlign.left : l.align == TextAlign.left ? TextAlign.right : TextAlign.center),
                icon: Icon(l.align == TextAlign.center ? Icons.format_align_center_rounded : l.align == TextAlign.left ? Icons.format_align_left_rounded : Icons.format_align_right_rounded, color: Colors.white),
              ),
              IconButton(
                tooltip: 'Text style',
                onPressed: () => setState(() => l.boxStyle = (l.boxStyle + 1) % 4),
                icon: Icon([Icons.text_format_rounded, Icons.format_color_fill_rounded, Icons.layers_rounded, Icons.border_color_rounded][l.boxStyle], color: Colors.white),
              ),
              const Spacer(),
              TextButton(onPressed: _done, child: Text('Done', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17))),
            ]),
            Expanded(
              child: Center(
                child: Stack(alignment: Alignment.center, children: [
                  IgnorePointer(child: Opacity(opacity: ctl.text.isEmpty ? 0 : 1, child: StoryLayerView(layer: preview))),
                  // The real field sits on top, invisible, so the keyboard and cursor work as usual.
                  SizedBox(
                    width: 300,
                    child: TextField(
                      controller: ctl,
                      autofocus: true,
                      maxLines: null,
                      maxLength: 300,
                      textAlign: l.align,
                      cursorColor: Colors.white,
                      onChanged: (_) => setState(() {}),
                      style: storyFont(l.font, const TextStyle(fontSize: 30, height: 1.2, color: Colors.transparent)),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        counterText: '',
                        hintText: 'Type something…',
                        hintStyle: storyFont(l.font, const TextStyle(fontSize: 30, color: Colors.white54)),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                for (var i = 0; i < _fonts.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => l.font = i),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: l.font == i ? Colors.white : Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
                      child: Text(_fonts[i].$1, style: storyFont(i, TextStyle(fontSize: 15, color: l.font == i ? Colors.black : Colors.white))),
                    ),
                  ),
              ]),
            ),
            Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), child: _ColorRow(selected: l.color, onPick: (c) => setState(() => l.color = c))),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ stickers

class _StickerSheet extends StatefulWidget {
  const _StickerSheet({required this.onPlace});
  final VoidCallback onPlace;

  @override
  State<_StickerSheet> createState() => _StickerSheetState();
}

class _StickerSheetState extends State<_StickerSheet> {
  int tab = 0;

  Future<void> _poll() async {
    final r = await showDialog<StoryLayer>(context: context, builder: (_) => const _PollDialog());
    if (r != null && mounted) Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final special = <(String, String, VoidCallback)>[
      ('📊', 'Poll', _poll),
      ('🗓', 'Date', () => Navigator.pop(context, StoryLayer('chip', text: dateChipVariants(now).first, color: Colors.white))),
      ('🕘', 'Time', () => Navigator.pop(context, StoryLayer('chip', text: '🕘 ${DateFormat('h:mm a').format(now)}', color: const Color(0xFFFFEB3B)))),
      ('📍', 'Place', widget.onPlace),
      ('💸', 'Kasle tirne?', () => Navigator.pop(context, StoryLayer('poll', text: 'Kasle tirne? 💸', options: ['Ma 🙋', 'Timi 👉'], pos: const Offset(0.5, 0.62)))),
      ('🍽️', 'Bill split', () => Navigator.pop(context, StoryLayer('chip', text: '🧾 Split on Jhamgat', color: C.accent))),
    ];
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(children: [
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in special)
                GestureDetector(
                  onTap: s.$3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
                    child: Text('${s.$1} ${s.$2}', style: T.cap.copyWith(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                  ),
                ),
            ]),
          ),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (var i = 0; i <= nepaliEmoji.length; i++)
                GestureDetector(
                  onTap: () => setState(() => tab = i),
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tab == i ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(20)),
                    child: Text(i == 0 ? '🇳🇵 Stickers' : '${nepaliEmoji[i - 1].$1} ${nepaliEmoji[i - 1].$2}',
                        style: T.cap.copyWith(color: tab == i ? Colors.black : Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: tab == 0
                ? GridView.count(
                    crossAxisCount: 3,
                    padding: const EdgeInsets.all(12),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    children: [
                      for (final s in NepaliSticker.all)
                        GestureDetector(onTap: () => Navigator.pop(context, StoryLayer('sticker', sticker: s, scale: 0.9)), child: FittedBox(child: StickerArt(s, size: 110))),
                    ],
                  )
                : GridView.count(
                    crossAxisCount: 6,
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final e in nepaliEmoji[tab - 1].$3)
                        GestureDetector(onTap: () => Navigator.pop(context, StoryLayer('emoji', text: e)), child: Center(child: Text(e, style: const TextStyle(fontSize: 34)))),
                    ],
                  ),
          ),
        ]),
      ),
    );
  }
}

class _PollDialog extends StatefulWidget {
  const _PollDialog();

  @override
  State<_PollDialog> createState() => _PollDialogState();
}

class _PollDialogState extends State<_PollDialog> {
  final q = TextEditingController();
  final opts = [TextEditingController(text: 'Yes 👍'), TextEditingController(text: 'No 👎')];

  @override
  Widget build(BuildContext context) {
    final ok = opts.where((o) => o.text.trim().isNotEmpty).length >= 2;
    return AlertDialog(
      title: const Text('Poll'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Wrap(spacing: 6, children: [
            for (final t in [
              ('Jaane? 🏔️', ['Jaane 🙌', 'Najaane 🙅']),
              ('Momo or chowmein?', ['Momo 🥟', 'Chowmein 🍜']),
              ('Which day works?', ['Saturday', 'Sunday']),
            ])
              ActionChip(
                label: Text(t.$1, style: T.cap),
                onPressed: () => setState(() {
                  q.text = t.$1;
                  for (var i = 0; i < 2; i++) {
                    opts[i].text = t.$2[i];
                  }
                }),
              ),
          ]),
          const Gap(8),
          TextField(controller: q, maxLength: 120, decoration: const InputDecoration(labelText: 'Question', hintText: 'e.g. Dashain trip, kata jaane?'), onChanged: (_) => setState(() {})),
          for (var i = 0; i < opts.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                controller: opts[i],
                maxLength: 40,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Answer ${i + 1}',
                  counterText: '',
                  suffixIcon: opts.length > 2 ? IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => opts.removeAt(i))) : null,
                ),
              ),
            ),
          if (opts.length < 4) Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() => opts.add(TextEditingController())), icon: const Icon(Icons.add_rounded), label: const Text('Add answer'))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: !ok ? null : () => Navigator.pop(context, StoryLayer('poll', text: q.text.trim(), options: [for (final o in opts) if (o.text.trim().isNotEmpty) o.text.trim()], pos: const Offset(0.5, 0.62))),
          child: const Text('Add poll'),
        ),
      ],
    );
  }
}


import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/platform.dart' as platform;
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/buddies.dart';
import 'buddy_studio.dart';
import '../auth/auth_layout.dart';
import '../expenses/receipt.dart' show pickAndCropImage;

/// The avatar gallery, read from assets/avatars/index.txt ("group/key" per line), drawn by brand/avatars/make_avatars.py.
class AvatarGallery {
  static List<(String, String)>? _all;

  static Future<List<(String, String)>> load() async {
    if (_all != null) return _all!;
    final txt = await rootBundle.loadString('assets/avatars/index.txt');
    return _all = [
      for (final l in txt.split('\n').map((x) => x.trim()).where((x) => x.contains('/')))
        (l.split('/')[0], l.split('/')[1]),
    ];
  }

  static String asset(String key) => 'assets/avatars/$key.png';
}

/// Choose a profile photo or one of the Jhamgat avatars. Everyone has one, so friends recognise each other in
/// chats, bills and the news feed. [required]: shown after sign-in to people who have none; no way to skip.
class AvatarPickerScreen extends StatefulWidget {
  const AvatarPickerScreen({super.key, this.required = false});
  final bool required;

  @override
  State<AvatarPickerScreen> createState() => _AvatarPickerScreenState();
}

class _AvatarPickerScreenState extends State<AvatarPickerScreen> {
  static const _groups = [('himalaya', 'Himalaya'), ('heritage', 'Heritage'), ('abstract', 'Abstract')];
  List<(String, String)> all = const [];
  String group = 'himalaya';
  String? selected; // avatar key
  String? photoPath; // own photo, cropped
  bool busy = false;

  @override
  void initState() {
    super.initState();
    AvatarGallery.load().then((a) => mounted ? setState(() => all = a) : null);
  }

  Future<void> _photo(bool camera) async {
    final path = await pickAndCropImage(context, camera: camera, title: 'Your photo', square: true);
    if (path == null || !mounted) return;
    setState(() {
      photoPath = path;
      selected = null;
    });
  }

  Future<void> _save() async {
    final s = sessionOf(context);
    setState(() => busy = true);
    try {
      var path = photoPath;
      if (path == null && selected != null) {
        // The avatar is uploaded like a photo, so every version of the app (and every friend) sees it.
        final bytes = await rootBundle.load(AvatarGallery.asset(selected!));
        path = await platform.writeTemp(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes), 'avatar-$selected.png', mime: 'image/png');
      }
      if (path == null) return;
      final up = await s.api.upload('/api/files', path, {'purpose': 'AVATAR'}, contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg');
      s.setMe(Map<String, dynamic>.from(await s.api.put('/api/me/avatar', {'fileId': up['id']})));
      if (!mounted) return;
      toast(context, 'Looking good! Friends see it next to your name.');
      if (widget.required) {
        context.go('/explore');
      } else {
        context.pop(true);
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// "Make your Buddy": a character you build yourself (buddy.dart), saved like a photo.
  Widget _buddyCard() => Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF6C5CE7), Color(0xFFFF7EB3)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: InkWell(
            onTap: busy
                ? null
                : () async {
                    final path = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const BuddyStudioScreen()));
                    if (path == null || !mounted) return;
                    setState(() {
                      photoPath = path;
                      selected = null;
                    });
                  },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xFFFFE3C2), Color(0xFFFFB38A)])),
                  child: ClipOval(child: Padding(padding: const EdgeInsets.only(top: 4), child: BuddyImage('momo', 'laugh', size: 58))),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Make your Buddy', style: T.body.copyWith(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                    Text('Momo, yeti, rato panda… in 3D, with nine moods', style: T.cap.copyWith(color: Colors.white.withValues(alpha: 0.9))),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: Colors.white),
              ]),
            ),
          ),
        ),
      );

  Widget _source(IconData icon, String label, VoidCallback onTap) => OutlinedButton.icon(
        onPressed: busy ? null : onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: C.text,
          backgroundColor: C.surface,
          minimumSize: const Size.fromHeight(50),
          side: BorderSide(color: C.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    final list = all.where((a) => a.$1 == group).toList();
    final chosen = photoPath != null || selected != null;
    Widget preview;
    if (photoPath != null) {
      preview = ClipOval(child: platform.localImage(photoPath!, width: 112, height: 112, fit: BoxFit.cover));
    } else if (selected != null) {
      preview = ClipOval(child: Image.asset(AvatarGallery.asset(selected!), width: 112, height: 112));
    } else {
      preview = Avatar((me['initials'] ?? '?').toString(), size: 112, label: me['displayName']?.toString(),
          photoId: (me['avatarFileId'] as num?)?.toInt());
    }
    return PopScope(
      canPop: !widget.required,
      child: Scaffold(
        backgroundColor: C.surface,
        appBar: widget.required
            ? null
            : AppBar(backgroundColor: C.surface, surfaceTintColor: Colors.transparent, title: const Text('Change profile picture')),
        body: CustomScrollView(slivers: [
          if (widget.required)
            const SliverSafeArea(bottom: false, sliver: SliverToBoxAdapter(child: AuthHeader(step: 4, canBack: false))),
          if (widget.required)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(header: true, child: Text('Add your picture', style: T.hero.copyWith(fontSize: 30, height: 1.12, letterSpacing: -0.6))),
                  const Gap(10),
                  Text('Friends see it next to your name in chats, bills and posts.', style: T.body.copyWith(color: C.text2, fontSize: 15.5, height: 1.45)),
                ]),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: c),
                  child: Container(
                    key: ValueKey('$photoPath$selected'),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: chosen ? C.text : C.border, width: 1.5)),
                    child: preview,
                  ),
                ),
                if (!widget.required) ...[
                  const Gap(10),
                  Text('Friends see it next to your name in chats, bills and posts.', textAlign: TextAlign.center, style: T.cap),
                ],
                const Gap(18),
                Row(children: [
                  Expanded(child: _source(Icons.photo_camera_outlined, 'Take a photo', () => _photo(true))),
                  const SizedBox(width: 10),
                  Expanded(child: _source(Icons.photo_library_outlined, 'From gallery', () => _photo(false))),
                ]),
                const Gap(12),
                _buddyCard(),
                const Gap(22),
                Row(children: [
                  Text('Or choose an artwork', style: T.body.copyWith(fontWeight: FontWeight.w700, fontSize: 16)),
                  const Spacer(),
                  Text('${all.length}', style: T.cap.copyWith(fontSize: 12.5)),
                ]),
                const Gap(8),
                Seg<String>(options: _groups, value: group, color: C.text, onChanged: (v) => setState(() => group = v)),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 10, crossAxisSpacing: 10),
              delegate: SliverChildBuilderDelegate(
                childCount: list.length,
                (c, i) {
                  final key = list[i].$2;
                  final on = selected == key;
                  return Semantics(
                    button: true,
                    selected: on,
                    label: key.replaceAll('-', ' '),
                    child: GestureDetector(
                      onTap: () => setState(() {
                        selected = key;
                        photoPath = null;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: EdgeInsets.all(on ? 3 : 0),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: on ? C.text : Colors.transparent,
                        ),
                        child: Stack(children: [
                          Positioned.fill(child: ClipOval(child: Image.asset(AvatarGallery.asset(key), fit: BoxFit.cover, cacheWidth: 220))),
                          if (on)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: CircleAvatar(radius: 11, backgroundColor: C.text, child: Icon(Icons.check_rounded, size: 15, color: C.onText)),
                            ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: AuthButton(chosen ? 'Use this picture' : 'Choose a photo or artwork', busy: busy, onPressed: chosen ? _save : null),
          ),
        ),
      ),
    );
  }
}

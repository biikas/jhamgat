import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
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
  static const _groups = [('people', 'People'), ('animals', 'Animals'), ('things', 'Food & places')];
  List<(String, String)> all = const [];
  String group = 'people';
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
        final f = File('${(await getTemporaryDirectory()).path}/avatar-$selected.png');
        await f.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
        path = f.path;
      }
      if (path == null) return;
      final up = await s.api.upload('/api/files', path, {'purpose': 'AVATAR'}, contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg');
      s.setMe(Map<String, dynamic>.from(await s.api.put('/api/me/avatar', {'fileId': up['id']})));
      if (!mounted) return;
      toast(context, 'Looking good! Friends see it next to your name.');
      if (widget.required) {
        context.go('/home');
      } else {
        context.pop(true);
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<Session>().me ?? {};
    final list = all.where((a) => a.$1 == group).toList();
    final chosen = photoPath != null || selected != null;
    Widget preview;
    if (photoPath != null) {
      preview = ClipOval(child: Image.file(File(photoPath!), width: 112, height: 112, fit: BoxFit.cover));
    } else if (selected != null) {
      preview = ClipOval(child: Image.asset(AvatarGallery.asset(selected!), width: 112, height: 112));
    } else {
      preview = Avatar((me['initials'] ?? '?').toString(), size: 112, label: me['displayName']?.toString(),
          photoId: (me['avatarFileId'] as num?)?.toInt());
    }
    return PopScope(
      canPop: !widget.required,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !widget.required,
          title: Text(widget.required ? 'Your profile picture' : 'Change profile picture'),
        ),
        body: CustomScrollView(slivers: [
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
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: C.brandGradient),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                      child: preview,
                    ),
                  ),
                ),
                const Gap(12),
                Text(widget.required ? 'Pick a photo or an avatar' : 'A photo or an avatar', style: T.t2),
                const Gap(4),
                Text('Friends see it next to your name in chats, bills and posts.', textAlign: TextAlign.center, style: T.cap),
                const Gap(14),
                Row(children: [
                  Expanded(child: Btn('Camera', icon: Icons.photo_camera_rounded, kind: BtnKind.secondary, onPressed: busy ? null : () => _photo(true))),
                  const SizedBox(width: 10),
                  Expanded(child: Btn('Gallery', icon: Icons.photo_library_rounded, kind: BtnKind.secondary, onPressed: busy ? null : () => _photo(false))),
                ]),
                const Gap(18),
                Row(children: [
                  Text('OR CHOOSE AN AVATAR', style: T.lab),
                  const Spacer(),
                  Text('${all.length} avatars', style: T.cap.copyWith(fontSize: 12)),
                ]),
                const Gap(8),
                Seg<String>(options: _groups, value: group, color: C.community, onChanged: (v) => setState(() => group = v)),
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
                          color: on ? C.community : Colors.transparent,
                          boxShadow: on ? S.glow(C.community) : null,
                        ),
                        child: Stack(children: [
                          Positioned.fill(child: ClipOval(child: Image.asset(AvatarGallery.asset(key), fit: BoxFit.cover, cacheWidth: 220))),
                          if (on)
                            const Positioned(
                              right: 0,
                              bottom: 0,
                              child: CircleAvatar(radius: 11, backgroundColor: C.community, child: Icon(Icons.check_rounded, size: 15, color: Colors.white)),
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
        bottomNavigationBar: Footer(children: [
          Btn(chosen ? 'Use this picture' : 'Choose a photo or avatar', busy: busy, onPressed: chosen && !busy ? _save : null),
        ]),
      ),
    );
  }
}

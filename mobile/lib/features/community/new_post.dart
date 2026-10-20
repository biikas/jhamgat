import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../expenses/receipt.dart' show pickAndCropImage;
import 'post_card.dart';

/// Write a post: what, a topic, optional place and photo, and who can see it (everyone or one group).
class NewPostScreen extends StatefulWidget {
  const NewPostScreen({super.key, this.groupId});
  final int? groupId;

  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen> {
  final body = TextEditingController();
  final place = TextEditingController();
  String topic = 'PLAN_IDEA';
  int? groupId; // null = everyone
  List groups = [];
  String? photoPath;
  int? photoId;
  double? progress;
  bool busy = false;

  Api get api => apiOf(context);

  @override
  void initState() {
    super.initState();
    groupId = widget.groupId;
    api.get('/api/groups').then((g) => mounted ? setState(() => groups = (g as List).where((x) => x['kind'] != 'DIRECT').toList()) : null).catchError((_) => null);
  }

  Future<void> _photo() async {
    final path = await pickAndCropImage(context, camera: false, title: 'Crop photo');
    if (path == null || !mounted) return;
    setState(() {
      photoPath = path;
      photoId = null;
      progress = 0;
    });
    try {
      final f = await api.upload('/api/files', path, {'purpose': 'POST_IMAGE'},
          contentType: path.endsWith('.png') ? 'image/png' : 'image/jpeg', onProgress: (v) => setState(() => progress = v));
      setState(() => photoId = f['id']);
    } catch (e) {
      if (mounted) showErr(context, e);
      setState(() => photoPath = null);
    } finally {
      if (mounted) setState(() => progress = null);
    }
  }

  Future<void> _post() async {
    setState(() => busy = true);
    try {
      final r = await api.post('/api/posts', {
        'body': body.text,
        'topic': topic,
        'place': place.text,
        'visibility': groupId == null ? 'PUBLIC' : 'GROUP',
        'groupId': groupId,
        'imageFileId': photoId,
      });
      if (!mounted) return;
      toast(context, groupId == null ? 'Posted for everyone' : 'Posted to ${groups.firstWhere((g) => g['id'] == groupId, orElse: () => {'name': 'your group'})['name']}');
      context.pop(r);
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPost = (body.text.trim().isNotEmpty || photoId != null) && progress == null;
    return Scaffold(
      appBar: AppBar(leading: const CloseButton(), title: const Text('New post')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('WHO CAN SEE THIS?', style: T.lab),
        const Gap(8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(
            avatar: const Icon(Icons.public, size: 18),
            label: const Text('Everyone'),
            selected: groupId == null,
            onSelected: (_) => setState(() => groupId = null),
          ),
          for (final g in groups)
            ChoiceChip(
              avatar: const Icon(Icons.group_outlined, size: 18),
              label: Text(g['name']),
              selected: groupId == g['id'],
              onSelected: (_) => setState(() => groupId = g['id'] as int),
            ),
        ]),
        const Gap(6),
        Text(groupId == null ? 'Anyone on Jhamgat can see, support and comment.' : 'Only members of this group can see it.', style: T.cap),
        const Gap(16),
        TextField(
          controller: body,
          minLines: 4,
          maxLines: 10,
          maxLength: 2000,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Share a spot, a trip idea, a money tip or ask a question…'),
          onChanged: (_) => setState(() {}),
        ),
        const Gap(8),
        Text('TOPIC', style: T.lab),
        const Gap(8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, l, i) in postTopics)
            ChoiceChip(avatar: Icon(i, size: 18), label: Text(l), selected: topic == v, onSelected: (_) => setState(() => topic = v)),
        ]),
        const Gap(16),
        TextField(controller: place, maxLength: 200, decoration: const InputDecoration(labelText: 'Place (optional)', hintText: 'Thamel, Kathmandu', prefixIcon: Icon(Icons.place_outlined))),
        const Gap(8),
        if (photoPath != null)
          Stack(children: [
            ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(photoPath!), height: 200, width: double.infinity, fit: BoxFit.cover)),
            if (progress != null) Positioned.fill(child: Center(child: CircularProgressIndicator(value: progress == 0 ? null : progress))),
            Positioned(
              right: 6,
              top: 6,
              child: IconButton.filledTonal(tooltip: 'Remove photo', icon: const Icon(Icons.close), onPressed: () => setState(() {
                photoPath = null;
                photoId = null;
              })),
            ),
          ])
        else
          Btn('Add a photo', icon: Icons.add_photo_alternate_outlined, kind: BtnKind.secondary, onPressed: _photo),
        const Gap(12),
        Text('Be kind. No payment screenshots or account numbers in public posts.', style: T.cap),
      ]),
      bottomNavigationBar: Footer(children: [Btn(groupId == null ? 'Post for everyone' : 'Post to group', busy: busy, onPressed: canPost ? _post : null)]),
    );
  }
}

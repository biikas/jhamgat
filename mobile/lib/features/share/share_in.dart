import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// "Share to Jhamgat" from other apps (a reel link, a photo, a video, some text). Android hands it to MainActivity,
/// which passes it here; the person picks chats and groups and sends.
class ShareIn {
  static const _ch = MethodChannel('jhamgat/share');

  /// Starts listening; [open] shows the Send-to screen for one share.
  static Future<void> start(void Function(Map share) open) async {
    if (kIsWeb || !Platform.isAndroid) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'shared' && call.arguments is Map) open(Map.from(call.arguments as Map));
    });
    try {
      final first = await _ch.invokeMethod('initial');
      if (first is Map) open(Map.from(first));
    } catch (_) {}
  }
}

class ShareInScreen extends StatefulWidget {
  const ShareInScreen({super.key, required this.share});
  final Map share;

  @override
  State<ShareInScreen> createState() => _ShareInScreenState();
}

class _ShareInScreenState extends State<ShareInScreen> {
  List<Map>? chats;
  final picked = <int>{};
  final search = TextEditingController();
  final note = TextEditingController();
  bool sending = false;
  int done = 0;

  String? get text => (widget.share['text'] as String?)?.trim();
  List<Map> get files => ((widget.share['files'] as List?) ?? const []).cast<Map>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    search.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = (await apiOf(context).get('/api/groups') as List).cast<Map>();
      // The official Jhamgat chat is read-only.
      final usable = r.where((g) => g['archived'] != true && g['peer']?['official'] != true).toList();
      if (mounted) setState(() => chats = usable);
    } catch (e) {
      if (mounted) {
        setState(() => chats = const []);
        showErr(context, e);
      }
    }
  }

  Future<void> _send() async {
    if (picked.isEmpty || sending) return;
    setState(() => sending = true);
    final api = apiOf(context);
    try {
      // Upload each file once, then post it to every chat picked.
      final uploaded = <(String, int)>[];
      for (final f in files) {
        final mime = '${f['mime']}';
        final video = mime.startsWith('video/');
        final r = await api.upload('/api/files', '${f['path']}', {'purpose': video ? 'CHAT_VIDEO' : 'CHAT_IMAGE'}, contentType: mime);
        uploaded.add((video ? 'videoFileId' : 'imageFileId', (r['id'] as num).toInt()));
      }
      final words = [if (note.text.trim().isNotEmpty) note.text.trim(), if (text != null && text!.isNotEmpty) text!].join('\n');
      for (final id in picked) {
        for (final (field, fileId) in uploaded) {
          await api.post('/api/groups/$id/messages', {field: fileId, 'clientId': const Uuid().v4(), 'body': null});
        }
        if (words.isNotEmpty) await api.post('/api/groups/$id/messages', {'body': words, 'clientId': const Uuid().v4()});
        if (mounted) setState(() => done++);
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      if (picked.length == 1) {
        context.go('/groups/${picked.first}');
      } else {
        toast(context, 'Sent to ${picked.length} chats');
        context.go('/groups');
      }
    } catch (e) {
      if (mounted) {
        setState(() => sending = false);
        showErr(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final list = (chats ?? const <Map>[]).where((g) => q.isEmpty || '${g['name']}'.toLowerCase().contains(q)).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Send to…'),
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.canPop() ? context.pop() : context.go('/groups'),
        ),
      ),
      body: Column(children: [
        _preview(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search chats and groups', isDense: true),
          ),
        ),
        Expanded(
          child: chats == null
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : list.isEmpty
                  ? Center(child: Text('No chats yet', style: T.cap))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (c, i) {
                        final g = list[i];
                        final id = (g['id'] as num).toInt();
                        final direct = g['kind'] == 'DIRECT';
                        final on = picked.contains(id);
                        return ListTile(
                          onTap: sending
                              ? null
                              : () => setState(() {
                                    if (!picked.remove(id)) {
                                      if (picked.length >= 5) {
                                        toast(context, 'Up to 5 chats at a time');
                                      } else {
                                        picked.add(id);
                                      }
                                    }
                                  }),
                          leading: direct ? Avatar.of(g['peer'], size: 44) : Avatar('${g['name']}'.characters.first.toUpperCase(), size: 44, label: g['name']),
                          title: Text('${g['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                          subtitle: Text(direct ? 'Chat' : 'Group', style: T.cap),
                          trailing: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: on ? C.accent : Colors.transparent,
                              border: Border.all(color: on ? C.accent : C.inputBorder, width: 2),
                            ),
                            child: on ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
                          ),
                        );
                      },
                    ),
        ),
        if (picked.isNotEmpty)
          SafeArea(
            top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(color: C.surface, border: Border(top: BorderSide(color: C.border))),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: note,
                      enabled: !sending,
                      minLines: 1,
                      maxLines: 3,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Add a message', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FloatingActionButton(
                    heroTag: 'share-send',
                    onPressed: sending ? null : _send,
                    backgroundColor: C.accent,
                    child: sending
                        ? Text('$done/${picked.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))
                        : const Icon(Icons.send_rounded, color: Colors.white),
                  ),
                ]),
              ),
            ),
      ]),
    );
  }

  String _what() {
    final v = files.where((f) => '${f['mime']}'.startsWith('video/')).length, p = files.length - v;
    return [if (p > 0) '$p photo${p == 1 ? '' : 's'}', if (v > 0) '$v video${v == 1 ? '' : 's'}'].join(' and ');
  }

  /// What's being shared: photos and videos as thumbnails, text or a link as a card.
  Widget _preview() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.border)),
      child: Row(children: [
        if (files.isNotEmpty)
          SizedBox(
            height: 64,
            child: ListView.separated(
              shrinkWrap: true,
              scrollDirection: Axis.horizontal,
              itemCount: files.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (c, i) {
                final f = files[i];
                final video = '${f['mime']}'.startsWith('video/');
                return ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 64,
                    child: video
                        ? Container(color: const Color(0xFF1B2233), child: const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 28))
                        : Image.file(File('${f['path']}'), fit: BoxFit.cover, cacheWidth: 200),
                  ),
                );
              },
            ),
          ),
        if (files.isNotEmpty && text != null) const SizedBox(width: 10),
        if (text != null)
          Expanded(
            child: Row(children: [
              if (files.isEmpty)
                Container(
                  width: 40,
                  height: 40,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(10)),
                  child: Icon(text!.contains('http') ? Icons.link_rounded : Icons.notes_rounded, color: C.accentInk),
                ),
              Expanded(child: Text(text!, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontSize: 13.5))),
            ]),
          )
        else if (files.isNotEmpty)
          Expanded(child: Padding(padding: const EdgeInsets.only(left: 10), child: Text(_what(), style: T.cap))),
      ]),
    );
  }
}

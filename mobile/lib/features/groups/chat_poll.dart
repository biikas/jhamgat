import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'chat_media.dart';

// ---------------------------------------------------------------- polls

/// A poll in the chat: tap an option to vote (tap again to take it back), see who voted, add an option, end it.
class ChatPollCard extends StatefulWidget {
  const ChatPollCard({super.key, required this.poll, this.canManage = false, this.onChanged, this.accent = C.accent});
  final Map poll;
  final bool canManage;
  final VoidCallback? onChanged;
  final Color accent;

  @override
  State<ChatPollCard> createState() => _ChatPollCardState();
}

class _ChatPollCardState extends State<ChatPollCard> {
  late Map p = widget.poll;
  bool busy = false;

  @override
  void didUpdateWidget(covariant ChatPollCard old) {
    super.didUpdateWidget(old);
    if (!busy) p = widget.poll;
  }

  List<Map> get options => [for (final o in (p['options'] as List? ?? [])) o as Map];

  Future<void> _run(String path, Map body) async {
    setState(() => busy = true);
    try {
      final r = await apiOf(context).post('/api/polls/${p['id']}$path', body);
      if (mounted && r is Map) setState(() => p = r);
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) {
        setState(() => p = widget.poll);
        showErr(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _pick(Map o) {
    if (p['closed'] == true || busy) return;
    final multiple = p['multiple'] == true;
    final now = [for (final x in options) if (x['mine'] == true) x['id']];
    final mine = o['mine'] == true;
    final next = multiple ? (mine ? now.where((x) => x != o['id']).toList() : [...now, o['id']]) : (mine ? [] : [o['id']]);
    // Show it at once; the server's answer replaces it.
    setState(() {
      p = {
        ...p,
        'options': [
          for (final x in options)
            {...x, 'mine': next.contains(x['id']), 'votes': (x['votes'] as num).toInt() + (next.contains(x['id']) && x['mine'] != true ? 1 : !next.contains(x['id']) && x['mine'] == true ? -1 : 0)}
        ],
      };
    });
    _run('/vote', {'optionIds': next});
  }

  String get _sub {
    final kind = p['multiple'] == true ? 'Pick one or more' : 'Pick one';
    if (p['closed'] == true) return 'Final results';
    final at = DateTime.tryParse('${p['closesAt'] ?? ''}');
    if (at == null) return kind;
    final left = at.difference(DateTime.now());
    final t = left.inMinutes < 60 ? '${left.inMinutes.clamp(1, 59)} min' : left.inHours < 48 ? '${left.inHours} h' : '${left.inDays} days';
    return '$kind · closes in $t';
  }

  void _addOption() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add an option'),
        content: TextField(controller: c, autofocus: true, maxLength: 100, decoration: const InputDecoration(hintText: 'New option'), onSubmitted: (v) => Navigator.pop(d, v)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Add')),
        ],
      ),
    );
    if (text != null && text.trim().isNotEmpty) _run('/options', {'text': text.trim()});
  }

  void _seeVotes() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.75),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), shrinkWrap: true, children: [
            Text(p['question'] ?? '', style: T.t2),
            for (final o in options) ...[
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: Text(o['text'] ?? '', style: T.body.copyWith(fontWeight: FontWeight.w800))),
                Text('${o['votes']}', style: T.cap.copyWith(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 6),
              if ((o['voters'] as List? ?? []).isEmpty)
                Text('No votes', style: T.cap)
              else
                for (final v in o['voters'] as List)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [Avatar.of(v, size: 30), const SizedBox(width: 10), Text(v['name'] ?? '', style: T.body)]),
                  ),
            ],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    final total = options.fold<int>(0, (n, o) => n + (o['votes'] as num).toInt());
    final closed = p['closed'] == true;
    final anonymous = p['anonymous'] == true;
    final voters = (p['voters'] as num? ?? 0).toInt();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), boxShadow: S.card, border: Border.all(color: C.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.poll_rounded, color: accent, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p['question'] ?? '', style: T.body.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 2),
              Row(children: [
                if (anonymous) ...[Icon(Icons.lock_outline_rounded, size: 12, color: C.text2), const SizedBox(width: 3), Text('Anonymous · ', style: T.cap.copyWith(fontSize: 12))],
                Flexible(child: Text(_sub, style: T.cap.copyWith(fontSize: 12))),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        for (final o in options) _option(o, total, accent, closed, anonymous),
        Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: !anonymous && voters > 0 ? _seeVotes : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('$voters ${voters == 1 ? 'person' : 'people'} voted${!anonymous && voters > 0 ? ' · See votes' : ''}', style: T.cap.copyWith(fontSize: 12.5)),
              ),
            ),
          ),
          if (p['canAdd'] == true)
            TextButton.icon(
              onPressed: busy ? null : _addOption,
              style: TextButton.styleFrom(foregroundColor: accent, visualDensity: VisualDensity.compact),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add'),
            ),
          if (!closed && (p['mine'] == true || widget.canManage))
            TextButton(
              onPressed: busy ? null : () => _run('/close', {}),
              style: TextButton.styleFrom(foregroundColor: accent, visualDensity: VisualDensity.compact),
              child: const Text('End poll'),
            ),
        ]),
      ]),
    );
  }

  Widget _option(Map o, int total, Color accent, bool closed, bool anonymous) {
    final mine = o['mine'] == true;
    final votes = (o['votes'] as num).toInt();
    final share = total == 0 ? 0.0 : votes / total;
    final won = closed && o['leading'] == true;
    final faces = anonymous ? const [] : (o['voters'] as List? ?? []).take(3).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        checked: mine,
        label: '${o['text']}, $votes ${votes == 1 ? 'vote' : 'votes'}',
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: closed ? null : () => _pick(o),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: won ? accent : C.border, width: won ? 1.5 : 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: share,
                  child: AnimatedContainer(duration: const Duration(milliseconds: 300), color: accent.withValues(alpha: mine ? 0.22 : 0.12)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Row(children: [
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: mine ? accent : null,
                      shape: p['multiple'] == true ? BoxShape.rectangle : BoxShape.circle,
                      borderRadius: p['multiple'] == true ? BorderRadius.circular(6) : null,
                      border: Border.all(color: mine ? accent : C.inputBorder, width: 2),
                    ),
                    child: mine ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(o['text'] ?? '', style: T.body.copyWith(fontSize: 14.5, fontWeight: FontWeight.w600))),
                  for (var i = 0; i < faces.length; i++)
                    Align(widthFactor: i == faces.length - 1 ? 1 : 0.7, child: Container(decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white), padding: const EdgeInsets.all(1), child: Avatar.of(faces[i], size: 20))),
                  const SizedBox(width: 8),
                  Text('$votes', style: T.cap.copyWith(fontWeight: FontWeight.w800, color: mine ? accent : C.text2)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The "New poll" sheet: a question, 2 to 12 options, and the choices for how it works.
Future<void> openNewPoll(BuildContext context, int groupId, {VoidCallback? sent}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
      child: _NewPoll(groupId: groupId, sent: sent),
    ),
  );
}

class _NewPoll extends StatefulWidget {
  const _NewPoll({required this.groupId, this.sent});
  final int groupId;
  final VoidCallback? sent;
  @override
  State<_NewPoll> createState() => _NewPollState();
}

class _NewPollState extends State<_NewPoll> {
  final question = TextEditingController();
  final options = [TextEditingController(), TextEditingController()];
  bool multiple = false, anonymous = false, allowAdd = true, busy = false;
  int? hours;
  final clientId = const Uuid().v4();

  List<String> get filled => [for (final o in options) if (o.text.trim().isNotEmpty) o.text.trim()];
  bool get dupes => filled.map((x) => x.toLowerCase()).toSet().length != filled.length;
  bool get ok => question.text.trim().isNotEmpty && filled.length >= 2 && !dupes;

  void _changed(int i) {
    if (i == options.length - 1 && options[i].text.trim().isNotEmpty && options.length < 12) options.add(TextEditingController());
    setState(() {});
  }

  Future<void> _send() async {
    setState(() => busy = true);
    try {
      await apiOf(context).post('/api/groups/${widget.groupId}/polls', {
        'question': question.text.trim(),
        'options': filled,
        'multiple': multiple,
        'anonymous': anonymous,
        'allowAdd': allowAdd,
        'closeInHours': hours,
        'clientId': clientId,
      });
      widget.sent?.call();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        showErr(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          Text('New poll', style: T.t2),
          const SizedBox(height: 12),
          TextField(
            controller: question,
            autofocus: true,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Question', hintText: 'Where should we go on Saturday?', counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          Text('OPTIONS', style: T.lab),
          for (var i = 0; i < options.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: options[i],
                    maxLength: 100,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(hintText: 'Option ${i + 1}', counterText: '', isDense: true),
                    onChanged: (_) => _changed(i),
                  ),
                ),
                if (options.length > 2)
                  IconButton(
                    tooltip: 'Remove option ${i + 1}',
                    icon: Icon(Icons.close_rounded, size: 20, color: C.text2),
                    onPressed: () => setState(() => options.removeAt(i)),
                  ),
              ]),
            ),
          if (dupes) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Two options are the same.', style: T.cap.copyWith(color: C.errInk))),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: multiple,
            onChanged: (v) => setState(() => multiple = v),
            title: const Text('Allow more than one answer'),
            subtitle: const Text('People can tick several options.'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: anonymous,
            onChanged: (v) => setState(() => anonymous = v),
            title: const Text('Anonymous votes'),
            subtitle: const Text('Everyone sees the counts, nobody sees who voted.'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: allowAdd,
            onChanged: (v) => setState(() => allowAdd = v),
            title: const Text('Let people add options'),
          ),
          const SizedBox(height: 6),
          Text('CLOSE THE POLL', style: T.lab),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (l, h) in const [('No end', null), ('1 hour', 1), ('1 day', 24), ('3 days', 72), ('1 week', 168)])
              ChoiceChip(label: Text(l), selected: hours == h, onSelected: (_) => setState(() => hours = h)),
          ]),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: ok && !busy ? _send : null,
            icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded),
            label: const Text('Send poll'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- link previews

final _link = urlPattern;

/// The first link in a message, if any.
String? firstLinkIn(String? text) {
  final m = text == null ? null : _link.firstMatch(text);
  if (m == null) return null;
  final l = m.group(0)!;
  return RegExp(r'^https?://', caseSensitive: false).hasMatch(l) ? l : 'https://$l';
}

final _previews = <String, Future<Map?>>{};

/// The title, site and picture of a shared link, fetched by the Jhamgat server (the phone never contacts the site).
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.url, this.accent = C.accent});
  final String url;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final api = apiOf(context);
    final future = _previews.putIfAbsent(url, () async {
      try {
        final r = await api.get('/api/link-preview', {'url': url});
        return r is Map ? r : null;
      } catch (_) {
        _previews.remove(url);
        return null;
      }
    });
    return FutureBuilder<Map?>(
      future: future,
      builder: (c, s) {
        final p = s.data;
        if (p == null) return const SizedBox.shrink();
        final img = p['image'] as String?;
        final host = Uri.tryParse('${p['url'] ?? url}')?.host.replaceFirst('www.', '') ?? '';
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: GestureDetector(
            onTap: () => openLink(url),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 280),
              decoration: BoxDecoration(color: C.surface.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                if (img != null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: Image.network('$apiBase$img', headers: api.authHeaders, fit: BoxFit.cover, width: 280, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                  ),
                Container(
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: accent, width: 3))),
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['siteName'] ?? host}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 11.5, color: accent, fontWeight: FontWeight.w700)),
                    if (p['title'] != null) Text('${p['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontSize: 13.5, fontWeight: FontWeight.w800, height: 1.25)),
                    if (p['description'] != null) Text('${p['description']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

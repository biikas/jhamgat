import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/formats.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Search inside one chat: words in messages since you joined, newest first, with the words highlighted.
class ChatSearchScreen extends StatefulWidget {
  const ChatSearchScreen({super.key, required this.groupId, required this.name});
  final int groupId;
  final String name;

  @override
  State<ChatSearchScreen> createState() => _ChatSearchScreenState();
}

class _ChatSearchScreenState extends State<ChatSearchScreen> {
  final input = TextEditingController();
  Timer? _wait;
  List<Map>? results;
  bool busy = false;
  String asked = '';

  @override
  void dispose() {
    _wait?.cancel();
    input.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 350), () => _search(q.trim()));
  }

  Future<void> _search(String q) async {
    if (q.length < 2) {
      setState(() {
        results = null;
        asked = q;
      });
      return;
    }
    setState(() => busy = true);
    try {
      final r = (await apiOf(context).get('/api/groups/${widget.groupId}/messages/search', {'q': q}) as List).cast<Map>();
      if (mounted && input.text.trim() == q) {
        setState(() {
          results = r.where((m) => m['body'] != null).toList();
          asked = q;
        });
      }
    } catch (e) {
      if (mounted) showErr(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: input,
          autofocus: true,
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          onSubmitted: (q) => _search(q.trim()),
          decoration: InputDecoration(
            hintText: 'Search in ${widget.name}',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            suffixIcon: busy
                ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                : input.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          input.clear();
                          _search('');
                        },
                      ),
          ),
        ),
      ),
      body: results == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(asked.isEmpty ? 'Type a word or a name to find a message.' : 'Type at least 2 letters.', textAlign: TextAlign.center, style: T.cap),
              ),
            )
          : results!.isEmpty
              ? Center(child: Text('Nothing with "$asked" in this chat.', style: T.cap))
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: results!.length + 1,
                  separatorBuilder: (_, i) => i == 0 ? const SizedBox.shrink() : Divider(height: 1, indent: 72, color: C.border),
                  itemBuilder: (c, i) {
                    if (i == 0) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        child: Text('${results!.length}${results!.length == 50 ? '+' : ''} ${results!.length == 1 ? 'message' : 'messages'}', style: T.lab),
                      );
                    }
                    final m = results![i - 1];
                    return ListTile(
                      leading: Avatar.of(m['sender'], size: 40),
                      title: Row(children: [
                        Expanded(
                          child: Text(m['mine'] == true ? 'You' : firstName(m['sender']),
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        Text(fmtChatTime(m['createdAt']), style: T.cap.copyWith(fontSize: 12)),
                      ]),
                      subtitle: Padding(padding: const EdgeInsets.only(top: 2), child: _highlight('${m['body']}', asked)),
                    );
                  },
                ),
    );
  }

  /// The message with every match in bold on a soft yellow, cut to show the first match.
  Widget _highlight(String text, String q) {
    final lower = text.toLowerCase(), ql = q.toLowerCase();
    var first = lower.indexOf(ql);
    var shown = text;
    if (first > 40) {
      shown = '…${text.substring(first - 30)}';
    }
    final sl = shown.toLowerCase();
    final spans = <TextSpan>[];
    var at = 0;
    while (true) {
      final i = sl.indexOf(ql, at);
      if (i < 0) break;
      if (i > at) spans.add(TextSpan(text: shown.substring(at, i)));
      spans.add(TextSpan(text: shown.substring(i, i + ql.length), style: TextStyle(fontWeight: FontWeight.w800, color: C.text, backgroundColor: C.lt(0xFFFFF1B8))));
      at = i + ql.length;
    }
    if (at < shown.length) spans.add(TextSpan(text: shown.substring(at)));
    return Text.rich(TextSpan(children: spans), maxLines: 3, overflow: TextOverflow.ellipsis, style: T.cap.copyWith(fontSize: 13.5, color: C.text2));
  }
}

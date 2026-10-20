import 'package:flutter/material.dart';

import '../../core/widgets.dart';
import '../groups/chat.dart';

/// O04 · Focused discussion for one outing. Messages also appear in the group chat.
class DiscussionScreen extends StatelessWidget {
  const DiscussionScreen({super.key, required this.outingId});
  final int outingId;

  @override
  Widget build(BuildContext context) {
    return Loader<Map>(
      load: () async => await apiOf(context).get('/api/outings/$outingId') as Map,
      builder: (context, o, _) => Scaffold(
        appBar: AppBar(title: Text(o['title'], overflow: TextOverflow.ellipsis)),
        body: ChatView(groupId: o['groupId'], outingId: outingId, groupName: o['groupName'], readOnly: o['status'] == 'ARCHIVED'),
      ),
    );
  }
}

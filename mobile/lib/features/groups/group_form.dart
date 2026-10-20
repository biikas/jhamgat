import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// G02 · Create or edit a group. Inviting is offered after, never forced.
class GroupFormScreen extends StatefulWidget {
  const GroupFormScreen({super.key, this.groupId});
  final int? groupId;

  @override
  State<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends State<GroupFormScreen> {
  final name = TextEditingController();
  final desc = TextEditingController();
  String type = 'FRIENDS';
  bool approval = false;
  bool busy = false;
  bool loading = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.groupId != null) _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    final g = await apiOf(context).get('/api/groups/${widget.groupId}');
    setState(() {
      name.text = g['name'];
      desc.text = g['description'] ?? '';
      type = g['groupType'] ?? 'FRIENDS';
      approval = g['requireApproval'] == true;
      loading = false;
    });
  }

  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    final body = {'name': name.text, 'description': desc.text, 'groupType': type, 'requireApproval': approval};
    try {
      if (widget.groupId == null) {
        final g = await apiOf(context).post('/api/groups', body);
        if (mounted) context.pushReplacement('/groups/${g['id']}?tab=chat&new=1');
      } else {
        await apiOf(context).put('/api/groups/${widget.groupId}', body);
        if (mounted) context.pop(true);
      }
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (name.text.isEmpty && desc.text.isEmpty) return true;
    return confirmDialog(context, title: 'Discard this group?', body: "What you've typed won't be saved.", confirm: 'Discard', destructive: true, cancel: 'Keep editing');
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.groupId != null;
    return PopScope(
      canPop: editing,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) context.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(editing ? 'Edit group' : 'New group')),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                TextField(
                  controller: name,
                  autofocus: !editing,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: 'Group name', hintText: 'Friday Friends', errorText: error),
                  onChanged: (_) => setState(() {}),
                ),
                const Gap(8),
                TextField(controller: desc, maxLength: 140, decoration: const InputDecoration(labelText: 'Description (optional)', hintText: 'Movies, momos and the odd trip')),
                const Gap(8),
                Text('What kind of group?', style: T.lab),
                const Gap(8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (v, l) in const [('FRIENDS', 'Friends'), ('TRIP', 'Trip crew'), ('FLAT', 'Flatmates'), ('WORK', 'Colleagues'), ('OTHER', 'Other')])
                    ChoiceChip(label: Text(l), selected: type == v, onSelected: (_) => setState(() => type = v)),
                ]),
                const Gap(16),
                AppCard(children: [
                  Row(children: [
                    Expanded(child: Text('Currency', style: T.body)),
                    const Tag('NPR · Nepali rupee'),
                  ]),
                  Text('Every bill in this group uses NPR. Other currencies come later.', style: T.cap),
                ]),
                const Gap(8),
                AppCard(children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: approval,
                    onChanged: (v) => setState(() => approval = v),
                    title: Text('Approve each join request', style: T.body),
                    subtitle: Text(approval ? 'An admin approves people before they see anything.' : 'Off: anyone with the link joins directly.', style: T.cap),
                  ),
                ]),
              ]),
        bottomNavigationBar: Footer(children: [
          Btn(editing ? 'Save changes' : 'Create group', busy: busy, onPressed: name.text.trim().length >= 2 ? save : null),
        ]),
      ),
    );
  }
}

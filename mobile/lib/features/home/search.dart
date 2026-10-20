import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/formats.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

/// H04 · Search across your groups: groups, outings (incl. archived), bills and people.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ctrl = TextEditingController();
  Timer? debounce;
  Map<String, dynamic>? results;
  Object? error;
  bool loading = false;

  void _onChanged(String q) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () => _search(q));
  }

  Future<void> _search(String q) async {
    if (q.trim().length < 2) {
      setState(() => results = null);
      return;
    }
    setState(() => loading = true);
    try {
      final r = await apiOf(context).get('/api/search', {'q': q.trim()});
      setState(() {
        results = Map<String, dynamic>.from(r);
        error = null;
      });
    } catch (e) {
      setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = results;
    final empty = r != null && (r['groups'] as List).isEmpty && (r['outings'] as List).isEmpty && (r['expenses'] as List).isEmpty && (r['people'] as List).isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Search bills, plans, people', border: InputBorder.none, filled: false, contentPadding: EdgeInsets.zero),
          onChanged: _onChanged,
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (loading) const LinearProgressIndicator(),
        if (error != null) ErrorPanel(error: error!, onRetry: () => _search(ctrl.text)),
        if (r == null && error == null) Text('Type at least 2 letters. Archived outings are included.', style: T.cap),
        if (empty) EmptyState(title: 'No matches for "${ctrl.text}"', body: 'Try a person\'s first name or a bill title like "Dinner".'),
        if (r != null && !empty) ...[
          if ((r['outings'] as List).isNotEmpty) ...[
            const SectionLabel('Outings'),
            for (final o in r['outings'])
              RowTile(
                leading: const Icon(Icons.event_outlined, color: C.accent),
                title: o['title'],
                subtitle: '${o['groupName']} · ${fmtWhen(o['startAt'])}',
                trailing: o['status'] == 'ARCHIVED' ? const Tag('Archived') : null,
                onTap: () => context.push('/outings/${o['id']}'),
              ),
          ],
          if ((r['expenses'] as List).isNotEmpty) ...[
            const SectionLabel('Bills'),
            for (final e in r['expenses'])
              RowTile(
                leading: const Icon(Icons.receipt_long_outlined, color: C.accent),
                title: e['title'],
                subtitle: 'Paid by ${firstName(e['payer'])} · ${fmtDate(e['expenseDate'])}',
                trailing: Text(npr(e['total']), style: T.amt),
                onTap: () => context.push('/expenses/${e['id']}'),
              ),
          ],
          if ((r['groups'] as List).isNotEmpty) ...[
            const SectionLabel('Groups'),
            for (final g in r['groups']) RowTile(leading: const Icon(Icons.group_outlined, color: C.accent), title: g['name'], onTap: () => context.push('/groups/${g['id']}')),
          ],
          if ((r['people'] as List).isNotEmpty) ...[
            const SectionLabel('People'),
            for (final p in r['people'])
              RowTile(leading: Avatar.of(p['user']), title: p['user']['name'], subtitle: p['groupName'], onTap: () => context.push('/groups/${p['groupId']}?tab=money')),
          ],
        ],
      ]),
    );
  }
}

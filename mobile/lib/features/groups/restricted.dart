import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../core/widgets.dart';

/// X03 · After leaving: only the bills where money is still open. Chat and plans are gone.
class RestrictedRecordsScreen extends StatelessWidget {
  const RestrictedRecordsScreen({super.key, required this.groupId});
  final int groupId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Unpaid bills')),
      body: Loader<Map>(
        load: () async => await apiOf(context).get('/api/groups/$groupId/outstanding-records') as Map,
        builder: (context, r, reload) {
          final rows = r['records'] as List;
          return RefreshIndicator(
            onRefresh: reload,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Note(
                icon: Icons.lock_outline,
                text: "You're no longer in ${r['groupName']}. You can still see and pay the bills below. Chat and plans aren't available.",
              ),
              const Gap(16),
              if (rows.isEmpty)
                EmptyState(
                  icon: Icons.check_circle_outline,
                  title: 'Everything is paid',
                  body: 'Your past bills stay in your history.',
                  actionLabel: 'Back to groups',
                  onAction: () => context.go('/groups'),
                )
              else
                AppCard(gap: 0, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const Hr(),
                    RowTile(
                      title: rows[i]['title'],
                      subtitle: rows[i]['role'] == 'PAYER'
                          ? 'You paid · you\'ll get back ${npr(rows[i]['amount'])}'
                          : 'You need to pay ${firstName(rows[i]['payer'])} ${npr(rows[i]['amount'])}',
                      onTap: () => context.push('/expenses/${rows[i]['id']}').then((_) => reload()),
                    ),
                  ],
                ]),
            ]),
          );
        },
      ),
    );
  }
}

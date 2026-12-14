import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:group_expenses/core/session.dart';
import 'package:group_expenses/core/usage.dart';

void main() {
  testWidgets('reports route patterns, not ids', (tester) async {
    final router = GoRouter(initialLocation: '/explore', routes: [
      GoRoute(path: '/explore', builder: (c, s) => const Text('explore')),
      GoRoute(path: '/groups/:id', builder: (c, s) => const Text('group')),
      GoRoute(path: '/expenses/:id', builder: (c, s) => const Text('bill')),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    final u = UsageReporter(Session(), router);
    expect(u.currentScreen(), '/explore');
    router.go('/groups/42');
    await tester.pumpAndSettle();
    expect(u.currentScreen(), '/groups/:id');
    router.push('/expenses/7');
    await tester.pumpAndSettle();
    expect(u.currentScreen(), '/expenses/:id');
  });
}

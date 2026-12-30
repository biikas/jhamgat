import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:group_expenses/features/games/sudoku.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Sudoku board must fit (no overflow) on a small phone, a tall phone and a tablet, and a full game must be winnable
/// by tapping squares and number keys.
void main() {
  const sizes = {
    'small phone 320x568': Size(320, 568),
    'budget phone 360x640': Size(360, 640),
    'tall phone 412x915': Size(412, 915),
    'tablet 800x1280': Size(800, 1280),
    'landscape tablet 1280x800': Size(1280, 800),
  };

  for (final e in sizes.entries) {
    testWidgets('fits on ${e.key}', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = e.value * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.runAsync(SudokuData.load);
      await t.pumpWidget(const MaterialApp(home: SudokuScreen(level: 'easy', number: 1)));
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Undo'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Row 9, column 9')), findsOneWidget);
      // The 9 keys are all on screen.
      for (var d = 1; d <= 9; d++) {
        final key = find.bySemanticsLabel('Put $d');
        if (key.evaluate().isNotEmpty) {
          final r = t.getRect(key);
          expect(r.bottom <= e.value.height + 0.5, true, reason: 'key $d is cut off on ${e.key}');
        }
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a whole game can be won, mistakes count, undo works', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(412, 915) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(SudokuData.load);
    await t.pumpWidget(const MaterialApp(home: SudokuScreen(level: 'easy', number: 1)));
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await t.pump(const Duration(milliseconds: 300));
    final data = (await t.runAsync(SudokuData.load))!;
    final (p, s) = data.puzzle('easy', 1);
    final empty = [for (var i = 0; i < 81; i++) if (p[i] == '0') i];
    expect(empty.length, greaterThan(30));

    Future<void> put(int i, int d) async {
      await t.tap(find.bySemanticsLabel(RegExp('^Row ${i ~/ 9 + 1}, column ${i % 9 + 1},')));
      await t.pump();
      await t.tap(find.bySemanticsLabel('Put $d'));
      await t.pump();
    }

    // One wrong number first: counted, shown, then undone.
    final first = empty.first;
    final right = int.parse(s[first]);
    final wrong = right % 9 + 1;
    await put(first, wrong);
    expect(find.textContaining('Mistakes 1', findRichText: true), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Row ${first ~/ 9 + 1}, column ${first % 9 + 1}, $wrong, wrong')), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(find.bySemanticsLabel(RegExp('^Row ${first ~/ 9 + 1}, column ${first % 9 + 1}, empty')), findsOneWidget);

    // Then solve it.
    for (final i in empty) {
      await put(i, int.parse(s[i]));
    }
    for (var k = 0; k < 6; k++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(find.textContaining('solved!'), findsOneWidget);
    expect(t.takeException(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('sudoku.n.easy'), 2);
    await t.pumpWidget(const SizedBox());
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:group_expenses/features/games/marriage.dart';

void main() {
  final none = Maal(null);
  test('sets', () {
    expect(isPureRun(['4H', '5H', '6H']), true);
    expect(isPureRun(['AS', '2S', '3S']), true);
    expect(isPureRun(['QS', 'KS', 'AS']), true);
    expect(isPureRun(['KS', 'AS', '2S']), false);
    expect(isTunnela(['7D', '7D', '7D']), true);
    expect(isTrial(['9S', '9H', '9D']), true);
    expect(isTrial(['9S', '9S', '9D']), false);
    expect(isSet(['4H', '5C', '6H'], none), false);
  });
  test('wild after Maal', () {
    final m = Maal('7S'); // wild: any 7, 6S, 8S
    expect(m.isWild('7D'), true);
    expect(m.isWild('6S'), true);
    expect(m.isWild('6D'), false);
    expect(isSet(['4H', '7D', '6H'], m), true);
    expect(isSet(['KH', 'KD', '8S'], m), true);
    expect(isSet(['2H', '9C', '7C'], m), false);
    expect(m.points('7S'), 3);
    expect(m.points('7C'), 5);
    expect(m.points('7H'), 0);
  });
  test('show and finish', () {
    final hand = ['2H', '3H', '4H', '9S', '9S', '9S', 'JD', 'QD', 'KD', '5C', '8C', 'TC', '3S', '6D', '2C', 'AH', '4S', '7H', '9D', 'QC', 'KC', 'AC'];
    final show = findShow(hand);
    expect(show, isNotNull);
    expect(show!.length, 3);
    final m = Maal('5C'); // wild: 5s, 4C, 6C
    // 19 cards after showing 9; plus a drawn card = 13 in hand needing 12 to set + 1 throw.
    final rest = ['2D', '3D', '4D', '5S', '8H', '8D', 'QC', 'KC', 'AC', '6C', 'JH', 'JS', '9H'];
    expect(partition(['2D', '3D', '4D', '5S', '8H', '8D', 'QC', 'KC', 'AC', '6C', 'JH', 'JS'], m), isNotNull);
    final t = findFinish(rest, m);
    expect(t, isNotNull);
    expect(partition([...rest]..remove(t), m), isNotNull);
    expect(findFinish(['2D', '9C', 'KH', 'QS'], m), isNull);
  });
  test('deal', () {
    final s = marriageRound(null, 4, 3);
    expect((s['hands'] as List).every((h) => (h as List).length == 21), true);
    expect((s['stock'] as List).length, 156 - 84 - 2);
    final r = settle({...s, 'seen': [true, true, false, false]}, 0);
    expect((r['net'] as List).fold<int>(0, (a, b) => a + (b as int)), 0);
  });
}

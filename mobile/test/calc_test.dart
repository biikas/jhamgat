import 'package:flutter_test/flutter_test.dart';
import 'package:group_expenses/features/money/money_common.dart';

void main() {
  test('calculator keys', () {
    expect(AmountField.parse('450−120'), 33000); // Unicode minus from the − key
    expect(AmountField.parse('450-120'), 33000);
    expect(AmountField.parse('120+80×2'), 28000);
    expect(AmountField.parse('1,000÷4'), 25000);
    expect(AmountField.parse('1,250.50'), 125050);
    expect(AmountField.parse('-500', allowNegative: true), -50000);
    expect(AmountField.parse('5÷0'), null);
  });
}

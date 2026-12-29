import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/utils/money_parser.dart';

void main() {
  test('Bangla digits are read like ASCII digits', () {
    expect(parseMoneyPaisa('৫০০'), 50000);
    expect(parseMoneyPaisa('১,২৫০.৫০'), 125050);
    expect(parseQuantity('২.৫'), 2.5);
    expect(parseMoneyPaisa('500'), 50000);
    expect(parseMoneyPaisa('পাঁচশ'), isNull);
  });
}

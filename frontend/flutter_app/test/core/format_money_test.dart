import 'package:flutter_test/flutter_test.dart';
import 'package:hishab_ai/core/widgets/money_text.dart';

void main() {
  test('formatMoney groups thousands and shows paisa only when present', () {
    expect(formatMoney(0), '৳ 0');
    expect(formatMoney(50000), '৳ 500');
    expect(formatMoney(1845000), '৳ 18,450');
    expect(formatMoney(123456789), '৳ 1,234,567.89');
    expect(formatMoney(1005), '৳ 10.05');
    expect(formatMoney(-25050), '-৳ 250.50');
  });
}

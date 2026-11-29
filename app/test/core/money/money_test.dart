import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/money/money.dart';

void main() {
  test('formatInr uses Indian grouping and hides zero paise', () {
    expect(formatInr(182000000), '₹18,20,000');
    expect(formatInr(0), '₹0');
    expect(formatInr(123450), '₹1,234.50');
    expect(formatInr(-500000), '−₹5,000');
  });

  test('rupeesToPaise accepts grouping, the ₹ sign and up to 2 decimals', () {
    expect(rupeesToPaise('18,20,000'), 182000000);
    expect(rupeesToPaise('₹ 1234.5'), 123450);
    expect(rupeesToPaise('12.345'), isNull);
    expect(rupeesToPaise('-5'), isNull);
    expect(rupeesToPaise(''), isNull);
    expect(rupeesToPaise('abc'), isNull);
  });
}

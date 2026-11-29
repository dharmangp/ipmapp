import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/money/quantity.dart';

void main() {
  test('decimals are trimmed', () {
    expect(formatQty(8.2, 'T'), '8.2 T');
    expect(formatQty(0.125, 'kg'), '0.125 kg');
    expect(formatQty(50.000, 'bag'), '50 bag');
  });

  test('Indian grouping', () {
    expect(formatQty(1250, 'bag'), '1,250 bag');
    expect(formatQty(125000, 'kg'), '1,25,000 kg');
  });

  test('parseQty accepts decimals and rejects zero or garbage', () {
    expect(parseQty('8.2'), 8.2);
    expect(parseQty(' 1,250 '), 1250);
    expect(parseQty('0'), isNull);
    expect(parseQty('abc'), isNull);
    expect(parseQty('1.2345'), isNull);
  });
}

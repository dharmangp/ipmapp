import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/validation/phone.dart';

void main() {
  // Review Focus #3: every spelling of one number normalises to the same E.164 value.
  test('normalizes Indian mobile spellings to +91', () {
    for (final raw in ['+91 98765 43210', '09876543210', '9876543210', '919876543210', '98765-43210']) {
      expect(normalizeIndianPhone(raw), '+919876543210', reason: raw);
    }
  });

  test('rejects numbers that are not Indian mobiles', () {
    expect(normalizeIndianPhone('12345'), isNull);
    expect(normalizeIndianPhone('5876543210'), isNull);
    expect(normalizeIndianPhone(''), isNull);
  });
}

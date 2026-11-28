import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/validation/gstin.dart';

void main() {
  group('isValidGstin', () {
    test('accepts valid GSTINs, any case and padding', () {
      expect(isValidGstin('27AAPFU0939F1ZV'), isTrue);
      expect(isValidGstin(' 29aagcb7383j1z4 '), isTrue);
      expect(isValidGstin('27aapfu0939f1zv'), isTrue);
    });

    test('rejects a bad check character', () {
      expect(isValidGstin('07AAACH7409R1ZZ'), isFalse);
    });

    test('rejects empty and short input', () {
      expect(isValidGstin(''), isFalse);
      expect(isValidGstin('27AAPFU0939F1Z'), isFalse);
    });
  });

  test('normalizeGstin upper-cases and trims', () {
    expect(normalizeGstin(' 27aapfu0939f1zv '), '27AAPFU0939F1ZV');
  });
}

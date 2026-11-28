import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/validation/email.dart';

void main() {
  test('accepts ordinary addresses', () {
    expect(isValidEmail('owner@studio.in'), isTrue);
    expect(isValidEmail(' a.b+site@x.co '), isTrue);
  });

  test('rejects malformed addresses', () {
    expect(isValidEmail(''), isFalse);
    expect(isValidEmail('owner'), isFalse);
    expect(isValidEmail('owner@'), isFalse);
    expect(isValidEmail('owner@studio'), isFalse);
    expect(isValidEmail('a b@x.in'), isFalse);
  });
}

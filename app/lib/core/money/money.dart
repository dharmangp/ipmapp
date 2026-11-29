import 'package:intl/intl.dart';

final _whole = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _withPaise = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

/// ₹ with Indian grouping (₹18,20,000). Paise are shown only when non-zero. Negative uses a true minus.
String formatInr(int paise) {
  final abs = paise.abs();
  final text = abs % 100 == 0 ? _whole.format(abs ~/ 100) : _withPaise.format(abs / 100);
  return paise < 0 ? '−$text' : text;
}

final _rupees = RegExp(r'^\d+(\.\d{1,2})?$');

/// Rupees typed by a person (commas, ₹ and spaces allowed, up to 2 decimals) to paise.
/// Null when empty, malformed or negative.
int? rupeesToPaise(String input) {
  final cleaned = input.replaceAll(RegExp(r'[,₹\s]'), '');
  if (!_rupees.hasMatch(cleaned)) return null;
  final parts = cleaned.split('.');
  final rupees = int.parse(parts[0]);
  final paise = parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0;
  return rupees * 100 + paise;
}

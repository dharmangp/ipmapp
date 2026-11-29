import 'package:intl/intl.dart';

final _qty = NumberFormat('#,##,##0.###', 'en_IN');

/// A quantity with Indian grouping and up to 3 decimals (trailing zeros dropped), then its unit: `1,250 bag`.
String formatQty(num qty, String unit) => '${_qty.format(qty)} $unit';

final _qtyInput = RegExp(r'^\d+(\.\d{1,3})?$');

/// A quantity typed by a person (commas and spaces allowed, up to 3 decimals). Null when empty, malformed or zero.
num? parseQty(String input) {
  final cleaned = input.replaceAll(RegExp(r'[,\s]'), '');
  if (!_qtyInput.hasMatch(cleaned)) return null;
  final value = num.parse(cleaned);
  if (value <= 0) return null;
  return value is double && value == value.truncateToDouble() ? value.toInt() : value;
}

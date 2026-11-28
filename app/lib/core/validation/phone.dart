/// Indian mobile numbers to E.164 (`+91XXXXXXXXXX`). Same rules as `public.normalize_in_phone`.
/// Returns null when the input is not an Indian mobile number.
String? normalizeIndianPhone(String raw) {
  var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('91')) {
    digits = digits.substring(2);
  } else if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (!RegExp(r'^[6-9][0-9]{9}$').hasMatch(digits)) return null;
  return '+91$digits';
}

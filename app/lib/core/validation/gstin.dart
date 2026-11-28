/// GSTIN validation: format plus the mod-36 check character. Same rules as `public.is_valid_gstin`.
library;

const _charset = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
final _format = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');

String normalizeGstin(String input) => input.trim().toUpperCase();

bool isValidGstin(String input) {
  final g = normalizeGstin(input);
  if (!_format.hasMatch(g)) return false;
  var sum = 0;
  for (var i = 0; i < 14; i++) {
    final value = _charset.indexOf(g[i]);
    final product = value * (i.isOdd ? 2 : 1);
    sum += product ~/ 36 + product % 36;
  }
  return _charset[(36 - sum % 36) % 36] == g[14];
}

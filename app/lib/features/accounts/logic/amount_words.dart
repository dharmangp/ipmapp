/// An amount in words, Indian system (thousand, lakh, crore): "Rupees One Lakh Eighteen Thousand Only".
library;

const _ones = [
  '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen',
  'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen',
];
const _tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];

String _below100(int n) => n < 20 ? _ones[n] : [_tens[n ~/ 10], if (n % 10 > 0) _ones[n % 10]].join(' ');

String _below1000(int n) => [
      if (n >= 100) '${_ones[n ~/ 100]} Hundred',
      if (n % 100 > 0) _below100(n % 100),
    ].join(' ');

String _words(int n) {
  if (n == 0) return 'Zero';
  final parts = <String>[];
  final crore = n ~/ 10000000;
  if (crore > 0) parts.add('${_words(crore)} Crore');
  final lakh = n % 10000000 ~/ 100000;
  if (lakh > 0) parts.add('${_below100(lakh)} Lakh');
  final thousand = n % 100000 ~/ 1000;
  if (thousand > 0) parts.add('${_below100(thousand)} Thousand');
  final rest = n % 1000;
  if (rest > 0) parts.add(_below1000(rest));
  return parts.join(' ');
}

String amountInWords(int paise) {
  final rupees = paise.abs() ~/ 100;
  final p = paise.abs() % 100;
  final minus = paise < 0 ? 'Minus ' : '';
  return 'Rupees $minus${_words(rupees)}${p > 0 ? ' and ${_below100(p)} Paise' : ''} Only';
}

import '../models/tally.dart';

String _x(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _amount(int paise) {
  final neg = paise < 0;
  final a = paise.abs();
  return '${neg ? '-' : ''}${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

/// A TallyPrime import file: ledger masters first, then the vouchers. In Tally a debit entry is
/// ISDEEMEDPOSITIVE Yes with a negative AMOUNT and a credit is No with a positive AMOUNT; our entries are
/// debit-positive, so the sign flips.
String tallyXml(TallyData d, TallyVoucherType type) {
  final b = StringBuffer()
    ..writeln('<ENVELOPE>')
    ..writeln('<HEADER>\n<TALLYREQUEST>Import Data</TALLYREQUEST>\n</HEADER>')
    ..writeln('<BODY>')
    ..writeln('<IMPORTDATA>')
    ..writeln('<REQUESTDESC>\n<REPORTNAME>All Masters</REPORTNAME>')
    ..writeln('<STATICVARIABLES>\n<SVCURRENTCOMPANY>${_x(d.company)}</SVCURRENTCOMPANY>\n</STATICVARIABLES>')
    ..writeln('</REQUESTDESC>')
    ..writeln('<REQUESTDATA>');
  for (final l in d.ledgers) {
    b
      ..writeln('<TALLYMESSAGE xmlns:UDF="TallyUDF">')
      ..writeln('<LEDGER NAME="${_x(l.name)}" ACTION="Create">')
      ..writeln('<NAME>${_x(l.name)}</NAME>')
      ..writeln('<PARENT>${_x(l.group)}</PARENT>')
      ..writeln('</LEDGER>')
      ..writeln('</TALLYMESSAGE>');
  }
  b
    ..writeln('</REQUESTDATA>')
    ..writeln('</IMPORTDATA>')
    ..writeln('<IMPORTDATA>')
    ..writeln('<REQUESTDESC>\n<REPORTNAME>Vouchers</REPORTNAME>')
    ..writeln('<STATICVARIABLES>\n<SVCURRENTCOMPANY>${_x(d.company)}</SVCURRENTCOMPANY>\n</STATICVARIABLES>')
    ..writeln('</REQUESTDESC>')
    ..writeln('<REQUESTDATA>');
  for (final v in d.vouchers) {
    b
      ..writeln('<TALLYMESSAGE xmlns:UDF="TallyUDF">')
      ..writeln('<VOUCHER VCHTYPE="${_x(v.vchType ?? type.tallyName)}" ACTION="Create">')
      ..writeln('<DATE>${_day(v.date)}</DATE>')
      ..writeln('<VOUCHERTYPENAME>${_x(v.vchType ?? type.tallyName)}</VOUCHERTYPENAME>')
      ..writeln('<VOUCHERNUMBER>${_x(v.number)}</VOUCHERNUMBER>')
      ..writeln('<NARRATION>${_x(v.narration ?? '')}</NARRATION>');
    for (final e in v.entries) {
      final debit = e.amountPaise > 0;
      b
        ..writeln('<ALLLEDGERENTRIES.LIST>')
        ..writeln('<LEDGERNAME>${_x(e.ledger)}</LEDGERNAME>')
        ..writeln('<ISDEEMEDPOSITIVE>${debit ? 'Yes' : 'No'}</ISDEEMEDPOSITIVE>')
        ..writeln('<AMOUNT>${_amount(-e.amountPaise)}</AMOUNT>')
        ..writeln('</ALLLEDGERENTRIES.LIST>');
    }
    b
      ..writeln('</VOUCHER>')
      ..writeln('</TALLYMESSAGE>');
  }
  b
    ..writeln('</REQUESTDATA>')
    ..writeln('</IMPORTDATA>')
    ..writeln('</BODY>')
    ..writeln('</ENVELOPE>');
  return b.toString();
}

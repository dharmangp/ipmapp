import 'xlsx.dart' show SheetData;

/// RFC 4180 CSV: quoted fields may hold commas, doubled quotes and line breaks; CRLF or LF; a leading BOM is
/// dropped; a trailing line break doesn't make an empty row.
List<List<String>> parseCsv(String text) {
  final s = text.startsWith('﻿') ? text.substring(1) : text;
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var i = 0;
  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  while (i < s.length) {
    final c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"' && field.isEmpty) {
      quoted = true;
    } else if (c == ',') {
      endField();
    } else if (c == '\r' || c == '\n') {
      endRow();
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
    } else {
      field.write(c);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

String _cell(String v) => v.contains(RegExp(r'[",\r\n]')) || v.startsWith(' ') || v.endsWith(' ')
    ? '"${v.replaceAll('"', '""')}"'
    : v;

/// Rows as CSV text with CRLF line ends, quoting only where needed.
String toCsv(List<List<String>> rows) => rows.map((r) => r.map(_cell).join(',')).join('\r\n') + (rows.isEmpty ? '' : '\r\n');

/// A CSV file as one sheet for the column-mapping page; cells trimmed, rows padded to the widest row.
SheetData csvSheet(String name, String text) {
  final rows = [
    for (final r in parseCsv(text)) [for (final c in r) c.trim()],
  ];
  final width = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
  return SheetData(name, [
    for (final r in rows) [...r, for (var i = r.length; i < width; i++) ''],
  ]);
}

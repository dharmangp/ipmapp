import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// One worksheet as trimmed text cells. Rows are padded to the sheet's widest row.
class SheetData {
  const SheetData(this.name, this.rows);

  final String name;
  final List<List<String>> rows;
}

/// Reads every worksheet of an .xlsx file. Numbers come back without a trailing `.0`.
/// Throws [FormatException] when the bytes are not an .xlsx workbook.
List<SheetData> readXlsx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('not an xlsx file');
  }
  XmlDocument? doc(String path) {
    final f = zip.findFile(path);
    return f == null ? null : XmlDocument.parse(utf8.decode(f.content));
  }

  final workbook = doc('xl/workbook.xml');
  if (workbook == null) throw const FormatException('not an xlsx file');
  final rels = <String, String>{
    for (final r in doc('xl/_rels/workbook.xml.rels')?.findAllElements('Relationship') ?? const <XmlElement>[])
      r.getAttribute('Id') ?? '': r.getAttribute('Target') ?? '',
  };
  final shared = [
    for (final si in doc('xl/sharedStrings.xml')?.findAllElements('si') ?? const <XmlElement>[]) _richText(si),
  ];

  final sheets = <SheetData>[];
  for (final s in workbook.findAllElements('sheet')) {
    final relId = s.attributes.firstWhere((a) => a.name.local == 'id', orElse: () => XmlAttribute(XmlName('id'), '')).value;
    var target = rels[relId] ?? '';
    if (target.startsWith('/')) {
      target = target.substring(1);
    } else {
      target = 'xl/$target';
    }
    final sheet = doc(target);
    if (sheet == null) continue;
    sheets.add(SheetData(s.getAttribute('name') ?? 'Sheet', _readRows(sheet, shared)));
  }
  return sheets;
}

String _richText(XmlElement si) {
  final b = StringBuffer();
  for (final child in si.childElements) {
    if (child.name.local == 't') {
      b.write(child.innerText);
    } else if (child.name.local == 'r') {
      for (final t in child.childElements.where((e) => e.name.local == 't')) {
        b.write(t.innerText);
      }
    }
  }
  return b.toString();
}

int _columnIndex(String ref) {
  var n = 0;
  for (final c in ref.codeUnits) {
    if (c < 65 || c > 90) break;
    n = n * 26 + (c - 64);
  }
  return n - 1;
}

String _number(String v) {
  final n = num.tryParse(v);
  if (n == null) return v;
  if (n is int) return n.toString();
  if (n == n.truncateToDouble() && n.abs() < 1e15) return n.toInt().toString();
  return double.parse(n.toStringAsFixed(10)).toString();
}

List<List<String>> _readRows(XmlDocument sheet, List<String> shared) {
  final byRow = <int, Map<int, String>>{};
  var maxRow = -1;
  var maxCol = -1;
  var nextRow = 0;
  for (final row in sheet.findAllElements('row')) {
    final r = (int.tryParse(row.getAttribute('r') ?? '') ?? (nextRow + 1)) - 1;
    nextRow = r + 1;
    var nextCol = 0;
    for (final c in row.childElements.where((e) => e.name.local == 'c')) {
      final ref = c.getAttribute('r');
      final col = ref == null ? nextCol : _columnIndex(ref);
      nextCol = col + 1;
      final type = c.getAttribute('t');
      final v = c.childElements.where((e) => e.name.local == 'v').map((e) => e.innerText).firstOrNull;
      final text = switch (type) {
        's' => shared.elementAtOrNull(int.tryParse(v ?? '') ?? -1) ?? '',
        'inlineStr' => c.childElements.where((e) => e.name.local == 'is').map(_richText).firstOrNull ?? '',
        'b' => v == '1' ? 'TRUE' : 'FALSE',
        'str' || 'e' => v ?? '',
        _ => v == null ? '' : _number(v),
      }
          .trim();
      if (text.isEmpty) continue;
      byRow.putIfAbsent(r, () => {})[col] = text;
      if (r > maxRow) maxRow = r;
      if (col > maxCol) maxCol = col;
    }
  }
  return [
    for (var r = 0; r <= maxRow; r++) [for (var c = 0; c <= maxCol; c++) byRow[r]?[c] ?? ''],
  ];
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _columnName(int index) {
  var n = index + 1;
  final b = StringBuffer();
  while (n > 0) {
    final m = (n - 1) % 26;
    b.write(String.fromCharCode(65 + m));
    n = (n - 1) ~/ 26;
  }
  return b.toString().split('').reversed.join();
}

final _plainNumber = RegExp(r'^-?\d{1,15}(\.\d+)?$');

/// Writes one worksheet. Cells that are plain numbers are stored as numbers, everything else as text.
Uint8List writeXlsx(String sheetName, List<List<String>> rows) {
  final name = sheetName.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ');
  final safeName = name.length > 31 ? name.substring(0, 31) : name;
  final sheet = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
  for (var r = 0; r < rows.length; r++) {
    sheet.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final v = rows[r][c];
      if (v.isEmpty) continue;
      final ref = '${_columnName(c)}${r + 1}';
      if (_plainNumber.hasMatch(v) && !(v.length > 1 && v.startsWith('0') && !v.startsWith('0.'))) {
        sheet.write('<c r="$ref"><v>$v</v></c>');
      } else {
        sheet.write('<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_esc(v)}</t></is></c>');
      }
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData></worksheet>');

  final archive = Archive()
    ..addFile(ArchiveFile.string(
        '[Content_Types].xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
            '</Types>'))
    ..addFile(ArchiveFile.string(
        '_rels/.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
            '</Relationships>'))
    ..addFile(ArchiveFile.string(
        'xl/workbook.xml',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
            'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
            '<sheets><sheet name="${_esc(safeName)}" sheetId="1" r:id="rId1"/></sheets></workbook>'))
    ..addFile(ArchiveFile.string(
        'xl/_rels/workbook.xml.rels',
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
            '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
            '</Relationships>'))
    ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet.toString()));
  return ZipEncoder().encodeBytes(archive);
}

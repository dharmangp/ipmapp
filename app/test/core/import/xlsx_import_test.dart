import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/core/import/column_mapping_page.dart';
import 'package:ipmapp/core/import/xlsx.dart';
import 'package:ipmapp/core/import/xlsx_import.dart';
import 'package:ipmapp/core/theme/app_theme.dart';
import 'package:ipmapp/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// An .xlsx laid out the way Excel saves one: shared strings plus numeric cells, one cell left empty.
Uint8List excelStyleWorkbook() {
  const workbook = '<?xml version="1.0" encoding="UTF-8"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="Items" sheetId="1" r:id="rId1"/></sheets></workbook>';
  const rels = '<?xml version="1.0" encoding="UTF-8"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
      'Target="worksheets/sheet1.xml"/></Relationships>';
  const shared = '<?xml version="1.0" encoding="UTF-8"?>'
      '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="7" uniqueCount="7">'
      '<si><t>Item Name</t></si><si><t>UOM</t></si><si><t>Brand</t></si><si><t>Rate</t></si>'
      '<si><t xml:space="preserve"> Cement OPC </t></si><si><r><t>ba</t></r><r><t>g</t></r></si><si><t>UltraTech</t></si>'
      '<si><t>TMT 12mm</t></si><si><t>kg</t></si></sst>';
  const sheet = '<?xml version="1.0" encoding="UTF-8"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
      '<row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c><c r="C1" t="s"><v>2</v></c><c r="D1" t="s"><v>3</v></c></row>'
      '<row r="2"><c r="A2" t="s"><v>4</v></c><c r="B2" t="s"><v>5</v></c><c r="C2" t="s"><v>6</v></c><c r="D2"><v>420</v></c></row>'
      '<row r="3"><c r="A3" t="s"><v>7</v></c><c r="B3" t="s"><v>8</v></c><c r="D3"><v>68.5</v></c></row>'
      '<row r="5"><c r="A5" t="inlineStr"><is><t>Putty</t></is></c><c r="B5" t="str"><v>kg</v></c><c r="D5"><v>12.0</v></c></row>'
      '</sheetData></worksheet>';
  final archive = Archive()
    ..addFile(ArchiveFile.string('xl/workbook.xml', workbook))
    ..addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels', rels))
    ..addFile(ArchiveFile.string('xl/sharedStrings.xml', shared))
    ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheet));
  return ZipEncoder().encodeBytes(archive);
}

const fields = [
  TargetField(key: 'name', label: 'Name', required: true, synonyms: ['item name', 'item', 'description', 'material']),
  TargetField(key: 'unit', label: 'Unit', required: true, synonyms: ['uom', 'units']),
  TargetField(key: 'brand', label: 'Brand', synonyms: ['make']),
  TargetField(key: 'rate', label: 'Rate', synonyms: ['price', 'unit rate']),
];

void main() {
  test('readXlsx reads shared strings, rich text, inline strings and numbers', () {
    final sheets = readXlsx(excelStyleWorkbook());
    expect(sheets.single.name, 'Items');
    expect(sheets.single.rows, [
      ['Item Name', 'UOM', 'Brand', 'Rate'],
      ['Cement OPC', 'bag', 'UltraTech', '420'],
      ['TMT 12mm', 'kg', '', '68.5'],
      ['', '', '', ''],
      ['Putty', 'kg', '', '12'],
    ]);
  });

  test('writeXlsx output reads back', () {
    final bytes = writeXlsx('FF&E', [
      ['Room', 'Item', 'Qty'],
      ['Living', 'Sofa <3-seater> & "co"', '1'],
    ]);
    final s = readXlsx(bytes).single;
    expect(s.name, 'FF&E');
    expect(s.rows[1], ['Living', 'Sofa <3-seater> & "co"', '1']);
    expect(utf8.decode(ZipDecoder().decodeBytes(bytes).findFile('[Content_Types].xml')!.content), contains('sheet1.xml'));
  });

  test('guessMapping matches labels and synonyms, each column once', () {
    expect(guessMapping(['Item Name', 'UOM', 'Brand', 'Rate'], fields), {'name': 0, 'unit': 1, 'brand': 2, 'rate': 3});
    expect(guessMapping(['Material description', 'Qty', 'Make'], fields), {'name': 0, 'brand': 2});
  });

  test('headerSignature is lower-case and trimmed', () {
    expect(headerSignature(['Item Name ', 'UOM']), 'item name|uom');
  });

  test('applyMapping drops empty rows and fills missing cells', () {
    final rows = applyMapping(readXlsx(excelStyleWorkbook()).single, 0, {'name': 0, 'unit': 1, 'brand': 2, 'rate': 3});
    expect(rows, hasLength(3));
    expect(rows[1], {'name': 'TMT 12mm', 'unit': 'kg', 'brand': '', 'rate': '68.5'});
  });

  testWidgets('ColumnMappingPage enables import once every required field is mapped', (tester) async {
    final bytes = writeXlsx('Sheet1', [
      ['Item Name', 'Measure', 'Brand'],
      ['Cement', 'bag', 'ACC'],
      ['Sand', 'cft', ''],
    ]);
    List<Map<String, String>>? done;
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [importMappingStoreProvider.overrideWithValue(MemoryMappingStore())],
      child: MaterialApp(
        theme: buildLightTheme(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ColumnMappingPage(purpose: 'catalog', fields: fields, bytes: bytes, onDone: (r) => done = r),
      ),
    ));
    await tester.pumpAndSettle();

    Finder importButton() => find.widgetWithText(FilledButton, 'Import 2 rows');
    expect(tester.widget<FilledButton>(importButton()).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('map-unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B: Measure').last);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(importButton()).onPressed, isNotNull);
    expect(find.text('cft'), findsOneWidget); // preview

    await tester.tap(importButton());
    await tester.pumpAndSettle();
    expect(done, [
      {'name': 'Cement', 'unit': 'bag', 'brand': 'ACC'},
      {'name': 'Sand', 'unit': 'cft', 'brand': ''},
    ]);
  });
}

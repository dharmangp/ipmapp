import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'xlsx.dart';

/// A field an import fills, with the header words that usually mean it.
class TargetField {
  const TargetField({required this.key, required this.label, this.required = false, this.synonyms = const []});

  final String key;
  final String label;
  final bool required;
  final List<String> synonyms;

  List<String> get _words => [label.toLowerCase(), key.toLowerCase(), ...synonyms.map((s) => s.toLowerCase())];
}

/// Field key → column index. Exact matches (label, key or synonym) win first, then headers containing a
/// synonym. Each column is used at most once; unmatched fields are absent.
Map<String, int> guessMapping(List<String> header, List<TargetField> fields) {
  final cells = [for (final h in header) h.trim().toLowerCase()];
  final used = <int>{};
  final result = <String, int>{};
  for (final exact in [true, false]) {
    for (final f in fields) {
      if (result.containsKey(f.key)) continue;
      for (var i = 0; i < cells.length; i++) {
        if (used.contains(i) || cells[i].isEmpty) continue;
        final hit = exact ? f._words.contains(cells[i]) : f._words.any((w) => cells[i].contains(w));
        if (hit) {
          result[f.key] = i;
          used.add(i);
          break;
        }
      }
    }
  }
  return result;
}

/// Lower-cased, trimmed headers joined with `|`, to recognise the same sheet layout next time.
String headerSignature(List<String> header) => [for (final h in header) h.trim().toLowerCase()].join('|');

/// Rows after [headerRow] as field key → cell text. Rows whose mapped cells are all empty are dropped.
List<Map<String, String>> applyMapping(SheetData sheet, int headerRow, Map<String, int> mapping) => [
      for (final row in sheet.rows.skip(headerRow + 1))
        if (mapping.values.any((c) => c < row.length && row[c].trim().isNotEmpty))
          {for (final e in mapping.entries) e.key: e.value < row.length ? row[e.value].trim() : ''},
    ];

/// FNV-1a, so saved mapping keys are the same on every platform and run.
String _hash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

String mappingKey(String purpose, List<String> header) => 'import_mapping.$purpose.${_hash(headerSignature(header))}';

/// Remembers the column choices for a sheet layout, per purpose.
abstract interface class MappingStore {
  Future<Map<String, int>?> load(String purpose, List<String> header);
  Future<void> save(String purpose, List<String> header, Map<String, int> mapping);
}

class PrefsMappingStore implements MappingStore {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<Map<String, int>?> load(String purpose, List<String> header) async {
    try {
      final v = await _prefs.getString(mappingKey(purpose, header));
      if (v == null) return null;
      return {
        for (final pair in v.split(',').where((p) => p.contains('=')))
          pair.split('=')[0]: int.parse(pair.split('=')[1]),
      };
    } catch (_) {
      return null; // storage unavailable or a stale value: fall back to guessing
    }
  }

  @override
  Future<void> save(String purpose, List<String> header, Map<String, int> mapping) async {
    try {
      await _prefs.setString(mappingKey(purpose, header), [for (final e in mapping.entries) '${e.key}=${e.value}'].join(','));
    } catch (_) {
      // Remembering is a convenience only.
    }
  }
}

class MemoryMappingStore implements MappingStore {
  final _saved = <String, Map<String, int>>{};

  @override
  Future<Map<String, int>?> load(String purpose, List<String> header) async => _saved[mappingKey(purpose, header)];

  @override
  Future<void> save(String purpose, List<String> header, Map<String, int> mapping) async =>
      _saved[mappingKey(purpose, header)] = Map.of(mapping);
}

final importMappingStoreProvider = Provider<MappingStore>((ref) => PrefsMappingStore());

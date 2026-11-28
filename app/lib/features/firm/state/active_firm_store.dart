import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which firm the user last worked in, on this device.
abstract interface class ActiveFirmStore {
  Future<String?> read();

  /// Null forgets the stored firm.
  Future<void> write(String? id);
}

final activeFirmStoreProvider = Provider<ActiveFirmStore>((ref) => SharedPrefsActiveFirmStore());

class SharedPrefsActiveFirmStore implements ActiveFirmStore {
  static const key = 'active_firm_id';

  final _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read() => _prefs.getString(key);

  @override
  Future<void> write(String? id) => id == null ? _prefs.remove(key) : _prefs.setString(key, id);
}

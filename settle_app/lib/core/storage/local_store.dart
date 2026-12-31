import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provided in `main()` after loading SharedPreferences. Null in widget tests.
final sharedPrefsProvider = Provider<SharedPreferences?>((ref) => null);

/// JSON-safe local persistence helper that silently no-ops in tests.
class LocalStore {
  LocalStore(this._prefs);
  final SharedPreferences? _prefs;

  String? getString(String key) => _prefs?.getString(key);
  bool? getBool(String key) => _prefs?.getBool(key);
  int? getInt(String key) => _prefs?.getInt(key);

  Future<void> setString(String key, String value) async {
    await _prefs?.setString(key, value);
  }

  Future<void> setBool(String key, bool value) async {
    await _prefs?.setBool(key, value);
  }

  Future<void> setInt(String key, int value) async {
    await _prefs?.setInt(key, value);
  }

  Future<void> remove(String key) async {
    await _prefs?.remove(key);
  }
}

final localStoreProvider = Provider<LocalStore>((ref) {
  return LocalStore(ref.watch(sharedPrefsProvider));
});

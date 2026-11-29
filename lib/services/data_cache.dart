import 'package:shared_preferences/shared_preferences.dart';

/// Keeps route / fare data downloaded by the update check (raw JSON text).
class DataCache {
  DataCache(this._prefs);

  static const routesKey = 'data.routes_json';
  static const faresKey = 'data.fares_json';

  final SharedPreferences _prefs;

  String? read(String key) => _prefs.getString(key);

  Future<void> write(String key, String json) => _prefs.setString(key, json);

  Future<void> remove(String key) => _prefs.remove(key);
}

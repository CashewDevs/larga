import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user settings locally.
class SettingsService {
  SettingsService(this._prefs);

  static const _themeModeKey = 'theme_mode';

  final SharedPreferences _prefs;

  ThemeMode get themeMode => ThemeMode.values.asNameMap()[_prefs.getString(_themeModeKey)] ?? ThemeMode.system;

  Future<void> setThemeMode(ThemeMode mode) => _prefs.setString(_themeModeKey, mode.name);
}

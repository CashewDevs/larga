import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user settings locally.
class SettingsService {
  SettingsService(this._prefs);

  static const _themeModeKey = 'theme_mode';
  static const _fareDiscountKey = 'fare_discount';

  final SharedPreferences _prefs;

  ThemeMode get themeMode => ThemeMode.values.asNameMap()[_prefs.getString(_themeModeKey)] ?? ThemeMode.system;

  Future<void> setThemeMode(ThemeMode mode) => _prefs.setString(_themeModeKey, mode.name);

  /// Student / senior / PWD discount applied to fare estimates.
  bool get fareDiscount => _prefs.getBool(_fareDiscountKey) ?? false;

  Future<void> setFareDiscount(bool value) => _prefs.setBool(_fareDiscountKey, value);
}

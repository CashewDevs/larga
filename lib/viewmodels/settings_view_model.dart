import 'package:flutter/material.dart';

import '../services/settings_service.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel(this._service)
      : _themeMode = _service.themeMode,
        _fareDiscount = _service.fareDiscount;

  final SettingsService _service;
  ThemeMode _themeMode;
  bool _fareDiscount;

  ThemeMode get themeMode => _themeMode;
  bool get fareDiscount => _fareDiscount;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _service.setThemeMode(mode);
  }

  Future<void> setFareDiscount(bool value) async {
    if (value == _fareDiscount) return;
    _fareDiscount = value;
    notifyListeners();
    await _service.setFareDiscount(value);
  }
}

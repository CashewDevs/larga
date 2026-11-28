import 'package:flutter/material.dart';

import '../services/settings_service.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel(this._service) : _themeMode = _service.themeMode;

  final SettingsService _service;
  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _service.setThemeMode(mode);
  }
}

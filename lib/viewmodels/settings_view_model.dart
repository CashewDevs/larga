import 'package:flutter/material.dart';

import '../services/settings_service.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel(this._service)
      : _themeMode = _service.themeMode,
        _fareDiscount = _service.fareDiscount,
        _welcomed = _service.welcomed,
        _locationConsent = _service.locationConsent,
        _tripNoticeSeen = _service.tripNoticeSeen;

  final SettingsService _service;
  ThemeMode _themeMode;
  bool _fareDiscount;
  bool _welcomed;
  bool _locationConsent;
  bool _tripNoticeSeen;

  ThemeMode get themeMode => _themeMode;
  bool get fareDiscount => _fareDiscount;

  /// First-run screen shown (location use, terms).
  bool get welcomed => _welcomed;

  /// Location may be used: the user tapped "Allow location" (or Start trip).
  bool get locationConsent => _locationConsent;

  /// The "location with the screen off" notice was shown before a guided trip.
  bool get tripNoticeSeen => _tripNoticeSeen;

  Future<void> finishWelcome({required bool allowLocation}) async {
    _welcomed = true;
    if (allowLocation) _locationConsent = true;
    notifyListeners();
    await _service.setWelcomed();
    if (allowLocation) await _service.setLocationConsent(true);
  }

  Future<void> allowLocation() async {
    if (_locationConsent) return;
    _locationConsent = true;
    notifyListeners();
    await _service.setLocationConsent(true);
  }

  Future<void> markTripNoticeSeen() async {
    if (_tripNoticeSeen) return;
    _tripNoticeSeen = true;
    notifyListeners();
    await _service.setTripNoticeSeen();
  }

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

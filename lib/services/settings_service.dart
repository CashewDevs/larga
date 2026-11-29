import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user settings locally.
class SettingsService {
  SettingsService(this._prefs);

  static const _themeModeKey = 'theme_mode';
  static const _fareDiscountKey = 'fare_discount';
  static const _welcomedKey = 'welcomed_v1';
  static const _locationConsentKey = 'location_consent';
  static const _tripNoticeKey = 'trip_location_notice_seen';

  final SharedPreferences _prefs;

  ThemeMode get themeMode => ThemeMode.values.asNameMap()[_prefs.getString(_themeModeKey)] ?? ThemeMode.system;

  Future<void> setThemeMode(ThemeMode mode) => _prefs.setString(_themeModeKey, mode.name);

  /// Student / senior / PWD discount applied to fare estimates.
  bool get fareDiscount => _prefs.getBool(_fareDiscountKey) ?? false;

  Future<void> setFareDiscount(bool value) => _prefs.setBool(_fareDiscountKey, value);

  /// The first-run screen (what the app does with location, terms) has been shown.
  bool get welcomed => _prefs.getBool(_welcomedKey) ?? false;

  Future<void> setWelcomed() => _prefs.setBool(_welcomedKey, true);

  /// The user chose to let the app use their location (asked for only after this).
  bool get locationConsent => _prefs.getBool(_locationConsentKey) ?? false;

  Future<void> setLocationConsent(bool value) => _prefs.setBool(_locationConsentKey, value);

  /// The notice about location with the screen off has been shown before a guided trip.
  bool get tripNoticeSeen => _prefs.getBool(_tripNoticeKey) ?? false;

  Future<void> setTripNoticeSeen() => _prefs.setBool(_tripNoticeKey, true);
}

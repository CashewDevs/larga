import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum LocationStatus { unknown, serviceDisabled, denied, deniedForever, granted }

/// Thin wrapper around geolocator so view-models never touch the plugin directly.
class LocationService {
  Future<LocationStatus> checkStatus({bool request = true}) async {
    if (!await Geolocator.isLocationServiceEnabled()) return LocationStatus.serviceDisabled;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && request) {
      permission = await Geolocator.requestPermission();
    }
    return switch (permission) {
      LocationPermission.always || LocationPermission.whileInUse => LocationStatus.granted,
      LocationPermission.deniedForever => LocationStatus.deniedForever,
      _ => LocationStatus.denied,
    };
  }

  Future<LatLng?> lastKnown() async {
    final p = await Geolocator.getLastKnownPosition();
    return p == null ? null : LatLng(p.latitude, p.longitude);
  }

  /// GPS updates. With [background] (trip guidance) Android keeps them coming with the
  /// screen off through a foreground service, which shows its own ongoing notification.
  Stream<LatLng> positions({bool background = false}) {
    final LocationSettings settings;
    if (background && defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        intervalDuration: const Duration(seconds: 3),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Lugar Lang is guiding your trip',
          notificationText: 'Following your location to tell you when to para. Stop the trip in the app.',
          notificationChannelName: 'Trip guidance',
          notificationIcon: AndroidResource(name: 'ic_stat_lugarlang', defType: 'drawable'),
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    } else {
      settings = const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5);
    }
    return Geolocator.getPositionStream(locationSettings: settings).map((p) => LatLng(p.latitude, p.longitude));
  }

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}

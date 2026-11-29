import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/location_service.dart';

class LocationViewModel extends ChangeNotifier {
  LocationViewModel(this._service);

  final LocationService _service;

  LocationStatus _status = LocationStatus.unknown;
  LatLng? _position;
  StreamSubscription<LatLng>? _subscription;
  bool _busy = false;
  bool _background = false;

  LocationStatus get status => _status;
  LatLng? get position => _position;
  bool get isGranted => _status == LocationStatus.granted;

  /// Checks (and optionally asks for) permission, then starts following the GPS.
  Future<void> start({bool request = true}) async {
    if (_busy) return;
    _busy = true;
    try {
      _status = await _service.checkStatus(request: request);
      notifyListeners();
      if (!isGranted) return;
      _position ??= await _service.lastKnown();
      notifyListeners();
      _subscription ??= _subscribe();
    } finally {
      _busy = false;
    }
  }

  StreamSubscription<LatLng> _subscribe() => _service.positions(background: _background).listen(
        (p) {
          _position = p;
          notifyListeners();
        },
        onError: (Object _) {
          // The stream errors when location gets switched off; re-check status.
          _subscription?.cancel();
          _subscription = null;
          start(request: false);
        },
      );

  /// Trip guidance: keep receiving positions with the screen off (Android foreground service).
  Future<void> setFollowInBackground(bool on) async {
    if (on == _background) return;
    _background = on;
    if (_subscription == null) return;
    await _subscription!.cancel();
    _subscription = isGranted ? _subscribe() : null;
  }

  /// Sends the user to the right system screen for the current problem.
  Future<void> fix() async {
    switch (_status) {
      case LocationStatus.serviceDisabled:
        await _service.openLocationSettings();
      case LocationStatus.deniedForever:
        await _service.openAppSettings();
      case LocationStatus.denied || LocationStatus.unknown:
        await start();
      case LocationStatus.granted:
        break;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

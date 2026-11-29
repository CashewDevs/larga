import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/trip.dart';
import '../models/trip_alert.dart';
import '../services/trip_alert_service.dart';
import 'location_view_model.dart';

/// Guided trip: follows the GPS (also with the screen off on Android) and fires "get ready",
/// "para now" and "arrived" alerts with vibration, a notification and an in-app popup.
class TripGuidanceViewModel extends ChangeNotifier {
  TripGuidanceViewModel({required this._location, required this._alerts});

  final LocationViewModel _location;
  final TripAlertService _alerts;
  static const _distance = Distance();

  TripOption? _trip;
  String _destinationName = '';
  List<TripAlert> _queue = const [];
  int _next = 0;
  double? _distanceToNext;
  TripAlert? _popup;
  TripAlert? _lastFired;

  bool get active => _trip != null;
  TripOption? get trip => _trip;
  String get destinationName => _destinationName;

  /// The next alert that will fire (where the rider is heading now).
  TripAlert? get nextAlert => active && _next < _queue.length ? _queue[_next] : null;

  /// Straight-line metres to [nextAlert]'s point, once there is a GPS fix.
  double? get distanceToNext => _distanceToNext;

  /// Most recent alert, for the banner.
  TripAlert? get lastFired => _lastFired;

  /// The view shows each alert once as a popup.
  TripAlert? takePopup() {
    final popup = _popup;
    _popup = null;
    return popup;
  }

  /// Returns false when location isn't available (permission / GPS off).
  Future<bool> start(TripOption trip, {required LatLng destination, required String destinationName}) async {
    if (!_location.isGranted) {
      await _location.start();
      if (!_location.isGranted) return false;
    }
    await _alerts.requestPermission();
    stop(notify: false);
    _trip = trip;
    _destinationName = destinationName;
    _queue = buildTripAlerts(trip, destination: destination, destinationName: destinationName);
    _next = 0;
    _lastFired = null;
    _location.addListener(_onPosition);
    await _location.setFollowInBackground(true);
    notifyListeners();
    _onPosition();
    return true;
  }

  void stop({bool notify = true}) {
    if (_trip == null) return;
    _location.removeListener(_onPosition);
    _location.setFollowInBackground(false);
    _trip = null;
    _distanceToNext = null;
    if (notify) notifyListeners();
  }

  void _onPosition() {
    final position = _location.position;
    if (!active || position == null || _next >= _queue.length) return;

    bool within(TripAlert a) => _distance(position, a.point) <= a.radius;
    final current = _queue[_next];
    final after = _next + 1 < _queue.length ? _queue[_next + 1] : null;
    TripAlert? fire;
    if (current.kind == TripAlertKind.getReady && after != null && within(after)) {
      // Missed "get ready" (GPS jump, short ride): go straight to "para now".
      fire = after;
      _next += 2;
    } else if (within(current)) {
      // Never skip "para now" for "arrived" while still at the para pin, even when the
      // destination is right next to it: the rider must be told to get off first.
      fire = current;
      _next += 1;
    } else if (current.kind == TripAlertKind.paraNow && after?.kind == TripAlertKind.arrived && within(after!)) {
      // Away from the para pin but at the destination: they got off; "para now" was missed.
      fire = after;
      _next += 2;
    }
    final upcoming = nextAlert;
    _distanceToNext = upcoming == null ? null : _distance(position, upcoming.point);

    if (fire != null) {
      _lastFired = fire;
      _popup = fire;
      _alerts.fire(fire);
      if (fire.kind == TripAlertKind.arrived) {
        stop(notify: false);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    stop(notify: false);
    super.dispose();
  }
}

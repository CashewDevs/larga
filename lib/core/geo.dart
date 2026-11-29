import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Flat x/y metres around a reference point (equirectangular). Metro Cebu is ~25 km
/// across, so the error stays well under 0.5% and distances are a cheap sqrt.
class LocalProjection {
  LocalProjection({this.lat0 = 10.31, this.lng0 = 123.9})
      : _mPerDegLat = _metresPerDegLat(lat0),
        _mPerDegLng = _metresPerDegLng(lat0);

  final double lat0;
  final double lng0;
  final double _mPerDegLat;
  final double _mPerDegLng;

  static double _metresPerDegLat(double lat) {
    final p = lat * math.pi / 180;
    return 111132.92 - 559.82 * math.cos(2 * p) + 1.175 * math.cos(4 * p);
  }

  static double _metresPerDegLng(double lat) {
    final p = lat * math.pi / 180;
    return 111412.84 * math.cos(p) - 93.5 * math.cos(3 * p) + 0.118 * math.cos(5 * p);
  }

  double x(LatLng p) => (p.longitude - lng0) * _mPerDegLng;
  double y(LatLng p) => (p.latitude - lat0) * _mPerDegLat;

  LatLng toLatLng(double x, double y) => LatLng(lat0 + y / _mPerDegLat, lng0 + x / _mPerDegLng);

  double distance(LatLng a, LatLng b) => math.sqrt(math.pow(x(a) - x(b), 2) + math.pow(y(a) - y(b), 2));
}

double hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

/// Compass bearing (0° = north, 90° = east) of the vector (dx east, dy north).
double bearingOf(double dx, double dy) => (math.atan2(dx, dy) * 180 / math.pi + 360) % 360;

enum Compass {
  north,
  northeast,
  east,
  southeast,
  south,
  southwest,
  west,
  northwest;

  /// Nearest of the 8 compass points to [bearing] (degrees, any range).
  static Compass fromBearing(double bearing) {
    final b = (bearing % 360 + 360) % 360;
    return Compass.values[((b + 22.5) ~/ 45) % 8];
  }

  String get word => name;
}

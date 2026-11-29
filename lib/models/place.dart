import 'package:latlong2/latlong.dart';

enum PlaceKind { myLocation, landmark, search, pin }

/// A trip start or destination.
class Place {
  const Place({required this.kind, required this.name, this.point, this.subtitle, this.codes = const []});

  /// Follows the GPS; [point] is resolved when planning.
  const Place.myLocation() : this(kind: PlaceKind.myLocation, name: 'My location');

  final PlaceKind kind;
  final String name;

  /// Null only for [PlaceKind.myLocation].
  final LatLng? point;

  /// Second line in lists (address, routes that pass, coordinates).
  final String? subtitle;

  /// Jeep codes that pass this landmark.
  final List<String> codes;

  bool get isMyLocation => kind == PlaceKind.myLocation;
}

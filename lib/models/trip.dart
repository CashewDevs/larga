import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import 'fare.dart';
import 'jeep_route.dart';

/// Where you board or get off a jeep, with the road direction at that spot.
class StopInfo {
  const StopInfo({required this.point, required this.bearing, this.landmark});

  final LatLng point;

  /// Direction the jeep is travelling here (degrees, 0 = north).
  final double bearing;

  /// Nearest known landmark, if one is close enough to name.
  final String? landmark;

  Compass get heading => Compass.fromBearing(bearing);

  /// The Philippines drives on the right, so the curb on the jeep's right is where
  /// passengers wait and get off.
  Compass get side => Compass.fromBearing(bearing + 90);

  /// "near JY Square Mall", or null when no landmark is close.
  String? get nearText => landmark == null ? null : 'near $landmark';
}

enum WalkKind { toStop, transfer, toDestination }

sealed class TripLeg {
  const TripLeg({required this.meters, required this.seconds});

  final double meters;
  final double seconds;
}

/// Walking is drawn as a dashed straight line for the MVP.
class WalkLeg extends TripLeg {
  const WalkLeg({
    required this.from,
    required this.to,
    required this.kind,
    required super.meters,
    required super.seconds,
  });

  final LatLng from;
  final LatLng to;
  final WalkKind kind;

  /// "≈ 4 min walk".
  String get label => '${formatDuration(seconds)} walk';
}

class RideLeg extends TripLeg {
  const RideLeg({
    required this.route,
    required this.direction,
    required this.board,
    required this.alight,
    required this.path,
    required this.fare,
    required super.meters,
    required super.seconds,
  });

  final JeepRoute route;
  final RouteDirection direction;
  final StopInfo board;
  final StopInfo alight;

  /// Road geometry between [board] and [alight], for drawing.
  final List<LatLng> path;

  /// Estimated fare in pesos (already discounted when the discount setting is on).
  final double fare;

  /// "SM City Cebu" from the headsign "to SM City Cebu".
  String get toward => direction.headsign.replaceFirst(RegExp(r'^to\s+', caseSensitive: false), '');

  /// "Wait on the east side of the road, jeep heading north toward SM City Cebu".
  String get waitText => '$waitSideText, jeep heading ${board.heading.word} toward $toward';

  /// "Wait on the east side of the road".
  String get waitSideText => 'Wait on the ${board.side.word} side of the road';

  /// "Jeep heading north toward SM City Cebu".
  String get headingText => 'Jeep heading ${board.heading.word} toward $toward';

  /// "Para (get off) near Ayala Center Cebu".
  String get paraText => 'Para (get off) ${alight.nearText ?? 'at the pin on the map'}';

  /// "You get off on the west side of the road".
  String get alightSideText => 'You get off on the ${alight.side.word} side of the road';

  String get fareText => formatFareEstimate(fare);
}

/// One way to get from A to B: walk → jeep → (walk → jeep) → walk.
class TripOption {
  TripOption({required this.legs, required this.transferPenalty});

  final List<TripLeg> legs;

  /// Extra seconds per transfer (waiting for the second jeep).
  final double transferPenalty;

  late final List<RideLeg> rides = [for (final l in legs) if (l is RideLeg) l];
  late final List<WalkLeg> walks = [for (final l in legs) if (l is WalkLeg) l];

  int get transfers => rides.length - 1;

  late final double totalSeconds =
      legs.fold<double>(0, (s, l) => s + l.seconds) + transfers * transferPenalty;
  late final double walkMeters = walks.fold<double>(0, (s, l) => s + l.meters);
  late final double walkSeconds = walks.fold<double>(0, (s, l) => s + l.seconds);
  late final double rideMeters = rides.fold<double>(0, (s, l) => s + l.meters);
  late final double fare = rides.fold<double>(0, (s, l) => s + l.fare);

  /// Route codes in riding order, e.g. ["13C", "03Q"].
  List<String> get codes => [for (final r in rides) r.route.code];

  /// Identifies options that use the same jeeps in the same order.
  String get key => codes.join('>');
}

enum TripSort {
  fastest('Fastest'),
  cheapest('Cheapest'),
  leastWalking('Least walking');

  const TripSort(this.label);

  final String label;
}

/// Sorted copy; ties fall back to total time.
List<TripOption> sortTrips(Iterable<TripOption> options, TripSort by) {
  final list = [...options];
  int byTime(TripOption a, TripOption b) => a.totalSeconds.compareTo(b.totalSeconds);
  list.sort(switch (by) {
    TripSort.fastest => byTime,
    TripSort.cheapest => (a, b) {
        final c = a.fare.compareTo(b.fare);
        return c != 0 ? c : byTime(a, b);
      },
    TripSort.leastWalking => (a, b) {
        final c = a.walkMeters.compareTo(b.walkMeters);
        return c != 0 ? c : byTime(a, b);
      },
  });
  return list;
}

/// "≈ 7 min", "≈ 1 h 5 min". Rounded up, at least 1 min.
String formatDuration(double seconds) {
  var minutes = (seconds / 60).ceil();
  if (minutes < 1) minutes = 1;
  if (minutes < 60) return '≈ $minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '≈ $h h' : '≈ $h h $m min';
}

/// "350 m", "2.4 km".
String formatDistance(double meters) =>
    meters < 1000 ? '${(meters / 10).round() * 10} m' : '${(meters / 1000).toStringAsFixed(1)} km';

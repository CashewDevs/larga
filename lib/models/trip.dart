import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import 'fare.dart';
import 'jeep_route.dart';

/// Whether you have to cross the road between the curb where the jeep stops and where
/// you walk from (boarding) or to (getting off).
enum Crossing {
  /// You are already on the curb side.
  none,

  /// The jeep stops on the far side of the road.
  cross,

  /// Too close to the road to tell (or a transfer); rely on the pin on the map.
  unknown,
}

/// Where you board or get off a jeep, with the road direction at that spot.
class StopInfo {
  const StopInfo({
    required this.point,
    required this.curb,
    required this.bearing,
    this.landmark,
    this.landmarkSameSide,
    this.crossing = Crossing.unknown,
  });

  /// On the route line (road centre).
  final LatLng point;

  /// Where to stand: a few metres to the right of the line, on the curb where the jeep
  /// stops. The Philippines drives on the right, so that is the right of travel.
  final LatLng curb;

  /// Direction the jeep is travelling here (degrees, 0 = north).
  final double bearing;

  /// Nearest known landmark, if one is close enough to name.
  final String? landmark;

  /// True when [landmark] is on the curb side, false when it is across the road, null
  /// when it is too close to the road to say.
  final bool? landmarkSameSide;

  final Crossing crossing;

  Compass get heading => Compass.fromBearing(bearing);

  /// Compass side of the curb (right of travel). Not shown to riders, who can't be
  /// expected to know north on the street; see [landmarkCue] and [crossing] instead.
  Compass get side => Compass.fromBearing(bearing + 90);

  /// "near JY Square Mall", or null when no landmark is close.
  String? get nearText => landmark == null ? null : 'near $landmark';

  /// "On the same side as CIT" / "Across the road from CIT" / "Near CIT".
  String? get landmarkCue => landmark == null
      ? null
      : switch (landmarkSameSide) {
          true => 'On the same side as $landmark',
          false => 'Across the road from $landmark',
          null => 'Near $landmark',
        };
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
    this.boardIndex = 0,
    this.alightIndex = 0,
    this.boardsAtStart = false,
  });

  final JeepRoute route;
  final RouteDirection direction;
  final StopInfo board;
  final StopInfo alight;

  /// Road geometry between [board] and [alight], for drawing.
  final List<LatLng> path;

  /// Estimated fare in pesos (already discounted when the discount setting is on).
  final double fare;

  /// Positions of the stops among the planner's resampled route points (planner-internal,
  /// used to move a stop when street walking distances are known).
  final int boardIndex;
  final int alightIndex;

  /// Boarding where the route starts (its terminal): jeeps leave there nearly empty, so
  /// it's the easiest place to get a seat. Riders transfer at E-Mall or Parkmall for this.
  final bool boardsAtStart;

  /// Shown at the wait step when [boardsAtStart].
  static const startText = 'The route starts here, so jeeps leave nearly empty: easy to get a seat';

  /// "SM City Cebu" from the headsign "to SM City Cebu".
  String get toward => direction.headsign.replaceFirst(RegExp(r'^to\s+', caseSensitive: false), '');

  /// "Cross the road, then wait at the pin".
  String get waitTitle => switch (board.crossing) {
        Crossing.none => 'Wait at the pin, on your side of the road',
        Crossing.cross => 'Cross the road, then wait at the pin',
        Crossing.unknown => 'Wait at the pin on the map',
      };

  /// "Face the road: 10F to Colon comes from your left". Jeeps keep right, so standing
  /// on their curb and facing the road, they always approach from your left.
  String get lookText => 'Face the road: ${route.code} to $toward comes from your left';

  /// Everything a rider needs at the stop, in one sentence list.
  String get waitText => [waitTitle, ?board.landmarkCue, lookText].join('. ');

  /// "Para (get off) near Ayala Center Cebu".
  String get paraText => 'Para (get off) ${alight.nearText ?? 'at the pin on the map'}';

  /// After getting off on the last jeep: do you cross to reach the destination?
  /// Null on a transfer (the next wait step says it).
  String? get afterAlightText => switch (alight.crossing) {
        Crossing.none => 'Your destination is on this side, no need to cross',
        Crossing.cross => 'Then cross the road to reach your destination',
        Crossing.unknown => null,
      };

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

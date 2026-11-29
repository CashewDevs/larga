import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'trip.dart';

enum TripAlertKind { getReady, paraNow, arrived }

/// One alert during trip guidance: fires once when the rider comes within [radius] of [point].
class TripAlert {
  const TripAlert({
    required this.kind,
    required this.point,
    required this.radius,
    required this.title,
    required this.body,
    this.rideIndex,
  });

  final TripAlertKind kind;
  final LatLng point;

  /// Metres.
  final double radius;
  final String title;
  final String body;

  /// Which jeep of the trip (null for [TripAlertKind.arrived]).
  final int? rideIndex;

  /// Vibration pattern (Android: wait, buzz, wait, buzz… in ms): stronger the closer it is.
  List<int> get vibration => switch (kind) {
        TripAlertKind.getReady => const [0, 350, 150, 350],
        TripAlertKind.paraNow => const [0, 700, 200, 700, 200, 700],
        TripAlertKind.arrived => const [0, 300, 120, 300],
      };

  /// Stable notification id, so a repeated alert replaces the old one.
  int get notificationId => 100 + (rideIndex ?? 9) * 10 + kind.index;
}

/// Alerts for a trip, in the order they should fire: for each jeep "get ready" then
/// "para now" near the get-off pin, then "arrived" at the destination.
List<TripAlert> buildTripAlerts(
  TripOption trip, {
  required LatLng destination,
  required String destinationName,
  double getReadyMeters = 400,
  double paraNowMeters = 120,
  double arrivedMeters = 60,
}) {
  final alerts = <TripAlert>[];
  for (final (i, ride) in trip.rides.indexed) {
    final last = i == trip.rides.length - 1;
    final where = ride.alight.nearText ?? 'at the pin on the map';
    final then = last
        ? (ride.afterAlightText ?? 'Then walk to $destinationName.')
        : 'Then walk to the next jeep, ${trip.rides[i + 1].route.code}.';
    alerts
      ..add(TripAlert(
        kind: TripAlertKind.getReady,
        rideIndex: i,
        point: ride.alight.curb,
        // Short rides: don't fire the moment you board.
        radius: math.min(getReadyMeters, ride.meters * 0.6),
        title: 'Get ready to para',
        body: 'Your stop is coming up, $where. Move near the back of the ${ride.route.code}.',
      ))
      ..add(TripAlert(
        kind: TripAlertKind.paraNow,
        rideIndex: i,
        point: ride.alight.curb,
        radius: paraNowMeters,
        title: 'Para now! Say "Lugar lang!"',
        body: 'Get off $where. ${then.endsWith('.') ? then : '$then.'}',
      ));
  }
  alerts.add(TripAlert(
    kind: TripAlertKind.arrived,
    point: destination,
    radius: arrivedMeters,
    title: 'You have arrived',
    body: 'You are at $destinationName. Ingat!',
  ));
  return alerts;
}

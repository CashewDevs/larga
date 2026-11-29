import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:lugar_lang/models/fare.dart';
import 'package:lugar_lang/models/jeep_route.dart';
import 'package:lugar_lang/models/trip.dart';
import 'package:lugar_lang/models/trip_alert.dart';
import 'package:lugar_lang/services/location_service.dart';
import 'package:lugar_lang/services/trip_alert_service.dart';
import 'package:lugar_lang/services/trip_planner.dart';
import 'package:lugar_lang/viewmodels/location_view_model.dart';
import 'package:lugar_lang/viewmodels/trip_guidance_view_model.dart';

/// GPS we can move by hand.
class _FakeLocation extends LocationService {
  final controller = StreamController<LatLng>.broadcast();
  bool background = false;

  @override
  Future<LocationStatus> checkStatus({bool request = true}) async => LocationStatus.granted;

  @override
  Future<LatLng?> lastKnown() async => null;

  @override
  Stream<LatLng> positions({bool background = false}) {
    this.background = background;
    return controller.stream;
  }
}

/// Records alerts instead of vibrating / notifying.
class _FakeAlerts extends TripAlertService {
  final fired = <TripAlert>[];

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> fire(TripAlert alert) async => fired.add(alert);
}

void main() {
  late FareTable fares;
  late TripOption trip;
  const south = LatLng(10.30, 123.90), north = LatLng(10.34, 123.90);
  const from = LatLng(10.301, 123.9005), to = LatLng(10.335, 123.9005);

  setUpAll(() {
    fares = FareTable.fromJson(jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>);
    final route = JeepRoute(
      code: 'N1',
      name: 'South – North',
      type: JeepType.traditional,
      verified: false,
      sources: const [],
      directions: [
        RouteDirection(
          id: 'N1-fwd',
          headsign: 'to North',
          waypoints: const [Waypoint(name: 'North Plaza', point: LatLng(10.3352, 123.9002))],
          path: const [south, north],
        ),
      ],
    );
    trip = TripPlanner([route], fares).plan(from, to).single;
  });

  test('alerts: get ready, para now, arrived, in that order', () {
    final alerts = buildTripAlerts(trip, destination: to, destinationName: 'the office');
    expect(alerts.map((a) => a.kind), [TripAlertKind.getReady, TripAlertKind.paraNow, TripAlertKind.arrived]);
    expect(alerts[1].title, contains('Lugar lang'));
    expect(alerts[1].body, contains('North Plaza'));
    expect(alerts[1].body, contains('no need to cross'));
    expect(alerts[0].point, trip.rides.single.alight.curb);
    expect(alerts.last.body, contains('the office'));
  });

  group('guidance', () {
    late _FakeLocation gps;
    late _FakeAlerts alerts;
    late LocationViewModel location;
    late TripGuidanceViewModel guidance;

    Future<void> moveTo(double lat) async {
      gps.controller.add(LatLng(lat, 123.9005));
      await Future<void>.delayed(Duration.zero);
    }

    setUp(() {
      gps = _FakeLocation();
      alerts = _FakeAlerts();
      location = LocationViewModel(gps);
      guidance = TripGuidanceViewModel(location: location, alerts: alerts);
    });

    test('rides along and fires each alert once, then stops', () async {
      expect(await guidance.start(trip, destination: to, destinationName: 'the office'), isTrue);
      expect(guidance.active, isTrue);
      expect(gps.background, isTrue, reason: 'keeps tracking with the screen off');

      await moveTo(10.301); // at the stop
      await moveTo(10.320); // riding, ~1.6 km to go
      expect(alerts.fired, isEmpty);
      expect(guidance.distanceToNext, greaterThan(1000));

      await moveTo(10.3320); // ~350 m before the para pin
      expect(alerts.fired.map((a) => a.kind), [TripAlertKind.getReady]);
      expect(guidance.takePopup()?.kind, TripAlertKind.getReady);
      expect(guidance.takePopup(), isNull, reason: 'each popup shows once');

      await moveTo(10.3322); // still near: no repeat
      expect(alerts.fired, hasLength(1));

      await moveTo(10.3345); // ~70 m before the pin
      expect(alerts.fired.last.kind, TripAlertKind.paraNow);

      await moveTo(10.3350); // walking to the destination
      expect(alerts.fired.last.kind, TripAlertKind.arrived);
      expect(guidance.active, isFalse);
      expect(gps.background, isFalse, reason: 'background tracking ends with the trip');
    });

    test('a missed "get ready" does not block "para now"', () async {
      await guidance.start(trip, destination: to, destinationName: 'x');
      await moveTo(10.3345); // first fix already next to the para pin
      expect(alerts.fired.map((a) => a.kind), [TripAlertKind.paraNow]);
    });

    test('stop ends tracking without alerts', () async {
      await guidance.start(trip, destination: to, destinationName: 'x');
      guidance.stop();
      await moveTo(10.3345);
      expect(alerts.fired, isEmpty);
      expect(guidance.active, isFalse);
    });
  });
}

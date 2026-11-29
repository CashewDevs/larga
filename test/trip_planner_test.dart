import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:lugar_lang/core/geo.dart';
import 'package:lugar_lang/models/fare.dart';
import 'package:lugar_lang/models/jeep_route.dart';
import 'package:lugar_lang/models/trip.dart';
import 'package:lugar_lang/services/trip_planner.dart';

/// A straight jeep line between two points; [both] adds the reverse direction.
JeepRoute line(String code, LatLng a, LatLng b, {String aName = 'A', String bName = 'B', bool both = true}) {
  RouteDirection dir(String id, LatLng s, LatLng e, String sName, String eName) => RouteDirection(
        id: id,
        headsign: 'to $eName',
        waypoints: [Waypoint(name: sName, point: s), Waypoint(name: eName, point: e)],
        path: [s, e],
      );
  return JeepRoute(
    code: code,
    name: '$aName – $bName',
    type: JeepType.traditional,
    verified: false,
    sources: const [],
    directions: [
      dir('$code-fwd', a, b, aName, bName),
      if (both) dir('$code-rev', b, a, bName, aName),
    ],
  );
}

void main() {
  late FareTable fares;

  // N1 runs north along lng 123.90 (~4.4 km); E1 runs east from N1's north end (~4.4 km).
  const south = LatLng(10.30, 123.90);
  const corner = LatLng(10.34, 123.90);
  const east = LatLng(10.34, 123.94);

  setUpAll(() {
    fares = FareTable.fromJson(
        jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>);
  });

  group('geo', () {
    test('local projection distance matches the haversine within 0.5%', () {
      final proj = LocalProjection();
      const a = LatLng(10.2925, 123.8995), b = LatLng(10.3713, 123.9253);
      final expected = const Distance()(a, b);
      expect(proj.distance(a, b), closeTo(expected, expected * 0.005));
    });

    test('compass words', () {
      expect(Compass.fromBearing(0), Compass.north);
      expect(Compass.fromBearing(359), Compass.north);
      expect(Compass.fromBearing(95), Compass.east);
      expect(Compass.fromBearing(225), Compass.southwest);
      expect(Compass.fromBearing(-90), Compass.west);
      expect(bearingOf(0, 1), closeTo(0, 1e-9));
      expect(bearingOf(1, 0), closeTo(90, 1e-9));
    });
  });

  group('direct trips', () {
    test('rides north, waits on the east side, para near the landmark', () {
      final planner = TripPlanner([line('N1', south, corner, aName: 'South Gate', bName: 'North Plaza')], fares);
      final trips = planner.plan(const LatLng(10.301, 123.9005), const LatLng(10.335, 123.9005));
      expect(trips, hasLength(1));
      final t = trips.single;
      expect(t.codes, ['N1']);
      expect(t.transfers, 0);
      expect(t.legs.map((l) => l.runtimeType), [WalkLeg, RideLeg, WalkLeg]);

      final ride = t.rides.single;
      expect(ride.direction.id, 'N1-fwd');
      expect(ride.board.heading, Compass.north);
      expect(ride.board.side, Compass.east);
      expect(ride.alight.side, Compass.east);
      // Start is east of the line = the curb side when heading north: no crossing.
      expect(ride.board.crossing, Crossing.none);
      expect(ride.alight.crossing, Crossing.none);
      expect(
        ride.waitText,
        'Wait at the pin, on your side of the road. Near South Gate. '
        'Face the road: N1 to North Plaza comes from your left',
      );
      expect(ride.afterAlightText, 'Your destination is on this side, no need to cross');
      // The pin is ~9 m east of the line, and the walk ends exactly there.
      expect(ride.board.curb.longitude, greaterThan(123.9));
      expect(const Distance()(ride.board.point, ride.board.curb), closeTo(9, 0.5));
      expect(t.walks.first.to, ride.board.curb);
      expect(t.walks.last.from, ride.alight.curb);
      expect(ride.board.landmark, 'South Gate');
      // North Plaza is ~555 m past the alight point, beyond the 400 m landmark radius.
      expect(ride.alight.landmark, isNull);
      expect(ride.paraText, 'Para (get off) at the pin on the map');
      expect(ride.meters, closeTo(3800, 60));
      expect(ride.fare, 14);
      // Walks are short: origin and destination are ~55 m from the line.
      expect(t.walks.first.meters, lessThan(100));
      expect(t.walks.last.meters, lessThan(100));
      expect(ride.path.first.latitude, lessThan(ride.path.last.latitude));
    });

    test('start across the road -> cross; destination across -> cross after para', () {
      final planner = TripPlanner([line('N1', south, corner)], fares);
      // Heading north the jeep stops on the east curb; start and end are west of the road.
      final ride = planner.plan(const LatLng(10.301, 123.8995), const LatLng(10.335, 123.8995)).single.rides.single;
      expect(ride.direction.id, 'N1-fwd');
      expect(ride.board.crossing, Crossing.cross);
      expect(ride.waitTitle, 'Cross the road, then wait at the pin');
      expect(ride.alight.crossing, Crossing.cross);
      expect(ride.afterAlightText, 'Then cross the road to reach your destination');
    });

    test('landmark side: same side vs across the road', () {
      JeepRoute withLandmark(LatLng landmark) => JeepRoute(
            code: 'N1',
            name: 'x',
            type: JeepType.traditional,
            verified: false,
            sources: const [],
            directions: [
              RouteDirection(
                id: 'N1-fwd',
                headsign: 'to North',
                waypoints: [Waypoint(name: 'Mall', point: landmark)],
                path: const [south, corner],
              ),
            ],
          );
      const from = LatLng(10.301, 123.9005), to = LatLng(10.335, 123.9005);
      final east = TripPlanner([withLandmark(const LatLng(10.3012, 123.9004))], fares).plan(from, to).single;
      expect(east.rides.single.board.landmarkCue, 'On the same side as Mall');
      final west = TripPlanner([withLandmark(const LatLng(10.3012, 123.8996))], fares).plan(from, to).single;
      expect(west.rides.single.board.landmarkCue, 'Across the road from Mall');
    });

    test('takes the reverse direction when travelling south', () {
      final planner = TripPlanner([line('N1', south, corner)], fares);
      final trips = planner.plan(const LatLng(10.335, 123.8995), const LatLng(10.301, 123.8995));
      final ride = trips.single.rides.single;
      expect(ride.direction.id, 'N1-rev');
      expect(ride.board.heading, Compass.south);
      expect(ride.board.side, Compass.west);
      expect(ride.paraText, startsWith('Para (get off)'));
    });

    test('never rides against the direction of travel', () {
      final planner = TripPlanner([line('N1', south, corner, both: false)], fares);
      expect(planner.plan(const LatLng(10.335, 123.9), const LatLng(10.301, 123.9)), isEmpty);
    });

    test('nothing within walking distance -> no trips', () {
      final planner = TripPlanner([line('N1', south, corner)], fares);
      // 1.1 km west of the line.
      expect(planner.plan(const LatLng(10.301, 123.89), const LatLng(10.335, 123.89)), isEmpty);
    });

    test('short hops: no ride under 300 m, and nothing slower than walking', () {
      final planner = TripPlanner([line('N1', south, corner)], fares);
      for (final to in const [LatLng(10.312, 123.9), LatLng(10.316, 123.9)]) {
        final walkAll = const PlannerConfig().walkSeconds(LocalProjection().distance(const LatLng(10.310, 123.9), to));
        for (final t in planner.plan(const LatLng(10.310, 123.9), to)) {
          expect(t.rides.single.meters, greaterThanOrEqualTo(300));
          expect(t.totalSeconds, lessThan(walkAll));
        }
      }
      // Walking east-west across the line never beats just walking.
      expect(planner.plan(const LatLng(10.32, 123.897), const LatLng(10.32, 123.903)), isEmpty);
    });

    test('discount lowers the fare', () {
      final planner = TripPlanner([line('N1', south, corner)], fares);
      final trip = planner.plan(const LatLng(10.301, 123.9), const LatLng(10.335, 123.9), discounted: true).single;
      expect(trip.fare, 11.25);
    });
  });

  group('one transfer', () {
    test('north on N1, then east on E1', () {
      final planner = TripPlanner([
        line('N1', south, corner, bName: 'Corner'),
        line('E1', corner, east, aName: 'Corner', bName: 'East End'),
      ], fares);
      final trips = planner.plan(const LatLng(10.301, 123.9005), const LatLng(10.3405, 123.935));
      expect(trips, isNotEmpty);
      final t = trips.first;
      expect(t.codes, ['N1', 'E1']);
      expect(t.transfers, 1);
      expect(t.legs.map((l) => l.runtimeType), [WalkLeg, RideLeg, WalkLeg, RideLeg, WalkLeg]);
      expect((t.legs[2] as WalkLeg).kind, WalkKind.transfer);
      expect(t.legs[2].meters, lessThanOrEqualTo(250));
      expect(t.rides[0].board.heading, Compass.north);
      expect(t.rides[1].board.heading, Compass.east);
      expect(t.rides[1].board.side, Compass.south);
      // Total includes the 5-minute transfer penalty.
      final legSum = t.legs.fold<double>(0, (s, l) => s + l.seconds);
      expect(t.totalSeconds, closeTo(legSum + 300, 1e-6));
      expect(t.fare, t.rides[0].fare + t.rides[1].fare);
      // E1 starts at the corner: its jeeps leave from there nearly empty.
      expect(t.rides[1].boardsAtStart, isTrue);
    });

    test('boarding at the start of a route vs halfway along it', () {
      final planner = TripPlanner([line('N1', south, corner, both: false)], fares);
      final atStart = planner.plan(const LatLng(10.301, 123.9005), const LatLng(10.335, 123.9005)).single;
      expect(atStart.rides.single.boardsAtStart, isTrue);
      final halfway = planner.plan(const LatLng(10.32, 123.9005), const LatLng(10.338, 123.9005)).single;
      expect(halfway.rides.single.boardsAtStart, isFalse);
    });

    test('a transfer is dropped when one of its jeeps goes all the way', () {
      final planner = TripPlanner([
        line('N1', south, corner),
        line('N2', const LatLng(10.30, 123.9003), const LatLng(10.34, 123.9003)), // parallel duplicate
      ], fares);
      final trips = planner.plan(const LatLng(10.301, 123.9005), const LatLng(10.335, 123.9005));
      expect(trips.every((t) => t.transfers == 0), isTrue);
      expect(trips.map((t) => t.key).toSet(), {'N1', 'N2'});
    });
  });

  group('one ride', () {
    test('a one-ride trip may ask for a longer walk (up to 900 m)', () {
      final planner = TripPlanner([line('N1', south, corner)], fares);
      // ~740 m east of the line at both ends: too far for a transfer trip, fine for one ride.
      final trips = planner.plan(const LatLng(10.301, 123.9068), const LatLng(10.335, 123.9068));
      expect(trips.single.codes, ['N1']);
      expect(trips.single.walks.first.meters, greaterThan(600));
    });

    test('an extra jeep to save a short walk is dropped', () {
      final planner = TripPlanner([
        line('N1', south, corner),
        // A short feeder from the start toward N1.
        line('F1', const LatLng(10.3012, 123.9045), const LatLng(10.3012, 123.9003)),
      ], fares);
      final trips = planner.plan(const LatLng(10.3012, 123.9045), const LatLng(10.335, 123.9005));
      expect(trips.first.codes, ['N1']);
      expect(trips.any((t) => t.codes.join() == 'F1N1'), isFalse);
    });
  });

  group('two transfers', () {
    // N1 north, E1 east, then N3 north again from E1's east end.
    const northEast = LatLng(10.38, 123.94);
    final threeJeeps = [
      line('N1', south, corner, bName: 'Corner'),
      line('E1', corner, east, aName: 'Corner', bName: 'East End'),
      line('N3', east, northEast, aName: 'East End', bName: 'North East'),
    ];
    const from = LatLng(10.301, 123.9005), to = LatLng(10.375, 123.9405);

    test('three jeeps when two can not make it', () {
      final trips = TripPlanner(threeJeeps, fares).plan(from, to);
      expect(trips, isNotEmpty);
      final t = trips.first;
      expect(t.codes, ['N1', 'E1', 'N3']);
      expect(t.transfers, 2);
      expect(t.legs.map((l) => l.runtimeType),
          [WalkLeg, RideLeg, WalkLeg, RideLeg, WalkLeg, RideLeg, WalkLeg]);
      final legSum = t.legs.fold<double>(0, (s, l) => s + l.seconds);
      expect(t.totalSeconds, closeTo(legSum + 600, 1e-6));
      expect(t.fare, t.rides.fold<double>(0, (s, r) => s + r.fare));
    });

    test('no third jeep when two jeeps are as fast', () {
      // D1 runs from the corner straight to the north-east: N1 then D1 is shorter.
      final trips = TripPlanner([...threeJeeps, line('D1', corner, northEast)], fares).plan(from, to);
      expect(trips, isNotEmpty);
      expect(trips.first.codes, ['N1', 'D1']);
      expect(trips.every((t) => t.transfers <= 1), isTrue);
    });
  });

  group('sorting and formatting', () {
    test('fastest / cheapest / least walking', () {
      final planner = TripPlanner([
        line('N1', south, corner),
        line('E1', corner, east),
        line('D1', south, east), // diagonal: direct, longer walk at the end
      ], fares);
      final trips = planner.plan(const LatLng(10.301, 123.9005), const LatLng(10.3405, 123.935));
      expect(trips.length, greaterThanOrEqualTo(2));
      final fastest = sortTrips(trips, TripSort.fastest);
      final cheapest = sortTrips(trips, TripSort.cheapest);
      final walking = sortTrips(trips, TripSort.leastWalking);
      for (var i = 1; i < trips.length; i++) {
        expect(fastest[i - 1].totalSeconds, lessThanOrEqualTo(fastest[i].totalSeconds));
        expect(cheapest[i - 1].fare, lessThanOrEqualTo(cheapest[i].fare));
        expect(walking[i - 1].walkMeters, lessThanOrEqualTo(walking[i].walkMeters));
      }
    });

    test('durations and distances', () {
      expect(formatDuration(10), '≈ 1 min');
      expect(formatDuration(61), '≈ 2 min');
      expect(formatDuration(3900), '≈ 1 h 5 min');
      expect(formatDistance(347), '350 m');
      expect(formatDistance(2440), '2.4 km');
    });
  });

  group('bundled Cebu data', () {
    late TripPlanner planner;
    late Map<String, LatLng> places;

    setUpAll(() {
      final data = RouteData.fromJson(
          jsonDecode(File('assets/data/routes.json').readAsStringSync()) as Map<String, dynamic>);
      planner = TripPlanner(data.routes, fares);
      places = {
        for (final r in data.routes)
          for (final d in r.directions)
            for (final w in d.waypoints) w.name: w.point,
      };
    });

    test('resamples every path to ~50 m', () {
      expect(planner.sampleCount, greaterThan(1000));
    });

    test('JY Square → Ayala has a direct jeep', () {
      final trips = planner.plan(places['JY Square Mall']!, places['Ayala Center Cebu']!);
      expect(trips, isNotEmpty);
      expect(trips.any((t) => t.transfers == 0), isTrue);
      expect(trips.length, lessThanOrEqualTo(5));
      // No transfer that a direct jeep beats on time, fare and walking all at once.
      for (final t in trips.where((t) => t.transfers > 0)) {
        for (final d in trips.where((d) => d.transfers == 0)) {
          final dominated =
              d.totalSeconds <= t.totalSeconds && d.fare <= t.fare && d.walkMeters <= t.walkMeters;
          expect(dominated, isFalse, reason: '${t.key} vs ${d.key}');
        }
      }
    });

    test('Talamban → SM City Cebu plans quickly', () {
      final sw = Stopwatch()..start();
      final trips = planner.plan(places['Talamban']!, places['SM City Cebu']!);
      sw.stop();
      expect(trips, isNotEmpty);
      expect(sw.elapsedMilliseconds, lessThan(500));
      for (final t in trips) {
        for (final r in t.rides) {
          expect(r.meters, greaterThanOrEqualTo(300));
        }
        expect(t.walks.first.meters, lessThanOrEqualTo(600));
        expect(t.walks.last.meters, lessThanOrEqualTo(600));
      }
    });
  });
}

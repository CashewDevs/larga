import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:lugar_lang/models/fare.dart';
import 'package:lugar_lang/models/place.dart';
import 'package:lugar_lang/models/trip.dart';
import 'package:lugar_lang/services/fare_repository.dart';
import 'package:lugar_lang/services/location_service.dart';
import 'package:lugar_lang/services/place_search_service.dart';
import 'package:lugar_lang/services/route_repository.dart';
import 'package:lugar_lang/services/settings_service.dart';
import 'package:lugar_lang/services/trip_planner.dart';
import 'package:lugar_lang/services/walk_route_service.dart';
import 'package:lugar_lang/viewmodels/fares_view_model.dart';
import 'package:lugar_lang/viewmodels/location_view_model.dart';
import 'package:lugar_lang/viewmodels/place_search_view_model.dart';
import 'package:lugar_lang/viewmodels/plan_view_model.dart';
import 'package:lugar_lang/viewmodels/routes_view_model.dart';
import 'package:lugar_lang/viewmodels/settings_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Serves project files as assets.
class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(await File(key).readAsBytes());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RoutesViewModel routes;
  late SettingsViewModel settings;
  late PlanViewModel vm;

  Place landmark(String name) => routes.data!.landmarks.firstWhere((p) => p.name == name);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsViewModel(SettingsService(await SharedPreferences.getInstance()));
    routes = RoutesViewModel(RouteRepository(bundle: _FileBundle()));
    await routes.load();
    final fares = FareTable.fromJson(
        jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>);
    vm = PlanViewModel(
      routes: routes,
      location: LocationViewModel(LocationService()), // never started: no GPS fix
      settings: settings,
      fares: FaresViewModel(FareRepository(bundle: _FileBundle()), fares),
    );
  });

  test('plans between two landmarks, sorts, selects and backs out', () {
    expect(vm.ready, isTrue);
    vm.setFrom(landmark('JY Square Mall'));
    vm.setTo(landmark('Ayala Center Cebu'));
    expect(vm.canPlan, isTrue);
    vm.plan();
    expect(vm.status, PlanStatus.results);
    expect(vm.trips, isNotEmpty);

    vm.setSort(TripSort.cheapest);
    for (var i = 1; i < vm.trips.length; i++) {
      expect(vm.trips[i - 1].fare, lessThanOrEqualTo(vm.trips[i].fare));
    }

    vm.select(vm.trips.first);
    expect(vm.selected, isNotNull);
    expect(vm.back(), isTrue); // trip -> options
    expect(vm.selected, isNull);
    expect(vm.status, PlanStatus.results);
    expect(vm.back(), isTrue); // options -> card
    expect(vm.status, PlanStatus.idle);
    expect(vm.back(), isFalse); // nothing left: let the app close
  });

  test('turning on the discount re-plans with lower fares and keeps the selection', () async {
    vm.setFrom(landmark('JY Square Mall'));
    vm.setTo(landmark('Ayala Center Cebu'));
    vm.plan();
    final trip = vm.trips.first;
    vm.select(trip);
    await settings.setFareDiscount(true);
    expect(vm.selected?.key, trip.key);
    expect(vm.selected!.fare, lessThan(trip.fare));
  });

  test('my location without a GPS fix asks for a start', () {
    vm.setTo(landmark('Ayala Center Cebu'));
    vm.plan();
    expect(vm.status, PlanStatus.needOrigin);
  });

  test('swap and changing a point clears the results', () {
    vm.setFrom(landmark('Talamban'));
    vm.setTo(landmark('Carbon Market'));
    vm.plan();
    expect(vm.showingSheet, isTrue);
    vm.swap();
    expect(vm.from.name, 'Carbon Market');
    expect(vm.to!.name, 'Talamban');
    expect(vm.status, PlanStatus.idle);
  });

  test('long-press pin is named after a close landmark', () {
    final ayala = landmark('Ayala Center Cebu').point!;
    vm.setPending(LatLng(ayala.latitude + 0.0005, ayala.longitude));
    vm.usePending(asStart: false);
    expect(vm.pending, isNull);
    expect(vm.to!.kind, PlaceKind.pin);
    expect(vm.to!.name, 'Near Ayala Center Cebu');
    expect(vm.pinAt(const LatLng(10.40, 123.99)).name, 'Dropped pin');
  });

  test('nothing nearby -> noTrips with the straight-line distance', () {
    vm.setFrom(Place(kind: PlaceKind.pin, name: 'a', point: const LatLng(10.40, 123.99)));
    vm.setTo(Place(kind: PlaceKind.pin, name: 'b', point: const LatLng(10.405, 123.99)));
    vm.plan();
    expect(vm.status, PlanStatus.noTrips);
    expect(vm.walkOnlyMeters, closeTo(553, 10));
    expect(vm.walkOnlySeconds, greaterThan(500));
  });

  test('landmark search filters locally, accent-insensitive, and by jeep code', () {
    final search = PlaceSearchViewModel(landmarks: routes.data!.landmarks, service: PlaceSearchService());
    search.setQuery('fuente osmena');
    expect(search.local.map((p) => p.name), contains('Fuente Osmeña Circle'));
    search.setQuery('13c');
    expect(search.local.map((p) => p.name), contains('Talamban'));
    search.setQuery('');
    expect(search.local.length, routes.data!.landmarks.length);
    search.dispose();
  });

  test('parses Nominatim results', () {
    const body = '[{"lat":"10.3317","lon":"123.9061","name":"IT Park",'
        '"display_name":"IT Park, Apas, Cebu City, Central Visayas, Philippines"}]';
    final places = PlaceSearchService.parse(body);
    expect(places.single.name, 'IT Park');
    expect(places.single.subtitle, 'Apas, Cebu City, Central Visayas');
    expect(places.single.point, const LatLng(10.3317, 123.9061));
  });

  group('street walking paths', () {
    PlanViewModel withWalks(http.Client client) => PlanViewModel(
          routes: routes,
          location: LocationViewModel(LocationService()),
          settings: settings,
          fares: FaresViewModel(
            FareRepository(bundle: _FileBundle()),
            FareTable.fromJson(jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>),
          ),
          walkRoutes: WalkRouteService(client: client),
        );

    Future<void> planAndOpen(PlanViewModel p) async {
      p.setFrom(landmark('JY Square Mall'));
      p.setTo(landmark('Ayala Center Cebu'));
      p.plan();
      p.select(p.trips.first);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    test('walks follow the streets once fetched', () async {
      var calls = 0;
      final p = withWalks(MockClient((request) async {
        calls++;
        expect(request.url.host, 'routing.openstreetmap.de');
        expect(request.url.path, contains('/routed-foot/'));
        // A detour through one corner, so the street path is longer than the straight line.
        final parts = request.url.pathSegments.last.split(';').map((c) => c.split(',').map(double.parse).toList());
        final a = parts.first, b = parts.last;
        final body = {
          'code': 'Ok',
          'routes': [
            {
              'distance': 0,
              'geometry': {
                'coordinates': [a, [a[0], b[1]], b],
              },
            },
          ],
        };
        return http.Response(jsonEncode(body), 200);
      }));
      await planAndOpen(p);
      final walk = p.selected!.walks.firstWhere((w) => w.meters >= 30);
      expect(calls, greaterThan(0));
      final path = p.walkPathFor(walk)!;
      expect(path.points.first, walk.from);
      expect(path.points.last, walk.to);
      expect(p.walkMetersFor(walk), greaterThanOrEqualTo(walk.meters));
      expect(p.walkIsStraight(walk), isFalse);
    });

    test('offline: straight line, flagged', () async {
      final p = withWalks(MockClient((_) async => throw http.ClientException('offline')));
      await planAndOpen(p);
      final walk = p.selected!.walks.firstWhere((w) => w.meters >= 30);
      expect(p.walkPathFor(walk), isNull);
      expect(p.walkIsStraight(walk), isTrue);
      expect(p.walkSecondsFor(walk), walk.seconds);
    });
  });

  test('stops move to where the street walk is shortest', () async {
    // Street distances: every boarding candidate is 2 km away except the last one (100 m).
    late List<int> boardCandidates;
    final p = PlanViewModel(
      routes: routes,
      location: LocationViewModel(LocationService()),
      settings: settings,
      fares: FaresViewModel(
        FareRepository(bundle: _FileBundle()),
        FareTable.fromJson(jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>),
      ),
      walkRoutes: WalkRouteService(client: MockClient((request) async {
        if (request.url.path.contains('/table/')) {
          final q = request.url.queryParameters;
          final sources = q['sources']!.split(';');
          final dest = q['destinations']!.split(';');
          if (sources.length == 1) {
            // origin -> board candidates
            boardCandidates = List.generate(dest.length, (i) => i);
            return http.Response(jsonEncode({'code': 'Ok', 'distances': [[for (var i = 0; i < dest.length; i++) i == dest.length - 1 ? 100 : 2000]]}), 200);
          }
          // alight candidates -> destination: keep the current one cheapest by making all equal
          return http.Response(jsonEncode({'code': 'Ok', 'distances': [for (final _ in sources) [200]]}), 200);
        }
        return http.Response('{"code":"NoRoute"}', 200);
      })),
    );
    p.setFrom(landmark('JY Square Mall'));
    p.setTo(landmark('Ayala Center Cebu'));
    p.plan();
    final before = p.trips.first;
    final planner = TripPlanner(routes.data!.routes, FareTable.fromJson(jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>));
    final candidates = planner.boardCandidates(before, landmark('JY Square Mall').point!);
    expect(candidates.map((c) => c.index), contains(before.rides.first.boardIndex));
    p.select(before);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(boardCandidates, isNotEmpty);
    final after = p.selected!;
    expect(after.key, before.key);
    expect(after.rides.first.boardIndex, candidates.last.index);
    expect(after.walks.first.to, candidates.last.curb);
    expect(p.trips, contains(after), reason: 'the list shows the refined trip too');
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/core/app_scope.dart';
import 'package:lugar_lang/core/theme.dart';
import 'package:lugar_lang/models/fare.dart';
import 'package:lugar_lang/models/jeep_route.dart';
import 'package:lugar_lang/services/fare_repository.dart';
import 'package:lugar_lang/services/location_service.dart';
import 'package:lugar_lang/services/place_search_service.dart';
import 'package:lugar_lang/services/route_repository.dart';
import 'package:lugar_lang/services/settings_service.dart';
import 'package:lugar_lang/services/trip_alert_service.dart';
import 'package:lugar_lang/services/update_service.dart';
import 'package:lugar_lang/viewmodels/fares_view_model.dart';
import 'package:lugar_lang/viewmodels/location_view_model.dart';
import 'package:lugar_lang/viewmodels/routes_view_model.dart';
import 'package:lugar_lang/viewmodels/settings_view_model.dart';
import 'package:lugar_lang/viewmodels/trip_guidance_view_model.dart';
import 'package:lugar_lang/viewmodels/update_view_model.dart';
import 'package:lugar_lang/views/routes/route_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final data = RouteRepository.parse(File('assets/data/routes.json').readAsStringSync());
  JeepRoute route(String code) => data.routes.firstWhere((r) => r.code == code);

  test('bundled routes carry their OpenStreetMap stops in travel order', () {
    final dir = route('04L').directions.first;
    expect(dir.hasStops, isTrue);
    expect(dir.timeline, same(dir.stops));
    expect(dir.stops.map((s) => s.name), containsAllInOrder(['JY Square Mall', 'UP Cebu']));
    // 12L's line is road-snapped, so it has no mapped stops: the timeline falls back to landmarks.
    final l12 = route('12L').directions.first;
    expect(l12.hasStops, isFalse);
    expect(l12.timeline, same(l12.waypoints));
  });

  testWidgets('route screen lists stops; tapping one names it on the map', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final routes = RoutesViewModel(RouteRepository(bundle: _FileBundle()));
    await tester.runAsync(routes.load);
    final fares = FareTable.fromJson(
      jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>,
    );
    final faresVm = FaresViewModel(FareRepository(bundle: _FileBundle()), fares);
    final location = LocationViewModel(LocationService());

    await tester.binding.setSurfaceSize(const Size(400, 860));
    await tester.pumpWidget(AppScope(
      settings: SettingsViewModel(SettingsService(prefs)),
      location: location,
      guidance: TripGuidanceViewModel(location: location, alerts: TripAlertService()),
      routes: routes,
      fares: faresVm,
      updates: UpdateViewModel(service: UpdateService(), routes: routes, fares: faresVm),
      placeSearch: PlaceSearchService(),
      child: MaterialApp(theme: buildTheme(Brightness.light), home: RouteDetailScreen(route: route('04L'))),
    ));
    await settle(tester);

    expect(find.textContaining('stops ·'), findsOneWidget);
    await tester.dragUntilVisible(find.text('JY Square Mall'), find.byType(CustomScrollView), const Offset(0, -150));
    await settle(tester);
    expect(find.text('Stops', skipOffstage: false), findsOneWidget);
    expect(find.text('JY Square Mall'), findsOneWidget);

    await tester.tap(find.text('JY Square Mall'));
    await settle(tester);
    // Once in the timeline, once as the name tag above the stop on the map.
    expect(find.text('JY Square Mall'), findsNWidgets(2));
    await tester.binding.setSurfaceSize(null);
  });
}

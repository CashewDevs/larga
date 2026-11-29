import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/core/app_scope.dart';
import 'package:lugar_lang/core/theme.dart';
import 'package:lugar_lang/models/fare.dart';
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
import 'package:lugar_lang/views/plan/plan_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

/// Lets staggered entrance animations and camera moves finish without waiting on map tiles.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final (size, brightness) in const [(Size(400, 860), Brightness.light), (Size(360, 720), Brightness.dark)]) {
    testWidgets('pick start and destination, plan, open a trip ($size, ${brightness.name})', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final routes = RoutesViewModel(RouteRepository(bundle: _FileBundle()));
      await tester.runAsync(routes.load);
      final fares = FareTable.fromJson(
        jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>,
      );

      final faresVm = FaresViewModel(FareRepository(bundle: _FileBundle()), fares);

      final location = LocationViewModel(LocationService());

      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        AppScope(
          settings: SettingsViewModel(SettingsService(prefs)),
          location: location,
          guidance: TripGuidanceViewModel(location: location, alerts: TripAlertService()),
          routes: routes,
          fares: faresVm,
          updates: UpdateViewModel(service: UpdateService(), routes: routes, fares: faresVm),
          placeSearch: PlaceSearchService(),
          child: MaterialApp(
            theme: buildTheme(brightness),
            home: const Scaffold(body: PlanScreen()),
          ),
        ),
      );
      await settle(tester);

      // From: search a landmark.
      await tester.tap(find.text('My location'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'jy square');
      await settle(tester);
      await tester.tap(find.text('JY Square Mall'));
      await settle(tester);

      // To.
      await tester.tap(find.text('Where are you going?'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'ayala');
      await settle(tester);
      await tester.tap(find.text('Ayala Center Cebu'));
      await settle(tester);

      expect(find.text('JY Square Mall'), findsOneWidget);
      expect(find.text('Ayala Center Cebu'), findsOneWidget);

      await tester.tap(find.text('Tara na!'));
      await settle(tester);
      expect(find.textContaining('to get there'), findsOneWidget);
      expect(find.text('Least walking'), findsOneWidget);

      await tester.tap(find.text('Cheapest'));
      await settle(tester);

      // Open the first option (its first code badge in the sheet).
      await tester.tap(find.textContaining('No transfer').first);
      await settle(tester);
      expect(find.textContaining('at the pin'), findsWidgets);
      expect(find.textContaining('comes from your left'), findsWidgets);
      expect(find.textContaining('Para (get off)'), findsWidgets);
      expect(find.textContaining('Total fare'), findsOneWidget);

      // Back: trip -> options -> card.
      await tester.tap(find.byTooltip('All options'));
      await settle(tester);
      expect(find.textContaining('to get there'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await settle(tester);
      expect(find.text('Tara na!'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  }
}

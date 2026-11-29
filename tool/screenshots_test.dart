// Renders the main screens to PNGs in build/screenshots/, with the real fonts, for
// reviewing the design without a phone (map tiles stay blank: no network in tests):
//
//   flutter test tool/screenshots_test.dart
//
// Lives in tool/, not test/, so it doesn't run with the normal test suite.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/app.dart';
import 'package:lugar_lang/core/app_scope.dart';
import 'package:lugar_lang/models/fare.dart';
import 'package:lugar_lang/services/fare_repository.dart';
import 'package:lugar_lang/services/location_service.dart';
import 'package:lugar_lang/services/place_repository.dart';
import 'package:lugar_lang/services/place_search_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lugar_lang/services/route_repository.dart';
import 'package:lugar_lang/services/route_review_service.dart';
import 'package:lugar_lang/services/settings_service.dart';
import 'package:lugar_lang/services/trip_alert_service.dart';
import 'package:lugar_lang/services/update_service.dart';
import 'package:lugar_lang/viewmodels/fares_view_model.dart';
import 'package:lugar_lang/viewmodels/location_view_model.dart';
import 'package:lugar_lang/viewmodels/route_reviews_view_model.dart';
import 'package:lugar_lang/viewmodels/routes_view_model.dart';
import 'package:lugar_lang/viewmodels/settings_view_model.dart';
import 'package:lugar_lang/viewmodels/trip_guidance_view_model.dart';
import 'package:lugar_lang/viewmodels/update_view_model.dart';
import 'package:lugar_lang/views/routes/routes_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

const _size = Size(400, 860);
final _boundary = GlobalKey();

Future<void> _loadFonts() async {
  // flutter_tester lives in <sdk>/bin/cache/artifacts/engine/<platform>/.
  final material = '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts';
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  await family('MaterialIcons', ['$material/materialicons-regular.otf']);
  await family('Roboto', [
    for (final w in ['regular', 'medium', 'bold']) '$material/roboto-$w.ttf',
  ]);
  await family('PlusJakartaSans', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/PlusJakartaSans-$w.ttf',
  ]);
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> shot(WidgetTester tester, String name) async {
  await settle(tester);
  await tester.runAsync(() async {
    final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.25);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/screenshots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

/// Sample votes so the Route reviews screen has something to show.
final _sampleVotes = MockClient((_) async {
  Map<String, dynamic> issue(String code, int up, int down, int comments) => {
        'title': 'Route $code: x',
        'html_url': 'https://github.com/CashewDevs/lugar-lang/issues/1',
        'comments': comments,
        'reactions': {'+1': up, '-1': down},
      };
  return http.Response(
    jsonEncode([issue('13C', 1, 4, 3), issue('04L', 6, 0, 1), issue('12L', 2, 2, 2), issue('42E', 3, 1, 0)]),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
});

Future<void> _pumpApp(WidgetTester tester, ThemeMode mode, Size size, {bool welcomed = true}) async {
  // Tests draw shadows as solid outlines unless told otherwise.
  debugDisableShadows = false;
  SharedPreferences.setMockInitialValues({'welcomed_v1': welcomed, 'location_consent': welcomed});
  final prefs = await SharedPreferences.getInstance();
  final routes = RoutesViewModel(RouteRepository(bundle: _FileBundle()));
  await tester.runAsync(routes.load);
  final fares = FaresViewModel(
    FareRepository(bundle: _FileBundle()),
    FareTable.fromJson(jsonDecode(File('assets/data/fares.json').readAsStringSync()) as Map<String, dynamic>),
  );
  final location = LocationViewModel(LocationService());
  final settings = SettingsViewModel(SettingsService(prefs));
  settings.setThemeMode(mode);

  await tester.binding.setSurfaceSize(size);
  await tester.pumpWidget(RepaintBoundary(
    key: _boundary,
    child: AppScope(
      settings: settings,
      location: location,
      guidance: TripGuidanceViewModel(location: location, alerts: TripAlertService()),
      routes: routes,
      fares: fares,
      updates: UpdateViewModel(service: UpdateService(), routes: routes, fares: fares),
      placeSearch: PlaceSearchService(),
      places: PlaceRepository(bundle: _FileBundle()),
      reviews: RouteReviewsViewModel(RouteReviewService(client: _sampleVotes)),
      child: const LugarLangApp(),
    ),
  ));
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    // No device plugins in tests: no GPS, and the tile cache goes to a temp folder.
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/geolocator'), (call) async {
      return switch (call.method) {
        'isLocationServiceEnabled' => false,
        'checkPermission' => 0,
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => Directory.systemTemp.createTempSync('lugar_lang').path,
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('screens (${mode.name})', (tester) async {
      await _pumpApp(tester, mode, _size);
      final m = mode.name;
      await shot(tester, '1-plan-$m');

      await tester.tap(find.text('Where are you going?'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'ayala');
      await shot(tester, '2-search-$m');
      await tester.tap(find.text('Ayala Center Cebu'));
      await settle(tester);
      await tester.tap(find.text('My location'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'jy square');
      await settle(tester);
      await tester.tap(find.text('JY Square Mall'));
      await settle(tester);
      await shot(tester, '3-plan-set-$m');

      await tester.tap(find.text('Tara na!'));
      await shot(tester, '4-options-$m');
      await tester.tap(find.textContaining('No transfer').first);
      await shot(tester, '5-trip-$m');

      await tester.tap(find.text('Routes'));
      await shot(tester, '6-routes-$m');
      final card04L = find.descendant(of: find.byType(RouteCard), matching: find.text('04L'));
      await tester.enterText(find.byType(TextField), '04L');
      await settle(tester);
      await tester.tap(card04L);
      await shot(tester, '7-route-detail-$m');
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);

      await tester.tap(find.text('Settings'));
      await shot(tester, '8-settings-$m');
      await tester.tap(find.text('Route reviews'));
      await shot(tester, '11-reviews-$m');
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      await tester.tap(find.text('Current rates'));
      await shot(tester, '9-rates-sheet-$m');
      await tester.tapAt(const Offset(20, 20));
      await settle(tester);
      await tester.scrollUntilVisible(find.text('OpenStreetMap'), 200, scrollable: find.byType(Scrollable).last);
      await shot(tester, '10-attributions-$m');
      await tester.binding.setSurfaceSize(null);
      debugDisableShadows = true;
    });
  }

  testWidgets('first run: welcome screen', (tester) async {
    await _pumpApp(tester, ThemeMode.light, _size, welcomed: false);
    await shot(tester, '0-welcome-light');
    await tester.binding.setSurfaceSize(null);
    debugDisableShadows = true;
  });

  testWidgets('navigation bar on a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await _pumpApp(tester, ThemeMode.light, const Size(360, 760));
    await shot(tester, 'nav-small-plan');
    await tester.tap(find.text('Routes'));
    await shot(tester, 'nav-small-routes');
    await tester.tap(find.text('Settings'));
    await shot(tester, 'nav-small-settings');
    await tester.binding.setSurfaceSize(null);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    debugDisableShadows = true;
  });
}

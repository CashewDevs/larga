import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lugar_lang/core/app_info.dart';
import 'package:lugar_lang/core/app_scope.dart';
import 'package:lugar_lang/core/theme.dart';
import 'package:lugar_lang/models/release.dart';
import 'package:lugar_lang/services/data_cache.dart';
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
import 'package:lugar_lang/views/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(File(key).readAsBytesSync());
}

Map<String, dynamic> _json(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> _release(String tag, {bool data = true}) => {
      'tag_name': tag,
      'name': 'Lugar Lang $tag',
      'html_url': 'https://github.com/CashewDevs/lugar-lang/releases/tag/$tag',
      'published_at': '2026-11-30T08:00:00Z',
      'assets': [
        {'name': 'lugar-lang-${tag.substring(1)}.apk', 'browser_download_url': 'https://dl.test/lugar-lang.apk'},
        if (data) ...[
          {'name': 'routes.json', 'browser_download_url': 'https://dl.test/routes.json'},
          {'name': 'fares.json', 'browser_download_url': 'https://dl.test/fares.json'},
        ],
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('app version matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':')[1].trim().split('+').first, appVersion);
  });

  test('version comparison', () {
    expect(compareVersions('v1.1.0', '1.0.0'), greaterThan(0));
    expect(compareVersions('1.10.0', '1.9.2'), greaterThan(0));
    expect(compareVersions('1.0.0+5', '1.0.0'), 0);
    expect(compareVersions('1.0', '1.0.1'), lessThan(0));
  });

  test('release assets are recognised', () {
    final r = ReleaseInfo.fromJson(_release('v1.2.0'));
    expect(r.version, '1.2.0');
    expect(r.apkUrl, 'https://dl.test/lugar-lang.apk');
    expect(r.routesUrl, 'https://dl.test/routes.json');
    expect(r.faresUrl, 'https://dl.test/fares.json');
  });

  group('UpdateViewModel', () {
    late DataCache cache;
    late RoutesViewModel routes;
    late FaresViewModel fares;
    late Map<String, dynamic> routesJson;
    late Map<String, dynamic> faresJson;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      cache = DataCache(await SharedPreferences.getInstance());
      routes = RoutesViewModel(RouteRepository(bundle: _FileBundle(), cache: cache));
      await routes.load();
      final fareRepo = FareRepository(bundle: _FileBundle(), cache: cache);
      fares = FaresViewModel(fareRepo, await fareRepo.load());
      routesJson = _json('assets/data/routes.json');
      faresJson = _json('assets/data/fares.json');
    });

    UpdateViewModel vm(Map<String, dynamic>? release, {String current = '1.0.0'}) {
      final client = MockClient((request) async {
        final url = request.url.toString();
        if (url == UpdateService.latestReleaseUri.toString()) {
          return release == null ? http.Response('{"message":"Not Found"}', 404) : http.Response(jsonEncode(release), 200);
        }
        if (url.endsWith('routes.json')) return http.Response.bytes(utf8.encode(jsonEncode(routesJson)), 200);
        if (url.endsWith('fares.json')) return http.Response.bytes(utf8.encode(jsonEncode(faresJson)), 200);
        return http.Response('', 404);
      });
      return UpdateViewModel(
        service: UpdateService(client: client),
        routes: routes,
        fares: fares,
        currentAppVersion: current,
      );
    }

    test('newer data is downloaded, used right away and kept for the next start', () async {
      final before = routes.data!;
      final extra = Map<String, dynamic>.from((routesJson['routes'] as List).first as Map)..['code'] = '99Z';
      routesJson
        ..['revision'] = before.revision + 1
        ..['routes'] = [...routesJson['routes'] as List, extra];
      faresJson['revision'] = fares.table.revision + 1;
      (faresJson['types'] as Map)['traditional']['base_fare'] = 15;

      final updates = vm(_release('v1.0.0'));
      await updates.check();
      expect(updates.status, UpdateStatus.updated);
      expect(updates.changes.first, '${before.routes.length} → ${before.routes.length + 1} routes');
      expect(routes.data!.routes.length, before.routes.length + 1);
      expect(routes.usingDownloaded, isTrue);
      expect(fares.table.rateFor(fares.table.rates.keys.first).baseFare, 15);
      expect(updates.appUpdateAvailable, isFalse);

      // Next app start: the downloaded copy wins over the bundled one.
      final reloaded = await RouteRepository(bundle: _FileBundle(), cache: cache).load();
      expect(reloaded.routes.length, before.routes.length + 1);
      final reloadedFares = await FareRepository(bundle: _FileBundle(), cache: cache).load();
      expect(reloadedFares.revision, faresJson['revision']);
    });

    test('same revisions -> up to date, nothing replaced', () async {
      final before = routes.data;
      final updates = vm(_release('v1.0.0'));
      await updates.check();
      expect(updates.status, UpdateStatus.upToDate);
      expect(identical(routes.data, before), isTrue);
      expect(cache.read(DataCache.routesKey), isNull);
    });

    test('a newer app version offers the APK', () async {
      final updates = vm(_release('v1.1.0', data: false));
      await updates.check();
      expect(updates.status, UpdateStatus.upToDate);
      expect(updates.appUpdateAvailable, isTrue);
      expect(updates.downloadUrl, 'https://dl.test/lugar-lang.apk');
    });

    test('data in a newer format is not applied', () async {
      routesJson
        ..['version'] = 2
        ..['revision'] = 99999999999;
      final updates = vm(_release('v2.0.0'));
      await updates.check();
      expect(updates.dataNeedsNewerApp, isTrue);
      expect(routes.usingDownloaded, isFalse);
    });

    test('no release yet', () async {
      final updates = vm(null);
      await updates.check();
      expect(updates.status, UpdateStatus.noRelease);
    });

    test('damaged download changes nothing', () async {
      final client = MockClient((request) async => request.url.toString().endsWith('routes.json')
          ? http.Response('{"version": 1, "revi', 200)
          : http.Response(jsonEncode(_release('v1.0.0')), 200));
      final updates = UpdateViewModel(service: UpdateService(client: client), routes: routes, fares: fares);
      final before = routes.data;
      await updates.check();
      expect(updates.status, UpdateStatus.error);
      expect(identical(routes.data, before), isTrue);
    });

    test('offline -> friendly error', () async {
      final client = MockClient((_) async => throw const SocketException('offline'));
      final updates = UpdateViewModel(service: UpdateService(client: client), routes: routes, fares: fares);
      await updates.check();
      expect(updates.status, UpdateStatus.error);
      expect(updates.error, contains('internet'));
    });
  });

  testWidgets('Settings: check for updates shows the APK download for a newer app', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cache = DataCache(prefs);
    final routes = RoutesViewModel(RouteRepository(bundle: _FileBundle(), cache: cache));
    await tester.runAsync(routes.load);
    final fareRepo = FareRepository(bundle: _FileBundle(), cache: cache);
    final fares = FaresViewModel(fareRepo, (await tester.runAsync(fareRepo.load))!);
    final client = MockClient((_) async => http.Response(jsonEncode(_release('v99.0.0', data: false)), 200));
    final updates = UpdateViewModel(service: UpdateService(client: client), routes: routes, fares: fares);

    final location = LocationViewModel(LocationService());
    await tester.binding.setSurfaceSize(const Size(360, 1600));
    await tester.pumpWidget(AppScope(
      settings: SettingsViewModel(SettingsService(prefs)),
      location: location,
      routes: routes,
      fares: fares,
      updates: updates,
      guidance: TripGuidanceViewModel(location: location, alerts: TripAlertService()),
      placeSearch: PlaceSearchService(),
      child: MaterialApp(theme: buildTheme(Brightness.dark), home: const Scaffold(body: SettingsScreen())),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Data & updates'), findsOneWidget);
    expect(find.textContaining('jeepney routes'), findsOneWidget);

    await tester.tap(find.text('Check for updates'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Update to Lugar Lang 99.0.0'), findsOneWidget);
    expect(find.textContaining('is available (you have $appVersion)'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });
}

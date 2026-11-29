import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lugar_lang/services/data_cache.dart';
import 'package:lugar_lang/services/place_search_service.dart';
import 'package:lugar_lang/services/service_config.dart';
import 'package:lugar_lang/services/settings_service.dart';
import 'package:lugar_lang/services/walk_route_service.dart';
import 'package:lugar_lang/viewmodels/settings_view_model.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => ServiceConfigRepository.current = ServiceConfig.defaults);

  test('the bundled and the repository config are valid and match the defaults', () {
    for (final path in ['assets/data/services.json', 'config/services.json']) {
      final config = ServiceConfigRepository.parse(File(path).readAsStringSync())!;
      expect(config.searchUrl, ServiceConfig.defaults.searchUrl);
      expect(config.walkingUrl, ServiceConfig.defaults.walkingUrl);
      expect(config.tileUrl, ServiceConfig.defaults.tileUrl);
    }
  });

  test('"" switches a service off; bad entries are rejected', () {
    final off = ServiceConfigRepository.parse('{"version":1,"search":"","walking":"","tiles":""}')!;
    expect(off.searchUrl, isNull);
    expect(off.walkingUrl, isNull);
    expect(off.tileUrl, ServiceConfig.defaults.tileUrl, reason: 'the map always needs tiles');
    expect(ServiceConfigRepository.parse('{"version":1,"search":"http://insecure.example"}')!.searchUrl, isNull);
    expect(ServiceConfigRepository.parse('{"version":2}'), isNull);
    expect(ServiceConfigRepository.parse('not json'), isNull);
  });

  test('switched-off services fail fast without any request', () async {
    ServiceConfigRepository.current = ServiceConfigRepository.parse('{"version":1,"search":"","walking":""}')!;
    final noNetwork = MockClient((_) async => fail('no request expected'));
    await expectLater(
      WalkRouteService(client: noNetwork).route(const LatLng(10.3, 123.9), const LatLng(10.31, 123.9)),
      throwsA(isA<WalkUnavailableException>()),
    );
    await expectLater(
      PlaceSearchService(client: noNetwork).search('ayala'),
      throwsA(isA<PlaceSearchException>().having((e) => e.message, 'message', contains('switched off'))),
    );
  });

  test('a moved server is used at once; refresh keeps working offline', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = DataCache(await SharedPreferences.getInstance());
    final moved = ServiceConfigRepository(
      cache: cache,
      client: MockClient((_) async =>
          http.Response('{"version":1,"search":"https://search.example.org","walking":"","tiles":""}', 200)),
    );
    await moved.refresh(force: true);
    expect(ServiceConfigRepository.current.searchUrl, 'https://search.example.org');

    String? requested;
    final search = PlaceSearchService(client: MockClient((request) async {
      requested = request.url.toString();
      return http.Response('[]', 200);
    }));
    await search.search('ayala');
    expect(requested, startsWith('https://search.example.org/search?'));

    // Offline: the downloaded config stays.
    await ServiceConfigRepository(cache: cache, client: MockClient((_) async => throw const SocketException('offline')))
        .refresh(force: true);
    expect(ServiceConfigRepository.current.searchUrl, 'https://search.example.org');
  });

  test('first run: location only after "Allow location"; the trip notice shows once', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsViewModel(SettingsService(prefs));
    expect((settings.welcomed, settings.locationConsent), (false, false));

    await settings.finishWelcome(allowLocation: false);
    expect((settings.welcomed, settings.locationConsent), (true, false));

    await settings.allowLocation();
    await settings.markTripNoticeSeen();
    final reopened = SettingsViewModel(SettingsService(prefs));
    expect((reopened.welcomed, reopened.locationConsent, reopened.tripNoticeSeen), (true, true, true));
  });
}

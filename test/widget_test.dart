import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lugar_lang/models/jeep_route.dart';

void main() {
  late RouteData data;

  setUpAll(() {
    final raw = File('assets/data/routes.json').readAsStringSync();
    data = RouteData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  });

  test('bundled routes.json parses and every route is unverified', () {
    expect(data.version, 1);
    expect(data.routes, isNotEmpty);
    for (final r in data.routes) {
      expect(r.verified, isFalse, reason: r.code);
      expect(r.directions, isNotEmpty, reason: r.code);
      for (final d in r.directions) {
        expect(d.path.length, greaterThanOrEqualTo(2), reason: d.id);
      }
    }
  });

  test('search text matches codes and landmarks without accents', () {
    final r13c = data.routes.firstWhere((r) => r.code == '13C');
    expect(r13c.searchText, contains('13c'));
    expect(r13c.searchText, contains('ayala'));
    expect(normalizeSearch('Fuente Osmeña'), 'fuente osmena');
  });

  test('path falls back to straight lines between waypoints', () {
    final d = RouteDirection(
      id: 'x',
      headsign: 'to Y',
      waypoints: [
        Waypoint.fromJson({'name': 'A', 'lat': 10.3, 'lng': 123.9}),
        Waypoint.fromJson({'name': 'B', 'lat': 10.31, 'lng': 123.91}),
      ],
      path: const [],
    );
    expect(d.path.length, 2);
    expect(d.lengthMeters, greaterThan(1000));
  });
}

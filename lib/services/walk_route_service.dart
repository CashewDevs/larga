import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../core/app_info.dart';
import 'service_config.dart';

/// A walking path along the streets.
class WalkPath {
  const WalkPath({required this.points, required this.meters});

  final List<LatLng> points;
  final double meters;
}

/// Street-following walking routes from OSRM's foot profile (FOSSGIS server, OSM data):
/// the same road-snapping the data pipeline uses for jeep routes, on foot.
///
/// Online only; callers fall back to a straight line when this fails. Requests are made
/// one at a time, only for the trip the user opens, and cached.
/// Usage policy: https://routing.openstreetmap.de/about.html
class WalkRouteService {
  WalkRouteService({http.Client? client}) : _client = client ?? http.Client();

  /// Server from the remote service config (routing.openstreetmap.de by default).
  static String _service(String service) {
    final base = ServiceConfigRepository.current.walkingUrl;
    if (base == null) throw const WalkUnavailableException();
    return '$base/$service/v1/driving';
  }

  final http.Client _client;
  final _cache = <String, WalkPath>{};
  Future<void> _queue = Future.value();

  Future<WalkPath> route(LatLng from, LatLng to) {
    final key = '${from.latitude.toStringAsFixed(5)},${from.longitude.toStringAsFixed(5)};'
        '${to.latitude.toStringAsFixed(5)},${to.longitude.toStringAsFixed(5)}';
    final cached = _cache[key];
    if (cached != null) return Future.value(cached);
    // Serialise requests so a trip with three walks never sends them in parallel.
    final result = _queue.then((_) => _fetch(from, to));
    _queue = result.then((_) {}, onError: (_) {});
    return result.then((path) => _cache[key] = path);
  }

  /// Walking distances along the streets (metres; null where there is no path) from
  /// [sources] to [destinations], in one request (OSRM table service).
  Future<List<List<double?>>> distances(List<LatLng> sources, List<LatLng> destinations) {
    final result = _queue.then((_) => _fetchTable(sources, destinations));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<List<List<double?>>> _fetchTable(List<LatLng> sources, List<LatLng> destinations) async {
    final points = [...sources, ...destinations];
    final coords = points.map((p) => '${p.longitude},${p.latitude}').join(';');
    final src = List.generate(sources.length, (i) => i).join(';');
    final dst = List.generate(destinations.length, (i) => sources.length + i).join(';');
    final uri = Uri.parse('${_service('table')}/$coords'
        '?sources=$src&destinations=$dst&annotations=distance');
    final response = await _client
        .get(uri, headers: {'User-Agent': 'LugarLang/$appVersion (+$repoUrl)'})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}', uri);
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if (json['code'] != 'Ok') throw FormatException('OSRM: ${json['code']}');
    return [
      for (final row in json['distances'] as List)
        [for (final d in row as List) (d as num?)?.toDouble()],
    ];
  }

  Future<WalkPath> _fetch(LatLng from, LatLng to) async {
    final uri = Uri.parse('${_service('route')}/${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson');
    final response = await _client
        .get(uri, headers: {'User-Agent': 'LugarLang/$appVersion (+$repoUrl)'})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}', uri);
    return parse(response.body, from, to);
  }

  /// Parses an OSRM response; the path is joined to the exact start and end points
  /// (OSRM snaps them to the nearest street).
  static WalkPath parse(String body, LatLng from, LatLng to) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['code'] != 'Ok') throw FormatException('OSRM: ${json['code']}');
    final route = (json['routes'] as List).first as Map<String, dynamic>;
    final coords = (route['geometry'] as Map<String, dynamic>)['coordinates'] as List;
    final points = [
      from,
      for (final c in coords) LatLng(((c as List)[1] as num).toDouble(), (c[0] as num).toDouble()),
      to,
    ];
    const distance = Distance();
    var meters = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      meters += distance(points[i], points[i + 1]);
    }
    return WalkPath(points: points, meters: meters);
  }
}

/// Street walking paths are switched off in the remote service config.
class WalkUnavailableException implements Exception {
  const WalkUnavailableException();

  @override
  String toString() => 'Walking paths are switched off';
}

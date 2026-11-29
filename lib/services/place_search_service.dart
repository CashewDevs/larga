import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/place.dart';
import 'service_config.dart';

/// Online place search with OpenStreetMap Nominatim, limited to Metro Cebu.
///
/// Usage policy: identifying User-Agent, at most 1 request per second, and only on an
/// explicit submit (never per keystroke). https://operations.osmfoundation.org/policies/nominatim/
class PlaceSearchService {
  PlaceSearchService({http.Client? client}) : _client = client ?? http.Client();

  static const userAgent = 'LugarLang/1.0 (com.akihito0.lugarlang; +https://github.com/CashewDevs/lugar-lang)';

  /// west, north, east, south
  static const viewbox = '123.82,10.42,124.00,10.22';

  final http.Client _client;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  final _cache = <String, List<Place>>{};

  Future<List<Place>> search(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final cached = _cache[q.toLowerCase()];
    if (cached != null) return cached;

    final wait = const Duration(seconds: 1) - DateTime.now().difference(_last);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    _last = DateTime.now();

    final base = ServiceConfigRepository.current.searchUrl;
    if (base == null) throw PlaceSearchException('Online search is switched off for now.');
    final uri = Uri.parse('$base/search').replace(queryParameters: {
      'q': q,
      'format': 'jsonv2',
      'limit': '10',
      'viewbox': viewbox,
      'bounded': '1',
      'countrycodes': 'ph',
    });
    final response = await _client
        .get(uri, headers: {'User-Agent': userAgent, 'Accept-Language': 'en'})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw PlaceSearchException('Search failed (HTTP ${response.statusCode})');
    }
    final results = parse(response.body);
    _cache[q.toLowerCase()] = results;
    return results;
  }

  /// Parses a Nominatim jsonv2 response.
  static List<Place> parse(String body) {
    final list = jsonDecode(body) as List;
    return [
      for (final item in list.cast<Map<String, dynamic>>())
        () {
          final display = item['display_name'] as String? ?? '';
          final parts = display.split(', ');
          final name = (item['name'] as String?)?.trim();
          final title = name != null && name.isNotEmpty ? name : parts.first;
          final rest = parts.skipWhile((p) => p == title).where((p) => p != 'Philippines').take(3).join(', ');
          return Place(
            kind: PlaceKind.search,
            name: title,
            subtitle: rest.isEmpty ? null : rest,
            point: LatLng(double.parse(item['lat'] as String), double.parse(item['lon'] as String)),
          );
        }(),
    ];
  }
}

class PlaceSearchException implements Exception {
  PlaceSearchException(this.message);

  final String message;

  @override
  String toString() => message;
}

import 'package:latlong2/latlong.dart';

import 'place.dart';

enum JeepType {
  traditional,
  modern;

  static JeepType parse(String? value) => value == 'modern' ? modern : traditional;

  String get label => this == modern ? 'Modern' : 'Traditional';
}

class Waypoint {
  const Waypoint({required this.name, required this.point, this.landmark = true});

  factory Waypoint.fromJson(Map<String, dynamic> json) => Waypoint(
        name: json['name'] as String? ?? 'Stop',
        point: LatLng((json['lat'] as num).toDouble(), (json['lng'] as num).toDouble()),
        landmark: json['landmark'] as bool? ?? true,
      );

  final String name;
  final LatLng point;
  final bool landmark;
}

class RouteDirection {
  RouteDirection({
    required this.id,
    required this.headsign,
    required this.waypoints,
    this.stops = const [],
    required List<LatLng> path,
    this.osmRelation,
    this.pathSource,
  }) : path = path.length >= 2 ? path : [for (final w in waypoints) w.point];

  factory RouteDirection.fromJson(Map<String, dynamic> json) => RouteDirection(
        id: json['id'] as String,
        headsign: json['headsign'] as String,
        osmRelation: json['osm_relation'] as int?,
        pathSource: json['path_source'] as String?,
        waypoints: [
          for (final w in (json['waypoints'] as List? ?? const [])) Waypoint.fromJson(w as Map<String, dynamic>),
        ],
        stops: [
          for (final s in (json['stops'] as List? ?? const []))
            Waypoint.fromJson({...s as Map<String, dynamic>, 'landmark': false}),
        ],
        path: [
          for (final p in (json['path'] as List? ?? const []))
            LatLng(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble()),
        ],
      );

  final String id;
  final String headsign;
  final int? osmRelation;
  final String? pathSource;
  final List<Waypoint> waypoints;

  /// Stops mapped on OpenStreetMap, in travel order (empty when none are mapped).
  /// Jeeps still stop wherever a rider says "para" and it is safe.
  final List<Waypoint> stops;

  bool get hasStops => stops.length >= 2;

  /// What the route screen lists: the mapped stops, or the landmarks when there are none.
  List<Waypoint> get timeline => hasStops ? stops : waypoints;

  /// Road geometry; falls back to straight lines between waypoints when the data has no path.
  final List<LatLng> path;

  late final double lengthMeters = _length(path);

  static double _length(List<LatLng> pts) {
    const distance = Distance();
    var total = 0.0;
    for (var i = 0; i < pts.length - 1; i++) {
      total += distance(pts[i], pts[i + 1]);
    }
    return total;
  }
}

class JeepRoute {
  JeepRoute({
    required this.code,
    required this.name,
    required this.type,
    required this.verified,
    required this.sources,
    this.note,
    required this.directions,
  });

  factory JeepRoute.fromJson(Map<String, dynamic> json) => JeepRoute(
        code: json['code'] as String,
        name: json['name'] as String,
        type: JeepType.parse(json['type'] as String?),
        verified: json['verified'] as bool? ?? false,
        sources: [for (final s in (json['sources'] as List? ?? const [])) s as String],
        note: json['note'] as String?,
        directions: [
          for (final d in json['directions'] as List) RouteDirection.fromJson(d as Map<String, dynamic>),
        ],
      );

  final String code;
  final String name;
  final JeepType type;
  final bool verified;
  final List<String> sources;

  /// A caveat for the route page, e.g. that the code on the windshield is unconfirmed.
  final String? note;
  final List<RouteDirection> directions;

  /// Lower-cased, accent-free text used for search (code, name, headsigns, landmarks).
  late final String searchText = normalizeSearch([
    code,
    name,
    for (final d in directions) ...[d.headsign, for (final w in d.waypoints) w.name],
  ].join(' '));
}

class RouteData {
  RouteData({required this.version, this.revision = 0, required this.updated, required this.routes});

  /// Highest data-format version this app can read.
  static const supportedVersion = 1;

  factory RouteData.fromJson(Map<String, dynamic> json) => RouteData(
        version: json['version'] as int,
        revision: json['revision'] as int? ?? 0,
        updated: json['updated'] as String,
        routes: [for (final r in json['routes'] as List) JeepRoute.fromJson(r as Map<String, dynamic>)],
      );

  /// Data-format version (schema).
  final int version;

  /// Increases with every data build; newer downloaded data replaces older data.
  final int revision;
  final String updated;
  final List<JeepRoute> routes;

  /// Every named landmark once, with the codes of the jeeps that pass it, sorted by name.
  late final List<Place> landmarks = _landmarks();

  List<Place> _landmarks() {
    final points = <String, LatLng>{};
    final codes = <String, Set<String>>{};
    for (final r in routes) {
      for (final d in r.directions) {
        for (final w in d.waypoints) {
          if (!w.landmark) continue;
          points.putIfAbsent(w.name, () => w.point);
          (codes[w.name] ??= <String>{}).add(r.code);
        }
      }
    }
    final names = points.keys.toList()..sort();
    return [
      for (final n in names)
        Place(
          kind: PlaceKind.landmark,
          name: n,
          point: points[n],
          codes: codes[n]!.toList()..sort(),
          subtitle: 'Jeeps: ${(codes[n]!.toList()..sort()).join(', ')}',
        ),
    ];
  }
}

String normalizeSearch(String input) {
  const from = 'áàâäéèêëíìîïóòôöúùûüñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final lower = input.toLowerCase();
  final buffer = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }
  return buffer.toString();
}

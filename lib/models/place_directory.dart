import 'package:latlong2/latlong.dart';

import 'jeep_route.dart';

/// Bundled places for offline search (assets/data/places.json, from Overture Maps Places):
/// shops, schools, offices and the like that the map's OpenStreetMap data often lacks.
class PlaceDirectory {
  PlaceDirectory._(this.revision, this.source, this._names, this._search, this._lat, this._lng, this._category,
      this._categories);

  static const supportedVersion = 1;

  factory PlaceDirectory.fromJson(Map<String, dynamic> json) {
    final version = json['version'] as int? ?? 0;
    if (version != supportedVersion) throw FormatException('Unsupported places version $version');
    final rows = json['places'] as List;
    final names = <String>[];
    final search = <String>[];
    final lat = <double>[];
    final lng = <double>[];
    final category = <int>[];
    for (final row in rows) {
      final r = row as List;
      final name = r[0] as String;
      names.add(name);
      search.add(searchKey(name));
      lat.add((r[1] as num).toDouble());
      lng.add((r[2] as num).toDouble());
      category.add(r.length > 3 ? (r[3] as num).toInt() : -1);
    }
    return PlaceDirectory._(
      json['revision'] as int? ?? 0,
      json['source'] as String? ?? 'Overture Maps Places',
      names,
      search,
      lat,
      lng,
      category,
      [for (final c in json['categories'] as List? ?? const []) c as String],
    );
  }

  final int revision;
  final String source;
  final List<String> _names;
  final List<String> _search;
  final List<double> _lat;
  final List<double> _lng;
  final List<int> _category;
  final List<String> _categories;

  int get length => _names.length;

  /// Lower case, no accents, words separated by single spaces, with a leading space so
  /// " $term" finds a word that starts with term.
  static String searchKey(String text) =>
      ' ${normalizeSearch(text).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim()}';

  /// Places whose words start with every term of [query]; exact and starts-with matches
  /// first, then the most confident (the file's order).
  List<DirectoryHit> search(String query, {int limit = 40}) {
    final key = searchKey(query);
    final terms = key.trim().split(' ').where((t) => t.isNotEmpty).map((t) => ' $t').toList();
    if (terms.isEmpty) return const [];
    final exact = <DirectoryHit>[];
    final starts = <DirectoryHit>[];
    final rest = <DirectoryHit>[];
    for (var i = 0; i < _search.length; i++) {
      final s = _search[i];
      if (!terms.every(s.contains)) continue;
      final hit = DirectoryHit(
        name: _names[i],
        point: LatLng(_lat[i], _lng[i]),
        category: _category[i] >= 0 && _category[i] < _categories.length ? _categories[_category[i]] : null,
      );
      if (s == key) {
        exact.add(hit);
      } else if (s.startsWith(key)) {
        starts.add(hit);
      } else if (rest.length < limit) {
        rest.add(hit);
      }
      if (exact.length >= limit) break;
    }
    return [...exact, ...starts, ...rest].take(limit).toList();
  }
}

class DirectoryHit {
  const DirectoryHit({required this.name, required this.point, this.category});

  final String name;
  final LatLng point;

  /// e.g. "Fast food restaurant".
  final String? category;
}

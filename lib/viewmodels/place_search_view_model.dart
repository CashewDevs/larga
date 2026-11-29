import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models/jeep_route.dart';
import '../models/place.dart';
import '../models/place_directory.dart';
import '../services/place_search_service.dart';

enum OnlineSearchState { idle, loading, done, error }

/// Search screen: landmarks on jeep routes and the bundled place directory filter as you
/// type (offline); online search runs only on submit.
class PlaceSearchViewModel extends ChangeNotifier {
  PlaceSearchViewModel({
    required List<Place> landmarks,
    required this._service,
    Future<PlaceDirectory>? directory,
  })  : _landmarks = landmarks,
        _local = landmarks {
    directory?.then((d) {
      if (_disposed) return;
      _directory = d;
      _searchDirectory();
      notifyListeners();
    }, onError: (Object _) {});
  }

  static const _distance = Distance();

  final List<Place> _landmarks;
  final PlaceSearchService _service;
  PlaceDirectory? _directory;

  String _query = '';
  List<Place> _local;
  List<Place> _places = const [];
  List<Place> _online = const [];
  OnlineSearchState _onlineState = OnlineSearchState.idle;
  String? _error;
  int _generation = 0;
  bool _disposed = false;

  String get query => _query;

  /// Landmarks matching every word of the query (all landmarks when empty).
  List<Place> get local => _local;

  /// Matches from the bundled place directory (empty for an empty query).
  List<Place> get places => _places;
  List<Place> get online => _online;
  OnlineSearchState get onlineState => _onlineState;
  String? get error => _error;

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    final terms = normalizeSearch(value.trim()).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    _local = terms.isEmpty
        ? _landmarks
        : [
            for (final p in _landmarks)
              if (terms.every(normalizeSearch('${p.name} ${p.codes.join(' ')}').contains)) p,
          ];
    _searchDirectory();
    // Results for an older query no longer apply.
    _online = const [];
    _onlineState = OnlineSearchState.idle;
    _error = null;
    _generation++;
    notifyListeners();
  }

  Future<void> submit() async {
    final q = _query.trim();
    if (q.length < 2) return;
    final generation = ++_generation;
    _onlineState = OnlineSearchState.loading;
    _error = null;
    notifyListeners();
    try {
      final results = await _service.search(q);
      if (_disposed || generation != _generation) return;
      // Drop online hits that are already listed above.
      final localNames = {for (final p in [..._local, ..._places]) normalizeSearch(p.name)};
      _online = [for (final r in results) if (!localNames.contains(normalizeSearch(r.name))) r];
      _onlineState = OnlineSearchState.done;
    } catch (e) {
      if (_disposed || generation != _generation) return;
      _error = e is PlaceSearchException ? e.message : 'No internet connection, or the search service is busy.';
      _onlineState = OnlineSearchState.error;
    }
    notifyListeners();
  }

  void _searchDirectory() {
    final directory = _directory;
    final q = _query.trim();
    if (directory == null || q.length < 2) {
      _places = const [];
      return;
    }
    final landmarkNames = {for (final p in _local) normalizeSearch(p.name)};
    _places = [
      for (final hit in directory.search(q, limit: 40))
        if (!landmarkNames.contains(normalizeSearch(hit.name)))
          Place(kind: PlaceKind.search, name: hit.name, point: hit.point, subtitle: _subtitle(hit)),
    ];
  }

  /// "Fast food restaurant · near Ayala Center": riders know places by landmark.
  String? _subtitle(DirectoryHit hit) {
    Place? nearest;
    var best = 1500.0;
    for (final l in _landmarks) {
      final d = _distance(hit.point, l.point!);
      if (d < best) {
        best = d;
        nearest = l;
      }
    }
    final parts = [?hit.category, if (nearest != null) 'near ${nearest.name}'];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

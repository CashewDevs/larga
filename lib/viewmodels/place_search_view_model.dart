import 'package:flutter/foundation.dart';

import '../models/jeep_route.dart';
import '../models/place.dart';
import '../services/place_search_service.dart';

enum OnlineSearchState { idle, loading, done, error }

/// Search screen: local landmarks filter as you type; online search runs only on submit.
class PlaceSearchViewModel extends ChangeNotifier {
  PlaceSearchViewModel({required List<Place> landmarks, required this._service})
      : _landmarks = landmarks,
        _local = landmarks;

  final List<Place> _landmarks;
  final PlaceSearchService _service;

  String _query = '';
  List<Place> _local;
  List<Place> _online = const [];
  OnlineSearchState _onlineState = OnlineSearchState.idle;
  String? _error;
  int _generation = 0;
  bool _disposed = false;

  String get query => _query;

  /// Landmarks matching every word of the query (all landmarks when empty).
  List<Place> get local => _local;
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
      // Drop online hits that are just our own landmarks again.
      final localNames = {for (final p in _local) normalizeSearch(p.name)};
      _online = [for (final r in results) if (!localNames.contains(normalizeSearch(r.name))) r];
      _onlineState = OnlineSearchState.done;
    } catch (e) {
      if (_disposed || generation != _generation) return;
      _error = e is PlaceSearchException ? e.message : 'No internet connection, or the search service is busy.';
      _onlineState = OnlineSearchState.error;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

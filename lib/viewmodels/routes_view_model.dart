import 'package:flutter/foundation.dart';

import '../models/jeep_route.dart';
import '../services/route_repository.dart';

enum LoadState { loading, ready, error }

class RoutesViewModel extends ChangeNotifier {
  RoutesViewModel(this._repository);

  final RouteRepository _repository;

  LoadState _state = LoadState.loading;
  RouteData? _data;
  Object? _error;
  String _query = '';
  List<JeepRoute> _visible = const [];

  LoadState get state => _state;
  RouteData? get data => _data;
  Object? get error => _error;
  String get query => _query;

  /// Routes matching the search query (code, name, headsign or any landmark).
  List<JeepRoute> get visible => _visible;

  Future<void> load() async {
    _state = LoadState.loading;
    notifyListeners();
    try {
      _data = await _repository.load();
      _state = LoadState.ready;
      _applyFilter();
    } catch (e) {
      _error = e;
      _state = LoadState.error;
    }
    notifyListeners();
  }

  /// True when the routes came from an update instead of the app bundle.
  bool get usingDownloaded => _repository.usingDownloaded;

  /// Switches to downloaded data (already parsed and checked by the caller).
  Future<void> applyUpdate(String json, RouteData data) async {
    await _repository.saveDownloaded(json, data);
    _data = data;
    _state = LoadState.ready;
    _applyFilter();
    notifyListeners();
  }

  void setQuery(String value) {
    if (value == _query) return;
    _query = value;
    _applyFilter();
    notifyListeners();
  }

  JeepRoute? byCode(String code) {
    for (final r in _data?.routes ?? const <JeepRoute>[]) {
      if (r.code == code) return r;
    }
    return null;
  }

  void _applyFilter() {
    final routes = _data?.routes ?? const <JeepRoute>[];
    final terms = normalizeSearch(_query.trim()).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final matches = terms.isEmpty
        ? List.of(routes)
        : routes.where((r) => terms.every(r.searchText.contains)).toList();
    final code = _query.trim().toUpperCase();
    // Exact or prefix code matches first, then by code.
    matches.sort((a, b) {
      final ap = code.isNotEmpty && a.code.startsWith(code) ? 0 : 1;
      final bp = code.isNotEmpty && b.code.startsWith(code) ? 0 : 1;
      return ap != bp ? ap - bp : a.code.compareTo(b.code);
    });
    _visible = matches;
  }
}

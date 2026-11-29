import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../models/place.dart';
import '../models/trip.dart';
import '../services/trip_planner.dart';
import '../services/walk_route_service.dart';
import 'fares_view_model.dart';
import 'location_view_model.dart';
import 'routes_view_model.dart';
import 'settings_view_model.dart';

enum PlanStatus {
  /// Choosing start and destination.
  idle,

  /// Trip options are listed (or one is selected).
  results,

  /// Planned, but no jeep connects the two points.
  noTrips,

  /// "From" is my location, but there is no GPS fix.
  needOrigin,
}

/// Plan tab: start/destination, the dropped pin, trip options and the selected trip.
class PlanViewModel extends ChangeNotifier {
  PlanViewModel({
    required this._routes,
    required this._location,
    required this._settings,
    required this._fares,
    this._walkRoutes,
  }) {
    _routes.addListener(_onData);
    _fares.addListener(_onData);
    _settings.addListener(_onSettings);
    _discounted = _settings.fareDiscount;
    _onData();
  }

  final RoutesViewModel _routes;
  final LocationViewModel _location;
  final SettingsViewModel _settings;
  final FaresViewModel _fares;

  /// Street-following walking paths (online); null in tests / offline-only use.
  final WalkRouteService? _walkRoutes;
  final _walkPaths = <WalkLeg, WalkPath>{};
  final _walkFailed = <WalkLeg>{};
  final _proj = LocalProjection();

  TripPlanner? _planner;
  bool _discounted = false;

  Place _from = const Place.myLocation();
  Place? _to;
  LatLng? _pending;
  PlanStatus _status = PlanStatus.idle;
  List<TripOption> _trips = const [];
  TripSort _sort = TripSort.fastest;
  TripOption? _selected;
  double? _walkOnlyMeters;

  Place get from => _from;
  Place? get to => _to;

  /// Long-pressed point waiting for "Set as start / Set as destination".
  LatLng? get pending => _pending;
  PlanStatus get status => _status;
  TripSort get sort => _sort;

  /// Options in the current sort order.
  List<TripOption> get trips => _trips;
  TripOption? get selected => _selected;
  bool get ready => _planner != null;
  bool get canPlan => _to != null && ready;
  bool get showingSheet => _status != PlanStatus.idle;

  /// Straight-line distance between start and destination when nothing was found.
  double? get walkOnlyMeters => _walkOnlyMeters;
  double? get walkOnlySeconds => _walkOnlyMeters == null ? null : _planner?.config.walkSeconds(_walkOnlyMeters!);

  /// Map points for the start and destination (my location resolves to the GPS fix).
  LatLng? get fromPoint => _resolve(_from);
  LatLng? get toPoint => _to == null ? null : _resolve(_to!);

  LatLng? _resolve(Place p) => p.isMyLocation ? _location.position : p.point;

  /// (Re)builds the planner when the routes or fares change (first load, or an update).
  void _onData() {
    final data = _routes.data;
    final fares = _fares.table;
    final planner = _planner;
    if (data == null || (planner != null && identical(planner.routes, data.routes) && identical(planner.fares, fares))) {
      return;
    }
    _planner = TripPlanner(data.routes, fares);
    if (_status == PlanStatus.results || _status == PlanStatus.noTrips) {
      plan(keepSelection: true);
    } else {
      notifyListeners();
    }
  }

  void _onSettings() {
    if (_settings.fareDiscount == _discounted) return;
    _discounted = _settings.fareDiscount;
    // Fares changed: re-plan, keeping the selected option if it is still there.
    if (_status == PlanStatus.results) plan(keepSelection: true);
  }

  void setFrom(Place place) {
    _from = place;
    _clearResults();
    notifyListeners();
  }

  void setTo(Place place) {
    _to = place;
    _clearResults();
    notifyListeners();
  }

  void swap() {
    final to = _to;
    if (to == null) return;
    _to = _from;
    _from = to;
    _clearResults();
    notifyListeners();
  }

  void setPending(LatLng? point) {
    _pending = point;
    notifyListeners();
  }

  /// Turns the dropped pin into the start or destination.
  void usePending({required bool asStart}) {
    final point = _pending;
    if (point == null) return;
    _pending = null;
    final place = pinAt(point);
    asStart ? setFrom(place) : setTo(place);
  }

  /// A place for an arbitrary map point, named after the nearest landmark when close.
  Place pinAt(LatLng point) {
    final near = nearestLandmark(point, maxMeters: 300);
    final coords = '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
    return Place(
      kind: PlaceKind.pin,
      name: near == null ? 'Dropped pin' : 'Near ${near.name}',
      point: point,
      subtitle: coords,
    );
  }

  Place? nearestLandmark(LatLng point, {double maxMeters = 300}) {
    Place? best;
    var bestD = maxMeters;
    for (final p in _routes.data?.landmarks ?? const <Place>[]) {
      final d = _proj.distance(point, p.point!);
      if (d <= bestD) {
        bestD = d;
        best = p;
      }
    }
    return best;
  }

  void plan({bool keepSelection = false}) {
    final planner = _planner;
    final to = toPoint;
    if (planner == null || _to == null) return;
    final from = fromPoint;
    final keep = keepSelection ? _selected?.key : null;
    _selected = null;
    _walkOnlyMeters = null;
    if (from == null || to == null) {
      _trips = const [];
      _status = PlanStatus.needOrigin;
      notifyListeners();
      return;
    }
    final found = planner.plan(from, to, discounted: _discounted);
    _trips = sortTrips(found, _sort);
    if (_trips.isEmpty) {
      _status = PlanStatus.noTrips;
      _walkOnlyMeters = _proj.distance(from, to);
    } else {
      _status = PlanStatus.results;
      if (keep != null) {
        for (final t in _trips) {
          if (t.key == keep) _selected = t;
        }
      }
    }
    notifyListeners();
  }

  void setSort(TripSort sort) {
    if (sort == _sort) return;
    _sort = sort;
    _trips = sortTrips(_trips, sort);
    notifyListeners();
  }

  void select(TripOption? trip) {
    _selected = trip;
    notifyListeners();
    if (trip != null) _refineAndRoute(trip);
  }

  /// Total time with walks measured along the streets (once known).
  double tripSecondsFor(TripOption trip) =>
      trip.totalSeconds - trip.walks.fold<double>(0, (s, w) => s + w.seconds - walkSecondsFor(w));

  /// The street path is much longer than the straight line: the mapped streets go around
  /// (a wall, a river, or a shortcut missing from OpenStreetMap).
  bool walkGoesAround(WalkLeg walk) {
    final path = _walkPaths[walk];
    return path != null && path.meters > math.max(walk.meters * 1.8, walk.meters + 300);
  }

  /// Opening a trip: move the first / last stop to where the street walk is shortest, then
  /// fetch the street paths for its walks.
  Future<void> _refineAndRoute(TripOption trip) async {
    var current = trip;
    final refined = await _refineStops(trip);
    if (refined != null && identical(_selected, trip)) {
      final i = _trips.indexOf(trip);
      if (i >= 0) _trips = List.of(_trips)..[i] = refined;
      _selected = current = refined;
      notifyListeners();
    }
    if (identical(_selected, current)) await _routeWalks(current);
  }

  /// The planner picks stops by straight-line distance. With street distances to every
  /// nearby point on the route (one OSRM table request each end), choose the stop with the
  /// least walk + ride time. Null when nothing better (or offline).
  Future<TripOption?> _refineStops(TripOption trip) async {
    final service = _walkRoutes;
    final planner = _planner;
    final from = fromPoint, to = toPoint;
    if (service == null || planner == null || from == null || to == null) return null;
    final c = planner.config;
    var result = trip;
    var changed = false;

    try {
      final candidates = planner.boardCandidates(result, from);
      if (candidates.length > 1) {
        final meters = (await service.distances([from], [for (final k in candidates) k.curb])).first;
        // The ride's end is fixed, so ride time only depends on where you board.
        double? cost(int i) => meters[i] == null ? null : meters[i]! / c.walkSpeed - c.rideSeconds(candidates[i].along);
        final best = _cheapest(candidates, cost, result.rides.first.boardIndex);
        if (best != null) {
          result = planner.reboard(result, from: from, to: to, firstBoard: best, discounted: _discounted);
          changed = true;
        }
      }
    } catch (_) {
      // offline: keep the planner's stop
    }
    try {
      final candidates = planner.alightCandidates(result, to);
      if (candidates.length > 1) {
        final meters = [for (final row in await service.distances([for (final k in candidates) k.curb], [to])) row.first];
        double? cost(int i) => meters[i] == null ? null : meters[i]! / c.walkSpeed + c.rideSeconds(candidates[i].along);
        final best = _cheapest(candidates, cost, result.rides.last.alightIndex);
        if (best != null) {
          result = planner.reboard(result, from: from, to: to, lastAlight: best, discounted: _discounted);
          changed = true;
        }
      }
    } catch (_) {
      // offline
    }
    return changed ? result : null;
  }

  /// Index of the candidate with the lowest cost, if it beats [currentIndex] by more than 30 s.
  static int? _cheapest(List<StopCandidate> candidates, double? Function(int i) cost, int currentIndex) {
    double? currentCost;
    int? bestIndex;
    double? bestCost;
    for (var i = 0; i < candidates.length; i++) {
      final v = cost(i);
      if (v == null) continue;
      if (candidates[i].index == currentIndex) currentCost = v;
      if (bestCost == null || v < bestCost) {
        bestCost = v;
        bestIndex = candidates[i].index;
      }
    }
    if (bestIndex == null || bestIndex == currentIndex) return null;
    if (currentCost != null && bestCost! > currentCost - 30) return null;
    return bestIndex;
  }

  /// Street path of a walk, once fetched (otherwise the map draws a straight line).
  WalkPath? walkPathFor(WalkLeg walk) => _walkPaths[walk];

  /// True when the street path could not be fetched (offline): the walk is a straight line.
  bool walkIsStraight(WalkLeg walk) => _walkFailed.contains(walk);

  /// Walking distance: along the streets when known, else straight-line.
  double walkMetersFor(WalkLeg walk) => _walkPaths[walk]?.meters ?? walk.meters;

  /// Walking time: real street distance at walking speed when known, else the planner's
  /// estimate (straight line × detour factor).
  double walkSecondsFor(WalkLeg walk) {
    final path = _walkPaths[walk];
    final config = _planner?.config ?? const PlannerConfig();
    return path == null ? walk.seconds : path.meters / config.walkSpeed;
  }

  Future<void> _routeWalks(TripOption trip) async {
    final service = _walkRoutes;
    if (service == null) return;
    for (final walk in trip.walks) {
      if (walk.meters < 30 || _walkPaths.containsKey(walk) || _walkFailed.contains(walk)) continue;
      try {
        _walkPaths[walk] = await service.route(walk.from, walk.to);
      } catch (_) {
        _walkFailed.add(walk);
      }
      if (identical(_selected, trip)) notifyListeners();
    }
  }

  /// Android back: trip → options → planning card. Returns false when there was nothing to close.
  bool back() {
    if (_selected != null) {
      select(null);
      return true;
    }
    if (_status != PlanStatus.idle) {
      _clearResults();
      notifyListeners();
      return true;
    }
    return false;
  }

  void closeResults() {
    _clearResults();
    notifyListeners();
  }

  void _clearResults() {
    _walkPaths.clear();
    _walkFailed.clear();
    _status = PlanStatus.idle;
    _trips = const [];
    _selected = null;
    _walkOnlyMeters = null;
  }

  @override
  void dispose() {
    _routes.removeListener(_onData);
    _fares.removeListener(_onData);
    _settings.removeListener(_onSettings);
    super.dispose();
  }
}

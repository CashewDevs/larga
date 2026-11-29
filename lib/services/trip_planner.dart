import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../models/fare.dart';
import '../models/jeep_route.dart';
import '../models/trip.dart';

/// Tuning knobs for [TripPlanner]. Defaults follow the spec in CLAUDE.md.
class PlannerConfig {
  const PlannerConfig({
    this.sampleSpacing = 50,
    this.maxWalk = 600,
    this.transferRadius = 250,
    this.minRide = 300,
    this.walkDetour = 1.3,
    this.walkSpeed = 1.2,
    this.jeepSpeed = 15 / 3.6,
    this.transferPenalty = 300,
    this.maxOptions = 5,
    this.landmarkRadius = 400,
    this.bearingWindow = 25,
    this.curbOffset = 9,
    this.sideTolerance = 5,
    this.landmarkSideMin = 15,
    this.terminalRadius = 300,
    this.maxWalkOneRide = 900,
    this.oneRideSlack = 20 * 60,
    this.oneRideKeep = 2,
  });

  /// Paths are resampled to points this far apart (metres).
  final double sampleSpacing;

  /// Longest straight-line walk to a board point or from an alight point (metres).
  final double maxWalk;

  /// Longest straight-line walk between two jeeps (metres).
  final double transferRadius;

  /// Shortest ride worth taking (metres).
  final double minRide;

  final double walkDetour;

  /// Metres per second.
  final double walkSpeed;

  /// Metres per second (~15 km/h with stops and traffic).
  final double jeepSpeed;

  /// Seconds added per transfer.
  final double transferPenalty;

  final int maxOptions;

  /// A landmark is named at a stop only if it is this close (metres).
  final double landmarkRadius;

  /// The road bearing at a stop is measured over ± this many metres of path.
  final double bearingWindow;

  /// The wait / para pin sits this far right of the route line (metres), on the curb
  /// where jeeps stop.
  final double curbOffset;

  /// A point closer than this to the route line can't be said to be on either side.
  final double sideTolerance;

  /// A landmark closer than this to the route line gets "near", not "same side / across".
  final double landmarkSideMin;

  /// Boarding within this many metres of a route's start counts as boarding at its
  /// terminal (where jeeps leave nearly empty).
  final double terminalRadius;

  /// One-ride trips may ask for a longer walk at either end (metres): riders often walk
  /// ten minutes to skip a transfer.
  final double maxWalkOneRide;

  /// The best [oneRideKeep] one-ride trips stay in the results when they are at most
  /// this many seconds slower than the fastest trip.
  final double oneRideSlack;
  final int oneRideKeep;

  double walkSeconds(double meters) => meters * walkDetour / walkSpeed;
  double rideSeconds(double meters) => meters / jeepSpeed;
}

/// On-device trip planner: walk → jeep → (up to two transfers) → walk.
///
/// Built once when the route data loads; [plan] is then a pure function of the
/// two points and the discount flag.
class TripPlanner {
  TripPlanner(this.routes, this.fares, {this.config = const PlannerConfig()}) {
    for (final route in routes) {
      for (final direction in route.directions) {
        if (direction.path.length < 2) continue;
        final line = _Line(_lines.length, route, direction, _proj, config.sampleSpacing);
        _lines.add(line);
        _byDirection[direction.id] = line;
      }
    }
    // Every resampled point, bucketed by transfer radius, for finding transfers.
    for (final line in _lines) {
      for (var k = 0; k < line.length; k++) {
        final key = _cellKey((line.x[k] / config.transferRadius).floor(), (line.y[k] / config.transferRadius).floor());
        (_grid[key] ??= []).add(line.id << 16 | k);
      }
    }
    final seen = <String>{};
    for (final route in routes) {
      for (final d in route.directions) {
        for (final w in d.waypoints) {
          if (w.landmark && seen.add(w.name)) _landmarks.add((w.name, _proj.x(w.point), _proj.y(w.point)));
        }
      }
    }
  }

  final List<JeepRoute> routes;
  final FareTable fares;
  final PlannerConfig config;

  final _proj = LocalProjection();
  final _lines = <_Line>[];
  final _byDirection = <String, _Line>{};
  final _landmarks = <(String, double, double)>[];
  final _grid = <int, List<int>>{};

  /// Number of resampled points across all directions (for diagnostics).
  int get sampleCount => _lines.fold(0, (s, l) => s + l.length);

  /// Up to [PlannerConfig.maxOptions] distinct trips, fastest first.
  List<TripOption> plan(LatLng from, LatLng to, {bool discounted = false}) {
    final c = config;
    final ox = _proj.x(from), oy = _proj.y(from);
    final dx = _proj.x(to), dy = _proj.y(to);

    final reaches = [for (final line in _lines) _Reach.compute(line, ox, oy, dx, dy, c, c.maxWalk)];

    final options = <TripOption>[];

    // Direct trips: best board/alight pair on each direction, with the longer walk limit.
    for (final line in _lines) {
      final r = _Reach.compute(line, ox, oy, dx, dy, c, c.maxWalkOneRide);
      if (!r.canBoard || !r.canAlight) continue;
      var best = double.infinity;
      var bestM = -1;
      for (var m = 0; m < r.line.length; m++) {
        if (r.walkD[m] > c.maxWalkOneRide || r.g[m].isInfinite) continue;
        final cost = r.g[m] + c.walkSeconds(r.walkD[m]);
        if (cost < best) {
          best = cost;
          bestM = m;
        }
      }
      if (bestM < 0) continue;
      options.add(_trip([(r.line, r.gFrom[bestM], bestM)], from, to, discounted));
    }

    options.addAll(_transfers(reaches, from, to, discounted));

    // A third jeep only when it beats every trip with fewer jeeps (and walking): mostly
    // places two jeeps can't reach. Riders prefer fewer transfers at the same time.
    final walkAll = c.walkSeconds(_proj.distance(from, to));
    final fewer = options.fold(walkAll, (best, o) => math.min(best, o.totalSeconds));
    options.addAll(_twoTransfers(reaches, from, to, discounted, budget: fewer - 2 * c.transferPenalty));

    // Keep the best option per jeep sequence, drop anything slower than walking the
    // whole way, and drop transfers that are no faster than staying on one of their jeeps.
    final byKey = <String, TripOption>{};
    for (final o in options) {
      if (o.totalSeconds >= walkAll) continue;
      final prev = byKey[o.key];
      if (prev == null || o.totalSeconds < prev.totalSeconds) byKey[o.key] = o;
    }
    final directs = {for (final o in byKey.values) if (o.transfers == 0) o.key: o};
    bool beatenByDirect(TripOption t) =>
        // One of its jeeps goes all the way and is at most a transfer's worth slower: an
        // extra jeep (and fare) to save a short walk isn't worth it.
        t.codes.any((code) =>
            (directs[code]?.totalSeconds ?? double.infinity) <= t.totalSeconds + c.transferPenalty) ||
        // A direct trip at least as fast, as cheap and with as little walking.
        directs.values.any((d) =>
            d.totalSeconds <= t.totalSeconds && d.fare <= t.fare && d.walkMeters <= t.walkMeters);
    final kept = [
      for (final o in byKey.values)
        if (o.transfers == 0 || (!beatenByDirect(o) && (o.transfers < 2 || o.totalSeconds < fewer))) o,
    ];
    final top = sortTrips(kept, TripSort.fastest).take(c.maxOptions).toList();
    if (top.isEmpty) return top;

    // One ride beats two for most riders even when it's a little slower: keep the best
    // one-ride trips in the list, in place of the slowest transfers.
    final limit = top.first.totalSeconds + c.oneRideSlack;
    final oneRides = sortTrips([for (final o in kept) if (o.transfers == 0 && o.totalSeconds <= limit) o], TripSort.fastest)
        .take(c.oneRideKeep);
    for (final o in oneRides) {
      if (top.contains(o)) continue;
      final drop = top.lastIndexWhere((t) => t.transfers > 0);
      if (drop < 0) break;
      top[drop] = o;
    }
    return sortTrips(top, TripSort.fastest);
  }

  /// Three jeeps: one boarded near the origin, any jeep in the middle, and one that gets
  /// off near the destination (e.g. CIT → E-Mall → Parkmall → UCLM).
  ///
  /// Same idea as [_Reach]: the cost of boarding each middle point after the first
  /// transfer, then a prefix scan along the middle line for the cost of riding there, then
  /// the second transfer onto a last jeep. Transfer penalties are the same for every
  /// three-jeep trip, so they are left out of the comparison here.
  ///
  /// [budget]: walking + riding seconds a trip must beat to be worth building; it prunes
  /// the search to almost nothing when a good trip with fewer jeeps exists.
  List<TripOption> _twoTransfers(
    List<_Reach> reaches,
    LatLng from,
    LatLng to,
    bool discounted, {
    required double budget,
  }) {
    if (budget <= 0) return const [];
    final c = config;
    final firsts = [for (final r in reaches) if (r.canBoard) r];
    final lasts = [for (final r in reaches) if (r.canAlight) r];
    if (firsts.isEmpty || lasts.isEmpty) return const [];
    final n = _lines.length;

    // 1. Least cost to board each middle point, and where that transfer came from.
    final board = List<Float64List?>.filled(n, null);
    final boardFrom = List<Int32List?>.filled(n, null); // first line id << 16 | index
    for (final a in firsts) {
      for (var i = 0; i < a.line.length; i++) {
        final gi = a.g[i];
        if (gi >= budget) continue;
        _near(a.line.x[i], a.line.y[i], (m, j, d) {
          if (m.route.code == a.line.route.code) return;
          final cost = gi + c.walkSeconds(d);
          if (cost >= budget) return;
          final row = board[m.id] ??= Float64List(m.length)..fillRange(0, m.length, double.infinity);
          if (cost < row[j]) {
            row[j] = cost;
            (boardFrom[m.id] ??= Int32List(m.length))[j] = a.line.id << 16 | i;
          }
        });
      }
    }

    // 2. Least cost to be riding at each middle point, boarded at least minRide earlier.
    final riding = List<Float64List?>.filled(n, null);
    final ridingFrom = List<Int32List?>.filled(n, null);
    for (var id = 0; id < n; id++) {
      final b = board[id];
      if (b == null) continue;
      final line = _lines[id], cum = line.cum, len = line.length;
      final row = Float64List(len)..fillRange(0, len, double.infinity);
      final from = Int32List(len)..fillRange(0, len, -1);
      var best = double.infinity;
      var bestK = -1;
      var k = 0;
      for (var i = 0; i < len; i++) {
        while (k < len && cum[k] <= cum[i] - c.minRide) {
          final v = b[k] - c.rideSeconds(cum[k]);
          if (v < best) {
            best = v;
            bestK = k;
          }
          k++;
        }
        if (bestK >= 0) {
          row[i] = best + c.rideSeconds(cum[i]);
          from[i] = bestK;
        }
      }
      riding[id] = row;
      ridingFrom[id] = from;
    }

    // 3. Second transfer onto a last jeep; best per (first, middle, last) line.
    final lastById = {for (final r in lasts) r.line.id: r};
    final best = <int, (double, int, int, int, int, int, int, int)>{};
    for (var id = 0; id < n; id++) {
      final row = riding[id];
      if (row == null) continue;
      final mid = _lines[id];
      for (var k = 0; k < mid.length; k++) {
        final rk = row[k];
        if (rk >= budget) continue;
        final j = ridingFrom[id]![k];
        final src = boardFrom[id]![j];
        final first = _lines[src >> 16];
        _near(mid.x[k], mid.y[k], (last, jc, d) {
          final r = lastById[last.id];
          if (r == null || r.h[jc].isInfinite) return;
          if (last.route.code == mid.route.code || last.route.code == first.route.code) return;
          final cost = rk + c.walkSeconds(d) + r.h[jc];
          if (cost >= budget) return;
          final triple = (first.id * n + id) * n + last.id;
          final prev = best[triple];
          if (prev == null || cost < prev.$1) best[triple] = (cost, first.id, src & 0xFFFF, id, j, k, last.id, jc);
        });
      }
    }

    // Build only the cheapest few: each trip names its stops and landmarks.
    final ranked = best.values.toList()..sort((a, b) => a.$1.compareTo(b.$1));
    final reach = {for (final r in reaches) r.line.id: r};
    return [
      for (final (_, a, i, m, j, k, l, jc) in ranked.take(40))
        _trip([
          (_lines[a], reach[a]!.gFrom[i], i),
          (_lines[m], j, k),
          (_lines[l], jc, reach[l]!.hTo[jc]),
        ], from, to, discounted),
    ];
  }

  /// Calls [visit] with every resampled point (on any line) within the transfer radius.
  void _near(double x, double y, void Function(_Line line, int index, double meters) visit) {
    final cell = config.transferRadius;
    final cx = (x / cell).floor(), cy = (y / cell).floor();
    for (var gx = cx - 1; gx <= cx + 1; gx++) {
      for (var gy = cy - 1; gy <= cy + 1; gy++) {
        final bucket = _grid[_cellKey(gx, gy)];
        if (bucket == null) continue;
        for (final enc in bucket) {
          final line = _lines[enc >> 16];
          final j = enc & 0xFFFF;
          final d = hypot(line.x[j] - x, line.y[j] - y);
          if (d <= config.transferRadius) visit(line, j, d);
        }
      }
    }
  }

  static int _cellKey(int cx, int cy) => (cx + 50000) * 100000 + (cy + 50000);

  List<TripOption> _transfers(List<_Reach> reaches, LatLng from, LatLng to, bool discounted) {
    final c = config;
    final firsts = [for (final r in reaches) if (r.canBoard) r];
    final seconds = [for (final r in reaches) if (r.canAlight) r];
    if (firsts.isEmpty || seconds.isEmpty) return const [];

    // Grid of second-jeep points that still lead to the destination.
    final cell = c.transferRadius;
    final grid = <int, List<int>>{};
    int key(int cx, int cy) => (cx + 50000) * 100000 + (cy + 50000);
    for (var b = 0; b < seconds.length; b++) {
      final r = seconds[b];
      for (var j = 0; j < r.line.length; j++) {
        if (r.h[j].isInfinite) continue;
        final cx = (r.line.x[j] / cell).floor(), cy = (r.line.y[j] / cell).floor();
        (grid[key(cx, cy)] ??= []).add(b << 16 | j);
      }
    }

    // Best transfer per (first direction, second direction).
    final best = <int, (double, _Reach, int, _Reach, int)>{};
    for (final a in firsts) {
      for (var i = 0; i < a.line.length; i++) {
        final gi = a.g[i];
        if (gi.isInfinite) continue;
        final ax = a.line.x[i], ay = a.line.y[i];
        final cx = (ax / cell).floor(), cy = (ay / cell).floor();
        for (var gx = cx - 1; gx <= cx + 1; gx++) {
          for (var gy = cy - 1; gy <= cy + 1; gy++) {
            final bucket = grid[key(gx, gy)];
            if (bucket == null) continue;
            for (final enc in bucket) {
              final b = seconds[enc >> 16];
              if (b.line.route.code == a.line.route.code) continue;
              final j = enc & 0xFFFF;
              final d = hypot(b.line.x[j] - ax, b.line.y[j] - ay);
              if (d > c.transferRadius) continue;
              final cost = gi + c.walkSeconds(d) + b.h[j];
              final pair = a.line.id * _lines.length + b.line.id;
              final prev = best[pair];
              if (prev == null || cost < prev.$1) best[pair] = (cost, a, i, b, j);
            }
          }
        }
      }
    }

    return [
      for (final (_, a, i, b, j) in best.values)
        _trip([(a.line, a.gFrom[i], i), (b.line, j, b.hTo[j])], from, to, discounted),
    ];
  }

  /// Other places to board the first jeep of [trip]: points on its route within walking
  /// distance of [from] and at least a minimum ride before getting off. At most [max],
  /// spread along the route, always including the current stop.
  List<StopCandidate> boardCandidates(TripOption trip, LatLng from, {int max = 12}) {
    final ride = trip.rides.first;
    final line = _byDirection[ride.direction.id];
    if (line == null) return const [];
    final x = _proj.x(from), y = _proj.y(from);
    final limit = line.cum[ride.alightIndex] - config.minRide;
    final found = [
      for (var k = 0; k < line.length && line.cum[k] <= limit; k++)
        if (hypot(line.x[k] - x, line.y[k] - y) <= config.maxWalk) k,
    ];
    return _spread(line, found, ride.boardIndex, max);
  }

  /// Other places to get off the last jeep of [trip], near [to].
  List<StopCandidate> alightCandidates(TripOption trip, LatLng to, {int max = 12}) {
    final ride = trip.rides.last;
    final line = _byDirection[ride.direction.id];
    if (line == null) return const [];
    final x = _proj.x(to), y = _proj.y(to);
    final start = line.cum[ride.boardIndex] + config.minRide;
    final found = [
      for (var k = 0; k < line.length; k++)
        if (line.cum[k] >= start && hypot(line.x[k] - x, line.y[k] - y) <= config.maxWalk) k,
    ];
    return _spread(line, found, ride.alightIndex, max);
  }

  List<StopCandidate> _spread(_Line line, List<int> found, int current, int max) {
    final picked = <int>{current};
    if (found.length <= max) {
      picked.addAll(found);
    } else {
      for (var i = 0; i < max - 1; i++) {
        picked.add(found[(i * (found.length - 1) / (max - 2)).round()]);
      }
    }
    return [
      for (final k in picked.toList()..sort())
        StopCandidate(index: k, along: line.cum[k], curb: _curb(line, line.cum[k])),
    ];
  }

  /// [trip] with the first jeep boarded at [firstBoard] and/or the last left at [lastAlight]
  /// (indices from [boardCandidates] / [alightCandidates]).
  TripOption reboard(
    TripOption trip, {
    required LatLng from,
    required LatLng to,
    int? firstBoard,
    int? lastAlight,
    bool discounted = false,
  }) {
    final rides = [
      for (final r in trip.rides) (_byDirection[r.direction.id]!, r.boardIndex, r.alightIndex),
    ];
    if (firstBoard != null) rides[0] = (rides[0].$1, firstBoard, rides[0].$3);
    if (lastAlight != null) rides[rides.length - 1] = (rides.last.$1, rides.last.$2, lastAlight);
    return _trip(rides, from, to, discounted);
  }

  /// Builds walk → ride (→ walk → ride) → walk. Walks end and start at the curb pins,
  /// so the dashed line shows which side of the road to stand on.
  TripOption _trip(List<(_Line, int, int)> rides, LatLng from, LatLng to, bool discounted) {
    final alightCurbs = [for (final (line, _, a) in rides) _curb(line, line.cum[a])];
    final legs = <TripLeg>[];
    for (var r = 0; r < rides.length; r++) {
      final (line, b, a) = rides[r];
      final comeFrom = r == 0 ? from : alightCurbs[r - 1];
      final ride = _ride(line, b, a, discounted, comeFrom: comeFrom, goTo: r == rides.length - 1 ? to : null);
      legs
        ..add(_walk(comeFrom, ride.board.curb, r == 0 ? WalkKind.toStop : WalkKind.transfer))
        ..add(ride);
    }
    legs.add(_walk(alightCurbs.last, to, WalkKind.toDestination));
    return TripOption(legs: legs, transferPenalty: config.transferPenalty);
  }

  WalkLeg _walk(LatLng from, LatLng to, WalkKind kind) {
    final m = _proj.distance(from, to);
    return WalkLeg(from: from, to: to, kind: kind, meters: m, seconds: config.walkSeconds(m));
  }

  RideLeg _ride(_Line line, int board, int alight, bool discounted, {required LatLng comeFrom, LatLng? goTo}) {
    final start = line.cum[board], end = line.cum[alight];
    final meters = end - start;
    return RideLeg(
      route: line.route,
      direction: line.direction,
      board: _stop(line, start, reference: comeFrom),
      alight: _stop(line, end, reference: goTo),
      path: line.slice(start, end),
      fare: fares.fare(line.route.type, meters, discounted: discounted),
      meters: meters,
      seconds: config.rideSeconds(meters),
      boardIndex: board,
      alightIndex: alight,
      boardsAtStart: start <= config.terminalRadius,
    );
  }

  /// Unit vector pointing to the right of travel at [along] (x east, y north).
  (double, double) _right(_Line line, double along) {
    final rad = line.bearingAt(along, config.bearingWindow) * math.pi / 180;
    return (math.cos(rad), -math.sin(rad));
  }

  LatLng _curb(_Line line, double along) {
    final (px, py) = line.pointAt(along);
    final (rx, ry) = _right(line, along);
    return _proj.toLatLng(px + rx * config.curbOffset, py + ry * config.curbOffset);
  }

  /// [reference]: where you walk from (boarding) or to (getting off), to tell whether
  /// you have to cross the road.
  StopInfo _stop(_Line line, double along, {LatLng? reference}) {
    final (px, py) = line.pointAt(along);
    final (rx, ry) = _right(line, along);
    // Signed distance from the route line, positive on the curb (right) side.
    double lateral(double x, double y) => (x - px) * rx + (y - py) * ry;

    var crossing = Crossing.unknown;
    if (reference != null) {
      final d = lateral(_proj.x(reference), _proj.y(reference));
      if (d.abs() >= config.sideTolerance) crossing = d > 0 ? Crossing.none : Crossing.cross;
    }
    final landmark = _nearestLandmark(px, py);
    bool? sameSide;
    if (landmark != null) {
      final d = lateral(landmark.$2, landmark.$3);
      if (d.abs() >= config.landmarkSideMin) sameSide = d > 0;
    }
    return StopInfo(
      point: _proj.toLatLng(px, py),
      curb: _proj.toLatLng(px + rx * config.curbOffset, py + ry * config.curbOffset),
      bearing: line.bearingAt(along, config.bearingWindow),
      landmark: landmark?.$1,
      landmarkSameSide: sameSide,
      crossing: crossing,
    );
  }

  (String, double, double)? _nearestLandmark(double x, double y) {
    (String, double, double)? found;
    var best = config.landmarkRadius;
    for (final l in _landmarks) {
      final d = hypot(l.$2 - x, l.$3 - y);
      if (d <= best) {
        best = d;
        found = l;
      }
    }
    return found;
  }
}

/// A possible stop along a jeep route.
class StopCandidate {
  const StopCandidate({required this.index, required this.along, required this.curb});

  /// Position among the resampled route points.
  final int index;

  /// Metres along the route.
  final double along;

  /// Where the rider would stand.
  final LatLng curb;
}

/// One route direction: the original path in metres plus points resampled every
/// [spacing] metres, each with its distance along the path.
class _Line {
  _Line(this.id, this.route, this.direction, this._proj, double spacing) {
    final path = direction.path;
    final n = path.length;
    _vx = Float64List(n);
    _vy = Float64List(n);
    _vcum = Float64List(n);
    for (var i = 0; i < n; i++) {
      _vx[i] = _proj.x(path[i]);
      _vy[i] = _proj.y(path[i]);
      if (i > 0) _vcum[i] = _vcum[i - 1] + hypot(_vx[i] - _vx[i - 1], _vy[i] - _vy[i - 1]);
    }
    final total = _vcum[n - 1];
    final count = (total / spacing).floor() + (total % spacing > 1e-6 || total == 0 ? 2 : 1);
    x = Float64List(count);
    y = Float64List(count);
    cum = Float64List(count);
    for (var k = 0; k < count; k++) {
      final along = math.min(k * spacing, total);
      final (px, py) = pointAt(along);
      x[k] = px;
      y[k] = py;
      cum[k] = along;
    }
  }

  final int id;
  final JeepRoute route;
  final RouteDirection direction;
  final LocalProjection _proj;

  late final Float64List _vx, _vy, _vcum;

  /// Resampled points (metres) and their distance along the path.
  late final Float64List x, y, cum;

  int get length => x.length;
  double get totalLength => _vcum[_vcum.length - 1];

  LatLng latLngAt(int k) => _proj.toLatLng(x[k], y[k]);

  /// Index of the original segment that contains [along].
  int _segment(double along) {
    var lo = 0, hi = _vcum.length - 2;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_vcum[mid] <= along) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  (double, double) pointAt(double along) {
    final d = along.clamp(0.0, totalLength);
    final s = _segment(d);
    final len = _vcum[s + 1] - _vcum[s];
    final t = len <= 0 ? 0.0 : (d - _vcum[s]) / len;
    return (_vx[s] + (_vx[s + 1] - _vx[s]) * t, _vy[s] + (_vy[s + 1] - _vy[s]) * t);
  }

  /// Travel direction at [along], measured over ±[window] metres of path.
  double bearingAt(double along, double window) {
    var a = along - window, b = along + window;
    if (a < 0) {
      b -= a;
      a = 0;
    }
    if (b > totalLength) {
      a = math.max(0, a - (b - totalLength));
      b = totalLength;
    }
    final (x1, y1) = pointAt(a);
    final (x2, y2) = pointAt(b);
    return bearingOf(x2 - x1, y2 - y1);
  }

  /// Original road geometry between two distances along the path.
  List<LatLng> slice(double from, double to) {
    final (sx, sy) = pointAt(from);
    final (ex, ey) = pointAt(to);
    return [
      _proj.toLatLng(sx, sy),
      for (var i = 0; i < _vcum.length; i++)
        if (_vcum[i] > from && _vcum[i] < to) _proj.toLatLng(_vx[i], _vy[i]),
      _proj.toLatLng(ex, ey),
    ];
  }
}

/// Per-trip reachability on one line.
///
/// g[i]: least cost (seconds) to be riding at point i, having walked from the origin
/// and boarded at gFrom[i] at least minRide earlier.
/// h[j]: least cost from riding at point j to the destination, getting off at hTo[j]
/// at least minRide later and walking.
class _Reach {
  _Reach(this.line, this.walkD, this.g, this.gFrom, this.h, this.hTo, this.canBoard, this.canAlight);

  factory _Reach.compute(_Line line, double ox, double oy, double dx, double dy, PlannerConfig c, double maxWalk) {
    final n = line.length;
    final walkO = Float64List(n), walkD = Float64List(n);
    var canBoard = false, canAlight = false;
    for (var i = 0; i < n; i++) {
      walkO[i] = hypot(line.x[i] - ox, line.y[i] - oy);
      walkD[i] = hypot(line.x[i] - dx, line.y[i] - dy);
      canBoard |= walkO[i] <= maxWalk;
      canAlight |= walkD[i] <= maxWalk;
    }
    final g = Float64List(n)..fillRange(0, n, double.infinity);
    final gFrom = Int32List(n)..fillRange(0, n, -1);
    final h = Float64List(n)..fillRange(0, n, double.infinity);
    final hTo = Int32List(n)..fillRange(0, n, -1);
    final cum = line.cum;

    if (canBoard) {
      var best = double.infinity;
      var bestK = -1;
      var k = 0;
      for (var i = 0; i < n; i++) {
        while (k < n && cum[k] <= cum[i] - c.minRide) {
          if (walkO[k] <= maxWalk) {
            final v = c.walkSeconds(walkO[k]) - c.rideSeconds(cum[k]);
            if (v < best) {
              best = v;
              bestK = k;
            }
          }
          k++;
        }
        if (bestK >= 0) {
          g[i] = best + c.rideSeconds(cum[i]);
          gFrom[i] = bestK;
        }
      }
    }
    if (canAlight) {
      var best = double.infinity;
      var bestM = -1;
      var m = n - 1;
      for (var j = n - 1; j >= 0; j--) {
        while (m >= 0 && cum[m] >= cum[j] + c.minRide) {
          if (walkD[m] <= maxWalk) {
            final v = c.rideSeconds(cum[m]) + c.walkSeconds(walkD[m]);
            if (v < best) {
              best = v;
              bestM = m;
            }
          }
          m--;
        }
        if (bestM >= 0) {
          h[j] = best - c.rideSeconds(cum[j]);
          hTo[j] = bestM;
        }
      }
    }
    return _Reach(line, walkD, g, gFrom, h, hTo, canBoard, canAlight);
  }

  final _Line line;
  final Float64List walkD;
  final Float64List g;
  final Int32List gFrom;
  final Float64List h;
  final Int32List hTo;
  final bool canBoard;
  final bool canAlight;
}

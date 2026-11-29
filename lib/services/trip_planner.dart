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

  double walkSeconds(double meters) => meters * walkDetour / walkSpeed;
  double rideSeconds(double meters) => meters / jeepSpeed;
}

/// On-device trip planner: walk → jeep → (one optional transfer) → walk.
///
/// Built once when the route data loads; [plan] is then a pure function of the
/// two points and the discount flag.
class TripPlanner {
  TripPlanner(List<JeepRoute> routes, this.fares, {this.config = const PlannerConfig()}) {
    for (final route in routes) {
      for (final direction in route.directions) {
        if (direction.path.length < 2) continue;
        _lines.add(_Line(_lines.length, route, direction, _proj, config.sampleSpacing));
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

  final FareTable fares;
  final PlannerConfig config;

  final _proj = LocalProjection();
  final _lines = <_Line>[];
  final _landmarks = <(String, double, double)>[];

  /// Number of resampled points across all directions (for diagnostics).
  int get sampleCount => _lines.fold(0, (s, l) => s + l.length);

  /// Up to [PlannerConfig.maxOptions] distinct trips, fastest first.
  List<TripOption> plan(LatLng from, LatLng to, {bool discounted = false}) {
    final c = config;
    final ox = _proj.x(from), oy = _proj.y(from);
    final dx = _proj.x(to), dy = _proj.y(to);

    final reaches = [for (final line in _lines) _Reach.compute(line, ox, oy, dx, dy, c)];

    final options = <TripOption>[];

    // Direct trips: best board/alight pair on each direction.
    for (final r in reaches) {
      if (!r.canBoard || !r.canAlight) continue;
      var best = double.infinity;
      var bestM = -1;
      for (var m = 0; m < r.line.length; m++) {
        if (r.walkD[m] > c.maxWalk || r.g[m].isInfinite) continue;
        final cost = r.g[m] + c.walkSeconds(r.walkD[m]);
        if (cost < best) {
          best = cost;
          bestM = m;
        }
      }
      if (bestM < 0) continue;
      final k = r.gFrom[bestM];
      final line = r.line;
      options.add(TripOption(transferPenalty: c.transferPenalty, legs: [
        _walk(from, line.latLngAt(k), WalkKind.toStop),
        _ride(line, k, bestM, discounted),
        _walk(line.latLngAt(bestM), to, WalkKind.toDestination),
      ]));
    }

    options.addAll(_transfers(reaches, from, to, discounted));

    // Keep the best option per jeep sequence, drop anything slower than walking the
    // whole way, and drop transfers that are no faster than staying on one of their jeeps.
    final walkAll = c.walkSeconds(_proj.distance(from, to));
    final byKey = <String, TripOption>{};
    for (final o in options) {
      if (o.totalSeconds >= walkAll) continue;
      final prev = byKey[o.key];
      if (prev == null || o.totalSeconds < prev.totalSeconds) byKey[o.key] = o;
    }
    final directs = {for (final o in byKey.values) if (o.transfers == 0) o.key: o};
    bool beatenByDirect(TripOption t) =>
        t.codes.any((code) => (directs[code]?.totalSeconds ?? double.infinity) <= t.totalSeconds) ||
        // A direct trip at least as fast, as cheap and with as little walking.
        directs.values.any((d) =>
            d.totalSeconds <= t.totalSeconds && d.fare <= t.fare && d.walkMeters <= t.walkMeters);
    final kept = [for (final o in byKey.values) if (o.transfers == 0 || !beatenByDirect(o)) o];
    return sortTrips(kept, TripSort.fastest).take(c.maxOptions).toList();
  }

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
        TripOption(transferPenalty: c.transferPenalty, legs: [
          _walk(from, a.line.latLngAt(a.gFrom[i]), WalkKind.toStop),
          _ride(a.line, a.gFrom[i], i, discounted),
          _walk(a.line.latLngAt(i), b.line.latLngAt(j), WalkKind.transfer),
          _ride(b.line, j, b.hTo[j], discounted),
          _walk(b.line.latLngAt(b.hTo[j]), to, WalkKind.toDestination),
        ]),
    ];
  }

  WalkLeg _walk(LatLng from, LatLng to, WalkKind kind) {
    final m = _proj.distance(from, to);
    return WalkLeg(from: from, to: to, kind: kind, meters: m, seconds: config.walkSeconds(m));
  }

  RideLeg _ride(_Line line, int board, int alight, bool discounted) {
    final start = line.cum[board], end = line.cum[alight];
    final meters = end - start;
    return RideLeg(
      route: line.route,
      direction: line.direction,
      board: _stop(line, start),
      alight: _stop(line, end),
      path: line.slice(start, end),
      fare: fares.fare(line.route.type, meters, discounted: discounted),
      meters: meters,
      seconds: config.rideSeconds(meters),
    );
  }

  StopInfo _stop(_Line line, double along) {
    final (px, py) = line.pointAt(along);
    return StopInfo(
      point: _proj.toLatLng(px, py),
      bearing: line.bearingAt(along, config.bearingWindow),
      landmark: _nearestLandmark(px, py),
    );
  }

  String? _nearestLandmark(double x, double y) {
    String? name;
    var best = config.landmarkRadius;
    for (final (n, lx, ly) in _landmarks) {
      final d = hypot(lx - x, ly - y);
      if (d <= best) {
        best = d;
        name = n;
      }
    }
    return name;
  }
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

  factory _Reach.compute(_Line line, double ox, double oy, double dx, double dy, PlannerConfig c) {
    final n = line.length;
    final walkO = Float64List(n), walkD = Float64List(n);
    var canBoard = false, canAlight = false;
    for (var i = 0; i < n; i++) {
      walkO[i] = hypot(line.x[i] - ox, line.y[i] - oy);
      walkD[i] = hypot(line.x[i] - dx, line.y[i] - dy);
      canBoard |= walkO[i] <= c.maxWalk;
      canAlight |= walkD[i] <= c.maxWalk;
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
          if (walkO[k] <= c.maxWalk) {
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
          if (walkD[m] <= c.maxWalk) {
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

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../models/trip.dart';
import '../../viewmodels/plan_view_model.dart';
import '../widgets/route_badges.dart';

/// Colour of the n-th jeep in a trip (first jeep blue, second the tertiary accent).
Color rideColor(ColorScheme scheme, int index) => index.isEven ? scheme.primary : scheme.tertiary;

/// Map layers for the Plan tab: the selected trip, the start/destination and the dropped pin.
List<Widget> planLayers(BuildContext context, PlanViewModel vm) {
  final scheme = Theme.of(context).colorScheme;
  final trip = vm.selected;
  final from = vm.from.isMyLocation ? null : vm.fromPoint;
  final to = vm.toPoint;
  final pending = vm.pending;

  return [
    if (trip != null) ..._tripLayers(scheme, trip),
    MarkerLayer(markers: [
      if (trip != null)
        for (final (i, ride) in trip.rides.indexed) ...[
          Marker(
            key: ValueKey('alight-${trip.key}-$i'),
            point: ride.alight.point,
            width: 22,
            height: 22,
            child: _StopDot(color: rideColor(scheme, i)).animate().scaleXY(begin: 0, curve: Curves.easeOutBack),
          ),
          Marker(
            key: ValueKey('board-${trip.key}-$i'),
            point: ride.board.point,
            width: 64,
            height: 30,
            child: Center(
              child: RouteCodeBadge(code: ride.route.code, small: true, hero: false, color: rideColor(scheme, i)),
            ).animate().scaleXY(begin: 0, delay: 120.ms, curve: Curves.easeOutBack),
          ),
        ],
      if (from != null)
        Marker(
          key: ValueKey('from-$from'),
          point: from,
          width: 22,
          height: 22,
          child: _StopDot(color: scheme.primary, filled: true).animate().scaleXY(begin: 0, curve: Curves.easeOutBack),
        ),
      if (to != null)
        Marker(
          key: ValueKey('to-$to'),
          point: to,
          width: 44,
          height: 44,
          alignment: Alignment.topCenter,
          child: Icon(Icons.location_on_rounded, size: 44, color: scheme.error, shadows: const [
            Shadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2)),
          ]).animate().scaleXY(begin: 0, alignment: Alignment.bottomCenter, curve: Curves.easeOutBack),
        ),
      if (pending != null)
        Marker(
          key: ValueKey('pending-$pending'),
          point: pending,
          width: 40,
          height: 40,
          alignment: Alignment.topCenter,
          child: Icon(Icons.location_on_rounded, size: 40, color: scheme.outline)
              .animate()
              .scaleXY(begin: 0, alignment: Alignment.bottomCenter, curve: Curves.easeOutBack),
        ),
    ]),
  ];
}

List<Widget> _tripLayers(ColorScheme scheme, TripOption trip) {
  return [
    // Walks: dashed straight lines (MVP).
    PolylineLayer(polylines: [
      for (final w in trip.walks)
        Polyline(
          points: [w.from, w.to],
          strokeWidth: 4,
          color: scheme.onSurfaceVariant,
          pattern: StrokePattern.dashed(segments: const [10, 8]),
        ),
    ]),
    // Jeep legs fade in.
    TweenAnimationBuilder<double>(
      key: ValueKey(trip.key),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 480),
      builder: (context, t, _) => PolylineLayer(polylines: [
        for (final (i, ride) in trip.rides.indexed)
          Polyline(
            points: ride.path,
            strokeWidth: 6,
            color: rideColor(scheme, i).withValues(alpha: t),
            borderStrokeWidth: 2,
            borderColor: scheme.surface.withValues(alpha: t),
          ),
      ]),
    ),
  ];
}

/// Every point of a trip, for fitting the camera.
List<LatLng> tripPoints(TripOption trip) => [
      for (final leg in trip.legs)
        ...switch (leg) {
          WalkLeg w => [w.from, w.to],
          RideLeg r => r.path,
        },
    ];

class _StopDot extends StatelessWidget {
  const _StopDot({required this.color, this.filled = false});

  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? color : Colors.white,
          border: Border.all(color: filled ? Colors.white : color, width: filled ? 3 : 4),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1))],
        ),
      ),
    );
  }
}

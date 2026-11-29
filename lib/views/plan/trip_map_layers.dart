import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme.dart';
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
    if (trip != null) ..._tripLayers(scheme, trip, vm),
    MarkerLayer(markers: [
      if (trip != null)
        for (final (i, ride) in trip.rides.indexed) ...[
          // Code badge mid-ride, so it never covers the pins.
          Marker(
            key: ValueKey('code-${trip.key}-$i'),
            point: ride.path[ride.path.length ~/ 2],
            width: 64,
            height: 30,
            child: Center(
              child: RouteCodeBadge(code: ride.route.code, small: true, hero: false, color: rideColor(scheme, i)),
            ).animate().scaleXY(begin: 0, delay: 120.ms, curve: Curves.easeOutBack),
          ),
          // Teardrop pins on the curb where the jeep stops: where to wait, where to para.
          Marker(
            key: ValueKey('para-${trip.key}-$i'),
            point: ride.alight.curb,
            width: _TripPin.size,
            height: _TripPin.size,
            alignment: Alignment.topCenter,
            child: _TripPin(color: rideColor(scheme, i), icon: Icons.notifications_active_rounded)
                .animate()
                .scaleXY(begin: 0, delay: 200.ms, alignment: Alignment.bottomCenter, curve: Curves.easeOutBack),
          ),
          Marker(
            key: ValueKey('wait-${trip.key}-$i'),
            point: ride.board.curb,
            width: _TripPin.size,
            height: _TripPin.size,
            alignment: Alignment.topCenter,
            child: _TripPin(color: rideColor(scheme, i), icon: Icons.front_hand_rounded)
                .animate()
                .scaleXY(begin: 0, delay: 80.ms, alignment: Alignment.bottomCenter, curve: Curves.easeOutBack),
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
          child: const _MapPin(color: destinationRed, size: 44)
              .animate()
              .scaleXY(begin: 0, alignment: Alignment.bottomCenter, curve: Curves.easeOutBack),
        ),
      if (pending != null)
        Marker(
          key: ValueKey('pending-$pending'),
          point: pending,
          width: 40,
          height: 40,
          alignment: Alignment.topCenter,
          child: _MapPin(color: scheme.outline, size: 40)
              .animate()
              .scaleXY(begin: 0, alignment: Alignment.bottomCenter, curve: Curves.easeOutBack),
        ),
    ]),
  ];
}

List<Widget> _tripLayers(ColorScheme scheme, TripOption trip, PlanViewModel vm) {
  return [
    // Walks: dotted along the streets once the path is fetched; dashed straight line until then
    // (or offline).
    PolylineLayer(polylines: [
      for (final w in trip.walks)
        if (vm.walkPathFor(w) case final path?)
          Polyline(
            points: path.points,
            strokeWidth: 5,
            color: scheme.onSurfaceVariant,
            pattern: const StrokePattern.dotted(spacingFactor: 1.6),
          )
        else
          Polyline(
            points: [w.from, w.to],
            strokeWidth: 4,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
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

/// Map pin (round head, pointed tip); the tip marks the exact spot, [icon] sits in the head.
///
/// The drop shadow is a plain offset copy of the glyph, not a blurred text shadow: blurred
/// Icon shadows inside the moving map layer left a ghost pin behind on Android.
class _MapPin extends StatelessWidget {
  const _MapPin({required this.color, required this.size, this.icon});

  final Color color;
  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    // The location_on glyph's head is centred at x 50%, y ~37.5% of its box.
    final head = size * 0.375;
    final inner = size * 0.37;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.translate(
          offset: const Offset(0, 1.5),
          child: Icon(Icons.location_on, size: size, color: Colors.black.withValues(alpha: 0.28)),
        ),
        Icon(Icons.location_on, size: size, color: color),
        if (icon != null)
          Positioned(
            left: (size - inner) / 2,
            top: head - inner / 2,
            child: Icon(icon, size: inner, color: Colors.white),
          ),
      ],
    );
  }
}

/// Wait / para pin.
class _TripPin extends StatelessWidget {
  const _TripPin({required this.color, required this.icon});

  static const size = 46.0;

  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _MapPin(color: color, size: size, icon: icon);
}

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

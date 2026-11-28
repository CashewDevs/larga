import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/motion.dart';

/// Tweens the map camera between positions instead of jumping.
class MapAnimator {
  MapAnimator({required TickerProvider vsync, required this.controller})
      : _animation = AnimationController(vsync: vsync, duration: Motion.camera);

  final MapController controller;
  final AnimationController _animation;
  VoidCallback? _listener;
  bool _ready = false;

  /// Call from MapOptions.onMapReady; moves requested before that are ignored.
  void markReady() => _ready = true;

  /// [offset] places [target] that many pixels away from the screen centre when the move ends.
  void moveTo(LatLng target, double zoom, {Duration? duration, Offset offset = Offset.zero}) {
    if (!_ready) return;
    final camera = controller.camera;
    final lat = Tween(begin: camera.center.latitude, end: target.latitude);
    final lng = Tween(begin: camera.center.longitude, end: target.longitude);
    final z = Tween(begin: camera.zoom, end: zoom);
    final curve = CurvedAnimation(parent: _animation, curve: Curves.easeInOutCubic);

    _animation.stop();
    if (_listener != null) _animation.removeListener(_listener!);
    _listener = () => controller.move(
          LatLng(lat.evaluate(curve), lng.evaluate(curve)),
          z.evaluate(curve),
          offset: Offset.lerp(Offset.zero, offset, curve.value)!,
        );
    _animation
      ..addListener(_listener!)
      ..duration = duration ?? Motion.camera
      ..forward(from: 0);
  }

  void fitPoints(List<LatLng> points, {EdgeInsets padding = const EdgeInsets.all(48), double maxZoom = 17}) {
    if (!_ready || points.isEmpty) return;
    final fitted = CameraFit.coordinates(coordinates: points, padding: padding, maxZoom: maxZoom).fit(controller.camera);
    moveTo(fitted.center, fitted.zoom);
  }

  void dispose() => _animation.dispose();
}

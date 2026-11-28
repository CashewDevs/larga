import 'package:flutter/foundation.dart';

import '../models/jeep_route.dart';

class RouteDetailViewModel extends ChangeNotifier {
  RouteDetailViewModel(this.route);

  final JeepRoute route;
  int _directionIndex = 0;
  int? _focusedWaypoint;

  int get directionIndex => _directionIndex;
  RouteDirection get direction => route.directions[_directionIndex];

  /// The direction not currently selected (drawn faintly), if the route has two.
  RouteDirection? get otherDirection =>
      route.directions.length > 1 ? route.directions[(_directionIndex + 1) % route.directions.length] : null;

  int? get focusedWaypoint => _focusedWaypoint;

  void selectDirection(int index) {
    if (index == _directionIndex || index < 0 || index >= route.directions.length) return;
    _directionIndex = index;
    _focusedWaypoint = null;
    notifyListeners();
  }

  void focusWaypoint(int? index) {
    if (index == _focusedWaypoint) return;
    _focusedWaypoint = index;
    notifyListeners();
  }
}

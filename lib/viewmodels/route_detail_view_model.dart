import 'package:flutter/foundation.dart';

import '../models/jeep_route.dart';

class RouteDetailViewModel extends ChangeNotifier {
  RouteDetailViewModel(this.route);

  final JeepRoute route;
  int _directionIndex = 0;
  int? _focusedStop;

  int get directionIndex => _directionIndex;
  RouteDirection get direction => route.directions[_directionIndex];

  /// The direction not currently selected (drawn faintly), if the route has two.
  RouteDirection? get otherDirection =>
      route.directions.length > 1 ? route.directions[(_directionIndex + 1) % route.directions.length] : null;

  /// Index into [RouteDirection.timeline] of the stop shown on the map, if any.
  int? get focusedStop => _focusedStop;

  void selectDirection(int index) {
    if (index == _directionIndex || index < 0 || index >= route.directions.length) return;
    _directionIndex = index;
    _focusedStop = null;
    notifyListeners();
  }

  void focusStop(int? index) {
    if (index == _focusedStop) return;
    _focusedStop = index;
    notifyListeners();
  }
}

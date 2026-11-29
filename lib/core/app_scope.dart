import 'package:flutter/widgets.dart';

import '../models/fare.dart';
import '../services/place_search_service.dart';
import '../viewmodels/location_view_model.dart';
import '../viewmodels/routes_view_model.dart';
import '../viewmodels/settings_view_model.dart';

/// Hands the app-wide view-models to the widget tree. Views listen to the
/// view-models they need with ListenableBuilder; the scope itself never changes.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.location,
    required this.routes,
    required this.fares,
    required this.placeSearch,
    required super.child,
  });

  final SettingsViewModel settings;
  final LocationViewModel location;
  final RoutesViewModel routes;

  /// Bundled fare matrix (immutable, loaded before the first frame).
  final FareTable fares;

  /// Online place search (Nominatim); one instance so its rate limit and cache are shared.
  final PlaceSearchService placeSearch;

  static AppScope of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found above this context');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}

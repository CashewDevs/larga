import 'package:flutter/widgets.dart';

import '../services/place_repository.dart';
import '../services/place_search_service.dart';
import '../viewmodels/fares_view_model.dart';
import '../viewmodels/location_view_model.dart';
import '../viewmodels/route_reviews_view_model.dart';
import '../viewmodels/routes_view_model.dart';
import '../viewmodels/settings_view_model.dart';
import '../viewmodels/trip_guidance_view_model.dart';
import '../viewmodels/update_view_model.dart';

/// Hands the app-wide view-models to the widget tree. Views listen to the
/// view-models they need with ListenableBuilder; the scope itself never changes.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.settings,
    required this.location,
    required this.routes,
    required this.fares,
    required this.updates,
    required this.guidance,
    required this.placeSearch,
    this.places,
    this.reviews,
    required super.child,
  });

  final SettingsViewModel settings;
  final LocationViewModel location;
  final RoutesViewModel routes;

  /// Fare matrix in use (bundled, or newer from an update).
  final FaresViewModel fares;

  /// "Check for updates" (GitHub latest release).
  final UpdateViewModel updates;

  /// Guided trip: alerts near the para point and the destination.
  final TripGuidanceViewModel guidance;

  /// Online place search (Nominatim); one instance so its rate limit and cache are shared.
  final PlaceSearchService placeSearch;

  /// Bundled offline place directory (Overture Maps Places), loaded on first search.
  final PlaceRepository? places;

  /// Riders' route votes from GitHub (Settings → Route reviews).
  final RouteReviewsViewModel? reviews;

  static AppScope of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found above this context');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}

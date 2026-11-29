import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_scope.dart';
import 'services/data_cache.dart';
import 'services/fare_repository.dart';
import 'services/location_service.dart';
import 'services/place_repository.dart';
import 'services/place_search_service.dart';
import 'services/route_repository.dart';
import 'services/route_review_service.dart';
import 'services/settings_service.dart';
import 'services/trip_alert_service.dart';
import 'services/update_service.dart';
import 'viewmodels/fares_view_model.dart';
import 'viewmodels/location_view_model.dart';
import 'viewmodels/route_reviews_view_model.dart';
import 'viewmodels/routes_view_model.dart';
import 'viewmodels/settings_view_model.dart';
import 'viewmodels/trip_guidance_view_model.dart';
import 'viewmodels/update_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The bundled font's license (SIL OFL 1.1) travels with the app.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Plus Jakarta Sans'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  final prefs = await SharedPreferences.getInstance();
  final cache = DataCache(prefs);
  final fareRepository = FareRepository(cache: cache);
  final fares = FaresViewModel(fareRepository, await fareRepository.load());
  final routes = RoutesViewModel(RouteRepository(cache: cache))..load();
  final location = LocationViewModel(LocationService());

  runApp(AppScope(
    settings: SettingsViewModel(SettingsService(prefs)),
    location: location,
    routes: routes,
    fares: fares,
    updates: UpdateViewModel(service: UpdateService(), routes: routes, fares: fares),
    guidance: TripGuidanceViewModel(location: location, alerts: TripAlertService()),
    placeSearch: PlaceSearchService(),
    places: PlaceRepository(),
    reviews: RouteReviewsViewModel(RouteReviewService(cache: cache)),
    child: const LargaApp(),
  ));
}

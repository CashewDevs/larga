import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_scope.dart';
import 'services/fare_repository.dart';
import 'services/location_service.dart';
import 'services/place_search_service.dart';
import 'services/route_repository.dart';
import 'services/settings_service.dart';
import 'viewmodels/location_view_model.dart';
import 'viewmodels/routes_view_model.dart';
import 'viewmodels/settings_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final fares = await FareRepository().load();

  runApp(AppScope(
    settings: SettingsViewModel(SettingsService(prefs)),
    location: LocationViewModel(LocationService()),
    routes: RoutesViewModel(RouteRepository())..load(),
    fares: fares,
    placeSearch: PlaceSearchService(),
    child: const LargaApp(),
  ));
}

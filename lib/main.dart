import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_scope.dart';
import 'services/location_service.dart';
import 'services/route_repository.dart';
import 'services/settings_service.dart';
import 'viewmodels/location_view_model.dart';
import 'viewmodels/routes_view_model.dart';
import 'viewmodels/settings_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(AppScope(
    settings: SettingsViewModel(SettingsService(prefs)),
    location: LocationViewModel(LocationService()),
    routes: RoutesViewModel(RouteRepository())..load(),
    child: const LargaApp(),
  ));
}

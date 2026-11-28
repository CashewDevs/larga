import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/jeep_route.dart';

/// Loads the bundled route data (assets/data/routes.json).
class RouteRepository {
  RouteRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/data/routes.json';

  final AssetBundle _bundle;
  RouteData? _cache;

  Future<RouteData> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final raw = await _bundle.loadString(assetPath);
    final data = RouteData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    _cache = data;
    return data;
  }
}

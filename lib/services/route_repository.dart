import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/jeep_route.dart';
import 'data_cache.dart';

/// Loads route data: the bundled assets/data/routes.json, or a newer copy downloaded by
/// the update check.
class RouteRepository {
  RouteRepository({AssetBundle? bundle, this._cache}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/data/routes.json';

  final AssetBundle _bundle;
  final DataCache? _cache;
  RouteData? _loaded;
  bool _downloaded = false;

  /// True when the data in use came from an update, not from the app bundle.
  bool get usingDownloaded => _downloaded;

  static RouteData parse(String json) => RouteData.fromJson(jsonDecode(json) as Map<String, dynamic>);

  Future<RouteData> load() async {
    final loaded = _loaded;
    if (loaded != null) return loaded;
    var data = parse(await _bundle.loadString(assetPath));
    _downloaded = false;
    final cached = _readCached();
    // A newer app may bundle newer data than an old download; the higher revision wins.
    if (cached != null && cached.revision > data.revision) {
      data = cached;
      _downloaded = true;
    }
    return _loaded = data;
  }

  RouteData? _readCached() {
    final json = _cache?.read(DataCache.routesKey);
    if (json == null) return null;
    try {
      final data = parse(json);
      return data.version <= RouteData.supportedVersion ? data : null;
    } catch (_) {
      return null; // corrupt download: ignore it
    }
  }

  /// Stores downloaded data (already parsed and checked by the caller) and makes it current.
  Future<void> saveDownloaded(String json, RouteData data) async {
    await _cache?.write(DataCache.routesKey, json);
    _loaded = data;
    _downloaded = true;
  }
}

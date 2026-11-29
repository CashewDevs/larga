import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../core/app_info.dart';
import 'data_cache.dart';

/// Addresses of the free online services the app uses. Read from config/services.json in
/// the repository, so a server can be changed or switched off ("") without an app update:
/// the Nominatim usage policy requires this, and FOSSGIS asks for it.
class ServiceConfig {
  const ServiceConfig({this.searchUrl, this.walkingUrl, required this.tileUrl});

  static const defaults = ServiceConfig(
    searchUrl: 'https://nominatim.openstreetmap.org',
    walkingUrl: 'https://routing.openstreetmap.de/routed-foot',
    tileUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  /// Null when the JSON is not a usable config (then the previous one stays in use).
  static ServiceConfig? fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) return null;
    String? url(String key) {
      final v = json[key];
      if (v is! String || v.isEmpty) return null;
      final uri = Uri.tryParse(v);
      return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty ? v.replaceFirst(RegExp(r'/+$'), '') : null;
    }

    final tiles = url('tiles');
    return ServiceConfig(
      searchUrl: url('search'),
      walkingUrl: url('walking'),
      // The map always needs tiles: a missing or bad entry keeps the default.
      tileUrl: tiles != null && tiles.contains('{z}') ? tiles : defaults.tileUrl,
    );
  }

  /// Online place search (Nominatim); null when switched off.
  final String? searchUrl;

  /// Street walking paths (OSRM foot profile); null when switched off.
  final String? walkingUrl;

  /// Map tiles, with {z}/{x}/{y}.
  final String tileUrl;
}

/// Loads the bundled config, then the last downloaded one, and refreshes it from GitHub at
/// most once a day. [current] is what the HTTP services read.
class ServiceConfigRepository {
  ServiceConfigRepository({this._cache, http.Client? client, AssetBundle? bundle})
      : _client = client ?? http.Client(),
        _bundle = bundle ?? rootBundle;

  static ServiceConfig current = ServiceConfig.defaults;

  static final remoteUri = Uri.https('raw.githubusercontent.com', '/$repoSlug/main/config/services.json');
  static const assetPath = 'assets/data/services.json';
  static const cacheKey = 'data.services_json';
  static const _fetchedKey = 'data.services_fetched';
  static const refreshEvery = Duration(days: 1);

  final DataCache? _cache;
  final http.Client _client;
  final AssetBundle _bundle;

  static ServiceConfig? parse(String text) {
    try {
      return ServiceConfig.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  Future<void> load() async {
    current = parse(await _bundle.loadString(assetPath)) ?? ServiceConfig.defaults;
    final cached = _cache?.read(cacheKey);
    if (cached != null) current = parse(cached) ?? current;
  }

  /// Fetches the config from the repository unless it was fetched recently. Failures keep
  /// the current config (offline is normal).
  Future<void> refresh({bool force = false}) async {
    final last = DateTime.tryParse(_cache?.read(_fetchedKey) ?? '');
    if (!force && last != null && DateTime.now().difference(last) < refreshEvery) return;
    try {
      final response = await _client
          .get(remoteUri, headers: {'User-Agent': 'LugarLang/$appVersion (+$repoUrl)'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;
      final config = parse(response.body);
      if (config == null) return;
      current = config;
      await _cache?.write(cacheKey, response.body);
      await _cache?.write(_fetchedKey, DateTime.now().toIso8601String());
    } on Object {
      // Keep the current config.
    }
  }
}

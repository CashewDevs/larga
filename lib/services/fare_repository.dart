import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/fare.dart';
import 'data_cache.dart';

/// Loads the fare matrix: the bundled assets/data/fares.json, or a newer copy downloaded
/// by the update check.
class FareRepository {
  FareRepository({AssetBundle? bundle, this._cache}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/data/fares.json';

  final AssetBundle _bundle;
  final DataCache? _cache;

  static FareTable parse(String json) => FareTable.fromJson(jsonDecode(json) as Map<String, dynamic>);

  Future<FareTable> load() async {
    final bundled = parse(await _bundle.loadString(assetPath));
    final json = _cache?.read(DataCache.faresKey);
    if (json == null) return bundled;
    try {
      final cached = parse(json);
      if (cached.version <= FareTable.supportedVersion && cached.revision > bundled.revision) return cached;
    } catch (_) {
      // corrupt download: ignore it
    }
    return bundled;
  }

  Future<void> saveDownloaded(String json) async => _cache?.write(DataCache.faresKey, json);
}

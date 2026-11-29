import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/place_directory.dart';

/// Loads the bundled place directory once, off the UI thread (about 24k places).
class PlaceRepository {
  PlaceRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/data/places.json';

  final AssetBundle _bundle;
  Future<PlaceDirectory>? _loading;

  static PlaceDirectory parse(String json) => PlaceDirectory.fromJson(jsonDecode(json) as Map<String, dynamic>);

  Future<PlaceDirectory> load() => _loading ??= () async {
        final text = await _bundle.loadString(assetPath);
        return compute(parse, text);
      }();
}

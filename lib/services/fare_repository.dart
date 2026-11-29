import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/fare.dart';

/// Loads the bundled fare matrix (assets/data/fares.json).
class FareRepository {
  FareRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const assetPath = 'assets/data/fares.json';

  final AssetBundle _bundle;

  Future<FareTable> load() async {
    final raw = await _bundle.loadString(assetPath);
    return FareTable.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}

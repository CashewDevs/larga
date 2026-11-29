import 'package:flutter/foundation.dart';

import '../models/fare.dart';
import '../services/fare_repository.dart';

/// The fare matrix in use; replaced when the update check downloads newer fares.
class FaresViewModel extends ChangeNotifier {
  FaresViewModel(this._repository, this._table);

  final FareRepository _repository;
  FareTable _table;

  FareTable get table => _table;

  Future<void> applyUpdate(String json, FareTable table) async {
    await _repository.saveDownloaded(json);
    _table = table;
    notifyListeners();
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_info.dart';
import '../models/fare.dart';
import '../models/jeep_route.dart';
import '../models/release.dart';
import '../services/apk_installer.dart';
import '../services/data_cache.dart';
import '../services/fare_repository.dart';
import '../services/route_repository.dart';
import '../services/update_service.dart';
import 'fares_view_model.dart';
import 'routes_view_model.dart';

enum UpdateStatus {
  idle,
  checking,

  /// Nothing newer than what the app has.
  upToDate,

  /// Newer routes and/or fares were downloaded and are in use.
  updated,

  /// The repository has no published release yet.
  noRelease,
  error,
}

/// The in-app download of a newer APK.
enum DownloadState { idle, downloading, ready, failed }

/// "Check for updates": reads the latest GitHub release, switches to its newer route / fare
/// data right away, and reports when a newer app version (APK) is available.
class UpdateViewModel extends ChangeNotifier {
  UpdateViewModel({
    required this._service,
    required this._routes,
    required this._fares,
    this.currentAppVersion = appVersion,
    this._cache,
    ApkInstaller? installer,
  }) : _installer = installer ?? ApkInstaller();

  /// The automatic check runs at most this often (on app start).
  static const autoCheckEvery = Duration(days: 1);
  static const _lastAutoCheckKey = 'update.last_auto_check';

  final UpdateService _service;
  final RoutesViewModel _routes;
  final FaresViewModel _fares;
  final String currentAppVersion;
  final DataCache? _cache;
  final ApkInstaller _installer;

  DownloadState _download = DownloadState.idle;
  int _received = 0;
  int? _total;
  String? _downloadError;
  String? _installError;
  File? _apk;
  bool _cancel = false;

  DownloadState get downloadState => _download;

  /// 0–1 while downloading (null when the size is unknown).
  double? get progress => _total == null || _total == 0 ? null : (_received / _total!).clamp(0.0, 1.0);
  int get receivedBytes => _received;
  int? get totalBytes => _total;
  String? get downloadError => _downloadError;

  /// Why Android's installer didn't open, if it didn't.
  String? get installError => _installError;

  UpdateStatus _status = UpdateStatus.idle;
  ReleaseInfo? _release;
  List<String> _changes = const [];
  String? _error;
  bool _dataNeedsNewerApp = false;

  UpdateStatus get status => _status;
  ReleaseInfo? get release => _release;

  /// What changed, e.g. ["34 → 40 routes", "fares"].
  List<String> get changes => _changes;
  String? get error => _error;
  bool get checking => _status == UpdateStatus.checking;

  /// The latest release is a newer app version than this one.
  bool get appUpdateAvailable => _release != null && compareVersions(_release!.version, currentAppVersion) > 0;

  /// The release's data uses a format this app can't read; the new APK is needed.
  bool get dataNeedsNewerApp => _dataNeedsNewerApp;

  /// Where "Download" goes: the APK itself, or the release page if it has none.
  String? get downloadUrl => _release?.apkUrl ?? _release?.htmlUrl;

  /// Once a day, on app start: checks GitHub, applies newer routes and fares right away, and
  /// returns true when a newer app version is out (the caller shows the update popup).
  /// Offline or failed checks are retried on the next start.
  Future<bool> checkIfDue({DateTime? now}) async {
    final time = now ?? DateTime.now();
    final last = DateTime.tryParse(_cache?.read(_lastAutoCheckKey) ?? '');
    if (last != null && time.difference(last) < autoCheckEvery) return false;
    await check();
    if (_status == UpdateStatus.error) return false;
    await _cache?.write(_lastAutoCheckKey, time.toIso8601String());
    return appUpdateAvailable || dataNeedsNewerApp;
  }

  /// Downloads the newer APK inside the app (no browser), then opens Android's installer.
  Future<void> downloadUpdate() async {
    final release = _release;
    final url = release?.apkUrl;
    if (release == null || url == null || _download == DownloadState.downloading) return;
    _download = DownloadState.downloading;
    _received = 0;
    _total = release.apkSize;
    _downloadError = null;
    _installError = null;
    _cancel = false;
    notifyListeners();
    var shown = -1;
    try {
      _apk = await _installer.download(
        url,
        version: release.version,
        size: release.apkSize,
        sha256Hex: release.apkSha256,
        cancelled: () => _cancel,
        onProgress: (received, total) {
          _received = received;
          _total = total;
          final percent = progress == null ? received ~/ 1000000 : (progress! * 100).floor();
          if (percent != shown) {
            shown = percent;
            notifyListeners();
          }
        },
      );
      _download = DownloadState.ready;
      notifyListeners();
      await install();
    } on ApkException catch (e) {
      _download = e.cancelled ? DownloadState.idle : DownloadState.failed;
      _downloadError = e.cancelled ? null : e.message;
      notifyListeners();
    }
  }

  void cancelDownload() => _cancel = true;

  /// Opens Android's installer for the downloaded APK (the user confirms there).
  Future<void> install() async {
    final apk = _apk;
    if (apk == null) return;
    _installError = await _installer.install(apk);
    notifyListeners();
  }

  /// Removes downloaded APKs that are no longer needed (e.g. after updating).
  Future<void> cleanDownloads() =>
      _installer.clean(keepVersion: appUpdateAvailable ? _release?.version : null);

  Future<void> check() async {
    if (checking) return;
    _status = UpdateStatus.checking;
    _error = null;
    _dataNeedsNewerApp = false;
    notifyListeners();
    try {
      final release = await _service.latestRelease();
      _release = release;
      if (release == null) {
        _status = UpdateStatus.noRelease;
      } else {
        final changes = <String>[];
        await _updateRoutes(release, changes);
        await _updateFares(release, changes);
        _changes = changes;
        _status = changes.isEmpty ? UpdateStatus.upToDate : UpdateStatus.updated;
      }
    } on UpdateException catch (e) {
      _error = e.message;
      _status = UpdateStatus.error;
    } on FormatException {
      _error = 'The release has a damaged data file. Nothing was changed.';
      _status = UpdateStatus.error;
    } catch (_) {
      _error = 'Could not reach GitHub. Check your internet connection.';
      _status = UpdateStatus.error;
    }
    notifyListeners();
  }

  Future<void> _updateRoutes(ReleaseInfo release, List<String> changes) async {
    final url = release.routesUrl;
    if (url == null) return;
    final json = await _service.download(url);
    final data = RouteRepository.parse(json);
    if (data.version > RouteData.supportedVersion) {
      _dataNeedsNewerApp = true;
      return;
    }
    final current = _routes.data;
    if (current != null && data.revision <= current.revision) return;
    if (data.routes.isEmpty) throw const FormatException('no routes');
    final before = current?.routes.length;
    await _routes.applyUpdate(json, data);
    changes.add(before == null || before == data.routes.length
        ? '${data.routes.length} routes (data of ${data.updated})'
        : '$before → ${data.routes.length} routes');
  }

  Future<void> _updateFares(ReleaseInfo release, List<String> changes) async {
    final url = release.faresUrl;
    if (url == null) return;
    final json = await _service.download(url);
    final table = FareRepository.parse(json);
    if (table.version > FareTable.supportedVersion) {
      _dataNeedsNewerApp = true;
      return;
    }
    if (table.revision <= _fares.table.revision) return;
    await _fares.applyUpdate(json, table);
    changes.add('fares (since ${table.effective})');
  }
}

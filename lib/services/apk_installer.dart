import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../core/app_info.dart';

/// In-app updates: downloads the new APK into the app's own cache (no browser) and hands it
/// to Android's package installer. Android still asks the user to confirm, and the first
/// time to allow "install unknown apps" for Lugar Lang; no app can skip that.
class ApkInstaller {
  ApkInstaller({
    http.Client? client,
    Future<Directory> Function()? directory,
    Future<String?> Function(String path)? open,
  })  : _client = client ?? http.Client(),
        _directory = directory ?? _cacheDirectory,
        _open = open ?? _openWithInstaller;

  final http.Client _client;
  final Future<Directory> Function() _directory;
  final Future<String?> Function(String path) _open;

  static Future<Directory> _cacheDirectory() async =>
      Directory('${(await getApplicationCacheDirectory()).path}/updates').create(recursive: true);

  /// Null when the installer opened; otherwise why not.
  static Future<String?> _openWithInstaller(String path) async {
    final result = await OpenFilex.open(path, type: 'application/vnd.android.package-archive');
    return switch (result.type) {
      ResultType.done => null,
      ResultType.permissionDenied =>
        'Allow Lugar Lang to install apps: Settings → Apps → Lugar Lang → Install unknown apps.',
      _ => result.message,
    };
  }

  /// Downloads [url] as version [version], reporting progress (received, total bytes).
  /// Checks the size and SHA-256 when known. Returns the file; throws [ApkException].
  Future<File> download(
    String url, {
    required String version,
    int? size,
    String? sha256Hex,
    void Function(int received, int? total)? onProgress,
    bool Function()? cancelled,
  }) async {
    final dir = await _directory();
    final file = File('${dir.path}/lugar-lang-$version.apk');
    if (await _isComplete(file, size, sha256Hex)) return file;

    final part = File('${file.path}.part');
    final request = http.Request('GET', Uri.parse(url))..headers['User-Agent'] = 'LugarLang/$appVersion (+$repoUrl)';
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(const Duration(seconds: 20));
    } on Object {
      throw ApkException('Could not reach GitHub. Check your internet connection.');
    }
    if (response.statusCode != 200) throw ApkException('Download failed (HTTP ${response.statusCode}).');
    final total = response.contentLength ?? size;
    final sink = part.openWrite();
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
        if (cancelled?.call() ?? false) throw ApkException('Download cancelled.', cancelled: true);
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await sink.close();
    } on ApkException {
      await sink.close();
      await _delete(part);
      rethrow;
    } on Object {
      await sink.close();
      await _delete(part);
      throw ApkException('The download stopped. Check your internet connection and try again.');
    }
    if (!await _isComplete(part, size, sha256Hex)) {
      await _delete(part);
      throw ApkException('The download was damaged. Please try again.');
    }
    if (await file.exists()) await file.delete();
    return part.rename(file.path);
  }

  /// Opens Android's installer for [file]. Null when it opened; otherwise why not.
  Future<String?> install(File file) => _open(file.path);

  /// Deletes downloaded updates (after updating, or when they are no longer newer).
  Future<void> clean({String? keepVersion}) async {
    try {
      final dir = await _directory();
      await for (final f in dir.list()) {
        if (f is File && (keepVersion == null || !f.path.endsWith('lugar-lang-$keepVersion.apk'))) await _delete(f);
      }
    } on Object {
      // Nothing to clean.
    }
  }

  static Future<bool> _isComplete(File file, int? size, String? sha256Hex) async {
    if (!await file.exists()) return false;
    if (size != null && await file.length() != size) return false;
    if (sha256Hex != null) return (await sha256.bind(file.openRead()).first).toString() == sha256Hex;
    return size != null;
  }

  static Future<void> _delete(File f) async {
    try {
      if (await f.exists()) await f.delete();
    } on Object {
      // Best effort.
    }
  }
}

class ApkException implements Exception {
  ApkException(this.message, {this.cancelled = false});

  final String message;
  final bool cancelled;

  @override
  String toString() => message;
}

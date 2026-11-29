import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/app_info.dart';
import '../models/release.dart';

/// Reads the latest GitHub release and downloads its data files.
class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static final latestReleaseUri = Uri.https('api.github.com', '/repos/$repoSlug/releases/latest');
  static const _headers = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'LugarLang/$appVersion (+$repoUrl)',
  };

  /// Null when the repository has no published release yet.
  Future<ReleaseInfo?> latestRelease() async {
    final response = await _client.get(latestReleaseUri, headers: _headers).timeout(const Duration(seconds: 15));
    if (response.statusCode == 404) return null;
    if (response.statusCode == 403 || response.statusCode == 429) {
      throw UpdateException('GitHub is limiting requests right now. Try again in an hour.');
    }
    if (response.statusCode != 200) throw UpdateException('GitHub answered HTTP ${response.statusCode}.');
    return ReleaseInfo.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Downloads a release asset as text (follows GitHub's redirect to its file host).
  Future<String> download(String url) async {
    final response = await _client
        .get(Uri.parse(url), headers: {'User-Agent': _headers['User-Agent']!})
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) throw UpdateException('Download failed (HTTP ${response.statusCode}).');
    return utf8.decode(response.bodyBytes);
  }
}

class UpdateException implements Exception {
  UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

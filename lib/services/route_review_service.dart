import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/app_info.dart';
import '../models/route_review.dart';
import 'data_cache.dart';

/// Reads riders' route votes from the repository's "route-review" GitHub issues (no login:
/// the public API allows 60 requests an hour per phone) and keeps the last result so the
/// list also shows offline. Voting itself happens on GitHub.
class RouteReviewService {
  RouteReviewService({http.Client? client, this._cache}) : _client = client ?? http.Client();

  static const cacheKey = 'data.reviews_json';
  static const _headers = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'LugarLang/$appVersion (+$repoUrl)',
  };

  final http.Client _client;
  final DataCache? _cache;

  static Uri pageUri(int page) => Uri.https('api.github.com', '/repos/$repoSlug/issues', {
        'labels': 'route-review',
        'state': 'all',
        'per_page': '100',
        'page': '$page',
      });

  Future<List<RouteReview>> fetch() async {
    final reviews = <RouteReview>[];
    for (var page = 1; page <= 5; page++) {
      final response = await _client.get(pageUri(page), headers: _headers).timeout(const Duration(seconds: 15));
      if (response.statusCode == 403 || response.statusCode == 429) {
        throw ReviewException('GitHub is limiting requests right now. Try again in an hour.');
      }
      if (response.statusCode != 200) throw ReviewException('GitHub answered HTTP ${response.statusCode}.');
      final issues = jsonDecode(response.body) as List;
      reviews.addAll([for (final i in issues) ?RouteReview.fromIssue(i as Map<String, dynamic>)]);
      if (issues.length < 100) break;
    }
    await _cache?.write(
      cacheKey,
      jsonEncode({'fetched': DateTime.now().toIso8601String(), 'reviews': [for (final r in reviews) r.toJson()]}),
    );
    return reviews;
  }

  /// The last fetched votes and when they were fetched, if any.
  (List<RouteReview>, DateTime)? cached() {
    final text = _cache?.read(cacheKey);
    if (text == null) return null;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      return (
        [for (final r in json['reviews'] as List) RouteReview.fromJson(r as Map<String, dynamic>)],
        DateTime.parse(json['fetched'] as String),
      );
    } on Object {
      return null;
    }
  }
}

class ReviewException implements Exception {
  ReviewException(this.message);

  final String message;

  @override
  String toString() => message;
}

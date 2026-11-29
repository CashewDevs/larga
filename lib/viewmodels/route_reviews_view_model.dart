import 'package:flutter/foundation.dart';

import '../models/jeep_route.dart';
import '../models/route_review.dart';
import '../services/route_review_service.dart';

enum ReviewsState { idle, loading, ready, error }

enum ReviewSort {
  disputed('Most disputed'),
  votes('Most votes'),
  code('Code');

  const ReviewSort(this.label);

  final String label;
}

/// Settings → Route reviews: riders' 👍 / 👎 per route, read from GitHub.
class RouteReviewsViewModel extends ChangeNotifier {
  RouteReviewsViewModel(this._service) {
    final cached = _service.cached();
    if (cached != null) {
      _reviews = {for (final r in cached.$1) r.code: r};
      _fetchedAt = cached.$2;
    }
  }

  final RouteReviewService _service;

  /// Votes this fresh are not fetched again (GitHub allows 60 requests an hour).
  static const freshFor = Duration(minutes: 10);

  Map<String, RouteReview> _reviews = const {};
  DateTime? _fetchedAt;
  ReviewsState _state = ReviewsState.idle;
  String? _error;
  ReviewSort _sort = ReviewSort.disputed;

  ReviewsState get state => _state;
  String? get error => _error;
  DateTime? get fetchedAt => _fetchedAt;
  bool get hasData => _reviews.isNotEmpty;
  ReviewSort get sort => _sort;

  RouteReview? reviewFor(String code) => _reviews[code];

  /// The route's review issue: its direct link once loaded, else a GitHub search.
  String issueUrlFor(String code) => _reviews[code]?.url ?? RouteReview.searchUrl(code);

  Future<void> load({bool force = false}) async {
    if (_state == ReviewsState.loading) return;
    final fetched = _fetchedAt;
    if (!force && _state == ReviewsState.ready && fetched != null && DateTime.now().difference(fetched) < freshFor) {
      return;
    }
    _state = ReviewsState.loading;
    _error = null;
    notifyListeners();
    try {
      final reviews = await _service.fetch();
      _reviews = {for (final r in reviews) r.code: r};
      _fetchedAt = DateTime.now();
      _state = ReviewsState.ready;
    } catch (e) {
      _error = e is ReviewException ? e.message : 'No internet connection, or GitHub is busy.';
      _state = ReviewsState.error;
    }
    notifyListeners();
  }

  void setSort(ReviewSort sort) {
    if (sort == _sort) return;
    _sort = sort;
    notifyListeners();
  }

  /// [routes] with their votes, in the chosen order (ties keep the route list's order).
  List<(JeepRoute, RouteReview?)> rows(List<JeepRoute> routes) {
    final order = {for (final (i, r) in routes.indexed) r.code: i};
    final rows = [for (final r in routes) (r, _reviews[r.code])];
    int up(RouteReview? r) => r?.up ?? 0;
    int down(RouteReview? r) => r?.down ?? 0;
    int compare((JeepRoute, RouteReview?) a, (JeepRoute, RouteReview?) b) {
      final (ra, va) = a;
      final (rb, vb) = b;
      final c = switch (_sort) {
        ReviewSort.code => 0,
        ReviewSort.votes => (up(vb) + down(vb)).compareTo(up(va) + down(va)),
        // Most 👎 over 👍 first; then the most 👎.
        ReviewSort.disputed => switch ((down(vb) - up(vb)).compareTo(down(va) - up(va))) {
            0 => down(vb).compareTo(down(va)),
            final c => c,
          },
      };
      return c != 0 ? c : order[ra.code]!.compareTo(order[rb.code]!);
    }

    return rows..sort(compare);
  }
}

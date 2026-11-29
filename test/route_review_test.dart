import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lugar_lang/models/route_review.dart';
import 'package:lugar_lang/services/data_cache.dart';
import 'package:lugar_lang/services/route_repository.dart';
import 'package:lugar_lang/services/route_review_service.dart';
import 'package:lugar_lang/viewmodels/route_reviews_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> issue(String title, {int up = 0, int down = 0, int comments = 0, int number = 1}) => {
      'number': number,
      'title': title,
      'html_url': 'https://github.com/CashewDevs/lugar-lang/issues/$number',
      'comments': comments,
      'reactions': {'+1': up, '-1': down, 'total_count': up + down},
    };

MockClient github(List<Map<String, dynamic>> issues, {int status = 200}) => MockClient((request) async {
      expect(request.url.host, 'api.github.com');
      expect(request.url.queryParameters['labels'], 'route-review');
      return http.Response(jsonEncode(issues), status, headers: {'content-type': 'application/json; charset=utf-8'});
    });

void main() {
  test('reads code, votes and comments from a review issue', () {
    final r = RouteReview.fromIssue(issue('Route 04L: Lahug – SM City', up: 5, down: 1, comments: 2, number: 7))!;
    expect(r.code, '04L');
    expect((r.up, r.down, r.comments), (5, 1, 2));
    expect(r.url, endsWith('/issues/7'));
    expect(r.status, ReviewStatus.looksRight);
    expect(RouteReview.fromIssue(issue('Something else')), isNull);
    expect(RouteReview.codeFromTitle('Route NAGA-IT: Naga – IT Park'), 'NAGA-IT');
  });

  test('status: none, looks right, mixed, disputed', () {
    RouteReview r(int up, int down) => RouteReview(code: 'X', url: '', up: up, down: down, comments: 0);
    expect(r(0, 0).status, ReviewStatus.none);
    expect(r(4, 2).status, ReviewStatus.looksRight);
    expect(r(3, 2).status, ReviewStatus.mixed);
    expect(r(1, 1).status, ReviewStatus.disputed);
  });

  group('view model', () {
    late List routes;
    setUp(() {
      routes = RouteRepository.parse(File('assets/data/routes.json').readAsStringSync()).routes;
      SharedPreferences.setMockInitialValues({});
    });

    test('sorts most disputed first, then by votes, then by code; links each route', () async {
      final prefs = await SharedPreferences.getInstance();
      final vm = RouteReviewsViewModel(RouteReviewService(
        cache: DataCache(prefs),
        client: github([
          issue('Route 04L: Lahug – SM City', up: 5, number: 3),
          issue('Route 13C: Talamban – Colon', up: 1, down: 4, number: 9),
          issue('Route 12L: Labangon – Ayala', up: 2, down: 2, number: 5),
        ]),
      ));
      await vm.load();
      expect(vm.state, ReviewsState.ready);
      final disputed = vm.rows(routes.cast()).map((r) => r.$1.code).take(3).toList();
      expect(disputed, ['13C', '12L', '01B']);
      vm.setSort(ReviewSort.votes);
      expect(vm.rows(routes.cast()).map((r) => r.$1.code).take(3), ['04L', '13C', '12L']);
      vm.setSort(ReviewSort.code);
      expect(vm.rows(routes.cast()).first.$1.code, routes.first.code);
      expect(vm.issueUrlFor('13C'), endsWith('/issues/9'));
      expect(vm.issueUrlFor('01B'), contains('issues?q='));
    });

    test('offline: keeps the last votes and says so', () async {
      final prefs = await SharedPreferences.getInstance();
      final cache = DataCache(prefs);
      await RouteReviewsViewModel(RouteReviewService(
        cache: cache,
        client: github([issue('Route 04L: Lahug – SM City', up: 2)]),
      )).load();

      final offline = RouteReviewsViewModel(RouteReviewService(
        cache: cache,
        client: MockClient((_) async => throw const SocketException('offline')),
      ));
      expect(offline.reviewFor('04L')?.up, 2);
      await offline.load();
      expect(offline.state, ReviewsState.error);
      expect(offline.reviewFor('04L')?.up, 2);

      final limited = RouteReviewsViewModel(RouteReviewService(client: github(const [], status: 403)));
      await limited.load();
      expect(limited.error, contains('limiting'));
    });
  });

}

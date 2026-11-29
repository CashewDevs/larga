import '../core/app_info.dart';

enum ReviewStatus {
  none('No votes yet'),
  looksRight('Looks right'),
  mixed('Mixed'),
  disputed('Disputed');

  const ReviewStatus(this.label);

  final String label;
}

/// Riders' votes on one route: the reactions on its "Route <CODE>: …" GitHub issue
/// (👍 rides like this, 👎 wrong) and how many comments it has.
class RouteReview {
  const RouteReview({
    required this.code,
    required this.url,
    required this.up,
    required this.down,
    required this.comments,
  });

  /// From a GitHub issue (REST API); null when the title isn't "Route <CODE>: …".
  static RouteReview? fromIssue(Map<String, dynamic> issue) {
    final code = codeFromTitle(issue['title'] as String? ?? '');
    if (code == null) return null;
    final reactions = issue['reactions'] as Map<String, dynamic>? ?? const {};
    return RouteReview(
      code: code,
      url: issue['html_url'] as String? ?? searchUrl(code),
      up: (reactions['+1'] as num?)?.toInt() ?? 0,
      down: (reactions['-1'] as num?)?.toInt() ?? 0,
      comments: (issue['comments'] as num?)?.toInt() ?? 0,
    );
  }

  factory RouteReview.fromJson(Map<String, dynamic> json) => RouteReview(
        code: json['code'] as String,
        url: json['url'] as String,
        up: json['up'] as int? ?? 0,
        down: json['down'] as int? ?? 0,
        comments: json['comments'] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {'code': code, 'url': url, 'up': up, 'down': down, 'comments': comments};

  static String? codeFromTitle(String title) => RegExp(r'^Route\s+(\S+):').firstMatch(title)?.group(1);

  /// The route's review issue found by search, for when the issue list isn't loaded.
  static String searchUrl(String code) =>
      '$repoUrl/issues?q=${Uri.encodeQueryComponent('is:issue label:route-review "Route $code:"')}';

  final String code;
  final String url;
  final int up;
  final int down;
  final int comments;

  int get votes => up + down;

  ReviewStatus get status {
    if (votes == 0) return ReviewStatus.none;
    if (down >= up) return ReviewStatus.disputed;
    if (up >= 2 * down) return ReviewStatus.looksRight;
    return ReviewStatus.mixed;
  }
}

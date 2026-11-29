/// The latest GitHub release, as far as the update check cares.
///
/// Release convention: tag `vX.Y.Z` (the app version), assets `routes.json`,
/// `fares.json` and the Android `.apk`.
class ReleaseInfo {
  const ReleaseInfo({
    required this.tag,
    required this.name,
    required this.htmlUrl,
    this.publishedAt,
    this.apkUrl,
    this.routesUrl,
    this.faresUrl,
    this.notes = '',
  });

  factory ReleaseInfo.fromJson(Map<String, dynamic> json) {
    String? asset(bool Function(String name) match) {
      for (final a in (json['assets'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        final name = (a['name'] as String? ?? '').toLowerCase();
        if (match(name)) return a['browser_download_url'] as String?;
      }
      return null;
    }

    return ReleaseInfo(
      tag: json['tag_name'] as String? ?? '',
      name: json['name'] as String? ?? '',
      htmlUrl: json['html_url'] as String? ?? '',
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      // Prefer the stable name (the website links to it), else any APK.
      apkUrl: asset((n) => n == 'lugar-lang.apk') ?? asset((n) => n.endsWith('.apk')),
      routesUrl: asset((n) => n == 'routes.json'),
      faresUrl: asset((n) => n == 'fares.json'),
      notes: (json['body'] as String? ?? '').trim(),
    );
  }

  final String tag;
  final String name;
  final String htmlUrl;
  final DateTime? publishedAt;
  final String? apkUrl;
  final String? routesUrl;
  final String? faresUrl;

  /// The release notes (Markdown), shown in the update popup.
  final String notes;

  /// "1.1.0" from the tag "v1.1.0".
  String get version => tag.replaceFirst(RegExp('^[vV]'), '');
}

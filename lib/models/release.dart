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
    this.apkSize,
    this.apkSha256,
  });

  factory ReleaseInfo.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? find(bool Function(String name) match) {
      for (final a in (json['assets'] as List? ?? const []).cast<Map<String, dynamic>>()) {
        if (match((a['name'] as String? ?? '').toLowerCase())) return a;
      }
      return null;
    }

    String? asset(bool Function(String name) match) => find(match)?['browser_download_url'] as String?;
    // Prefer the stable name (the website links to it), else any APK.
    final apk = find((n) => n == 'lugar-lang.apk') ?? find((n) => n.endsWith('.apk'));
    final digest = apk?['digest'] as String?;

    return ReleaseInfo(
      tag: json['tag_name'] as String? ?? '',
      name: json['name'] as String? ?? '',
      htmlUrl: json['html_url'] as String? ?? '',
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      apkUrl: apk?['browser_download_url'] as String?,
      apkSize: (apk?['size'] as num?)?.toInt(),
      apkSha256: digest != null && digest.startsWith('sha256:') ? digest.substring(7).toLowerCase() : null,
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

  /// Size and SHA-256 of the APK as GitHub reports them, to check the download.
  final int? apkSize;
  final String? apkSha256;

  /// "1.1.0" from the tag "v1.1.0".
  String get version => tag.replaceFirst(RegExp('^[vV]'), '');
}

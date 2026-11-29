/// Keep in sync with `version:` in pubspec.yaml (a test checks this).
const appVersion = '1.0.0';

const repoSlug = 'CashewDevs/larga';
const repoUrl = 'https://github.com/$repoSlug';

/// Compares dotted versions ("1.10.0" > "1.9.2"); a leading "v" and any "+build" are ignored.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .trim()
      .replaceFirst(RegExp('^[vV]'), '')
      .split('+')
      .first
      .split('-')
      .first
      .split('.')
      .map((p) => int.tryParse(p) ?? 0)
      .toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

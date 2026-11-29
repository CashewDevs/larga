/// Keep in sync with `version:` in pubspec.yaml (a test checks this).
const appVersion = '1.2.0';

const repoSlug = 'CashewDevs/lugar-lang';
const repoUrl = 'https://github.com/$repoSlug';

/// The project website (GitHub Pages, from docs/) and its public pages.
const websiteUrl = 'https://cashewdevs.github.io/lugar-lang/';
const privacyUrl = '${websiteUrl}PRIVACY.html';
const termsUrl = '${websiteUrl}TERMS.html';

/// Where people can reach the developer (FOSSGIS asks apps to show a contact).
const contactUrl = '$repoUrl/issues';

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

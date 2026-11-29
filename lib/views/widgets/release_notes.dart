import 'package:flutter/material.dart';

/// Shows GitHub release notes: the bit of Markdown they use, namely `#` headings, `-`/`*` and
/// `1.` lists, `**bold**`, `*italic*`, `` `code` `` and `[links](url)` (shown as their text).
class ReleaseNotes extends StatelessWidget {
  const ReleaseNotes(this.markdown, {super.key});

  final String markdown;

  /// Lines as (kind, text): kind is `h`, `li`, `ol:N` (N = the item number) or `p`.
  static List<(String, String)> parse(String markdown) {
    final out = <(String, String)>[];
    for (final raw in markdown.replaceAll('\r', '').split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) continue;
      final heading = RegExp(r'^\s*#{1,6}\s+(.*)$').firstMatch(line);
      final bullet = RegExp(r'^\s*[-*+]\s+(.*)$').firstMatch(line);
      final numbered = RegExp(r'^\s*(\d+)[.)]\s+(.*)$').firstMatch(line);
      if (heading != null) {
        out.add(('h', heading.group(1)!));
      } else if (bullet != null) {
        out.add(('li', bullet.group(1)!));
      } else if (numbered != null) {
        out.add(('ol:${numbered.group(1)}', numbered.group(2)!));
      } else {
        out.add(('p', line.trim()));
      }
    }
    return out;
  }

  /// Inline Markdown to styled spans; links keep their text only.
  static List<InlineSpan> inline(String text, TextStyle base) {
    final cleaned = text.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!);
    final spans = <InlineSpan>[];
    final token = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`|\*(.+?)\*|_(.+?)_');
    var i = 0;
    for (final m in token.allMatches(cleaned)) {
      if (m.start > i) spans.add(TextSpan(text: cleaned.substring(i, m.start)));
      if (m.group(1) != null) {
        spans.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
      } else if (m.group(2) != null) {
        spans.add(TextSpan(text: m.group(2), style: const TextStyle(fontWeight: FontWeight.w600)));
      } else {
        spans.add(TextSpan(text: m.group(3) ?? m.group(4), style: const TextStyle(fontStyle: FontStyle.italic)));
      }
      i = m.end;
    }
    if (i < cleaned.length) spans.add(TextSpan(text: cleaned.substring(i)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final body = text.bodyMedium!.copyWith(color: scheme.onSurface);
    final lines = parse(markdown);
    if (lines.isEmpty) {
      return Text('No release notes.', style: body.copyWith(color: scheme.onSurfaceVariant));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, (kind, value)) in lines.indexed)
          switch (kind) {
            'h' => Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 14, bottom: 4),
                child: Text.rich(TextSpan(children: inline(value, body)), style: text.titleSmall),
              ),
            'p' => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text.rich(TextSpan(children: inline(value, body)), style: body),
              ),
            _ => Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        kind == 'li' ? '•' : '${kind.substring(3)}.',
                        style: body.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(child: Text.rich(TextSpan(children: inline(value, body)), style: body)),
                  ],
                ),
              ),
          },
      ],
    );
  }
}

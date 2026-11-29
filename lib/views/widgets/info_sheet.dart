import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/motion.dart';
import '../../core/theme.dart';
import 'press_scale.dart';

/// A detail popup: a rounded bottom sheet with an icon, a title, the full details and an
/// optional link. Lists show a one-line summary and open this for the rest.
Future<void> showInfoSheet(
  BuildContext context, {
  required Widget icon,
  required String title,
  required List<Widget> children,
  String? linkLabel,
  String? linkUrl,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final text = Theme.of(context).textTheme;
        var i = 0;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      icon,
                      const SizedBox(width: 14),
                      Expanded(child: Text(title, style: text.titleLarge)),
                    ],
                  ).poppyIn(i++),
                  const SizedBox(height: 16),
                  for (final child in children)
                    Padding(padding: const EdgeInsets.only(bottom: 12), child: child.poppyIn(i++)),
                  if (linkLabel != null && linkUrl != null) ...[
                    const SizedBox(height: 4),
                    PressScale(
                      child: FilledButton.tonalIcon(
                        onPressed: () => launchUrl(Uri.parse(linkUrl), mode: LaunchMode.externalApplication),
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: Text(linkLabel),
                      ),
                    ).poppyIn(i++),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );

/// A paragraph in an info sheet.
class InfoText extends StatelessWidget {
  const InfoText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
}

/// A labelled group of lines on a tinted card, e.g. "Traditional jeep" and its rates.
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(Radii.md)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: text.titleSmall),
            const SizedBox(height: 4),
            for (final line in lines) Text(line, style: text.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// A caution on an amber card ("Estimate only…", "Unverified…").
class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(Radii.md)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 20, color: scheme.onTertiaryContainer),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: scheme.onTertiaryContainer))),
          ],
        ),
      ),
    );
  }
}

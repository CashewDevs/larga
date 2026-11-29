import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/theme.dart';
import '../../models/release.dart';
import '../widgets/press_scale.dart';
import '../widgets/release_notes.dart';

/// "Lugar Lang 1.1.0 is here": the release notes (scrollable) and a Download button that
/// downloads the APK straight away. [needed]: the new routes need the new app version.
Future<void> showUpdateDialog(BuildContext context, ReleaseInfo release, {bool needed = false}) {
  final scheme = Theme.of(context).colorScheme;
  final text = Theme.of(context).textTheme;
  final download = release.apkUrl ?? release.htmlUrl;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(Icons.system_update_rounded, color: scheme.primary, size: 32),
      title: Text('Lugar Lang ${release.version} is here'),
      contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              needed
                  ? 'New routes need this version. You have $appVersion.'
                  : "You have $appVersion. Here's what's new:",
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      child: ReleaseNotes(release.notes),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Download starts in your browser. Then open lugar-lang.apk to install; your settings stay.',
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Later')),
        PressScale(
          child: FilledButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              launchUrl(Uri.parse(download), mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('Download'),
          ),
        ),
      ],
    ),
  );
}

import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../viewmodels/update_view_model.dart';
import '../widgets/press_scale.dart';
import '../widgets/release_notes.dart';

/// "Lugar Lang 1.2.0 is here": the release notes (scrollable), then the update downloads and
/// installs inside the app. Android shows its own install screen to confirm; the first time,
/// it asks to allow installing from Lugar Lang. [startDownload]: begin right away.
/// [needed]: the new routes need the new app version.
Future<void> showUpdateDialog(
  BuildContext context,
  UpdateViewModel updates, {
  bool needed = false,
  bool startDownload = false,
}) {
  final release = updates.release;
  if (release == null) return Future.value();
  if (startDownload) updates.downloadUpdate();
  return showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: updates,
      builder: (context, _) => _UpdateDialog(updates: updates, needed: needed),
    ),
  );
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.updates, required this.needed});

  final UpdateViewModel updates;
  final bool needed;

  static String _mb(int bytes) => (bytes / 1e6).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final release = updates.release!;
    final state = updates.downloadState;
    final small = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    final Widget status = switch (state) {
      DownloadState.idle => Text('Downloads inside the app, then Android asks you to install it. Your settings stay.',
          style: small),
      DownloadState.downloading => Column(
          key: const ValueKey('downloading'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: updates.progress, minHeight: 8),
            ),
            const SizedBox(height: 6),
            Text(
              updates.totalBytes == null
                  ? 'Downloading… ${_mb(updates.receivedBytes)} MB'
                  : 'Downloading… ${_mb(updates.receivedBytes)} of ${_mb(updates.totalBytes!)} MB',
              style: small,
            ),
          ],
        ),
      DownloadState.ready => Column(
          key: const ValueKey('ready'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Downloaded. Tap Install, then Update on the screen Android shows. Your settings stay.',
                style: text.bodySmall?.copyWith(color: scheme.onSurface)),
            const SizedBox(height: 6),
            Text(
              updates.installError ??
                  "First time only: if Android says it can't install from Lugar Lang, tap Settings, turn on "
                      '"Allow from this source", go back, and tap Install again.',
              style: updates.installError == null ? small : small?.copyWith(color: scheme.error),
            ),
          ],
        ),
      DownloadState.failed => Text(updates.downloadError ?? 'The download failed.',
          key: const ValueKey('failed'), style: small?.copyWith(color: scheme.error)),
    };

    return AlertDialog(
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
              needed ? 'New routes need this version. You have $appVersion.' : "You have $appVersion. Here's what's new:",
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: DecoratedBox(
                decoration:
                    BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(Radii.md)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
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
            AnimatedSwitcher(duration: Motion.medium, child: KeyedSubtree(key: ValueKey(state), child: status)),
          ],
        ),
      ),
      actions: switch (state) {
        DownloadState.downloading => [
            TextButton(onPressed: updates.cancelDownload, child: const Text('Cancel')),
            // The download goes on; Settings shows it too.
            FilledButton.tonal(onPressed: () => Navigator.of(context).pop(), child: const Text('Hide')),
          ],
        DownloadState.ready => [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Later')),
            PressScale(
              child: FilledButton.icon(
                onPressed: updates.install,
                icon: const Icon(Icons.install_mobile_rounded),
                label: const Text('Install'),
              ),
            ),
          ],
        DownloadState.idle || DownloadState.failed => [
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Later')),
            PressScale(
              child: FilledButton.icon(
                onPressed: updates.downloadUpdate,
                icon: Icon(state == DownloadState.failed ? Icons.refresh_rounded : Icons.download_rounded),
                label: Text(state == DownloadState.failed ? 'Try again' : 'Download'),
              ),
            ),
          ],
      },
    );
  }
}

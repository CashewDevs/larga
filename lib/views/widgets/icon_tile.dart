import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// A list icon on a soft tinted rounded square, e.g. in Settings.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.error = false});

  final IconData icon;

  /// Red instead of blue (e.g. a failed update check).
  final bool error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: error ? scheme.errorContainer : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Icon(icon, size: 22, color: error ? scheme.onErrorContainer : scheme.primary),
    );
  }
}

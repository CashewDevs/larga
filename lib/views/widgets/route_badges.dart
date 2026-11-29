import 'package:flutter/material.dart';

import '../../models/jeep_route.dart';

/// Pill with the jeepney code (e.g. "04L"). Shared as a Hero between the list and detail.
class RouteCodeBadge extends StatelessWidget {
  const RouteCodeBadge({
    super.key,
    required this.code,
    this.large = false,
    this.small = false,
    this.hero = true,
    this.color,
    this.minWidth = 0,
  });

  final String code;
  final bool large;

  /// Compact pill for trip options and map markers.
  final bool small;
  final bool hero;

  /// Background; defaults to the primary colour.
  final Color? color;

  /// Lists use a shared minimum so the names next to the badges line up.
  final double minWidth;

  static String heroTag(String code) => 'route-code-$code';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final badge = Material(
      color: color ?? scheme.primary,
      shape: const StadiumBorder(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: large ? 18 : (small ? 9 : 14),
            vertical: large ? 10 : (small ? 3 : 8),
          ),
          child: Text(
            code,
            textAlign: TextAlign.center,
            style: (large ? text.titleLarge : (small ? text.labelLarge : text.titleMedium))?.copyWith(
              color: color == null ? scheme.onPrimary : _onColor(color!),
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
    return hero ? Hero(tag: heroTag(code), child: badge) : badge;
  }

  static Color _onColor(Color c) =>
      ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? Colors.white : Colors.black;
}

/// Small rounded label, used for the jeep type and the "Unverified" warning.
class InfoPill extends StatelessWidget {
  const InfoPill({super.key, required this.label, this.icon, this.background, this.foreground});

  factory InfoPill.type(BuildContext context, JeepType type) {
    final scheme = Theme.of(context).colorScheme;
    return InfoPill(
      label: type.label,
      icon: type == JeepType.modern ? Icons.electric_bolt_rounded : Icons.directions_bus_rounded,
      background: scheme.secondaryContainer,
      foreground: scheme.onSecondaryContainer,
    );
  }

  factory InfoPill.unverified(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InfoPill(
      label: 'Unverified',
      icon: Icons.help_outline_rounded,
      background: scheme.tertiaryContainer,
      foreground: scheme.onTertiaryContainer,
    );
  }

  final String label;
  final IconData? icon;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = foreground ?? scheme.onSurfaceVariant;
    return DecoratedBox(
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: background ?? scheme.surfaceContainerHighest),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
            Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg)),
          ],
        ),
      ),
    );
  }
}

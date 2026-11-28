import 'package:flutter/material.dart';

import '../../models/jeep_route.dart';

/// Pill with the jeepney code (e.g. "04L"). Shared as a Hero between the list and detail.
class RouteCodeBadge extends StatelessWidget {
  const RouteCodeBadge({super.key, required this.code, this.large = false, this.hero = true});

  final String code;
  final bool large;
  final bool hero;

  static String heroTag(String code) => 'route-code-$code';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final badge = Material(
      color: scheme.primary,
      shape: const StadiumBorder(),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: large ? 18 : 14, vertical: large ? 10 : 8),
        child: Text(
          code,
          style: (large ? text.titleLarge : text.titleMedium)?.copyWith(
            color: scheme.onPrimary,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
    return hero ? Hero(tag: heroTag(code), child: badge) : badge;
  }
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

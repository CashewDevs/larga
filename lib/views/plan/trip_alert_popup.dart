import 'package:flutter/material.dart';

import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../models/trip_alert.dart';
import '../widgets/press_scale.dart';

/// Big, glanceable popup for a trip alert ("Para now!"). Pops in with easeOutBack.
Future<void> showTripAlert(BuildContext context, TripAlert alert) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black54,
    transitionDuration: Motion.medium,
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: 0.8, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Motion.pop)),
        child: child,
      ),
    ),
    pageBuilder: (context, _, _) => _TripAlertDialog(alert: alert),
  );
}

class _TripAlertDialog extends StatelessWidget {
  const _TripAlertDialog({required this.alert});

  final TripAlert alert;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final (IconData icon, Color bg, Color fg) = switch (alert.kind) {
      TripAlertKind.getReady => (Icons.notifications_active_rounded, scheme.secondaryContainer, scheme.onSecondaryContainer),
      TripAlertKind.paraNow => (Icons.front_hand_rounded, scheme.primary, scheme.onPrimary),
      TripAlertKind.arrived => (Icons.flag_rounded, scheme.tertiaryContainer, scheme.onTertiaryContainer),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Material(
          color: scheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(radius: 36, backgroundColor: bg, foregroundColor: fg, child: Icon(icon, size: 38))
                    .poppyIn(0),
                const SizedBox(height: 16),
                Text(
                  alert.title,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                ).poppyIn(1),
                const SizedBox(height: 8),
                Text(
                  alert.body,
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                ).poppyIn(2),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: PressScale(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(alert.kind == TripAlertKind.arrived ? 'Done' : 'OK'),
                    ),
                  ),
                ).poppyIn(3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

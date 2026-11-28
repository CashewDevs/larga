import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Shared animation timings so the whole app moves the same way.
abstract final class Motion {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 480);
  static const camera = Duration(milliseconds: 750);
  static const staggerStep = Duration(milliseconds: 45);
  static const pop = Curves.easeOutBack;
}

extension PoppyEntrance on Widget {
  /// Staggered "poppy" list entrance: fade + slide up + slight scale-in with easeOutBack.
  Widget poppyIn(int index, {Duration? baseDelay}) {
    final delay = (baseDelay ?? Duration.zero) + Motion.staggerStep * math.min(index, 12);
    return animate(delay: delay)
        .fadeIn(duration: Motion.medium, curve: Curves.easeOut)
        .slideY(begin: 0.18, end: 0, duration: Motion.slow, curve: Motion.pop)
        .scaleXY(begin: 0.94, end: 1, duration: Motion.slow, curve: Motion.pop);
  }
}

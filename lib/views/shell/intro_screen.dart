import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/motion.dart';
import '../widgets/app_logo.dart';

/// Shows the intro animation once per launch, then fades into [child].
class IntroGate extends StatefulWidget {
  const IntroGate({super.key, required this.child});

  final Widget child;

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    // With "remove animations" on, go straight to the app.
    final skip = MediaQuery.of(context).disableAnimations;
    return AnimatedSwitcher(
      duration: Motion.slow,
      switchInCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(animation), child: child),
      ),
      child: _done || skip
          ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
          : IntroScreen(key: const ValueKey('intro'), onDone: () => setState(() => _done = true)),
    );
  }
}

/// Brand-blue intro: the start ring pops in, a dot travels down the route and draws it,
/// the destination dot pops in when it arrives, then "Lugar Lang" slides up.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  static const duration = Duration(milliseconds: 1600);

  /// How long the finished logo stays before the app fades in.
  static const hold = Duration(milliseconds: 350);

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: IntroScreen.duration);
  Timer? _hold;

  late final _ring = CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.22, curve: Curves.easeOutBack));
  late final _line =
      CurvedAnimation(parent: _controller, curve: const Interval(0.16, 0.68, curve: Curves.easeInOutCubic));
  late final _dot = CurvedAnimation(parent: _controller, curve: const Interval(0.66, 0.86, curve: Curves.easeOutBack));
  late final _title = CurvedAnimation(parent: _controller, curve: const Interval(0.70, 0.98, curve: Curves.easeOutCubic));
  late final _tagline = CurvedAnimation(parent: _controller, curve: const Interval(0.80, 1.0, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    _controller.forward().whenComplete(() {
      if (mounted) _hold = Timer(IntroScreen.hold, widget.onDone);
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Material(
        color: AppLogo.brandBlue,
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CustomPaint(
                  size: const Size.square(168),
                  painter: AppMarkIntroPainter(
                    ring: _ring.value,
                    line: _line.value,
                    dot: _controller.value < 0.66 ? 0 : _dot.value,
                    scale: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Opacity(
                  opacity: _title.value.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 24 * (1 - _title.value)),
                    child: Text(
                      'Lugar Lang',
                      style: text.headlineLarge?.copyWith(color: Colors.white, fontSize: 38),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Opacity(
                  opacity: _tagline.value.clamp(0.0, 1.0),
                  child: Text(
                    'Find the right jeepney in Metro Cebu',
                    style: text.bodyLarge?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

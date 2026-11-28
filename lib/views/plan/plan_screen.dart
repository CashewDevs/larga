import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../services/location_service.dart';
import '../../viewmodels/location_view_model.dart';
import '../widgets/app_map.dart';
import '../widgets/map_animator.dart';
import '../widgets/press_scale.dart';

/// Home: full-screen map with my location and the From/To card.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> with TickerProviderStateMixin {
  final _controller = MapController();
  late final _animator = MapAnimator(vsync: this, controller: _controller);
  bool _centeredOnUser = false;
  LocationViewModel? _location;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final location = AppScope.of(context).location;
    if (location != _location) {
      _location?.removeListener(_onLocation);
      _location = location..addListener(_onLocation);
    }
  }

  @override
  void dispose() {
    _location?.removeListener(_onLocation);
    _animator.dispose();
    super.dispose();
  }

  /// Fly to the user once, the first time we learn where they are (if they are in Metro Cebu).
  void _onLocation() {
    final position = _location?.position;
    if (_centeredOnUser || position == null || !metroCebuBounds.contains(position)) return;
    _centeredOnUser = true;
    _animator.moveTo(position, 16);
  }

  void _recenter() {
    final location = _location!;
    final position = location.position;
    if (position != null) {
      _animator.moveTo(position, 16.5);
    } else {
      location.fix();
    }
  }

  void _comingSoon() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Trip planning arrives in the next update.')));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: AppMap(
            controller: _controller,
            onMapReady: () {
              _animator.markReady();
              _onLocation();
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                _TripCard(onTap: _comingSoon).poppyIn(0),
                const SizedBox(height: 10),
                const _LocationBanner(),
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 44,
          child: PressScale(
            child: FloatingActionButton(
              heroTag: 'recenter',
              tooltip: 'My location',
              onPressed: _recenter,
              child: const Icon(Icons.my_location_rounded),
            ),
          ).poppyIn(2),
        ),
      ],
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      child: Material(
        color: scheme.surfaceContainer,
        elevation: 3,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              children: [
                _TripRow(
                  icon: Icons.trip_origin_rounded,
                  color: scheme.primary,
                  label: 'From',
                  value: 'My location',
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 36),
                  child: Divider(height: 16, color: scheme.outlineVariant),
                ),
                _TripRow(
                  icon: Icons.place_rounded,
                  color: scheme.tertiary,
                  label: 'To',
                  value: 'Where are you going?',
                  muted: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.icon, required this.color, required this.label, required this.value, this.muted = false});

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
              Text(
                value,
                style: text.titleMedium?.copyWith(color: muted ? scheme.onSurfaceVariant : scheme.onSurface),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Explains why there is no location dot and offers the fix; animates in and out.
class _LocationBanner extends StatelessWidget {
  const _LocationBanner();

  @override
  Widget build(BuildContext context) {
    final location = AppScope.of(context).location;
    return ListenableBuilder(
      listenable: location,
      builder: (context, _) {
        final (String, String)? content = switch (location.status) {
          LocationStatus.serviceDisabled => ('Location (GPS) is turned off', 'Turn on'),
          LocationStatus.denied => ('Larga needs location to show where you are', 'Allow'),
          LocationStatus.deniedForever => ('Location is blocked for Larga', 'Settings'),
          LocationStatus.unknown || LocationStatus.granted => null,
        };
        return AnimatedSwitcher(
          duration: Motion.medium,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.9, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Motion.pop)),
              child: child,
            ),
          ),
          child: content == null
              ? const SizedBox.shrink(key: ValueKey('none'))
              : _BannerPill(
                  key: ValueKey(location.status),
                  message: content.$1,
                  action: content.$2,
                  onAction: location.fix,
                ),
        );
      },
    );
  }
}

class _BannerPill extends StatelessWidget {
  const _BannerPill({super.key, required this.message, required this.action, required this.onAction});

  final String message;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        child: Row(
          children: [
            Icon(Icons.location_off_rounded, size: 18, color: scheme.onSecondaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: TextStyle(color: scheme.onSecondaryContainer), maxLines: 2),
            ),
            PressScale(child: FilledButton(onPressed: onAction, child: Text(action))),
          ],
        ),
      ),
    );
  }
}

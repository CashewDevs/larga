import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../models/place.dart';
import '../../models/trip.dart';
import '../../models/trip_alert.dart';
import '../../services/location_service.dart';
import '../../viewmodels/location_view_model.dart';
import '../../services/walk_route_service.dart';
import '../../viewmodels/plan_view_model.dart';
import '../widgets/app_map.dart';
import '../widgets/larga_logo.dart';
import '../widgets/map_animator.dart';
import '../widgets/press_scale.dart';
import 'place_search_screen.dart';
import 'trip_map_layers.dart';
import 'trip_sheet.dart';

/// Home: full-screen map, From/To card, long-press to drop a pin, trip options sheet.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> with TickerProviderStateMixin {
  static const _sheetInitial = 0.45;
  static const _cardHeight = 150.0;

  final _controller = MapController();
  late final _animator = MapAnimator(vsync: this, controller: _controller);
  bool _centeredOnUser = false;
  LocationViewModel? _location;
  PlanViewModel? _vm;

  // What the camera last showed, so it only moves when that changes.
  PlanStatus _shownStatus = PlanStatus.idle;
  String? _shownTrip;

  PlanViewModel get vm => _vm!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    final location = scope.location;
    if (location != _location) {
      _location?.removeListener(_onLocation);
      _location = location..addListener(_onLocation);
    }
    _vm ??= PlanViewModel(
      routes: scope.routes,
      location: scope.location,
      settings: scope.settings,
      fares: scope.fares,
      walkRoutes: WalkRouteService(),
    )..addListener(_onPlan);
  }

  @override
  void dispose() {
    _location?.removeListener(_onLocation);
    _vm
      ?..removeListener(_onPlan)
      ..dispose();
    _animator.dispose();
    super.dispose();
  }

  /// Fly to the user once, the first time we learn where they are (if they are in Metro Cebu).
  void _onLocation() {
    final position = _location?.position;
    if (_centeredOnUser || position == null || !metroCebuBounds.contains(position)) return;
    _centeredOnUser = true;
    if (!vm.showingSheet) _animator.moveTo(position, 16);
  }

  /// Camera follows the plan: whole trip when one is selected, start + destination otherwise.
  void _onPlan() {
    final status = vm.status;
    final trip = vm.selected?.key;
    if (status == _shownStatus && trip == _shownTrip) return;
    _shownStatus = status;
    _shownTrip = trip;
    if (status == PlanStatus.idle) return;
    final selected = vm.selected;
    if (selected != null) {
      _animator.fitPoints(tripPoints(selected), padding: _fitPadding(), maxZoom: 17);
    } else {
      _fitEnds();
    }
  }

  EdgeInsets _fitPadding({bool sheet = true}) {
    final media = MediaQuery.of(context);
    final bottom = sheet ? media.size.height * _sheetInitial : media.padding.bottom + 96;
    return EdgeInsets.fromLTRB(48, media.padding.top + _cardHeight + 24, 48, bottom + 24);
  }

  void _fitEnds() {
    final points = [?vm.fromPoint, ?vm.toPoint];
    if (points.length == 2) {
      _animator.fitPoints(points, padding: _fitPadding(sheet: vm.showingSheet), maxZoom: 16.5);
    } else if (points.length == 1) {
      _animator.moveTo(points.single, 16);
    }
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

  Future<void> _pickFrom() async {
    final place = await PlaceSearchScreen.open(context, title: 'Search start', allowMyLocation: true);
    if (place == null || !mounted) return;
    vm.setFrom(place);
    _fitEnds();
  }

  Future<void> _pickTo() async {
    final place = await PlaceSearchScreen.open(context, title: 'Where are you going?');
    if (place == null || !mounted) return;
    vm.setTo(place);
    _fitEnds();
  }

  Future<void> _onLongPress(LatLng point) async {
    vm.setPending(point);
    final place = vm.pinAt(point);
    final asStart = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => _PinSheet(place: place),
    );
    if (!mounted) return;
    if (asStart == null) {
      vm.setPending(null);
      return;
    }
    vm.usePending(asStart: asStart);
    _fitEnds();
  }

  void _focus(LatLng point) {
    final sheet = MediaQuery.of(context).size.height * _sheetInitial;
    _animator.moveTo(point, 18, offset: Offset(0, -sheet / 2 + (_cardHeight / 2)));
  }

  @override
  Widget build(BuildContext context) {
    final vm = this.vm;
    final active = TickerMode.valuesOf(context).enabled;
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) => PopScope(
        // Back closes the trip, then the options, before leaving the app (only on this tab).
        canPop: !active || !vm.showingSheet,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) vm.back();
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: AppMap(
                controller: _controller,
                onMapReady: () {
                  _animator.markReady();
                  _onLocation();
                },
                onLongPress: _onLongPress,
                attributionPadding: EdgeInsets.only(
                  bottom: vm.showingSheet
                      ? MediaQuery.of(context).size.height * _sheetInitial
                      : MediaQuery.paddingOf(context).bottom,
                ),
                layers: planLayers(context, vm),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: [
                    _TripCard(vm: vm, onFrom: _pickFrom, onTo: _pickTo).poppyIn(0),
                    const SizedBox(height: 10),
                    _PlanButton(vm: vm),
                    const _GuidanceBanner(),
                    const _LocationBanner(),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 16,
              // Above the floating navigation bar and the map attribution.
              bottom: MediaQuery.paddingOf(context).bottom + 36,
              child: AnimatedScale(
                scale: vm.showingSheet ? 0 : 1,
                duration: Motion.medium,
                curve: vm.showingSheet ? Curves.easeIn : Motion.pop,
                child: PressScale(
                  child: FloatingActionButton(
                    heroTag: 'recenter',
                    tooltip: 'My location',
                    onPressed: _recenter,
                    child: const Icon(Icons.my_location_rounded),
                  ),
                ),
              ).poppyIn(2),
            ),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: Motion.slow,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => SlideTransition(
                  position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(animation),
                  child: child,
                ),
                child: vm.showingSheet
                    ? DraggableScrollableSheet(
                        key: const ValueKey('trip-sheet'),
                        initialChildSize: _sheetInitial,
                        minChildSize: 0.15,
                        maxChildSize: 0.9,
                        snap: true,
                        snapSizes: const [_sheetInitial],
                        builder: (context, scroll) =>
                            TripSheet(vm: vm, scroll: scroll, onFocus: _focus, onChooseStart: _pickFrom),
                      )
                    : const SizedBox.shrink(key: ValueKey('no-sheet')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.vm, required this.onFrom, required this.onTo});

  final PlanViewModel vm;
  final VoidCallback onFrom;
  final VoidCallback onTo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final to = vm.to;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: cardColor(scheme),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        shadows: softShadow(context),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            Expanded(
              // Start ring, dotted line, destination pin: the trip drawn like the logo.
              child: Stack(
                children: [
                  Positioned(
                    left: 23,
                    top: 40,
                    bottom: 40,
                    child: CustomPaint(painter: _DottedLine(scheme.outline), size: const Size(2, double.infinity)),
                  ),
                  Column(
                    children: [
                      _TripRow(
                        leading: _Ring(color: scheme.primary),
                        label: 'From',
                        value: vm.from.name,
                        onTap: onFrom,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 48, right: 8),
                        child: Divider(height: 1, color: scheme.outlineVariant),
                      ),
                      _TripRow(
                        leading: const Icon(Icons.location_on_rounded, color: destinationRed, size: 24),
                        label: 'To',
                        value: to?.name ?? 'Where are you going?',
                        muted: to == null,
                        onTap: onTo,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Takes no room until there is something to swap.
            AnimatedSize(
              duration: Motion.medium,
              curve: Curves.easeOutCubic,
              child: AnimatedScale(
                scale: to == null ? 0 : 1,
                duration: Motion.medium,
                curve: Motion.pop,
                child: to == null
                    ? const SizedBox(height: 48)
                    : Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: PressScale(
                          child: IconButton.filledTonal(
                            tooltip: 'Swap start and destination',
                            onPressed: vm.swap,
                            icon: const Icon(Icons.swap_vert_rounded),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 4)),
      );
}

class _DottedLine extends CustomPainter {
  const _DottedLine(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 0.0; y < size.height; y += 6) {
      canvas.drawCircle(Offset(size.width / 2, y + 1), 1.2, paint);
    }
  }

  @override
  bool shouldRepaint(_DottedLine old) => old.color != color;
}

class _TripRow extends StatelessWidget {
  const _TripRow({
    required this.leading,
    required this.label,
    required this.value,
    required this.onTap,
    this.muted = false,
  });

  final Widget leading;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(width: 24, child: Center(child: leading)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 1),
                    AnimatedSwitcher(
                      duration: Motion.medium,
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previous, ?current],
                      ),
                      child: Text(
                        value,
                        key: ValueKey(value),
                        style: text.titleMedium?.copyWith(
                          color: muted ? scheme.onSurfaceVariant : scheme.onSurface,
                          fontWeight: muted ? FontWeight.w500 : FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Larga na!" ("Let's go!" in Cebuano, and the app's name) with the logo mark: plans the
/// trip. Shown once a destination is set and the sheet is closed.
class _PlanButton extends StatelessWidget {
  const _PlanButton({required this.vm});

  final PlanViewModel vm;

  @override
  Widget build(BuildContext context) {
    final show = vm.to != null && !vm.showingSheet;
    return AnimatedSwitcher(
      duration: Motion.medium,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.8, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Motion.pop)),
          child: child,
        ),
      ),
      child: show
          ? Padding(
              key: const ValueKey('plan'),
              padding: const EdgeInsets.only(bottom: 10),
              child: SizedBox(
                width: double.infinity,
                child: PressScale(
                  child: FilledButton.icon(
                    onPressed: vm.canPlan ? vm.plan : null,
                    icon: const LargaMark(),
                    label: Text(vm.ready ? 'Larga na!' : 'Loading routes…', semanticsLabel: 'Larga na! Plan the trip'),
                    style: FilledButton.styleFrom(
                      elevation: 4,
                      shadowColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
                      textStyle: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(key: ValueKey('no-plan')),
    );
  }
}

/// While a trip is guided: what's next and how far, with a Stop button.
class _GuidanceBanner extends StatelessWidget {
  const _GuidanceBanner();

  @override
  Widget build(BuildContext context) {
    final guidance = AppScope.of(context).guidance;
    return ListenableBuilder(
      listenable: guidance,
      builder: (context, _) {
        final next = guidance.nextAlert;
        final trip = guidance.trip;
        Widget child = const SizedBox.shrink(key: ValueKey('no-guidance'));
        if (guidance.active && next != null && trip != null) {
          final target = switch (next.kind) {
            TripAlertKind.arrived => 'To ${guidance.destinationName}',
            _ => 'Para ${trip.rides[next.rideIndex!].alight.nearText ?? 'at the pin'}',
          };
          final d = guidance.distanceToNext;
          child = Padding(
            key: const ValueKey('guidance'),
            padding: const EdgeInsets.only(bottom: 10),
            child: _GuidancePill(
              title: target,
              subtitle: d == null ? 'Waiting for GPS…' : "${formatDistance(d)} away · we'll vibrate when it's time",
              onStop: guidance.stop,
            ),
          );
        }
        return AnimatedSwitcher(
          duration: Motion.medium,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.9, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Motion.pop)),
              child: child,
            ),
          ),
          child: child,
        );
      },
    );
  }
}

class _GuidancePill extends StatelessWidget {
  const _GuidancePill({required this.title, required this.subtitle, required this.onStop});

  final String title;
  final String subtitle;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: scheme.primaryContainer,
      shape: const StadiumBorder(),
      elevation: 3,
      shadowColor: const Color(0x401B2A4A),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        child: Row(
          children: [
            Icon(Icons.navigation_rounded, color: scheme.onPrimaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700)),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall?.copyWith(color: scheme.onPrimaryContainer)),
                ],
              ),
            ),
            PressScale(child: TextButton(onPressed: onStop, child: const Text('Stop'))),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet after a long-press: "Set as start" / "Set as destination". Pops true for start.
class _PinSheet extends StatelessWidget {
  const _PinSheet({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(place.name, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)).poppyIn(0),
            if (place.subtitle != null)
              Text(place.subtitle!, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)).poppyIn(1),
            const SizedBox(height: 20),
            PressScale(
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.location_on_rounded),
                label: const Text('Set as destination'),
              ),
            ).poppyIn(2),
            const SizedBox(height: 10),
            PressScale(
              child: FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.trip_origin_rounded),
                label: const Text('Set as start'),
              ),
            ).poppyIn(3),
          ],
        ),
      ),
    );
  }
}

/// Explains why there is no location dot and offers the fix; animates in and out.
class _LocationBanner extends StatelessWidget {
  const _LocationBanner();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final location = scope.location;
    final settings = scope.settings;
    return ListenableBuilder(
      listenable: Listenable.merge([location, settings]),
      builder: (context, _) {
        final (String, String)? content = switch (location.status) {
          _ when !settings.locationConsent => ('Use your location to plan from where you are', 'Allow'),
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
                  onAction: () async {
                    // Tapping Allow is the consent; Android then asks for the permission.
                    await settings.allowLocation();
                    await location.fix();
                  },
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
      color: cardColor(scheme),
      shape: const StadiumBorder(),
      elevation: 3,
      shadowColor: const Color(0x401B2A4A),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        child: Row(
          children: [
            Icon(Icons.location_off_rounded, size: 18, color: scheme.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: TextStyle(color: scheme.onSurface), maxLines: 2),
            ),
            PressScale(child: FilledButton(onPressed: onAction, child: Text(action))),
          ],
        ),
      ),
    );
  }
}

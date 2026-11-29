import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../models/fare.dart';
import '../../models/jeep_route.dart';
import '../../models/route_review.dart';
import '../../viewmodels/route_detail_view_model.dart';
import '../widgets/app_map.dart';
import '../widgets/info_sheet.dart';
import '../widgets/map_animator.dart';
import '../widgets/press_scale.dart';
import '../widgets/route_badges.dart';

/// Map with the route line and its stops, a direction toggle and the stop timeline.
class RouteDetailScreen extends StatefulWidget {
  const RouteDetailScreen({super.key, required this.route});

  final JeepRoute route;

  static Route<void> page(JeepRoute route) =>
      MaterialPageRoute(builder: (_) => RouteDetailScreen(route: route));

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen> with TickerProviderStateMixin {
  static const _sheetInitial = 0.42;

  late final _vm = RouteDetailViewModel(widget.route)..addListener(_onViewModel);
  final _controller = MapController();
  late final _animator = MapAnimator(vsync: this, controller: _controller);
  late int _shownDirection = _vm.directionIndex;
  int? _shownFocus;

  @override
  void dispose() {
    _vm
      ..removeListener(_onViewModel)
      ..dispose();
    _animator.dispose();
    super.dispose();
  }

  EdgeInsets _fitPadding(BuildContext context) {
    final media = MediaQuery.of(context);
    return EdgeInsets.fromLTRB(40, media.padding.top + 72, 40, media.size.height * _sheetInitial + 24);
  }

  void _onViewModel() {
    if (_vm.directionIndex != _shownDirection) {
      _shownDirection = _vm.directionIndex;
      _animator.fitPoints(_vm.direction.path, padding: _fitPadding(context));
    }
    final focus = _vm.focusedStop;
    if (focus != null && focus != _shownFocus) {
      // Put the stop in the middle of the map area that the sheet leaves visible.
      final sheet = MediaQuery.of(context).size.height * _sheetInitial;
      _animator.moveTo(_vm.direction.timeline[focus].point, 16.5, offset: Offset(0, -sheet / 2));
    }
    _shownFocus = focus;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: ListenableBuilder(
              listenable: _vm,
              builder: (context, _) => AppMap(
                controller: _controller,
                initialCameraFit: CameraFit.coordinates(
                  coordinates: _vm.direction.path,
                  padding: _fitPadding(context),
                ),
                onMapReady: _animator.markReady,
                attributionPadding: EdgeInsets.only(bottom: MediaQuery.of(context).size.height * _sheetInitial),
                layers: _routeLayers(scheme),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: PressScale(
                child: DecoratedBox(
                  decoration: ShapeDecoration(shape: const CircleBorder(), shadows: softShadow(context)),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: cardColor(scheme), foregroundColor: scheme.onSurface),
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: _sheetInitial,
            minChildSize: 0.2,
            maxChildSize: 0.9,
            snap: true,
            snapSizes: const [_sheetInitial],
            builder: (context, scroll) => _Sheet(vm: _vm, scroll: scroll),
          ),
        ],
      ),
    );
  }

  List<Widget> _routeLayers(ColorScheme scheme) {
    final dir = _vm.direction;
    final other = _vm.otherDirection;
    final focus = _vm.focusedStop;
    return [
      if (other != null)
        PolylineLayer(polylines: [
          Polyline(
            points: other.path,
            strokeWidth: 3,
            color: scheme.outline.withValues(alpha: 0.45),
            pattern: const StrokePattern.dotted(),
          ),
        ]),
      // Fade the selected line in whenever the direction changes.
      TweenAnimationBuilder<double>(
        key: ValueKey(dir.id),
        tween: Tween(begin: 0, end: 1),
        duration: Motion.slow,
        builder: (context, t, _) => PolylineLayer(polylines: [
          Polyline(
            points: dir.path,
            strokeWidth: 6,
            color: scheme.primary.withValues(alpha: t),
            borderStrokeWidth: 2,
            borderColor: scheme.surface.withValues(alpha: t),
          ),
        ]),
      ),
      // Stops appear once zoomed in far enough to tell them apart.
      if (dir.hasStops)
        _ZoomGate(
          minZoom: 15,
          child: MarkerLayer(markers: [
            for (var i = 0; i < dir.stops.length; i++)
              Marker(
                key: ValueKey('${dir.id}-stop-$i'),
                point: dir.stops[i].point,
                width: 30,
                height: 30,
                child: _StopMarker(focused: i == focus, onTap: () => _vm.focusStop(i)),
              ),
          ]),
        ),
      MarkerLayer(markers: [
        Marker(
          key: ValueKey('${dir.id}-start'),
          point: dir.path.first,
          width: 22,
          height: 22,
          child: const _EndDot(start: true),
        ),
        Marker(
          key: ValueKey('${dir.id}-end'),
          point: dir.path.last,
          width: 22,
          height: 22,
          child: const _EndDot(start: false),
        ),
        if (focus != null && focus < dir.timeline.length) ...[
          if (!dir.hasStops)
            Marker(
              key: ValueKey('${dir.id}-focus'),
              point: dir.timeline[focus].point,
              width: 30,
              height: 30,
              child: _StopMarker(focused: true, onTap: () {}),
            ),
          Marker(
            key: ValueKey('${dir.id}-label-$focus'),
            point: dir.timeline[focus].point,
            width: 220,
            height: 52,
            alignment: Alignment.topCenter,
            child: _NameTag(dir.timeline[focus].name),
          ),
        ],
      ]),
    ];
  }
}

/// Shows [child] (a map layer) only at [minZoom] and closer.
class _ZoomGate extends StatelessWidget {
  const _ZoomGate({required this.minZoom, required this.child});

  final double minZoom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final visible = MapCamera.of(context).zoom >= minZoom;
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(opacity: visible ? 1 : 0, duration: Motion.medium, child: child),
    );
  }
}

/// A jeep stop mapped on OpenStreetMap: a small rounded square with a hailing rider.
class _StopMarker extends StatelessWidget {
  const _StopMarker({required this.focused, required this.onTap});

  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedScale(
          scale: focused ? 1.35 : 1,
          duration: Motion.slow,
          curve: Motion.pop,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: focused ? scheme.primary : scheme.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: scheme.primary, width: 2),
            ),
            child: Icon(Icons.hail_rounded, size: 12, color: focused ? scheme.onPrimary : scheme.primary),
          ),
        ),
      ),
    );
  }
}

/// Where the line starts (dot) and ends (flag).
class _EndDot extends StatelessWidget {
  const _EndDot({required this.start});

  final bool start;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.primary,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3, offset: Offset(0, 1))],
        ),
        child: Icon(start ? Icons.circle : Icons.flag_rounded, size: start ? 5 : 10, color: scheme.onPrimary),
      ),
    );
  }
}

/// The focused stop's name, floating above it.
class _NameTag extends StatelessWidget {
  const _NameTag(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Center(
        child: DecoratedBox(
          decoration: ShapeDecoration(color: scheme.inverseSurface, shape: const StadiumBorder()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: scheme.onInverseSurface),
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: Motion.fast).scale(begin: const Offset(0.8, 0.8), curve: Motion.pop);
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.vm, required this.scroll});

  final RouteDetailViewModel vm;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final route = vm.route;

    return Material(
      color: scheme.surface,
      elevation: 8,
      shadowColor: Colors.black38,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl))),
      clipBehavior: Clip.antiAlias,
      child: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          final dir = vm.direction;
          final source = switch (dir.pathSource) {
            'osm' => 'line from OpenStreetMap',
            'osrm' => 'line estimated with OSRM',
            _ => 'straight lines between landmarks',
          };
          return CustomScrollView(
            controller: scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    width: 36,
                    height: 4,
                    decoration: ShapeDecoration(shape: const StadiumBorder(), color: scheme.outlineVariant),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                sliver: SliverList.list(children: [
                  Row(
                    children: [
                      RouteCodeBadge(code: route.code, large: true),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(route.name, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 6, children: [
                              InfoPill.type(context, route.type),
                              if (!route.verified) InfoPill.unverified(context),
                            ]),
                          ],
                        ),
                      ),
                    ],
                  ).poppyIn(0),
                  const SizedBox(height: 16),
                  if (route.directions.length > 1)
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: [
                          for (var i = 0; i < route.directions.length; i++)
                            ButtonSegment(
                              value: i,
                              label: Text(route.directions[i].headsign, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        selected: {vm.directionIndex},
                        onSelectionChanged: (s) => vm.selectDirection(s.first),
                      ),
                    ).poppyIn(1),
                  const SizedBox(height: 10),
                  Text(
                    '${(dir.lengthMeters / 1000).toStringAsFixed(1)} km · '
                    '${dir.hasStops ? '${dir.stops.length} stops' : '${dir.waypoints.length} landmarks'} · $source',
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ).poppyIn(2),
                  const SizedBox(height: 4),
                  _EndToEndFare(route: route, direction: dir).poppyIn(2),
                  if (dir.pathSource == 'osm' && dir.osmRelation != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PressScale(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                          onPressed: () => launchUrl(
                            Uri.parse('https://www.openstreetmap.org/relation/${dir.osmRelation}'),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Check this line on OpenStreetMap'),
                        ),
                      ),
                    ).poppyIn(2),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PressScale(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                        onPressed: () => launchUrl(
                          Uri.parse(AppScope.of(context).reviews?.issueUrlFor(route.code) ??
                              RouteReview.searchUrl(route.code)),
                          mode: LaunchMode.externalApplication,
                        ),
                        icon: const Icon(Icons.how_to_vote_rounded, size: 16),
                        label: const Text('Rate this route: does it ride like this?'),
                      ),
                    ),
                  ).poppyIn(2),
                  if (!route.verified) ...[
                    const SizedBox(height: 12),
                    _UnverifiedNote().poppyIn(3),
                  ],
                  if (route.note != null) ...[
                    const SizedBox(height: 8),
                    InfoNote(route.note!).poppyIn(3),
                  ],
                  const SizedBox(height: 16),
                  Text(dir.hasStops ? 'Stops' : 'Landmarks',
                      style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  if (dir.hasStops)
                    Text('Mapped on OpenStreetMap. You can also para anywhere it is safe.',
                        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                ]),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                sliver: SliverToBoxAdapter(
                  child: AnimatedSwitcher(
                    duration: Motion.medium,
                    child: Column(
                      key: ValueKey(dir.id),
                      children: [
                        for (var i = 0; i < dir.timeline.length; i++)
                          _TimelineTile(
                            waypoint: dir.timeline[i],
                            first: i == 0,
                            last: i == dir.timeline.length - 1,
                            focused: vm.focusedStop == i,
                            onTap: () => vm.focusStop(i),
                          ).poppyIn(i, baseDelay: const Duration(milliseconds: 120)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// "End to end ≈ ₱32 (fare guide inside the jeep takes precedence)", following the discount setting.
class _EndToEndFare extends StatelessWidget {
  const _EndToEndFare({required this.route, required this.direction});

  final JeepRoute route;
  final RouteDirection direction;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: Listenable.merge([scope.settings, scope.fares]),
      builder: (context, _) {
        final discounted = scope.settings.fareDiscount;
        final pesos = scope.fares.table.fare(route.type, direction.lengthMeters, discounted: discounted);
        return Text.rich(
          TextSpan(children: [
            TextSpan(text: 'End to end ', style: TextStyle(color: scheme.onSurfaceVariant)),
            TextSpan(
              text: formatFareEstimate(pesos),
              style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700),
            ),
            TextSpan(
              text: discounted ? ' with discount' : '',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            TextSpan(
              text: ' · the fare guide inside the jeep takes precedence',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ]),
          style: text.bodySmall,
        );
      },
    );
  }
}

class _UnverifiedNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.tertiaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 20, color: scheme.onTertiaryContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Not yet checked on the street. The real route and stops may differ; ask the driver when unsure.',
                style: TextStyle(color: scheme.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({
    required this.waypoint,
    required this.first,
    required this.last,
    required this.focused,
    required this.onTap,
  });

  final Waypoint waypoint;
  final bool first;
  final bool last;
  final bool focused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final terminal = first || last;
    return PressScale(
      child: Material(
        color: focused ? scheme.primaryContainer : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 40,
                  child: Column(
                    children: [
                      Expanded(child: _Rail(visible: !first, color: scheme.primary)),
                      Container(
                        width: terminal ? 16 : 12,
                        height: terminal ? 16 : 12,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: terminal ? scheme.primary : scheme.surface,
                          border: Border.all(color: scheme.primary, width: 3),
                        ),
                      ),
                      Expanded(child: _Rail(visible: !last, color: scheme.primary)),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (terminal)
                          Text(first ? 'Start' : 'End',
                              style: text.labelSmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
                        Text(
                          waypoint.name,
                          style: (terminal ? text.titleSmall : text.bodyMedium)
                              ?.copyWith(color: focused ? scheme.onPrimaryContainer : scheme.onSurface),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Icon(Icons.center_focus_strong_rounded,
                      size: 18, color: focused ? scheme.onPrimaryContainer : scheme.outline),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.visible, required this.color});

  final bool visible;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Center(child: Container(width: 3, color: visible ? color.withValues(alpha: 0.5) : Colors.transparent));
}

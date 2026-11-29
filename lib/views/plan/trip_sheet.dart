import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../models/fare.dart';
import '../../models/trip.dart';
import '../../viewmodels/plan_view_model.dart';
import '../widgets/press_scale.dart';
import '../widgets/route_badges.dart';
import 'trip_map_layers.dart';

/// Draggable sheet with the trip options, or the steps of the selected trip.
class TripSheet extends StatelessWidget {
  const TripSheet({
    super.key,
    required this.vm,
    required this.scroll,
    required this.onFocus,
    required this.onChooseStart,
  });

  final PlanViewModel vm;
  final ScrollController scroll;

  /// Fly the map to a step's location.
  final void Function(LatLng point) onFocus;
  final VoidCallback onChooseStart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 8,
      shadowColor: Colors.black38,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl))),
      clipBehavior: Clip.antiAlias,
      child: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          final selected = vm.selected;
          final List<Widget> body = switch (vm.status) {
            PlanStatus.needOrigin => _needOrigin(context),
            PlanStatus.noTrips => _noTrips(context),
            PlanStatus.results when selected != null => _steps(context, selected),
            _ => _options(context),
          };
          return CustomScrollView(
            controller: scroll,
            slivers: [
              const SliverToBoxAdapter(child: _Handle()),
              SliverToBoxAdapter(
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(animation),
                      child: child,
                    ),
                  ),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topCenter,
                    children: [...previous, ?current],
                  ),
                  child: Padding(
                    key: ValueKey('${vm.status}-${selected?.key}-${vm.sort}'),
                    // Clear of the floating navigation bar.
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 32 + MediaQuery.paddingOf(context).bottom),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ---- Options list -------------------------------------------------------

  List<Widget> _options(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final trips = vm.trips;
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              trips.length == 1 ? '1 way to get there' : '${trips.length} ways to get there',
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(tooltip: 'Close', onPressed: vm.closeResults, icon: const Icon(Icons.close_rounded)),
        ],
      ).poppyIn(0),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final s in TripSort.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: PressScale(
                child: ChoiceChip(
                  label: Text(s.label),
                  selected: vm.sort == s,
                  onSelected: (_) => vm.setSort(s),
                ),
              ),
            ),
        ]),
      ).poppyIn(1),
      const SizedBox(height: 12),
      for (final (i, t) in trips.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _TripOptionCard(trip: t, onTap: () => vm.select(t)).poppyIn(i + 2),
        ),
      const SizedBox(height: 4),
      Text(
        'Routes are not yet checked on the street. Times and fares are estimates.',
        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ).poppyIn(trips.length + 2),
    ];
  }

  // ---- Selected trip ------------------------------------------------------

  List<Widget> _steps(BuildContext context, TripOption trip) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final discounted = AppScope.of(context).settings.fareDiscount;
    final destination = vm.to?.name ?? 'your destination';
    final steps = <_StepData>[];
    var ride = 0;
    final lastRide = trip.rides.last;
    for (var i = 0; i < trip.legs.length; i++) {
      switch (trip.legs[i]) {
        case WalkLeg w:
          final next = i + 1 < trip.legs.length ? trip.legs[i + 1] : null;
          final near = next is RideLeg ? next.board.nearText : null;
          steps.add(_StepData(
            icon: Icons.directions_walk_rounded,
            color: scheme.onSurfaceVariant,
            title: switch (w.kind) {
              WalkKind.toStop => near == null ? 'Walk to the jeep stop' : 'Walk to the jeep stop $near',
              WalkKind.transfer => 'Walk to the next jeep',
              WalkKind.toDestination => 'Walk to $destination',
            },
            subtitle: '${formatDuration(vm.walkSecondsFor(w))} walk · ${formatDistance(vm.walkMetersFor(w))}'
                '${vm.walkIsStraight(w) ? ' (straight line, street path needs internet)' : ''}'
                '${vm.walkGoesAround(w) ? '\nThe mapped streets go around here. If you know a shorter path or gate, take it.' : ''}',
            point: w.to,
            walk: true,
          ));
        case RideLeg r:
          final color = rideColor(scheme, ride++);
          steps
            ..add(_StepData(
              icon: Icons.front_hand_rounded,
              color: color,
              title: r.waitTitle,
              subtitle: [?r.board.landmarkCue, r.lookText, if (r.boardsAtStart) RideLeg.startText].join('\n'),
              point: r.board.curb,
            ))
            ..add(_StepData(
              code: r.route.code,
              color: color,
              title: 'Ride ${r.route.code} toward ${r.toward}',
              subtitle: '${formatDistance(r.meters)} · ${formatDuration(r.seconds)} · ${r.fareText}',
              point: r.path[r.path.length ~/ 2],
            ))
            ..add(_StepData(
              icon: Icons.notifications_active_rounded,
              color: color,
              title: r.paraText,
              subtitle: [
                (identical(r, lastRide) ? r.afterAlightText : null) ??
                    'Get off at the pin, then walk to the next jeep',
                'Say "Lugar lang!" so the driver stops',
              ].join('\n'),
              point: r.alight.curb,
            ));
      }
    }

    return [
      Row(
        children: [
          IconButton(
            tooltip: 'All options',
            onPressed: () => vm.select(null),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 4),
          Expanded(child: _LegStrip(trip: trip)),
          const SizedBox(width: 8),
          _TimeAndFare(trip: trip, seconds: vm.tripSecondsFor(trip)),
        ],
      ).poppyIn(0),
      const SizedBox(height: 12),
      _GuideButton(trip: trip, vm: vm).poppyIn(1),
      const SizedBox(height: 8),
      for (final (i, s) in steps.indexed)
        _StepTile(data: s, first: i == 0, last: i == steps.length - 1, onTap: () => onFocus(s.point))
            .poppyIn(i + 1),
      const SizedBox(height: 12),
      DecoratedBox(
        decoration: ShapeDecoration(
          color: scheme.secondaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total fare ${formatFareEstimate(trip.fare)}${discounted ? ' (with discount)' : ''}',
                style: text.titleMedium?.copyWith(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'The fare guide inside the jeep takes precedence. Routes are unverified, so ask the driver '
                '"Moagi ba ni sa …?" (Does this pass …?) when unsure.',
                style: text.bodySmall?.copyWith(color: scheme.onSecondaryContainer),
              ),
            ],
          ),
        ),
      ).poppyIn(steps.length + 1),
    ];
  }

  // ---- Empty states -------------------------------------------------------

  List<Widget> _noTrips(BuildContext context) {
    final walk = vm.walkOnlyMeters;
    final walkable = walk != null && walk <= 1500;
    return [
      _Message(
        icon: walkable ? Icons.directions_walk_rounded : Icons.wrong_location_rounded,
        title: walkable ? 'It\'s a short walk' : 'No jeep route found',
        body: walkable
            ? 'About ${formatDistance(walk)}, ${formatDuration(vm.walkOnlySeconds!)} on foot. '
                'No bundled jeep route makes this trip faster.'
            : 'None of the bundled routes passes within 600 m of both points. '
                'Try a spot closer to a main road, or check the Routes tab.',
        actions: [FilledButton.tonal(onPressed: vm.closeResults, child: const Text('Change trip'))],
      ).poppyIn(0),
    ];
  }

  List<Widget> _needOrigin(BuildContext context) {
    final location = AppScope.of(context).location;
    return [
      _Message(
        icon: Icons.location_searching_rounded,
        title: 'Where are you starting?',
        body: 'Lugar Lang doesn\'t know your location yet. Turn on location, or choose a starting point.',
        actions: [
          FilledButton(onPressed: onChooseStart, child: const Text('Choose start')),
          FilledButton.tonal(
            onPressed: () async {
              await location.fix();
              vm.plan();
            },
            child: const Text('Use my location'),
          ),
        ],
      ).poppyIn(0),
    ];
  }
}

/// "Start trip": guidance with vibration, popup and notification near each para point and
/// the destination. Turns into "Stop trip" while this trip is being guided.
class _GuideButton extends StatelessWidget {
  const _GuideButton({required this.trip, required this.vm});

  final TripOption trip;
  final PlanViewModel vm;

  Future<void> _start(BuildContext context) async {
    final scope = AppScope.of(context);
    final guidance = scope.guidance;
    final messenger = ScaffoldMessenger.of(context);
    if (!scope.settings.tripNoticeSeen) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.navigation_rounded),
          title: const Text('Lugar Lang will follow your trip'),
          content: const Text(
            'While a trip is guided, Lugar Lang uses your location even when the screen is off or the app is '
            'closed, to alert you when to para and when you arrive. It stops when you arrive or tap Stop trip. '
            'Your location stays on your phone.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Start trip')),
          ],
        ),
      );
      if (go != true) return;
      await scope.settings.markTripNoticeSeen();
    }
    await scope.settings.allowLocation();
    final ok = await guidance.start(
      trip,
      destination: vm.toPoint!,
      destinationName: vm.to?.name ?? 'your destination',
    );
    if (!ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Turn on location so Lugar Lang can tell you when to para.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final guidance = AppScope.of(context).guidance;
    return ListenableBuilder(
      listenable: guidance,
      builder: (context, _) {
        final guiding = guidance.active && guidance.trip?.key == trip.key;
        return AnimatedSwitcher(
          duration: Motion.medium,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: Tween(begin: 0.9, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Motion.pop)),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: SizedBox(
            key: ValueKey(guiding),
            width: double.infinity,
            child: PressScale(
              child: guiding
                  ? FilledButton.tonalIcon(
                      onPressed: guidance.stop,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('Stop trip'),
                    )
                  : FilledButton.icon(
                      onPressed: () => _start(context),
                      icon: const Icon(Icons.navigation_rounded),
                      label: const Text('Start trip · alert me when to para'),
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          margin: const EdgeInsets.only(top: 10, bottom: 10),
          width: 36,
          height: 4,
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      );
}

class _TripOptionCard extends StatelessWidget {
  const _TripOptionCard({required this.trip, required this.onTap});

  final TripOption trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final transfers = switch (trip.transfers) {
      0 => 'No transfer',
      1 => '1 transfer',
      final n => '$n transfers',
    };
    return PressScale(
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LegStrip(trip: trip),
                      const SizedBox(height: 8),
                      Text(
                        [
                          'Walk ${formatDistance(trip.walkMeters)}',
                          transfers,
                          if (trip.rides.any((r) => r.boardsAtStart)) 'Easy seat',
                        ].join(' · '),
                        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _TimeAndFare(trip: trip),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 🚶 4 › [04L] › 🚶 2 › [13C] › 🚶 3
class _LegStrip extends StatelessWidget {
  const _LegStrip({required this.trip});

  final TripOption trip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final items = <Widget>[];
    var ride = 0;
    for (final leg in trip.legs) {
      if (items.isNotEmpty) items.add(Icon(Icons.chevron_right_rounded, size: 16, color: scheme.outline));
      switch (leg) {
        case WalkLeg w:
          items.add(Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.directions_walk_rounded, size: 18, color: scheme.onSurfaceVariant),
            Text('${(w.seconds / 60).ceil().clamp(1, 999)}', style: text.labelMedium),
          ]));
        case RideLeg r:
          items.add(RouteCodeBadge(code: r.route.code, small: true, hero: false, color: rideColor(scheme, ride++)));
      }
    }
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 2, runSpacing: 6, children: items);
  }
}

class _TimeAndFare extends StatelessWidget {
  const _TimeAndFare({required this.trip, this.seconds});

  final TripOption trip;

  /// Overrides the planner's estimate (e.g. with walks measured along the streets).
  final double? seconds;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(formatDuration(seconds ?? trip.totalSeconds).replaceFirst('≈ ', ''),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        Text(formatFareEstimate(trip.fare),
            style: text.labelLarge?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _StepData {
  const _StepData({
    required this.color,
    required this.title,
    required this.subtitle,
    required this.point,
    this.icon,
    this.code,
    this.walk = false,
  });

  final IconData? icon;
  final String? code;
  final Color color;
  final String title;
  final String subtitle;
  final LatLng point;
  final bool walk;
}

class _StepTile extends StatelessWidget {
  const _StepTile({required this.data, required this.first, required this.last, required this.onTap});

  final _StepData data;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final railColor = data.walk ? scheme.outlineVariant : data.color.withValues(alpha: 0.5);
    return PressScale(
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 56,
                  child: Column(
                    children: [
                      Expanded(child: _Rail(visible: !first, color: railColor)),
                      if (data.code != null)
                        RouteCodeBadge(code: data.code!, small: true, hero: false, color: data.color)
                      else
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: data.walk ? scheme.surfaceContainerHighest : data.color,
                          foregroundColor: data.walk ? scheme.onSurfaceVariant : _on(data.color),
                          child: Icon(data.icon, size: 18),
                        ),
                      Expanded(child: _Rail(visible: !last, color: railColor)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(data.title, style: text.titleSmall),
                        const SizedBox(height: 2),
                        Text(data.subtitle, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 4),
                  child: Icon(Icons.center_focus_strong_rounded, size: 18, color: scheme.outline),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Color _on(Color c) =>
      ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? Colors.white : Colors.black;
}

class _Rail extends StatelessWidget {
  const _Rail({required this.visible, required this.color});

  final bool visible;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Center(child: Container(width: 3, color: visible ? color : Colors.transparent));
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body, required this.actions});

  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: scheme.secondaryContainer,
            foregroundColor: scheme.onSecondaryContainer,
            child: Icon(icon, size: 28),
          ),
          const SizedBox(height: 12),
          Text(title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700), textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(body, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [for (final a in actions) PressScale(child: a)],
          ),
        ],
      ),
    );
  }
}

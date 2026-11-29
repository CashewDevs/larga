import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../models/jeep_route.dart';
import '../../viewmodels/routes_view_model.dart';
import '../widgets/press_scale.dart';
import '../widgets/route_badges.dart';
import 'route_detail_screen.dart';

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = AppScope.of(context).routes;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: vm,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Routes', style: text.headlineMedium),
                  const SizedBox(height: 2),
                  Text(
                    vm.data == null ? 'Jeepney routes in Metro Cebu' : '${vm.data!.routes.length} jeepney routes in Metro Cebu',
                    style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ).poppyIn(0),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: SearchBar(
                controller: _search,
                hintText: 'Code or landmark, e.g. 04L or Ayala',
                leading: const Icon(Icons.search_rounded),
                onChanged: vm.setQuery,
                trailing: [
                  AnimatedSwitcher(
                    duration: Motion.fast,
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: vm.query.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(
                            tooltip: 'Clear',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _search.clear();
                              vm.setQuery('');
                            },
                          ),
                  ),
                ],
              ),
            ).poppyIn(1),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.medium,
                child: switch (vm.state) {
                  LoadState.loading => const Center(key: ValueKey('loading'), child: CircularProgressIndicator()),
                  LoadState.error => _Message(
                      key: const ValueKey('error'),
                      icon: Icons.error_outline_rounded,
                      title: 'Could not load the route data',
                      body: '${vm.error}',
                    ),
                  LoadState.ready when vm.visible.isEmpty => _Message(
                      key: const ValueKey('empty'),
                      icon: Icons.search_off_rounded,
                      title: 'No routes match "${vm.query}"',
                      body: 'Try a code like 13C or a place like Colon, SM or IT Park.',
                    ),
                  LoadState.ready => _RouteList(
                      // New key when the result set changes, so the staggered entrance replays.
                      key: ValueKey(vm.visible.map((r) => r.code).join(',')),
                      routes: vm.visible,
                    ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RouteList extends StatelessWidget {
  const _RouteList({super.key, required this.routes});

  final List<JeepRoute> routes;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      // Clear of the floating navigation bar.
      padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: routes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) => RouteCard(route: routes[i]).poppyIn(i),
    );
  }
}

class RouteCard extends StatelessWidget {
  const RouteCard({super.key, required this.route});

  final JeepRoute route;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final first = route.directions.first;
    final ends = first.waypoints.length >= 2 ? '${first.waypoints.first.name} → ${first.waypoints.last.name}' : first.headsign;
    final km = (first.lengthMeters / 1000).toStringAsFixed(1);

    return PressScale(
      child: Card(
        child: InkWell(
          onTap: () => Navigator.of(context).push(RouteDetailScreen.page(route)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                RouteCodeBadge(code: route.code, minWidth: 76),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(route.name, style: text.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '$ends · $km km',
                        style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          InfoPill.type(context, route.type),
                          if (!route.verified) InfoPill.unverified(context),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: scheme.primary),
            const SizedBox(height: 12),
            Text(title, style: text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(body, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant), textAlign: TextAlign.center),
          ],
        ).poppyIn(0),
      ),
    );
  }
}

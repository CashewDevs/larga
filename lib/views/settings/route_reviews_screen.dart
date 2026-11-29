import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../models/jeep_route.dart';
import '../../models/route_review.dart';
import '../../viewmodels/route_reviews_view_model.dart';
import '../routes/route_detail_screen.dart';
import '../widgets/info_sheet.dart';
import '../widgets/press_scale.dart';
import '../widgets/route_badges.dart';

/// Settings → Route reviews: every route with riders' 👍 / 👎 (from its GitHub issue).
class RouteReviewsScreen extends StatefulWidget {
  const RouteReviewsScreen({super.key});

  static Route<void> page() => MaterialPageRoute(builder: (_) => const RouteReviewsScreen());

  @override
  State<RouteReviewsScreen> createState() => _RouteReviewsScreenState();
}

class _RouteReviewsScreenState extends State<RouteReviewsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.of(context).reviews?.load());
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final vm = scope.reviews;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final routes = scope.routes.data?.routes ?? const <JeepRoute>[];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: vm == null
            ? const SizedBox.shrink()
            : ListenableBuilder(
                listenable: vm,
                builder: (context, _) {
                  final rows = vm.rows(routes);
                  return RefreshIndicator(
                    onRefresh: () => vm.load(force: true),
                    child: CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                          sliver: SliverList.list(children: [
                            Row(children: [
                              IconButton(
                                tooltip: 'Back',
                                onPressed: () => Navigator.of(context).maybePop(),
                                icon: const Icon(Icons.arrow_back_rounded),
                              ),
                              const SizedBox(width: 4),
                              Expanded(child: Text('Route reviews', style: text.headlineSmall)),
                            ]).poppyIn(0),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 0, 12),
                              child: Text(
                                'Riders vote on whether each route is right. Tap a route to vote or '
                                'say what is different (needs a free GitHub account).',
                                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ).poppyIn(1),
                            Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(children: [
                                  for (final s in ReviewSort.values)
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
                              ),
                            ).poppyIn(2),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 0, 6),
                              child: AnimatedSwitcher(
                                duration: Motion.medium,
                                child: _StatusLine(key: ValueKey('${vm.state}-${vm.fetchedAt}'), vm: vm),
                              ),
                            ),
                          ]),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                          sliver: SliverList.separated(
                            itemCount: rows.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final (route, review) = rows[i];
                              return _ReviewCard(
                                key: ValueKey(route.code),
                                route: route,
                                review: review,
                                onTap: () => _showRoute(context, route, review, vm),
                              ).poppyIn(i + 3);
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  void _showRoute(BuildContext context, JeepRoute route, RouteReview? review, RouteReviewsViewModel vm) {
    final up = review?.up ?? 0, down = review?.down ?? 0, comments = review?.comments ?? 0;
    showInfoSheet(
      context,
      icon: RouteCodeBadge(code: route.code, hero: false),
      title: route.name,
      children: [
        InfoCard(title: review?.status.label ?? ReviewStatus.none.label, lines: [
          '👍 $up ${up == 1 ? 'rider says' : 'riders say'} it rides like this',
          '👎 $down ${down == 1 ? 'rider says' : 'riders say'} something is wrong',
          '💬 $comments ${comments == 1 ? 'comment' : 'comments'}',
        ]),
        const InfoText('On GitHub, react 👍 or 👎 to the first post, then comment with what is different '
            '(streets, stops, the code on the windshield) and when you rode it.'),
        PressScale(
          child: FilledButton.icon(
            onPressed: () => launchUrl(Uri.parse(vm.issueUrlFor(route.code)), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.how_to_vote_rounded),
            label: const Text('Vote or comment on GitHub'),
          ),
        ),
        PressScale(
          child: OutlinedButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(RouteDetailScreen.page(route));
            },
            icon: const Icon(Icons.map_rounded),
            label: const Text('See the route'),
          ),
        ),
      ],
    );
  }
}

/// "Updated just now" / "Checking GitHub…" / "Offline: votes from 3:05 PM".
class _StatusLine extends StatelessWidget {
  const _StatusLine({super.key, required this.vm});

  final RouteReviewsViewModel vm;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final at = vm.fetchedAt;
    final when = at == null ? null : TimeOfDay.fromDateTime(at).format(context);
    return switch (vm.state) {
      ReviewsState.loading => Text('Checking GitHub…', style: style),
      ReviewsState.error => Text(
          when == null ? '${vm.error} Pull down to try again.' : 'Offline: votes from $when. ${vm.error}',
          style: style?.copyWith(color: scheme.error),
        ),
      _ => Text(when == null ? 'Pull down to refresh' : 'Votes as of $when · pull down to refresh', style: style),
    };
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({super.key, required this.route, required this.review, required this.onTap});

  final JeepRoute route;
  final RouteReview? review;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final status = review?.status ?? ReviewStatus.none;
    return PressScale(
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                RouteCodeBadge(code: route.code, minWidth: 76, hero: false),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(route.name, style: text.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Row(children: [
                        _Count(icon: Icons.thumb_up_rounded, value: review?.up ?? 0),
                        const SizedBox(width: 14),
                        _Count(icon: Icons.thumb_down_rounded, value: review?.down ?? 0),
                        const SizedBox(width: 14),
                        _Count(icon: Icons.chat_bubble_rounded, value: review?.comments ?? 0),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatusPill(status),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.icon, required this.value});

  final IconData icon;
  final int value;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 4),
      Text('$value', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color)),
    ]);
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);

  final ReviewStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final (Color bg, Color fg) = switch (status) {
      ReviewStatus.looksRight =>
        dark ? (const Color(0xFF173A26), const Color(0xFF8BE0A8)) : (const Color(0xFFDDF5E5), const Color(0xFF146C34)),
      ReviewStatus.disputed => (scheme.errorContainer, scheme.onErrorContainer),
      ReviewStatus.mixed => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      ReviewStatus.none => (scheme.surfaceContainerHigh, scheme.onSurfaceVariant),
    };
    return DecoratedBox(
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(status.label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg)),
      ),
    );
  }
}

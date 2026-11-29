import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../models/fare.dart';
import '../../models/jeep_route.dart';
import '../../viewmodels/update_view_model.dart';
import '../widgets/icon_tile.dart';
import 'route_reviews_screen.dart';
import 'update_dialog.dart';
import '../widgets/info_sheet.dart';
import '../widgets/app_logo.dart';
import '../widgets/press_scale.dart';

const _repoUrl = repoUrl;

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sept', 'Oct', 'Nov', 'Dec'];

/// "2026-09-28" -> "Sept 28, 2026".
String _prettyDate(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final text = Theme.of(context).textTheme;

    final sections = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text('Settings', style: text.headlineMedium),
      ),
      _Section(
        title: 'Appearance',
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ListenableBuilder(
            listenable: scope.settings,
            builder: (context, _) => SizedBox(
              width: double.infinity,
              child: SegmentedButton<ThemeMode>(
                // Each segment's own icon is enough; a check mark too crowds "System" on small phones.
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: _OneLine('System'), icon: Icon(Icons.brightness_auto_rounded)),
                  ButtonSegment(value: ThemeMode.light, label: _OneLine('Light'), icon: Icon(Icons.light_mode_rounded)),
                  ButtonSegment(value: ThemeMode.dark, label: _OneLine('Dark'), icon: Icon(Icons.dark_mode_rounded)),
                ],
                selected: {scope.settings.themeMode},
                onSelectionChanged: (s) => scope.settings.setThemeMode(s.first),
              ),
            ),
          ),
        ),
      ),
      _Section(
        title: 'Fares',
        child: ListenableBuilder(
          listenable: Listenable.merge([scope.settings, scope.fares]),
          builder: (context, _) {
            final fares = scope.fares.table;
            final trad = fares.rateFor(JeepType.traditional);
            final modern = fares.rateFor(JeepType.modern);
            List<String> lines(FareRate r) => [
                  '${formatPeso(r.baseFare)} for the first ${r.baseKm.round()} km',
                  '+ ₱${r.perKm.toStringAsFixed(2)} for every km after that',
                  '${fares.discountPercent.round()}% off with discount (at least ${formatPeso(r.discountMin)})',
                ];
            return Column(children: [
              SwitchListTile(
                secondary: const IconTile(Icons.school_rounded),
                title: Text('${fares.discountLabel} discount'),
                subtitle: Text('${fares.discountPercent.round()}% off estimated fares'),
                value: scope.settings.fareDiscount,
                onChanged: scope.settings.setFareDiscount,
              ),
              _DetailTile(
                icon: Icons.payments_rounded,
                title: 'Current rates',
                summary: 'Traditional ${formatPeso(trad.baseFare)} · Modern ${formatPeso(modern.baseFare)}',
                onTap: () => showInfoSheet(
                  context,
                  icon: const IconTile(Icons.payments_rounded),
                  title: 'Current rates',
                  children: [
                    InfoCard(title: 'Traditional jeep', lines: lines(trad)),
                    InfoCard(title: 'Modern jeep', lines: lines(modern)),
                    InfoText('In effect since ${_prettyDate(fares.effective)}.'),
                    InfoNote(fares.note),
                  ],
                ),
              ),
            ]);
          },
        ),
      ),
      _Section(
        title: 'Data & updates',
        child: ListenableBuilder(
          listenable: scope.routes,
          builder: (context, _) {
            final data = scope.routes.data;
            final source = scope.routes.usingDownloaded ? 'Downloaded update' : 'Bundled with the app';
            return Column(children: [
              _DetailTile(
                icon: Icons.directions_bus_rounded,
                title: data == null ? 'Routes' : '${data.routes.length} jeepney routes',
                summary: data == null ? 'Loading…' : 'Works offline · ${_prettyDate(data.updated)}',
                onTap: data == null
                    ? null
                    : () => showInfoSheet(
                          context,
                          icon: const IconTile(Icons.directions_bus_rounded),
                          title: '${data.routes.length} jeepney routes',
                          children: [
                            InfoCard(title: 'Route data', lines: [
                              'Updated ${_prettyDate(data.updated)}',
                              source,
                              'Works without internet',
                            ]),
                            const InfoText('Route lines and stops come from OpenStreetMap, mapped by volunteers. '
                                'The list of routes and their sources is on GitHub.'),
                            const InfoNote('Every route is unverified until checked on the street. '
                                'If a jeep goes another way, use "Report a wrong route".'),
                          ],
                          linkLabel: 'See every route and its source',
                          linkUrl: '$_repoUrl/blob/main/docs/ROUTES.md',
                        ),
              ),
              const _UpdateTile(),
            ]);
          },
        ),
      ),
      _Section(
        title: 'Community',
        child: Column(children: [
          _DetailTile(
            icon: Icons.how_to_vote_rounded,
            title: 'Route reviews',
            summary: 'Vote on whether routes are right',
            onTap: () => Navigator.of(context).push(RouteReviewsScreen.page()),
          ),
          ListTile(
            leading: const IconTile(Icons.flag_rounded),
            title: const Text('Report a wrong route'),
            subtitle: const Text('Opens a GitHub issue'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => _open('$_repoUrl/issues/new?title=${Uri.encodeComponent('Wrong route: ')}'),
          ),
          ListTile(
            leading: const IconTile(Icons.edit_location_alt_rounded),
            title: const Text('Report a map problem'),
            subtitle: const Text('A missing road or gate? Fix it on OpenStreetMap'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => _open('https://www.openstreetmap.org/fixthemap'),
          ),
        ]),
      ),
      _Section(
        title: 'Privacy & terms',
        child: Column(children: [
          ListTile(
            leading: const IconTile(Icons.privacy_tip_rounded),
            title: const Text('Privacy policy'),
            subtitle: const Text('Location stays on your phone'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => _open(privacyUrl),
          ),
          ListTile(
            leading: const IconTile(Icons.gavel_rounded),
            title: const Text('Terms of use'),
            subtitle: const Text('Free, as is; routes are unverified'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => _open(termsUrl),
          ),
          ListTile(
            leading: const IconTile(Icons.mail_rounded),
            title: const Text('Contact'),
            subtitle: const Text('Questions or problems: GitHub issues'),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => _open(contactUrl),
          ),
        ]),
      ),
      _Section(
        title: 'Attributions',
        child: Column(children: [
          _DetailTile(
            icon: Icons.map_rounded,
            title: 'OpenStreetMap',
            summary: 'Map, routes and walking paths',
            onTap: () => showInfoSheet(
              context,
              icon: const IconTile(Icons.map_rounded),
              title: '© OpenStreetMap contributors',
              children: const [
                InfoText('The map, the jeepney route lines and stops, and the walking paths come from '
                    'OpenStreetMap, made by volunteers. Its data is available under the Open Database '
                    'License (ODbL).'),
                InfoText('Walking directions are calculated by OSRM on routing.openstreetmap.de, '
                    'run by FOSSGIS e.V.'),
              ],
              linkLabel: 'openstreetmap.org/copyright',
              linkUrl: 'https://www.openstreetmap.org/copyright',
            ),
          ),
          _DetailTile(
            icon: Icons.storefront_rounded,
            title: 'Overture Maps Foundation',
            summary: 'Offline place search',
            onTap: () => showInfoSheet(
              context,
              icon: const IconTile(Icons.storefront_rounded),
              title: 'Overture Maps Foundation',
              children: const [
                InfoText('The shops, schools and offices you can search without internet come from '
                    'Overture Maps Places, with data from Meta, Microsoft, Foursquare and AllThePlaces.'),
                InfoText('License: CDLA Permissive 2.0 (Foursquare records: Apache 2.0; '
                    'AllThePlaces: CC0).'),
              ],
              linkLabel: 'Overture attribution',
              linkUrl: 'https://docs.overturemaps.org/attribution/',
            ),
          ),
          _DetailTile(
            icon: Icons.menu_book_rounded,
            title: 'Cebu Jeepneys',
            summary: 'Route reference',
            onTap: () => showInfoSheet(
              context,
              icon: const IconTile(Icons.menu_book_rounded),
              title: 'Cebu Jeepneys by John Mercado Lee',
              children: const [
                InfoText('Cebu Jeepneys by John Mercado Lee was consulted as a reference while choosing '
                    'routes. No content from it is copied into Lugar Lang.'),
              ],
              linkLabel: 'cebujeepneys.weebly.com',
              linkUrl: 'https://cebujeepneys.weebly.com',
            ),
          ),
          _DetailTile(
            icon: Icons.font_download_rounded,
            title: 'Open-source licenses',
            summary: 'Font, packages and data',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Lugar Lang',
              applicationVersion: appVersion,
              applicationIcon: const Padding(padding: EdgeInsets.all(12), child: AppLogo(size: 56)),
            ),
          ),
          ListTile(
            leading: const AppLogo(size: 40),
            title: const Text('Lugar Lang is open source'),
            subtitle: const Text('Version $appVersion · MIT license', maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => _open(_repoUrl),
          ),
        ]),
      ),
    ];

    return SafeArea(
      bottom: false,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(16, 20, 16, 24 + MediaQuery.paddingOf(context).bottom),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (context, i) => sections[i].poppyIn(i),
      ),
    );
  }
}

/// A segment label that shrinks a little instead of wrapping on small phones / large text.
class _OneLine extends StatelessWidget {
  const _OneLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));
}

/// A one-line summary with an arrow; tapping shows the details in a popup.
class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.title, required this.summary, this.onTap});

  final IconData icon;
  final String title;
  final String summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: IconTile(icon),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: onTap == null ? null : Icon(Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.outline),
        onTap: onTap,
      );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: scheme.primary)),
        ),
        Card(child: child),
      ],
    );
  }
}

/// "Check for updates": latest GitHub release → newer routes/fares now, newer app as an APK link.
class _UpdateTile extends StatelessWidget {
  const _UpdateTile();

  @override
  Widget build(BuildContext context) {
    final updates = AppScope.of(context).updates;
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: updates,
      builder: (context, _) {
        final release = updates.release;
        final (String subtitle, IconData icon) = switch (updates.status) {
          UpdateStatus.idle => ('Lugar Lang v$appVersion · tap to check', Icons.system_update_rounded),
          UpdateStatus.checking => ('Checking GitHub…', Icons.system_update_rounded),
          UpdateStatus.upToDate => ('You have the latest routes and fares.', Icons.check_circle_rounded),
          UpdateStatus.updated => ('Updated: ${updates.changes.join(', ')}. Already in use.', Icons.check_circle_rounded),
          UpdateStatus.noRelease => ('No release has been published yet.', Icons.info_outline_rounded),
          UpdateStatus.error => (updates.error ?? 'Update check failed.', Icons.error_outline_rounded),
        };
        return Column(
          children: [
            ListTile(
              leading: IconTile(icon, error: updates.status == UpdateStatus.error),
              title: const Text('Check for updates'),
              subtitle: AnimatedSwitcher(
                duration: Motion.medium,
                layoutBuilder: (current, previous) =>
                    Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                child: Text(subtitle, key: ValueKey(subtitle)),
              ),
              trailing: AnimatedSwitcher(
                duration: Motion.fast,
                child: updates.checking
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.refresh_rounded, key: ValueKey('refresh')),
              ),
              onTap: updates.checking ? null : updates.check,
            ),
            AnimatedSize(
              duration: Motion.medium,
              curve: Motion.pop,
              alignment: Alignment.topCenter,
              child: release != null && (updates.appUpdateAvailable || updates.dataNeedsNewerApp)
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            updates.dataNeedsNewerApp
                                ? 'New route data needs the new app version ${release.version}.'
                                : 'Lugar Lang ${release.version} is available (you have $appVersion).',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            switch (updates.downloadState) {
                              DownloadState.downloading => updates.progress == null
                                  ? 'Downloading…'
                                  : 'Downloading… ${(updates.progress! * 100).round()}%',
                              DownloadState.ready => 'Downloaded. Tap Install to finish.',
                              _ => 'Downloads inside the app, then Android asks you to install it. Your settings stay.',
                            },
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          PressScale(
                            child: FilledButton.icon(
                              onPressed: () => showUpdateDialog(
                                context,
                                updates,
                                needed: updates.dataNeedsNewerApp && !updates.appUpdateAvailable,
                                startDownload: updates.downloadState == DownloadState.idle ||
                                    updates.downloadState == DownloadState.failed,
                              ),
                              icon: Icon(updates.downloadState == DownloadState.ready
                                  ? Icons.install_mobile_rounded
                                  : Icons.download_rounded),
                              label: Text(updates.downloadState == DownloadState.ready
                                  ? 'Install Lugar Lang ${release.version}'
                                  : 'Update to Lugar Lang ${release.version}'),
                            ),
                          ),
                          const SizedBox(height: 6),
                          PressScale(
                            child: OutlinedButton.icon(
                              onPressed: () => showUpdateDialog(context, updates,
                                  needed: updates.dataNeedsNewerApp && !updates.appUpdateAvailable),
                              icon: const Icon(Icons.article_rounded),
                              label: const Text("What's new"),
                            ),
                          ),
                        ],
                      ).poppyIn(0),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        );
      },
    );
  }
}

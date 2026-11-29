import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../models/fare.dart';
import '../../models/jeep_route.dart';
import '../../viewmodels/update_view_model.dart';
import '../widgets/icon_tile.dart';
import '../widgets/larga_logo.dart';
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
            String rule(FareRate r) =>
                '${formatPeso(r.baseFare)} first ${r.baseKm.round()} km + ₱${r.perKm.toStringAsFixed(2)}/km';
            return Column(children: [
              SwitchListTile(
                secondary: const IconTile(Icons.school_rounded),
                title: Text('${fares.discountLabel} discount'),
                subtitle: Text('${fares.discountPercent.round()}% off estimated fares'),
                value: scope.settings.fareDiscount,
                onChanged: scope.settings.setFareDiscount,
              ),
              ListTile(
                leading: const IconTile(Icons.payments_rounded),
                title: const Text('Current rates'),
                subtitle: Text('Traditional: ${rule(trad)}\nModern: ${rule(modern)}\n'
                    'Since ${_prettyDate(fares.effective)}. ${fares.note}'),
                isThreeLine: true,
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
            final source = scope.routes.usingDownloaded ? 'downloaded update' : 'bundled with the app';
            return Column(children: [
              ListTile(
                leading: const IconTile(Icons.directions_bus_rounded),
                title: Text(data == null ? 'Routes' : '${data.routes.length} jeepney routes'),
                subtitle: Text(data == null
                    ? 'Loading…'
                    : 'Data of ${_prettyDate(data.updated)} ($source). Works offline. '
                        'Unverified until checked on the street.'),
              ),
              const _UpdateTile(),
            ]);
          },
        ),
      ),
      _Section(
        title: 'Help',
        child: ListTile(
          leading: const IconTile(Icons.flag_rounded),
          title: const Text('Report a wrong route'),
          subtitle: const Text('Opens a GitHub issue'),
          trailing: const Icon(Icons.open_in_new_rounded),
          onTap: () => _open('$_repoUrl/issues/new?title=${Uri.encodeComponent('Wrong route: ')}'),
        ),
      ),
      _Section(
        title: 'Attributions',
        child: Column(children: [
          ListTile(
            leading: const IconTile(Icons.map_rounded),
            title: const Text('© OpenStreetMap contributors'),
            subtitle: const Text('Map tiles, map data, route geometry and walking paths, ODbL. '
                'Walking routes by OSRM on routing.openstreetmap.de (FOSSGIS).'),
            onTap: () => _open('https://www.openstreetmap.org/copyright'),
          ),
          ListTile(
            leading: const IconTile(Icons.storefront_rounded),
            title: const Text('Overture Maps Foundation'),
            subtitle: const Text('Offline place search (Overture Maps Places: Meta, Microsoft, Foursquare, '
                'AllThePlaces), CDLA Permissive 2.0'),
            onTap: () => _open('https://docs.overturemaps.org/attribution/'),
          ),
          ListTile(
            leading: const IconTile(Icons.menu_book_rounded),
            title: const Text('Cebu Jeepneys by John Mercado Lee'),
            subtitle: const Text('Route reference, CC BY-NC 3.0'),
            onTap: () => _open('https://cebujeepneys.weebly.com'),
          ),
          ListTile(
            leading: const LargaLogo(size: 40),
            title: const Text('Larga $appVersion is open source'),
            subtitle: const Text('MIT license · github.com/CashewDevs/larga'),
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
          UpdateStatus.idle => ('Larga v$appVersion. Tap to look for new routes, fares and app versions.', Icons.system_update_rounded),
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
                                : 'Larga ${release.version} is available (you have $appVersion).',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'The download opens in your browser. Android will ask you to allow installing apps '
                            'from it; your settings and saved data are kept.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 12),
                          PressScale(
                            child: FilledButton.icon(
                              onPressed: () => launchUrl(Uri.parse(updates.downloadUrl!),
                                  mode: LaunchMode.externalApplication),
                              icon: const Icon(Icons.download_rounded),
                              label: Text('Download Larga ${release.version}'),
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

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';

const _repoUrl = 'https://github.com/CashewDevs/larga';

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
        child: Text('Settings', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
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
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_rounded)),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_rounded)),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_rounded)),
                ],
                selected: {scope.settings.themeMode},
                onSelectionChanged: (s) => scope.settings.setThemeMode(s.first),
              ),
            ),
          ),
        ),
      ),
      _Section(
        title: 'Route data',
        child: ListenableBuilder(
          listenable: scope.routes,
          builder: (context, _) {
            final data = scope.routes.data;
            return Column(children: [
              ListTile(
                leading: const Icon(Icons.dataset_outlined),
                title: const Text('Data version'),
                subtitle: Text(data == null ? 'Loading…' : 'v${data.version} · updated ${data.updated}'),
              ),
              ListTile(
                leading: const Icon(Icons.directions_bus_outlined),
                title: Text(data == null ? 'Routes' : '${data.routes.length} jeepney routes'),
                subtitle: const Text('Bundled with the app, works offline. Unverified until checked on the street.'),
              ),
            ]);
          },
        ),
      ),
      _Section(
        title: 'Help',
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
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
            leading: const Icon(Icons.map_outlined),
            title: const Text('© OpenStreetMap contributors'),
            subtitle: const Text('Route geometry and map data, ODbL'),
            onTap: () => _open('https://www.openstreetmap.org/copyright'),
          ),
          ListTile(
            leading: const Icon(Icons.layers_outlined),
            title: const Text('© CARTO'),
            subtitle: const Text('Voyager and Dark Matter map tiles'),
            onTap: () => _open('https://carto.com/attributions'),
          ),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('Cebu Jeepneys by John Mercado Lee'),
            subtitle: const Text('Route reference, CC BY-NC 3.0'),
            onTap: () => _open('https://cebujeepneys.weebly.com'),
          ),
          ListTile(
            leading: const Icon(Icons.code_rounded),
            title: const Text('Larga is open source'),
            subtitle: const Text('MIT license · github.com/CashewDevs/larga'),
            onTap: () => _open(_repoUrl),
          ),
        ]),
      ),
    ];

    return SafeArea(
      bottom: false,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (context, i) => sections[i].poppyIn(i),
      ),
    );
  }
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

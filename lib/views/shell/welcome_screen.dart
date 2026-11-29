import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/motion.dart';
import '../widgets/icon_tile.dart';
import '../widgets/app_logo.dart';
import '../widgets/press_scale.dart';

/// First run: what the app does, what happens to your location, and the terms, shown before
/// Android asks for location (Google Play requires this disclosure first). Pops true for
/// "Allow location", false for "Not now". Leaving it any other way is not consent.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static Future<bool> show(BuildContext context) async =>
      await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const WelcomeScreen(),
      )) ??
      false;

  static Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    var i = 0;
    return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  children: [
                    const Align(alignment: Alignment.centerLeft, child: AppLogo(size: 64)).poppyIn(i++),
                    const SizedBox(height: 20),
                    Text('Welcome to Lugar Lang', style: text.headlineMedium).poppyIn(i++),
                    const SizedBox(height: 6),
                    Text(
                      'Find which jeepney to ride in Metro Cebu, where to wait and where to para.',
                      style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ).poppyIn(i++),
                    const SizedBox(height: 24),
                    const _Point(
                      icon: Icons.my_location_rounded,
                      title: 'Your location stays on your phone',
                      body: 'Lugar Lang uses it to plan trips from where you are and to alert you when to para. '
                          'To draw walking paths, only the start and end of each walk are sent to the '
                          'OpenStreetMap routing service.',
                    ).poppyIn(i++),
                    const _Point(
                      icon: Icons.public_rounded,
                      title: 'Free map services',
                      body: 'Map pictures, online place search and walking paths come from free OpenStreetMap '
                          'servers, which see your internet address like any website. No account, no tracking.',
                    ).poppyIn(i++),
                    const _Point(
                      icon: Icons.fact_check_rounded,
                      title: 'Routes are not yet checked on the street',
                      body: 'Route lines come from volunteers and riders. Fares are estimates. When unsure, '
                          'ask the driver; the fare guide inside the jeep is what counts.',
                    ).poppyIn(i++),
                    const _Point(
                      icon: Icons.health_and_safety_rounded,
                      title: 'Stay safe',
                      body: 'Watch the road, not your phone. Cross only where it is safe.',
                    ).poppyIn(i++),
                    const SizedBox(height: 8),
                    Wrap(spacing: 4, children: [
                      TextButton(onPressed: () => _open(privacyUrl), child: const Text('Privacy policy')),
                      TextButton(onPressed: () => _open(termsUrl), child: const Text('Terms of use')),
                    ]).poppyIn(i++),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'By continuing, you agree to the Terms of use.',
                      textAlign: TextAlign.center,
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    PressScale(
                      child: FilledButton.icon(
                        onPressed: () => Navigator.of(context).pop(true),
                        icon: const Icon(Icons.my_location_rounded),
                        label: const Text('Allow location'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    PressScale(
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Not now, I will search places'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

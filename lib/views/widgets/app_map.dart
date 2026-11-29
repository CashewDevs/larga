import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_scope.dart';
import '../../services/service_config.dart';
import 'icon_tile.dart';
import 'info_sheet.dart';
import 'press_scale.dart';

const cebuCenter = LatLng(10.3157, 123.8954);
final metroCebuBounds = LatLngBounds(const LatLng(9.95, 123.55), const LatLng(10.75, 124.25));

/// Map with OpenStreetMap tiles (darkened in dark mode), visible attribution and the my-location dot.
class AppMap extends StatelessWidget {
  const AppMap({
    super.key,
    required this.controller,
    this.initialCenter = cebuCenter,
    this.initialZoom = 13,
    this.initialCameraFit,
    this.layers = const [],
    this.onMapReady,
    this.onLongPress,
    this.attributionPadding = EdgeInsets.zero,
  });

  final MapController controller;
  final LatLng initialCenter;
  final double initialZoom;
  final CameraFit? initialCameraFit;
  final List<Widget> layers;
  final VoidCallback? onMapReady;
  final void Function(LatLng point)? onLongPress;
  final EdgeInsets attributionPadding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: initialCenter,
        initialZoom: initialZoom,
        initialCameraFit: initialCameraFit,
        minZoom: 10,
        maxZoom: 19,
        backgroundColor: dark ? const Color(0xFF1B1B1D) : const Color(0xFFF2F0EB),
        cameraConstraint: CameraConstraint.containCenter(bounds: metroCebuBounds),
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onMapReady: onMapReady,
        onLongPress: onLongPress == null ? null : (_, point) => onLongPress!(point),
      ),
      children: [
        // OpenStreetMap standard tiles: free, no API key. Usage policy requires an identifying
        // User-Agent (userAgentPackageName) and visible attribution; tiles are cached on device.
        TileLayer(
          key: ValueKey(dark),
          urlTemplate: ServiceConfigRepository.current.tileUrl,
          maxNativeZoom: 19,
          userAgentPackageName: 'com.akihito0.lugarlang',
          tileBuilder: dark ? _darkTileBuilder : null,
        ),
        ...layers,
        const MyLocationLayer(),
        MapAttribution(padding: attributionPadding),
      ],
    );
  }
}

/// Dark map from the light tiles: invert + 180° hue rotation (keeps water blue, parks green),
/// then dimmed slightly with a lifted black point so it sits on the app's dark surfaces.
Widget _darkTileBuilder(BuildContext context, Widget tile, TileImage _) => ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        0.471, -1.173, -0.118, 0, 223, //
        -0.349, -0.353, -0.118, 0, 223, //
        -0.349, -1.173, 0.702, 0, 223, //
        0, 0, 0, 1, 0, //
      ]),
      child: tile,
    );

class MyLocationLayer extends StatelessWidget {
  const MyLocationLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final location = AppScope.of(context).location;
    return ListenableBuilder(
      listenable: location,
      builder: (context, _) {
        final position = location.position;
        return MarkerLayer(markers: [
          if (position != null) Marker(point: position, width: 64, height: 64, child: const MyLocationDot()),
        ]);
      },
    );
  }
}

/// Blue dot with a white ring and a soft pulsing halo.
class MyLocationDot extends StatelessWidget {
  const MyLocationDot({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primary.withValues(alpha: 0.22)),
        )
            .animate(onPlay: (c) => c.repeat())
            .scaleXY(begin: 0.4, end: 1, duration: 1600.ms, curve: Curves.easeOut)
            .fadeOut(begin: 1, duration: 1600.ms, curve: Curves.easeIn),
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.primary,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 2))],
          ),
        ).animate().scaleXY(begin: 0, end: 1, duration: 450.ms, curve: Curves.easeOutBack),
      ],
    );
  }
}

/// Always-visible tile/data attribution, as required by the OpenStreetMap tile usage policy.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.all(8) + padding,
          child: Material(
            color: scheme.surface.withValues(alpha: 0.85),
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => showMapCredits(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  '© OpenStreetMap contributors',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Map data credit and licence, plus a link to report map errors (FOSSGIS requires it).
Future<void> showMapCredits(BuildContext context) {
  Future<void> open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  return showInfoSheet(
    context,
    icon: const IconTile(Icons.map_rounded),
    title: 'Map data',
    children: [
      const InfoText('Map data © OpenStreetMap contributors, available under the Open Database License '
          '(ODbL). Map pictures by the OpenStreetMap Foundation; walking paths by OSRM on FOSSGIS servers.'),
      const InfoText('See something wrong on the map, like a missing road or gate? Anyone can fix it on '
          'OpenStreetMap, and the fix reaches every app that uses it.'),
      PressScale(
        child: FilledButton.icon(
          onPressed: () => open('https://www.openstreetmap.org/fixthemap'),
          icon: const Icon(Icons.edit_location_alt_rounded),
          label: const Text('Report a map problem'),
        ),
      ),
      PressScale(
        child: OutlinedButton.icon(
          onPressed: () => open('https://www.openstreetmap.org/copyright'),
          icon: const Icon(Icons.copyright_rounded),
          label: const Text('Copyright and licence'),
        ),
      ),
    ],
  );
}

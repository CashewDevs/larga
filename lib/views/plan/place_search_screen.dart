import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../models/place.dart';
import '../../viewmodels/place_search_view_model.dart';
import '../widgets/press_scale.dart';

/// Full-screen place picker: landmarks on jeep routes and bundled places as you type,
/// OpenStreetMap search on submit.
class PlaceSearchScreen extends StatefulWidget {
  const PlaceSearchScreen({super.key, required this.title, required this.allowMyLocation});

  final String title;
  final bool allowMyLocation;

  static Future<Place?> open(BuildContext context, {required String title, bool allowMyLocation = false}) =>
      Navigator.of(context).push<Place>(MaterialPageRoute(
        builder: (_) => PlaceSearchScreen(title: title, allowMyLocation: allowMyLocation),
      ));

  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  late final PlaceSearchViewModel _vm;
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    final scope = AppScope.of(context);
    _vm = PlaceSearchViewModel(
      landmarks: scope.routes.data?.landmarks ?? const [],
      service: scope.placeSearch,
      directory: scope.places?.load(),
    );
  }

  @override
  void dispose() {
    _vm.dispose();
    _text.dispose();
    super.dispose();
  }

  void _pick(Place place) => Navigator.of(context).pop(place);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: _vm,
                      builder: (context, _) => TextField(
                        controller: _text,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onChanged: _vm.setQuery,
                        onSubmitted: (_) => _vm.submit(),
                        decoration: InputDecoration(
                          hintText: widget.title,
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _vm.query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () {
                                    _text.clear();
                                    _vm.setQuery('');
                                  },
                                ),
                          contentPadding: const EdgeInsets.symmetric(vertical: 14),
                          border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(100)), borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: _vm,
                builder: (context, _) => _results(context, scheme),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _results(BuildContext context, ColorScheme scheme) {
    final q = _vm.query.trim();
    var i = 0;
    final children = <Widget>[
      if (widget.allowMyLocation && q.isEmpty)
        _PlaceTile(
          icon: Icons.my_location_rounded,
          title: 'My location',
          subtitle: 'Use the GPS',
          onTap: () => _pick(const Place.myLocation()),
        ).poppyIn(i++),
      if (_vm.local.isNotEmpty) _Header(q.isEmpty ? 'Landmarks on jeep routes' : 'Landmarks').poppyIn(i++),
      for (final p in _vm.local.take(40))
        _PlaceTile(
          icon: Icons.location_city_rounded,
          title: p.name,
          subtitle: p.subtitle,
          onTap: () => _pick(p),
        ).poppyIn(i++),
      if (_vm.places.isNotEmpty) const _Header('Places').poppyIn(i++),
      for (final p in _vm.places)
        _PlaceTile(
          icon: Icons.storefront_rounded,
          title: p.name,
          subtitle: p.subtitle,
          onTap: () => _pick(p),
        ).poppyIn(i++),
      if (q.length >= 2) ...[
        const _Header('More places online (OpenStreetMap)'),
        switch (_vm.onlineState) {
          OnlineSearchState.idle => _PlaceTile(
              icon: Icons.travel_explore_rounded,
              title: 'Search “$q” online',
              subtitle: 'Press search on the keyboard, or tap here',
              onTap: _vm.submit,
            ),
          OnlineSearchState.loading => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          OnlineSearchState.error => _PlaceTile(
              icon: Icons.wifi_off_rounded,
              title: 'Could not search online',
              subtitle: '${_vm.error} Tap to try again.',
              onTap: _vm.submit,
            ),
          OnlineSearchState.done when _vm.online.isEmpty => const _PlaceTile(
              icon: Icons.search_off_rounded,
              title: 'No places found in Metro Cebu',
              subtitle: 'Try another name, or long-press the map to drop a pin',
            ),
          OnlineSearchState.done => Column(children: [
              for (final (k, p) in _vm.online.indexed)
                _PlaceTile(icon: Icons.place_outlined, title: p.name, subtitle: p.subtitle, onTap: () => _pick(p))
                    .poppyIn(k),
            ]),
        },
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Text(
          'Tip: you can also long-press the map to drop a pin.\nOnline search by OpenStreetMap Nominatim.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    ];
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      children: children,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Text(text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({required this.icon, required this.title, this.subtitle, this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PressScale(
      enabled: onTap != null,
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: scheme.secondaryContainer,
          foregroundColor: scheme.onSecondaryContainer,
          child: Icon(icon, size: 20),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: subtitle == null ? null : Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

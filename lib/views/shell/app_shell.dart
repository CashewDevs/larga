import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../viewmodels/trip_guidance_view_model.dart';
import '../plan/plan_screen.dart';
import '../plan/trip_alert_popup.dart';
import '../routes/routes_screen.dart';
import '../../viewmodels/update_view_model.dart';
import '../settings/settings_screen.dart';
import '../settings/update_dialog.dart';
import 'welcome_screen.dart';
import '../widgets/press_scale.dart';

/// Bottom navigation (Plan / Routes / Settings). Only the selected tab is on screen;
/// the others are kept offstage so they keep their state (scroll, map camera).
/// Tabs are built on first visit, so their entrance animations play when first opened.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  // Tabs left to right: Routes, Plan (home, in the middle), Settings.
  int _index = 1;
  final _visited = <int>{1};

  /// Drives the entrance of the newly selected tab. Lives in the shell (not inside a tab's
  /// TickerMode) so it always runs.
  late final _entrance = AnimationController(vsync: this, duration: Motion.medium, value: 1);

  static const _pages = <Widget>[RoutesScreen(), PlanScreen(), SettingsScreen()];

  TripGuidanceViewModel? _guidance;
  bool _alertOpen = false;
  int _alertToken = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Trip alerts pop up over whichever tab is showing.
    final guidance = AppScope.of(context).guidance;
    if (guidance != _guidance) {
      _guidance?.removeListener(_onGuidance);
      _guidance = guidance..addListener(_onGuidance);
    }
  }

  Future<void> _onGuidance() async {
    final alert = _guidance?.takePopup();
    if (alert == null || !mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    if (_alertOpen) navigator.pop(); // a newer alert replaces the one on screen
    _alertOpen = true;
    final token = ++_alertToken;
    await showTripAlert(context, alert);
    if (token == _alertToken) _alertOpen = false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _welcomeAndLocate());
  }

  /// First run: explain location use before Android asks for it (Play policy, Data Privacy
  /// Act). Location starts only once the user allowed it.
  Future<void> _welcomeAndLocate() async {
    final scope = AppScope.of(context);
    if (!scope.settings.welcomed) {
      final allow = await WelcomeScreen.show(context);
      await scope.settings.finishWelcome(allowLocation: allow);
    }
    if (scope.settings.locationConsent) await scope.location.start();
    await _checkForUpdates();
  }

  /// Once a day: newer routes and fares apply at once (with a short note); a newer app
  /// version shows its release notes and a Download button.
  Future<void> _checkForUpdates() async {
    final updates = AppScope.of(context).updates;
    final popup = await updates.checkIfDue();
    if (!mounted) return;
    unawaited(updates.cleanDownloads());
    if (popup && updates.release != null) {
      await showUpdateDialog(context, updates, needed: updates.dataNeedsNewerApp && !updates.appUpdateAvailable);
    } else if (updates.status == UpdateStatus.updated) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated: ${updates.changes.join(', ')}')),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _guidance?.removeListener(_onGuidance);
    _entrance.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the system settings: pick up a newly granted permission / enabled GPS.
    final scope = AppScope.of(context);
    if (state == AppLifecycleState.resumed && scope.settings.locationConsent) scope.location.start(request: false);
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _visited.add(index);
    });
    _entrance.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          for (var i = 0; i < _pages.length; i++)
            if (_visited.contains(i)) _TabPage(active: i == _index, entrance: _entrance, child: _pages[i]),
        ],
      ),
      // Floats over the content; pages get its height as bottom padding (MediaQuery).
      extendBody: true,
      bottomNavigationBar: _NavBar(index: _index, onSelect: _select),
    );
  }
}

/// Floating navigation bar: each tab shows its icon with its full name underneath; the
/// selected one gets a blue pill behind the icon and a blue name.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  static const _items = [
    (Icons.directions_bus_outlined, Icons.directions_bus_rounded, 'Routes'),
    (Icons.map_outlined, Icons.map_rounded, 'Plan'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: ShapeDecoration(
            color: scheme.brightness == Brightness.light ? scheme.surfaceContainerLowest : scheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
            shadows: softShadow(context, strength: 1.4),
          ),
          // A fixed-height bar: very large system text would not fit it.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Row(
              children: [
                for (final (i, (icon, selectedIcon, label)) in _items.indexed)
                  Expanded(
                    child: _NavItem(
                      icon: icon,
                      selectedIcon: selectedIcon,
                      label: label,
                      selected: i == index,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: PressScale(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: Motion.medium,
                curve: Curves.easeOutCubic,
                width: selected ? 56 : 40,
                height: 30,
                decoration: ShapeDecoration(
                  color: selected ? scheme.primary : scheme.primary.withValues(alpha: 0),
                  shape: const StadiumBorder(),
                ),
                child: AnimatedSwitcher(
                  duration: Motion.medium,
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: animation, curve: Motion.pop)),
                    child: child,
                  ),
                  child: Icon(
                    selected ? selectedIcon : icon,
                    key: ValueKey(selected),
                    size: 22,
                    color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // The whole name, always: it shrinks a little rather than being cut off.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedDefaultTextStyle(
                  duration: Motion.medium,
                  style: text.labelMedium!.copyWith(
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                  child: Text(label, maxLines: 1, softWrap: false),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabPage extends StatelessWidget {
  const _TabPage({required this.active, required this.entrance, required this.child});

  final bool active;
  final Animation<double> entrance;
  final Widget child;

  static const _idle = AlwaysStoppedAnimation<double>(1);

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: entrance, curve: Curves.easeOutCubic);
    // Offstage: not painted, not hit-testable, hidden from accessibility, but state is kept.
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: FadeTransition(
          opacity: active ? curve : _idle,
          child: ScaleTransition(
            scale: active ? Tween(begin: 0.98, end: 1.0).animate(curve) : _idle,
            child: child,
          ),
        ),
      ),
    );
  }
}

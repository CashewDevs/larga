import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../../viewmodels/trip_guidance_view_model.dart';
import '../plan/plan_screen.dart';
import '../plan/trip_alert_popup.dart';
import '../routes/routes_screen.dart';
import '../settings/settings_screen.dart';

/// Bottom navigation (Plan / Routes / Settings). Only the selected tab is on screen;
/// the others are kept offstage so they keep their state (scroll, map camera).
/// Tabs are built on first visit, so their entrance animations play when first opened.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  int _index = 0;
  final _visited = <int>{0};

  /// Drives the entrance of the newly selected tab. Lives in the shell (not inside a tab's
  /// TickerMode) so it always runs.
  late final _entrance = AnimationController(vsync: this, duration: Motion.medium, value: 1);

  static const _pages = <Widget>[PlanScreen(), RoutesScreen(), SettingsScreen()];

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
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.of(context).location.start());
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
    if (state == AppLifecycleState.resumed) AppScope.of(context).location.start(request: false);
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map_rounded), label: 'Plan'),
          NavigationDestination(
              icon: Icon(Icons.directions_bus_outlined), selectedIcon: Icon(Icons.directions_bus_rounded), label: 'Routes'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
        ],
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

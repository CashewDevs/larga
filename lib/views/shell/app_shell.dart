import 'package:flutter/material.dart';

import '../../core/app_scope.dart';
import '../../core/motion.dart';
import '../plan/plan_screen.dart';
import '../routes/routes_screen.dart';
import '../settings/settings_screen.dart';

/// Bottom navigation (Plan / Routes / Settings). Tabs keep their state and are
/// built on first visit, so their entrance animations play when first opened.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  final _visited = <int>{0};

  static const _pages = <Widget>[PlanScreen(), RoutesScreen(), SettingsScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.of(context).location.start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the system settings: pick up a newly granted permission / enabled GPS.
    if (state == AppLifecycleState.resumed) AppScope.of(context).location.start(request: false);
  }

  void _select(int index) => setState(() {
        _index = index;
        _visited.add(index);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          for (var i = 0; i < _pages.length; i++)
            if (_visited.contains(i)) _TabPage(active: i == _index, child: _pages[i]),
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
  const _TabPage({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !active,
      child: TickerMode(
        enabled: active,
        child: AnimatedOpacity(
          opacity: active ? 1 : 0,
          duration: Motion.medium,
          curve: Curves.easeOut,
          child: AnimatedScale(
            scale: active ? 1 : 0.98,
            duration: Motion.medium,
            curve: Curves.easeOutCubic,
            child: ExcludeSemantics(excluding: !active, child: child),
          ),
        ),
      ),
    );
  }
}

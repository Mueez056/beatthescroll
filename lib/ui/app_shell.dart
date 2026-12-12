import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/focus_controller.dart';
import '../state/user_store.dart';
import 'screens/favourites_screen.dart';
import 'screens/focus_screen.dart';
import 'screens/home_screen.dart';
import 'screens/places_screen.dart';
import 'screens/progress_screen.dart';

/// Bottom-navigation host for the signed-in experience.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.deviceId});
  final String deviceId;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  bool _restored = false;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final focus = context.watch<FocusController>();
    final store = context.watch<UserStore>();

    // Give the focus controller access to today's sessions (daily challenge)
    // and restore an interrupted session once the profile has loaded.
    focus.todaysSessions = () => store.todaysSessions;
    if (!_restored && store.profile != null) {
      _restored = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        focus.restore(store.profile!, widget.deviceId);
        if (focus.hasActiveSession && mounted) _go(1);
      });
    }

    final pages = [
      HomeScreen(onStartFocus: () => _go(1), onOpenPlaces: () => _go(2)),
      const FocusScreen(),
      const PlacesScreen(),
      FavouritesScreen(onFindPlaces: () => _go(2)),
      const ProgressScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(
            icon: Badge(isLabelVisible: focus.hasActiveSession, child: const Icon(Icons.timer_outlined)),
            selectedIcon: const Icon(Icons.timer_rounded),
            label: 'Focus',
          ),
          const NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Places'),
          const NavigationDestination(icon: Icon(Icons.favorite_border_rounded), selectedIcon: Icon(Icons.favorite_rounded), label: 'Saved'),
          const NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights_rounded), label: 'Progress'),
        ],
      ),
    );
  }
}
